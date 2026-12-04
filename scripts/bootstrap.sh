#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
brew install swiftformat swiftlint
git config core.hooksPath .githooks
echo "Перед каждым push будет запускаться scripts/check.sh."
