# mobile（Flutter アプリ群）

このリポジトリで作業するすべてのエージェント（hermes・Claude Code など）向けの指示書。**このファイルが正本**で、`CLAUDE.md` はこのファイルを読み込むだけ。アプリの所在・鍵（App Store Connect の API キーなど）・事業全体の方針は台帳（`~/ledger`、skill `app-ledger`。このリポジトリは `apps/mobile.md`）にある。iOS のリリース手順と落とし穴は `.claude/skills/ios-release/SKILL.md`（Claude Code 以外のエージェントも、このファイルを手順書として読んでよい）。

個人の Flutter アプリ群のモノレポ（GitHub `ICHINOMIYA1038/mobile`、default branch `main`）。
セットアップ・構成の詳細は [README.md](README.md)、共通資料の一覧は [docs/README.md](docs/README.md)。

## 構成

- `apps/<app>/` — 1アプリ1ディレクトリの独立した Flutter プロジェクト。依存解決はルートの
  pub workspace（melos）で1本。`melos bootstrap` はルートで、`flutter run` / `flutter test` はアプリごと
- `packages/` — 2本以上で実際に使うコードだけ（今は `app_insights` = Analytics / Crashlytics、`app_polish` = レビュー依頼と動きの部品、
  `gikyoku_catalog` = 戯曲の作品カタログ）。先回りで共通化しない
- `scripts/create_app.sh` 新規アプリ作成 / `scripts/check_all.sh` 全アプリの analyze + test /
  `scripts/asc/` App Store Connect API（`asc.py` 状態一覧、`attach_submit.py` 添付〜審査提出、`search_rank.py` 検索順位）
- 関連する別リポジトリ: `~/pairof-shikaku`（takken_talk・fp1_talk の裏側。shikaku.pairof.jp）、
  `~/gikyoku_tosyokan`（gikyoku_library・theater_log・tomoshibi の API と DB）、
  `~/nullstead/web`（nullstead.com の LP・プライバシーページ。アプリ一覧データは `apps/homepage/src/lib/data/apps.ts`）。
  出し方はそれぞれの台帳（`~/ledger/apps/<名前>.md`）に従う。doremi_scan の OMR サーバー（doremi-omr）は Mac Studio に置いていない
- GitHub Actions は検査にもデプロイにも使わない（台帳 `policies.md`「手動デプロイと並行PR」）。マージの前に、手元で
  `./scripts/check_all.sh` と `python3 scripts/check_insights.py` を流す

## スコープ: iOS 優先

- 作業・提案・次のアクションは iOS（App Store）だけにする。Google Play / Android（ストア掲載、Play 用スクショ、
  AdMob の Android 広告ユニット、`tool/upload_to_play.py` 等）は、頼まれない限りやらないし提案もしない
- iOS 専用の実装（SoundAnalysis、ARKit、Swift のネイティブコード）は採用してよい

## 新しいアプリ

- 必ず `./scripts/create_app.sh <name> <bundle id>` で作る（Bundle ID は `jp.pairof.*`）。手で `flutter create` した場合や
  古いブランチでは、スクリプトがやっている次の2点が入っているか確認する
  - `ios/Runner/Info.plist` の `CFBundleDevelopmentRegion` = `ja_JP`、`CFBundleLocalizations` = `[ja]`
    （無いとストアの「言語」が英語表示になる。ASC のプライマリ言語では直らない、バイナリ側の設定）
  - iOS の最低ターゲットは **15.0**（pbxproj / Podfile / AppFrameworkInfo。未満だと ITMS-90068 警告）
- 初回提出までに作るもの: `docs/store-listing.md`（ポジショニング・キーワード・ストア文言。雛形は
  `apps/takken_simple/docs/store-listing.md`）、`docs/app-store-submission.md`、プライバシーポリシー
  （計測項目は [docs/analytics.md](docs/analytics.md)）
- **iPad のスクリーンショットは必須**: `TARGETED_DEVICE_FAMILY` に iPad が含まれる限り ASC が要求する。
  iPhone 専用にするのでなければ iPhone / iPad 両方を撮る。作り方は [docs/screenshot-guidelines.md](docs/screenshot-guidelines.md)
  （`tool/screenshots.sh` → `scripts/store_compose/compose.mjs`。`tool/store_compose/` の無いアプリは fastlane `frameit`）

## 計測（全アプリ共通）

- 計測は `packages/app_insights` だけを通す（Firebase を直接触らない）。新規アプリは `create_app.sh` が入れる。
  入れていないのは `scripts/insights-exempt.txt` に理由つきで書いたアプリだけ
- 画面遷移には必ず `RouteSettings(name: ...)` を付ける。タブなど遷移しない切り替えは `AppInsights.logScreen`
- `python3 scripts/check_insights.py` が入れ忘れを見つける（マージの前に手元で流す）。詳細は [docs/analytics.md](docs/analytics.md)
- debug ビルドと iOS シミュレータは計測を送らない。撮影や動作確認の数字が DAU・継続率に混ざらないようにするため

## 各アプリの資料

- もう手を入れないアプリ：`doremi_scan`（直し・審査の出し直し・サーバーの確認もしない）、`sound_shield`（改善を勧めない）。
  月 1 回の監査からも外す。アプリごとのオーナーの決定は台帳 `apps/mobile.md` にある
- 提出済みのアプリには `apps/<app>/docs/app-store-submission.md` がある（審査履歴・却下理由・直したもの・未対応の項目）。
  アプリを触る前にまずこれを読む。ストア文言の控えは `docs/store-listing.md`
- 定期メンテ（月1回目安の監査 → 修正 → 提出、季節要因、SKAdNetwork、署名の作り直し）は
  [docs/maintenance.md](docs/maintenance.md) の手順で回す
- ブラウザ操作が要る作業（GA4 リンク、プライバシー申告、AdMob）は [docs/console-runbook.md](docs/console-runbook.md)

## リリース・審査提出

- ビルド番号更新 → ビルド → アップロード → 審査提出 → 承認後の配信確認は `ios-release` skill（`.claude/skills/ios-release/SKILL.md`）の手順で。
  鍵・署名・API の呼び方は [ios-app-review-submission.md](ios-app-review-submission.md)。却下の型と通し方・提出の前に確かめること
  （どのアプリにも当てはまる分）は、台帳の skill `app-store-review`
- アップロード・`fastlane ios upload_metadata` / `submit_review`・`attach_submit.py`・`asc.send()` での書き込みは
  App Store Connect に実際に反映される。ユーザーが頼んだ範囲を超えて実行しない。審査への提出と、課金・契約の変更は、
  そのつどオーナーに確かめる（台帳 `policies.md`）
- 書き出しの署名は手動（ExportOptions に証明書とプロファイルの名前を書く）。Xcode プロジェクトの設定は Automatic のままでよい
- 公開リポジトリなので、API キー・パスワード・署名鍵の値と、個人の Gmail・電話番号・下の名前を書かない（App Store の著作権表記の氏名はそのままでよい）。鍵は Bitwarden にあり、台帳の `bin/bws-run` を通して使う。
  ファイルが要る道具のときだけ戻し、使い終わったら消す（Key ID / Issuer ID は `scripts/asc/asc.py` 参照）

## ASO の原則（2026-08 の全アプリ監査から）

- 新規アプリは「競合が少ないニッチ」でないと検索に出てこない。即興演劇（エチュード）や舞台照明（TOMOSHIBI）は
  1位、宅建・化学クイズ・名前診断のような飽和カテゴリは圏外だった。何を作るか決める前に
  `scripts/asc/search_rank.py` で主要キーワードの順位・競合の評価件数を見て、go / no-go の判断材料にする
- スクリーンショットは広告として作る: 全枚に太字のベネフィット見出し、色帯・バッジ、具体的な数字、
  アイコンと同じ背景色（詳細は docs/screenshot-guidelines.md）
- 名前・サブタイトル・キーワードの変更は新バージョンが要る。プロモーションテキストは配信中でも即時に変えられる
- スクショやメタデータに「無料」と書かない（2.3.7）。同種のアプリが多いジャンルで作るときは 4.3(a) の前例を見る。却下の事例と
  通し方は、台帳の skill `app-store-review`（`~/ledger/skills/app-store-review/SKILL.md`）「却下の型」
