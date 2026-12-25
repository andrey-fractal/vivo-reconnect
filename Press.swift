// Нажатие через интерфейс универсального доступа Office Kit без координат и эмуляции клавиш.
import AppKit
import ApplicationServices

typealias Element = AXUIElement
let openMenu: Set<String> = ["Connect", "Подключить"]
let footers: Set<String> = [
  "Connect to other devices", "Подключиться к другим устройствам",
  "Подключение к другим устройствам",
]
let titles: Set<String> = ["Connect to my devices", "Подключение к моим устройствам"]
let ready = connectLabels
let forbidden = blockedLabels
let homeLabels: Set<String> = ["Home", "Главный экран"]
let notesLabels: Set<String> = ["Notes", "Заметки"]
func attr(_ e: Element, _ key: String) -> CFTypeRef? {
  var obj: CFTypeRef?
  guard AXUIElementCopyAttributeValue(e, key as CFString, &obj) == .success else { return nil }
  return obj
}
func children(_ e: Element, _ limit: Int = 24) -> [Element] {
  var list: CFArray?
  guard AXUIElementCopyAttributeValues(e, "AXChildren" as CFString, 0, limit, &list) == .success
  else { return [] }
  return list as? [Element] ?? []
}
func role(_ e: Element) -> String { attr(e, "AXRole") as? String ?? "" }
func label(_ e: Element) -> String {
  for k in ["AXValue", "AXTitle", "AXDescription"] {
    if let s = attr(e, k) as? String, !s.isEmpty { return normalized(s) }
  }
  return ""
}
func pressable(_ e: Element) -> Bool {
  var a: CFArray?
  guard AXUIElementCopyActionNames(e, &a) == .success else { return false }
  return (a as? [String] ?? []).contains("AXPress") && attr(e, "AXEnabled") as? Bool != false
}
func pause(_ s: Double) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }
func webView(_ e: Element, depth: Int = 0) -> Element? {
  if role(e) == "AXWebArea" {
    let url = attr(e, "AXURL")
    let path = (url as? URL)?.path ?? (url as? String).flatMap { URL(string: $0)?.path } ?? ""
    return path.hasPrefix(kitApp.path + "/Contents/Resources/") && path.hasSuffix("/index.html")
      ? e : nil
  }
  if depth < 8 {
    for c in children(e, 8) { if let x = webView(c, depth: depth + 1) { return x } }
  }
  return nil
}
struct Item {
  let label: String
  let path: [Element]
}
func getItems(_ root: Element, limit: Int = 95, stopAtNotes: Bool = false) -> [Item] {
  var result = [Item]()
  var budget = limit
  var done = false
  func walk(_ el: Element, _ path: [Element]) {
    if budget <= 0 || path.count > 18 || done { return }
    budget -= 1
    let r = role(el)
    let p = path + [el]
    if ["AXStaticText", "AXButton", "AXLink", "AXHeading"].contains(r) {
      let s = label(el)
      if !s.isEmpty { result.append(Item(label: s, path: p)) }
      if (stopAtNotes && notesLabels.contains(s)) || footers.contains(s) { done = true }
      if r == "AXStaticText" || (r != "AXHeading" && !s.isEmpty) { return }
    }
    if ["AXTextArea", "AXTextField", "AXImage", "AXMenuBar", "AXTable", "AXOutline"].contains(r) {
      return
    }
    for child in children(el, 22) { walk(child, p) }
  }
  walk(root, [])
  return result
}
func shared(_ a: Item, _ b: Item) -> [Element] {
  var path = [Element]()
  for (x, y) in zip(a.path, b.path) {
    if !CFEqual(x, y) { break }
    path.append(x)
  }
  return path
}
struct Sidebar {
  let root: Element
  let command: Item
  let web: Element
}
func findBar(_ app: Element) -> Sidebar? {
  for win in attr(app, "AXWindows") as? [Element] ?? [] {
    guard let web = webView(win) else { continue }
    let items = getItems(web, limit: 95, stopAtNotes: true)
    guard let h = items.firstIndex(where: { homeLabels.contains($0.label) }),
      let n = items.firstIndex(where: { notesLabels.contains($0.label) }), h < n,
      let cmd = items[(h + 1)..<n].first(where: { openMenu.contains($0.label) })
    else { continue }
    let common = shared(items[h], items[n])
    guard common.count >= 2, let menu = common.last,
      cmd.path.contains(where: { CFEqual($0, menu) }),
      let at = cmd.path.firstIndex(where: { CFEqual($0, menu) }), at > 0
    else { continue }
    // У Office Kit список устройств находится рядом с группой Home / Connect / Notes.
    return Sidebar(root: cmd.path[at - 1], command: cmd, web: web)
  }
  return nil
}
func control(_ item: Item) -> Element? {
  for e in item.path.suffix(3).reversed() {
    if ["AXList", "AXWebArea", "AXWindow", "AXListItem"].contains(role(e)) { break }
    if pressable(e) { return e }
  }
  return nil
}
func press(_ item: Item) -> Bool {
  guard unlocked(), linkState() == .offline, let button = control(item),
    let leaf = item.path.last, label(leaf) == item.label
  else { return false }
  return AXUIElementPerformAction(button, "AXPress" as CFString) == .success
}
func dialogItems(_ bar: Sidebar) -> [Item] {
  let panel = getItems(bar.root, limit: 160)
  if panel.contains(where: { titles.contains($0.label) })
    && panel.contains(where: { footers.contains($0.label) })
  {
    return panel
  }
  // В части версий Electron между боковой панелью и пунктами меню есть
  // дополнительные группы. Берём только начало дерева до данных текущей вкладки.
  return getItems(bar.web, limit: 145)
}
func summary(_ items: [Item]) -> String {
  let allowed = ready.union(forbidden).union(titles).union(openMenu).union(homeLabels).union(
    notesLabels
  ).union([
    name, "Initiate connection", "Инициировать подключение", "Connect to other devices", "Settings",
  ])
  return items.filter { allowed.contains($0.label) || targetName($0.label) }.prefix(15).map {
    item in
    let kinds = item.path.map { role($0).replacingOccurrences(of: "AX", with: "") }
    let short = kinds.map { $0 == "Group" ? "g" : $0 }.joined(separator: ".")
    return item.label + "(" + short + ")"
  }.joined(separator: ", ")
}
func deviceRow(_ all: [Item]) -> [Item]? {
  guard let start = all.firstIndex(where: { titles.contains($0.label) }) else { return nil }
  let slice = Array(all.dropFirst(start + 1).prefix(while: { !footers.contains($0.label) }))
  let targets = slice.filter { targetName($0.label) }
  guard targets.count == 1, let target = targets.first else { return nil }
  // В обычной разметке берём один элемент списка. Для версий Chromium,
  // которые сворачивают список, допускается только единственная строка
  // с именем и кнопкой между заголовком и нижней ссылкой Office Kit.
  if let list = target.path.lastIndex(where: { role($0) == "AXList" }),
    list + 1 < target.path.count - 1
  {
    let row = target.path[list + 1]
    let matches = slice.filter { $0.path.contains(where: { CFEqual($0, row) }) }
    if matches.count > 1 { return matches }
  }
  guard all.contains(where: { footers.contains($0.label) }),
    slice.filter({ ready.contains($0.label) || $0.label == "Disconnect" || $0.label == "Отключить" }
    ).count == 1
  else { return nil }
  for parent in target.path.dropLast().suffix(4).reversed() {
    let row = slice.filter { $0.path.contains(where: { CFEqual($0, parent) }) }
    if row.count > 1 && row.count <= 5
      && row.allSatisfy({ item in
        targetName(item.label) || ready.contains(item.label) || forbidden.contains(item.label)
          || ["Recently connected", "Недавние подключения"].contains(item.label)
      })
    {
      return row
    }
  }
  return nil
}
func check(_ test: Bool) -> String {
  guard let proc = runningKit(), unlocked() else { return "kit-closed-or-locked" }
  if !test && linkState() != .offline { return "skip-\(linkState().rawValue)" }
  let app = AXUIElementCreateApplication(proc.processIdentifier)
  AXUIElementSetMessagingTimeout(app, 0.65)
  AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
  var bar: Sidebar?
  for wait in [0.0, 0.35, 0.9, 1.25] {
    if wait > 0 { pause(wait) }
    bar = findBar(app)
    if bar != nil { break }
  }
  guard let b = bar else { return "sidebar-not-found" }
  var items = dialogItems(b)
  let isOpen = items.contains(where: { titles.contains($0.label) })
  if test {
    if CommandLine.arguments.contains("--test-menu") && !isOpen, let c = control(b.command),
      openMenu.contains(b.command.label)
    {
      let result = AXUIElementPerformAction(c, "AXPress" as CFString)
      note("test", "open-menu \(result.rawValue)")
      pause(1.6)
      if let updated = findBar(app) { items = dialogItems(updated) }
    }
    let status = deviceRow(items) != nil
    note("test", summary(items))
    return
      "check menu=\(control(b.command) != nil) dialog=\(items.contains(where:{titles.contains($0.label)})) targetRow=\(status) link=\(linkState().rawValue)"
  }
  if !isOpen {
    guard press(b.command) else { return "menu-unavailable" }
  }
  for delay in [0.45, 0.9, 1.5, 2.5, 3.0] {
    pause(delay)
    guard linkState() == .offline, unlocked() else { return "state-changed" }
    guard let current = findBar(app) else { continue }
    items = dialogItems(current)
    guard let entries = deviceRow(items) else { continue }
    if entries.contains(where: { forbidden.contains($0.label) }) { return "connected-or-busy" }
    guard let index = connectionChoice(entries.map { $0.label }),
      let leaf = entries.first(where: { targetName($0.label) })?.path.last,
      targetName(label(leaf))
    else { continue }
    return press(entries[index]) ? "pressed-connect" : "button-unavailable"
  }
  note("test", summary(items))
  return "waiting-for-device"
}
@main struct Press {
  static func main() {
    _ = NSApplication.shared
    NSApp.setActivationPolicy(.accessory)
    let args = CommandLine.arguments
    let request = args.contains("--authorize")
    let trusted =
      request
      ? AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
      : AXIsProcessTrusted()
    let message: String
    if !trusted {
      message = "accessibility-required"
    } else if request {
      message = "accessibility-ok"
    } else {
      message = check(!args.contains("--connect"))
    }
    note("button", message)
    print(message)
    if request && !trusted { pause(0.6) }
  }
}
