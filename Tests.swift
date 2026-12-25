import Foundation

@main struct Tests {
  static func main() {
    // Эти данные вымышлены. Для запуска тестов не нужны Office Kit и телефон.
    let id = "example-phone"
    let item: [String: Any] = [
      "mobileDeviceId": id,
      "bleId": "example-ble",
      "model": "vivo X300",
      "mobileDeviceName": "vivo X300",
      "deviceType": "phone",
      "isOpenIdSame": true,
    ]
    let h: [String: Any] = ["last_time_phone": item]
    let disconnected: [String: Any] = ["appVersion": "test"]
    precondition(link(disconnected, h) == .offline)
    var connected = disconnected
    connected["getConnectedDeviceIdList"] = [id]
    precondition(link(connected, h) == .connected)
    connected["getConnectedDeviceIdList"] = ["someone-else"]
    precondition(link(connected, h) == .anotherDevice)
    precondition(link(nil, h) == .unknown)
    precondition(link(disconnected, nil) == .unpaired)
    precondition(
      link(["appVersion": "test", "getConnectedDeviceBleIdList": ["example-ble"]], h) == .connected)
    precondition(
      link(["appVersion": "test", "getConnectedDeviceBleIdList": ["other-ble"]], h)
        == .anotherDevice)
    var changed = item
    changed["isOpenIdSame"] = false
    precondition(link(disconnected, ["last_time_phone": changed]) == .unpaired)
    changed = item
    changed["mobileDeviceName"] = "Someone else"
    precondition(link(disconnected, ["last_time_phone": changed]) == .unpaired)
    precondition(connectionChoice(["vivo X300 Recently connected", "Connect now"]) == 1)
    precondition(connectionChoice(["vivo X300", "Recently connected", "Connect now"]) == 2)
    precondition(connectionChoice(["vivo X300", "Connected", "Disconnect"]) == nil)
    precondition(connectionChoice(["vivo X300 Pro", "Connect now"]) == nil)
    precondition(connectionChoice(["vivo X300", "Connect now", "vivo X300", "Connect now"]) == nil)
    precondition(connectionChoice(["vivo X300 Недавние подключения", "Подключиться"]) == 1)
    precondition(connectionChoice(["vivo X300", "Initiate connection"]) == nil)
    precondition(connectionChoice(["vivo X300", "Disconnect", "Connect now"]) == nil)
    print("Пройдено 9 проверок состояния и 8 проверок выбора кнопки.")
  }
}
