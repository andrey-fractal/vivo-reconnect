import AppKit
import Foundation

let base = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
  "Library/Application Support")
let kit = base.appendingPathComponent("pcsuite")
let store = base.appendingPathComponent("Vivo Reconnect")
let name = "vivo X300"
let bundle = "com.vivo.pcsuite"
let kitApp = URL(fileURLWithPath: "/Applications/pcsuite.app")
func runningKit() -> NSRunningApplication? {
  NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first {
    !$0.isTerminated && $0.bundleURL?.path == kitApp.path
  }
}
func json(_ url: URL) -> [String: Any]? {
  guard let data = try? Data(contentsOf: url), data.count < 2_000_000 else { return nil }
  return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
}
enum Link: String {
  case connected, offline, anotherDevice, unknown, unpaired
}
func link(_ config: [String: Any]?, _ history: [String: Any]?) -> Link {
  guard let h = history, let phone = h["last_time_phone"] as? [String: Any],
    let id = phone["mobileDeviceId"] as? String, !id.isEmpty,
    phone["model"] as? String == name, phone["mobileDeviceName"] as? String == name,
    phone["isOpenIdSame"] as? Bool == true,
    phone["deviceType"] as? String == "phone"
  else { return .unpaired }
  guard let c = config, c["appVersion"] != nil else { return .unknown }
  let ids = c["getConnectedDeviceIdList"] as? [String] ?? []
  let ble = c["getConnectedDeviceBleIdList"] as? [String] ?? []
  if ids.contains(id) || ble.contains(phone["bleId"] as? String ?? "none") { return .connected }
  if !ids.isEmpty || !ble.isEmpty
    || !(c["getConnectedDeviceInfoList"] as? [[String: Any]] ?? []).isEmpty
  {
    return .anotherDevice
  }
  return .offline
}
func linkState() -> Link {
  link(
    json(kit.appendingPathComponent("config.json")),
    json(kit.appendingPathComponent("historyPhone.json")))
}
func note(_ file: String, _ text: String) {
  let url = store.appendingPathComponent(file + ".log")
  let data = Data(("\(ISO8601DateFormatter().string(from:Date()))  \(text)\n").utf8)
  if let out = try? FileHandle(forWritingTo: url) {
    defer { try? out.close() }
    if (try? out.seekToEnd()) ?? 0 > 65536 { try? out.truncate(atOffset: 0) }
    try? out.write(contentsOf: data)
  } else {
    try? data.write(to: url, options: .atomic)
  }
}
func unlocked() -> Bool {
  guard let s = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
  return (s["CGSSessionScreenIsLocked"] as? Bool != true)
    && (s["kCGSSessionOnConsoleKey"] as? Bool != false)
}
