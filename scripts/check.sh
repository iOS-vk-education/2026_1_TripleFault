#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

echo "== SwiftFormat =="
swiftformat . --lint

echo "== SwiftLint =="
swiftlint lint --strict

echo "== Тесты пакета =="
(cd ios/Packages/MemeHelperKit && swift test)

echo "Всё в порядке."
