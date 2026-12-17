#!/bin/bash
set -eu
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app ]]; then export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer; fi
cd "$(dirname "$0")"
mkdir -p build
swiftc -module-cache-path build/cache Sources/Quality.swift Sources/Router.swift Tests/Tests.swift -o build/tests
build/tests "$@"
