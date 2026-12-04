#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
swiftformat .
swiftlint --fix --quiet || true
