#!/bin/zsh
# 操作性の確かめの画面を撮る: tool/usability_shots.sh <シミュレーターの UDID> <出力先> [--dart-define=…]
# 本番には向けない（--dart-define=API_BASE=http://localhost:3172。integration_test/usability_test.dart の先頭を参照）
set -u
UDID=$1; OUT=$2; shift 2
cd "$(dirname "$0")/.."
mkdir -p "$OUT"
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 2>/dev/null
flutter test integration_test/usability_test.dart -d "$UDID" "$@" 2>&1 | while IFS= read -r line; do
  echo "$line"
  case "$line" in *"SHOT "*) n=${line##*SHOT }; xcrun simctl io "$UDID" screenshot "$OUT/$n.png" >/dev/null 2>&1;; esac
done
