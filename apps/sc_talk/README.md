# sc_talk

iOS アプリ「AIとチャットしながら学ぶ支援士 - pAIrOf」（ホーム画面は「pAIrOf 支援士」、Bundle ID `jp.pairof.sc.talk`）。情報処理安全確保支援士試験の教材。
FP1 アプリ（apps/fp1_talk）を 2026-12-30 に写して直したもの。

- 裏側はサイト（~/pairof-shikaku、shikaku.pairof.jp）の `/api/v1/sc/…`。教材はサイトの content/sc（いまは draft。第1章だけ）
- 科目A-2 は四択、科目B は事例とログを読んで語句と記述で答える。記述の欄（kind `essay`）は、字数を数え、答え合わせで要点ごとの目安と解答例を出す。添削は「AIに聞く」
- 電卓は出さない（本試験で使わない）。問題はすべて自作なので「過去問」と呼ばない

## 確かめ方
- `flutter analyze`、`flutter test`
- 通し: サイトの worktree で `pnpm dev --port 3160`（AI はモック）→ `tool/shots.sh <UDID> <出力先> integration_test/sc_flow_test.dart --dart-define=API_BASE=http://localhost:3160`

## 出す前に要ること（どれも未登録）
- App Store Connect のアプリと Pro の商品（`lib/config.dart` の `proProductId` は仮）、RevenueCat の公開キー、AdMob の ID（いまは Google のテスト用）、Firebase
- アイコン（いまは FP1 アプリの絵のまま）、ストアの文言と画像、サポートのページ
