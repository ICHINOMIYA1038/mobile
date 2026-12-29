#!/bin/zsh
# 初めて開いた人の最初の会話を撮る: tool/first_lesson_shots.sh <シミュレーターの UDID> <出力先> [--dart-define=…]
# TEST=teacher_states_test で、今日の分おわりと上限の画面を撮る。
# 本番には向けない（--dart-define=API_BASE=http://localhost:3130）
set -u
UDID=$1; OUT=$2; shift 2
cd "$(dirname "$0")/.."
mkdir -p "$OUT"
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 2>/dev/null
flutter test "integration_test/${TEST:-first_lesson_test}.dart" -d "$UDID" "$@" 2>&1 | while IFS= read -r line; do
  echo "$line"
  case "$line" in *"SHOT "*) n=${line##*SHOT }; xcrun simctl io "$UDID" screenshot "$OUT/$n.png" >/dev/null 2>&1;; esac
done
