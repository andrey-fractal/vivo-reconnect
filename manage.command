#!/bin/zsh
# Управление установленным помощником от имени текущего пользователя.
set -u
label="local.vivoreconnect.watcher"
domain="gui/$(/usr/bin/id -u)"
job="$domain/$label"
agent="$HOME/Library/LaunchAgents/$label.plist"
base="$HOME/Library/Application Support/Vivo Reconnect"
app="$HOME/Applications/Vivo Reconnect.app"
if [[ ! -x "$base/VivoWatch" || ! -e "$app" || ! -f "$agent" ]]; then
  print "Приложение не установлено или его файлы перемещены."
  exit 1
fi
status() {
  if /bin/launchctl print "$job" >/dev/null 2>&1; then
    print "Автоподключение включено."
  else
    print "Автоподключение остановлено."
  fi
  if "$base/VivoWatch" --status | /usr/bin/grep -q 'Office Kit: true, .*X300: connected'; then
    print "vivo X300 подключён."
  else
    print "Активное соединение с vivo X300 не найдено."
  fi
}
status
print
print "1  Включить автоподключение и автозапуск"
print "2  Остановить до следующего входа в macOS"
print "3  Выключить автоподключение и автозапуск"
print "4  Проверить разрешение macOS"
print "5  Открыть папку с журналами"
print "Enter  Закрыть"
read -r "choice?Выбор  "
case "$choice" in
  1)
    /bin/launchctl enable "$job" || exit 1
    /bin/launchctl print "$job" >/dev/null 2>&1 || /bin/launchctl bootstrap "$domain" "$agent" || exit 1
    /bin/launchctl kickstart "$job" || exit 1
    status ;;
  2|3)
    if [[ "$choice" == 3 ]]; then /bin/launchctl disable "$job" || exit 1; fi
    if /bin/launchctl print "$job" >/dev/null 2>&1; then /bin/launchctl bootout "$job" || exit 1; fi
    status ;;
  4)
    /usr/bin/open -g -W "$app" --args --authorize
    if /usr/bin/tail -1 "$base/button.log" | /usr/bin/grep -q 'accessibility-ok'; then
      print "Универсальный доступ разрешён."
    else
      print "Если переключатель уже включён, выделите старую строку Vivo Reconnect и удалите её кнопкой «−»."
      print "Затем перетащите Vivo Reconnect из открывшегося окна Finder в список Универсального доступа и включите переключатель."
      /usr/bin/open -R "$app"
      /usr/bin/open 'x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility'
    fi ;;
  5) /usr/bin/open "$base" ;;
  *) exit 0 ;;
esac
