import AppKit
import Darwin
// Наблюдатель следит за изменением файла состояния через kqueue. События пробуждения
// объединяются. Если Office Kit закрыли вручную, он останется закрытым.
import Foundation

let configURL = kit.appendingPathComponent("config.json")
let clickApp = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
  "Applications/Vivo Reconnect.app")
let waits: [TimeInterval] = [30, 90, 180, 300]
final class Watcher {
  var source: DispatchSourceFileSystemObject?
  var debounce: DispatchWorkItem?
  var timer: DispatchSourceTimer?
  var lastMessage = ""
  var failures = 0
  var next: TimeInterval = 0
  var mayLaunch = true
  var asleep = false
  var busy = false
  var triedReopen = false
  var checkResult: Date?
  var scheduleTime: TimeInterval = 0
  var uptime: TimeInterval { ProcessInfo.processInfo.systemUptime }
  func log(_ s: String) {
    if lastMessage != s {
      note("watch", s)
      lastMessage = s
    }
  }
  func watch() {
    guard source == nil else { return }
    let fd = open(configURL.path, O_EVTONLY | O_CLOEXEC)
    guard fd >= 0 else { return }
    let s = DispatchSource.makeFileSystemObjectSource(
      fileDescriptor: fd, eventMask: [.write, .rename, .delete, .revoke], queue: .main)
    s.setCancelHandler { close(fd) }
    s.setEventHandler { [weak self] in
      guard let self = self, let active = self.source else { return }
      if !active.data.intersection([.rename, .delete, .revoke]).isEmpty {
        active.cancel()
        self.source = nil
      }
      if !self.asleep { self.schedule(2.5) }
    }
    source = s
    s.resume()
  }
  func schedule(_ delay: TimeInterval) {
    let t = uptime + delay
    if debounce != nil && scheduleTime <= t { return }
    debounce?.cancel()
    let block = DispatchWorkItem { [weak self] in
      self?.debounce = nil
      self?.check()
    }
    debounce = block
    scheduleTime = t
    DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: block)
  }
  func reset() {
    failures = 0
    next = 0
    triedReopen = false
    checkResult = nil
  }
  func check() {
    if asleep || busy { return }
    watch()
    guard unlocked() else {
      log("locked")
      return
    }
    guard let proc = runningKit() else {
      reset()
      if mayLaunch && FileManager.default.fileExists(atPath: kitApp.path) {
        mayLaunch = false
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.activates = false
        cfg.hides = true
        cfg.arguments = ["--openAsHidden"]
        log("launch-office-kit")
        NSWorkspace.shared.openApplication(at: kitApp, configuration: cfg) { _, err in
          DispatchQueue.main.async {
            if err != nil { self.log("launch-failed") }
            self.schedule(14)
          }
        }
      } else {
        log("kit-closed")
      }
      return
    }
    mayLaunch = false
    let state = linkState()
    guard state == .offline else {
      reset()
      log(state.rawValue)
      return
    }
    guard proc.isFinishedLaunching else {
      schedule(12)
      return
    }
    if let d = proc.launchDate, Date().timeIntervalSince(d) < 12 {
      schedule(13 - Date().timeIntervalSince(d))
      return
    }
    if let start = checkResult {
      let url = store.appendingPathComponent("button.log")
      if let data = try? url.resourceValues(forKeys: [.contentModificationDateKey]),
        let d = data.contentModificationDate, d >= start,
        let last = (try? String(contentsOf: url, encoding: .utf8))?.split(separator: "\n").last
      {
        checkResult = nil
        if last.hasSuffix("sidebar-not-found") && !triedReopen {
          triedReopen = true
          let cfg = NSWorkspace.OpenConfiguration()
          cfg.activates = false
          cfg.addsToRecentItems = false
          log("reopen-window")
          NSWorkspace.shared.openApplication(at: kitApp, configuration: cfg) { _, _ in }
          next = uptime + 3
          schedule(3.5)
          return
        }
        if last.hasSuffix("accessibility-required") {
          log("permission-needed")
          next = uptime + 240
        }
      }
    }
    if next > uptime {
      schedule(next - uptime + 0.2)
      return
    }
    let delay = waits[min(failures, waits.count - 1)]
    next = uptime + delay
    failures = min(failures + 1, waits.count - 1)
    log("offline, retry \(Int(delay))s")
    busy = true
    checkResult = Date()
    let cfg = NSWorkspace.OpenConfiguration()
    cfg.activates = false
    cfg.arguments = ["--connect"]
    cfg.addsToRecentItems = false
    NSWorkspace.shared.openApplication(at: clickApp, configuration: cfg) { _, err in
      DispatchQueue.main.async {
        self.busy = false
        if err != nil { self.log("helper-launch-failed") }
        self.schedule(4)
        DispatchQueue.main.asyncAfter(deadline: .now() + 14) { [self] in
          if self.checkResult != nil { self.check() }
        }
      }
    }
    schedule(delay + 0.5)
  }
  func start() {
    let center = NSWorkspace.shared.notificationCenter
    for event in [
      NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
      NSWorkspace.sessionDidResignActiveNotification,
    ] {
      center.addObserver(forName: event, object: nil, queue: .main) { [weak self] _ in
        self?.asleep = true
        self?.debounce?.cancel()
        self?.debounce = nil
      }
    }
    for event in [
      NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
      NSWorkspace.sessionDidBecomeActiveNotification,
    ] {
      center.addObserver(forName: event, object: nil, queue: .main) { [weak self] _ in
        self?.asleep = false
        self?.reset()
        self?.schedule(7)
      }
    }
    for event in [
      NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
    ] {
      center.addObserver(forName: event, object: nil, queue: .main) { [weak self] n in
        if let p = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
          p.bundleIdentifier == bundle
        {
          self?.mayLaunch = false
          self?.reset()
          self?.schedule(6)
        }
      }
    }
    DistributedNotificationCenter.default().addObserver(
      forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main
    ) { [weak self] _ in
      self?.asleep = false
      self?.reset()
      self?.schedule(6)
    }
    let t = DispatchSource.makeTimerSource(queue: .main)
    t.schedule(deadline: .now() + 300, repeating: 300, leeway: .seconds(25))
    t.setEventHandler { [weak self] in self?.check() }
    timer = t
    t.resume()
    watch()
    log("started")
    schedule(runningKit() == nil ? 12 : 1)
  }
}
@main struct Service {
  static func main() {
    if CommandLine.arguments.contains("--status") {
      print(
        "Office Kit: \(runningKit() != nil), unlocked: \(unlocked()), X300: \(linkState().rawValue)"
      )
      return
    }
    let w = Watcher()
    w.start()
    withExtendedLifetime(w) { RunLoop.main.run() }
  }
}
