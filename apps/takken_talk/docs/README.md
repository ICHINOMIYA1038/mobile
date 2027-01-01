# 宅建の AI アプリ（takken_talk。旧 話して受かる宅建）

AI の先生と会話しながら宅建を学ぶアプリ。今の状態・料金・オーナーの決定は台帳 `~/ledger/apps/takken-talk.md`、審査の記録は
[app-store-submission.md](app-store-submission.md)、ストアの文言は [store-listing.md](store-listing.md)。

裏側は pAIrOf 資格（`~/pairof-shikaku`、shikaku.pairof.jp）。API の仕様はそのリポジトリの `docs/app-api.md`。
旧 API の `takken-talk-api` はこのアプリからは使わない。

## ローカルで動かす
サイトを手元で起動し、`flutter run --dart-define=API_BASE=http://localhost:<ポート>` で向ける（既定は本番。`lib/config.dart`）。

## iPad
`TARGETED_DEVICE_FAMILY = "1,2"` で iPad も対象。本文は `Readable`（最大680pt）で中央に寄せ、
iPad で1行が長くなりすぎないようにしている。提出には iPad 13インチのスクリーンショットが要る
（無いと審査提出が 409 `SCREENSHOT_REQUIRED.APP_IPAD_PRO_3GEN_129` で弾かれる）。

## スクリーンショット
`./tool/screenshots.sh` で撮る。向き先は環境変数 `API_BASE`。掲載用は、会話が定型文にならないように本番の API に向けて撮る。
本番の先生との通しは 1 日に数回だけにする（同じ回線は 1 日 120 回まで。FP1級の通しと同じ日に重ねない）。
