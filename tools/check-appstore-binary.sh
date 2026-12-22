#!/bin/bash
# Fails if an App Store build contains Accessibility or synthetic-keystroke code, which App Review
# rejects (guideline 2.4.5). Usage: tools/check-appstore-binary.sh [path/to/Pastry.app]
set -euo pipefail
BIN="${1:-build/Pastry.app}/Contents/MacOS/Pastry"
FOUND=$( { nm -arch all -u "$BIN"; strings -a "$BIN"; } | grep -E 'AXIsProcessTrusted|AXUIElement|CGEventPost|CGEventCreateKeyboard|Privacy_Accessibility' | sort -u || true)
if [[ -n "$FOUND" ]]; then
  echo "✗ App Store build still uses Accessibility:" >&2; echo "$FOUND" >&2; exit 1
fi
echo "✓ No Accessibility code in $BIN"
