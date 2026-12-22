#!/usr/bin/env bash
# Pre-merge verification for the comparison-adjustments feature.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

echo "==> Swift build"
swift build

echo "==> Swift tests"
swift test

echo "==> Localization parity"
python3 scripts/check_l10n.py

echo "==> All checks passed"
