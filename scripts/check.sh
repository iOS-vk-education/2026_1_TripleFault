#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

echo "== SwiftFormat =="
swiftformat . --lint

echo "== SwiftLint =="
swiftlint lint --strict

echo "Всё в порядке."
