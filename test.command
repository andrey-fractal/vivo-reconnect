#!/bin/zsh
set -eu
cd "${0:A:h}"
mkdir -p build
swiftc -module-cache-path build/modules Shared.swift Selection.swift Tests.swift -o build/Tests
./build/Tests
