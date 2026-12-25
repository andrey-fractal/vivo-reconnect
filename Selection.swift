import Foundation

// Chromium может объединить имя и пометку о последнем подключении в один текст.
func normalized(_ s: String) -> String {
  s.split(whereSeparator: { $0.isWhitespace || $0 == "\u{200B}" }).joined(separator: " ")
}
func targetName(_ s: String) -> Bool {
  let label = normalized(s)
  return [
    "vivo X300", "vivo X300 Recently connected", "vivo X300Recently connected",
    "vivo X300 Недавние подключения", "vivo X300Недавние подключения",
  ].contains(label)
}
let connectLabels: Set<String> = ["Connect now", "Подключиться", "Connect", "Подключить"]
let blockedLabels: Set<String> = [
  "Disconnect", "Отключить", "Connected", "Подключено", "Connecting", "Подключение",
  "Cancel connection", "Отменить подключение",
]
func connectionChoice(_ labels: [String]) -> Int? {
  let labels = labels.map(normalized)
  guard labels.filter(targetName).count == 1,
    !labels.contains(where: { blockedLabels.contains($0) })
  else { return nil }
  let commands = labels.indices.filter { connectLabels.contains(labels[$0]) }
  return commands.count == 1 ? commands.first : nil
}
