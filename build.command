#!/bin/zsh
# Сборка локальной копии в build. Установленную версию этот скрипт не изменяет.
set -eu
cd "${0:A:h}"
mkdir -p "build/Vivo Reconnect.app/Contents/MacOS"
cp Info.plist "build/Vivo Reconnect.app/Contents"
swiftc -O -module-cache-path build/modules Shared.swift Selection.swift Press.swift -o 'build/Vivo Reconnect.app/Contents/MacOS/Vivo Reconnect'
codesign --force --sign - --identifier local.vivoreconnect.helper --timestamp=none 'build/Vivo Reconnect.app'
codesign --verify --strict 'build/Vivo Reconnect.app'
swiftc -O -module-cache-path build/modules Shared.swift Watcher.swift -o build/VivoWatch
print "Сборка находится в папке build."
