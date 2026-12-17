#!/bin/bash
set -eu
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
cd "$(dirname "$0")"
mkdir -p build
swiftc -module-cache-path build/cache Quality.swift Router.swift Tests.swift -o build/tests
build/tests "$@"
