# Mobile apps

複数のモバイルアプリを管理するモノレポです。各アプリは独立した Flutter プロジェクトとして
`apps/` に置き、複数アプリで実際に再利用するコードだけを `packages/` に切り出します。
リポジトリ全体を1つの Dart pub workspace（[melos](https://melos.invertase.dev/)管理）に
しており、依存パッケージのバージョン解決は全アプリ共通の`pubspec.lock`1本にまとまります。

前提コマンド（初回のみ）:

```sh
dart pub global activate melos 7.8.1  # 8.2.2以降はcli_util ^0.5.0を要求し、
                                        # flutter_launcher_icons(^0.4.1要求)と
                                        # workspace内で共存できない
dart pub global activate flutterfire_cli
```

## 構成

```text
pubspec.yaml           workspace定義（apps/*・packages/*）とmelosスクリプト
apps/
  takken_simple/       シンプルに学ぶ宅建（1アプリ1ディレクトリ、他のアプリも並ぶ）
packages/
  app_insights/        全アプリ共通の計測（Analytics / Crashlytics）
  app_polish/          レビュー依頼と動きの部品
  gikyoku_catalog/     戯曲の作品カタログ
scripts/               リポジトリ全体を対象にするスクリプト
docs/                  全アプリ共通の方針や運用資料
```

宅建シリーズを増やす場合は、用途が分かる名前で並べます。

```text
apps/takken_simple
apps/takken_mock_exam
apps/takken_terms
```

Bundle ID、アイコン、ストア文言、課金、広告、通知、スクリーンショット、審査資料は
アプリごとに管理します。共通化を先に行わず、2本以上で同じ実装が必要になった時点で
`packages/` へ移します。

## 既存アプリ

`apps/` 配下に1アプリ1ディレクトリで並んでいます。それぞれ独立した Flutter
プロジェクトとして`flutter run`等はアプリごとに行いますが、依存解決はworkspace
全体で1本になっているため、`pub get`はリポジトリルートから行います（個別ディレクトリで
`flutter pub get`しても動きますが、実体はルートの`pubspec.lock`を見に行きます）。

```sh
melos bootstrap        # workspace全体の依存解決（初回・pubspec.yaml変更後）
cd apps/takken_simple
flutter test
flutter run
```

全アプリの解析とテストは次で実行できます（`melos bootstrap` → `melos run analyze` →
`melos run test`を内部で呼びます）。

```sh
./scripts/check_all.sh
```

## 新しいアプリ

作成スクリプトから追加します。名前とBundle IDの重複を防ぎ、Bundle IDの反映、
pub workspaceへの参加（`resolution: workspace`）、計測（Firebase Analytics /
Crashlytics）、ストア提出用のfastlaneひな形の配線まで済ませます。

```sh
./scripts/create_app.sh takken_mock_exam jp.pairof.takken.mockexam
```

このあと手で決めるのは、表示名、アイコン、署名、課金商品、広告ID、ストア資料です。
**ストアのプライバシー申告とプライバシーポリシーには、計測している項目の記載が要ります。**
書くべき内容は [`docs/analytics.md`](docs/analytics.md) にまとめてあります。

## 計測

ダウンロード数はストアのコンソール、アプリ内の利用状況は Firebase Analytics、
クラッシュは Crashlytics で見ます。全アプリを1つの Firebase プロジェクト
`ichinomiya-apps` に集約しているため、アプリ横断で DAU や継続率を比較できます。

方針とイベント命名規約は [`docs/analytics.md`](docs/analytics.md) を参照してください。

## ストア提出

iOSのビルドのアップロードと審査提出は `xcrun altool` と `scripts/asc/`（App Store Connect API）で
行います。順番と落とし穴は [`.claude/skills/ios-release/SKILL.md`](.claude/skills/ios-release/SKILL.md)、
鍵・署名・課金商品の細かい所は [`ios-app-review-submission.md`](ios-app-review-submission.md) にあります。

各アプリの`ios/`に配線済みのfastlaneは、メタデータ・スクリーンショットのアップロード（`deliver`）と、
`tool/store_compose/` の無いアプリのスクリーンショットの合成（`frameit`）に使います（`snapshot`はFlutterと非互換のため不採用。
審査提出まで行う`submit_review`レーンがあるのは sound_shield だけ）。スクリーンショットの作り方は
[`docs/screenshot-guidelines.md`](docs/screenshot-guidelines.md) を参照してください。

```sh
cd apps/takken_simple/ios
bundle install                              # 初回のみ
bundle exec fastlane ios compose_screenshots  # frameitでスクショ合成（ローカルのみ、安全。tool/store_compose/ の無いアプリ）
bundle exec fastlane ios upload_metadata      # ASCへメタデータ+スクショをアップロード
```

App Store Connect に反映される操作の決まり（頼まれた範囲だけ・提出は確かめてから）は
[`AGENTS.md`](AGENTS.md)「リリース・審査提出」にあります。
