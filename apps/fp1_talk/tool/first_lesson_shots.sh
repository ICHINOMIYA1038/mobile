#!/bin/zsh
# 初めて開いた人の最初の会話を撮る: tool/first_lesson_shots.sh <シミュレーターの UDID> <出力先> [--dart-define=…]
# 新しい画面の通しは TEST=town_test（本番につなぎ、匿名の学習者を1人作って終わりに消す）
set -u
UDID=$1; OUT=$2; shift 2
cd "$(dirname "$0")/.."
mkdir -p "$OUT"
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 2>/dev/null
flutter test "integration_test/${TEST:-first_lesson_test}.dart" -d "$UDID" "$@" 2>&1 | while IFS= read -r line; do
  echo "$line"
  case "$line" in *"SHOT "*) n=${line##*SHOT }; xcrun simctl io "$UDID" screenshot "$OUT/$n.png" >/dev/null 2>&1;; esac
done
