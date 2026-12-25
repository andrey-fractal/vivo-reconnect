#!/bin/zsh
# Установка для текущего пользователя. Существующую копию не перезаписываем.
set -eu
umask 077
cd "${0:A:h}"
if [[ "$(id -u)" == 0 ]]; then
  print -u2 "Запустите установку из своей учётной записи без sudo."
  exit 1
fi
label=$(/usr/bin/plutil -extract Label raw LaunchAgent.plist)
domain="gui/$(/usr/bin/id -u)"
agent="$HOME/Library/LaunchAgents/$label.plist"
app="$HOME/Applications/Vivo Reconnect.app"
base="$HOME/Library/Application Support/Vivo Reconnect"

if [[ ! -d /Applications/pcsuite.app ]]; then
  print -u2 "Сначала установите vivo Office Kit в папку «Программы» и подключите vivo X300 вручную."
  exit 1
fi
if [[ -e "$app" || -e "$base" || -e "$agent" ]]; then
  print -u2 "Найдена предыдущая установка Vivo Reconnect. Файлы оставлены без изменений."
  exit 1
fi

./test.command
./build.command
/usr/bin/plutil -replace ProgramArguments.0 -string "$base/VivoWatch" -o build/LaunchAgent.plist LaunchAgent.plist
/usr/bin/plutil -lint build/LaunchAgent.plist
mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents" "$base"
/usr/bin/ditto 'build/Vivo Reconnect.app' "$app"
/usr/bin/install -m 700 build/VivoWatch "$base/VivoWatch"
/usr/bin/install -m 600 build/LaunchAgent.plist "$agent"
/bin/launchctl enable "$domain/$label"
/bin/launchctl bootstrap "$domain" "$agent"
print "Автозапуск включён. Для нажатия Connect разрешите Vivo Reconnect управлять интерфейсом в настройках macOS."
/usr/bin/open -g -W "$app" --args --authorize
