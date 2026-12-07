# App Store / Google Play 提出メモ

このアプリを審査に出すときの手順と、審査員に伝える内容をまとめたもの。
提出のたびにこの文書を上から順に確認すること。

## 0. 提出前チェック（必ず実行）

```sh
flutter analyze
flutter test
```

両方エラーなしになるまで提出しないこと。

## 1. 提出前にやること

| 項目 | 状態 | 場所 |
| --- | --- | --- |
| Bundle ID / applicationId | 済 | `jp.pairof.netamaker`（iOS/Androidで統一済み） |
| アプリアイコン | 仮 | `icon/icon.png`・`icon/icon_foreground.png` はプレースホルダー（星のシンプル図形）。本番リリース前にブランド用アイコンへ差し替え、`dart run flutter_launcher_icons` で再生成すること |
| pubspec の説明文・バージョン | 済 | `description` を実際の内容に更新済み。現在 `version: 1.0.2+3`（提出のたびに上げる） |
| 広告SDK（Google AdMob） | 済 | `google_mobile_ads` を組み込み済み。AdMobで「ネタメーカー」(iOS/Android)を登録し、実アプリID・実広告ユニットIDに差し替え済み（2026-08-01）。新規広告ユニットは配信開始まで1時間程度かかる場合がある |
| 課金 | 今回は出さない | 広告なしの買い切り `neta_maker.remove_ads`（非消費型・¥160 の想定）は、2026-12-07 オーナー判断「課金モードはまだ早い」で出さない。`lib/data/purchase_repository.dart` の `kPurchasesEnabled = false` で「広告を消す」の入口を隠し、ストアにも問い合わせない。売る版で true にして ASC で商品を作る |
| プライバシーマニフェスト（iOS） | 未確認 | `ios/Runner/PrivacyInfo.xcprivacy` の内容が実際のデータ収集方針（トラッキングなし、収集データなし）と合っているか確認すること |
| プライバシーポリシーの公開URL | 済 | https://nullstead.com/apps/neta-maker/privacy （2026-08-01公開）。実体は `~/nullstead/web` の別リポジトリ |
| 問い合わせ先 | 済 | support@gikyokutosyokan.com（`docs/privacy-policy.md` に記載） |
| ストア掲載文（説明・キーワード・カテゴリ） | 済 | `docs/store-listing.md` |
| Androidのリリース署名鍵 | 未 | リリース用の署名鍵をまだ生成していない。`android/key.properties.example` を参考に用意すること |
| **Xcodeで Team を確認** | 済 | `DEVELOPMENT_TEAM = SZFUZ58P49`（etude_generatorと同じチーム）、`CODE_SIGN_STYLE = Automatic`設定済み。実機ビルド・アーカイブ前に一度Xcodeで開いて証明書エラーがないか確認すること |
| ストア用スクリーンショット | 済 | `./tool/screenshots.sh` で撮影済み（6.9インチ 1320×2868、5枚）。UIを変えたら撮り直すこと |
| 起動画面（Launch Image / launch_background） | 済 | `icon/icon.png`（羊皮紙+封蝋アイコン）から書き出し済み。アイコンを変更したら再生成すること |
| **App Store Connect / Google Play Console 上の情報入力** | iOS一部完了 | 下記「6. 提出状況」参照。ビルド未アップロードのため審査提出はまだ |
| **有料アプリ契約・納税・銀行口座（Apple）** | 該当なし | 無料アプリ・今回は IAP を出さないため不要（売る版では、他アプリで締結済みの契約を使う） |

## 2. AdMobの本番設定（完了済み）

etude_generator/takken_simpleと同じAdMobアカウントに「ネタメーカー」を登録済み（2026-08-01）。

| | iOS | Android |
| --- | --- | --- |
| アプリID | `ca-app-pub-8691137965825158~5167470264` | `ca-app-pub-8691137965825158~5502512189` |
| バナー広告ユニットID（結果画面バナー） | `ca-app-pub-8691137965825158/8852544345` | `ca-app-pub-8691137965825158/7790478182` |

`ios/Runner/Info.plist`・`android/app/src/main/AndroidManifest.xml`・`lib/data/ad_service.dart`
の3箇所に反映済み。新規に作成した広告ユニットは、配信が始まるまで1時間ほどかかる場合がある
（すぐに広告が表示されなくてもテストIDへの巻き戻し等は不要）。

広告は**常に非パーソナライズ広告**として配信する設定にしているため、ATT（トラッキング許可）ダイアログは表示されない。パートナーでの入札（サードパーティのメディエーション/RTB）は使わずAdMob単独運用とする。

## 3. コンソール入力の下書き

### アプリ情報

- **名前**: ネタメーカー
- **サブタイトル**: 名前を入れるだけ。二つ名・前世・脳内をジョーク診断
- **カテゴリ**: エンターテインメント
- **年齢制限**: 4+ / 全年齢

### App のプライバシー（申告内容）

本アプリはアカウント登録を持たないが、**Google AdMobを組み込んでいるため、SDKが扱う分を申告する必要がある**。2026-10-24 からは Firebase の計測も入っているので、末尾の「2026-10-24 追記」の分も申告する。

- トラッキング: **なし**（非パーソナライズ広告のみを配信し、ATT も要求していない）
- 収集するデータ:
  - **識別子 → デバイスID**: 「サードパーティ広告」目的、**ユーザーに紐付けない**
  - **使用状況データ → 広告データ**: 「サードパーティ広告」目的、**ユーザーに紐付けない**
- 入力した名前・診断結果は端末内でのみ扱われ、保存も外部送信もされないため申告対象外。

App Store Connect の「App のプライバシー」、Google Play の「データセーフティ」とも上記の内容で申告する。

> AdMobの設定を非パーソナライズから変更した場合、この申告と `docs/privacy-policy.md` の
> 2箇所を必ず揃えること。ずれていると審査で落ちる。

### 審査メモ（App Review Information の Notes 欄にそのまま貼る）

```
本アプリは名前を入力してジョーク診断結果を生成するエンターテインメントアプリです。

【アカウント不要】
ログイン機能はありません。起動してすぐ全機能をお試しいただけます。

【通信・データ収集について】
分析SDKは組み込んでいません。Google AdMobによる広告表示のときのみ通信が発生します。
入力した名前・診断結果は端末内でのみ扱われ、外部へ送信されません。

【広告について】
結果の画面（カード・パーティ・前世・脳内）にのみ、Google AdMobのバナー広告を表示します。
名前を入れる画面には広告を表示しません。常に非パーソナライズ広告として配信するため、
ATT（トラッキング許可）のダイアログは表示していません。

【アプリ内課金】
ありません。すべての機能を無料・無制限でご利用いただけます。

【動作確認の手順】
1. 起動 → 名前・ニックネームを入力し、「二つ名カード」のまま「カードを引く」をタップ
2. カードが回って表を向きます（同じ名前を入れると常に同じカードになります）
3. 「画像で保存・共有」でカードの画像を共有・保存できます。「友達も引く」で最初の画面に戻ります
4. 「パーティ診断」で 2〜4 人の名前を入れると、パーティ編成が出ます
5. 「前世だけ」「脳内だけ」では「もう一度」で別の結果を試せます
```

## 4. スクリーンショット

`./tool/screenshots.sh` を用意済み（etude_generator と同じ方式）。撮る内容は
`integration_test/screenshots_test.dart` にある。見出し合成は2026-08-21〜 fastlane
`frameit`（実機ベゼル付き）で行う。詳しい仕組みは
[`docs/screenshot-guidelines.md`](../../../docs/screenshot-guidelines.md)参照。

```sh
./tool/screenshots.sh
./tool/screenshots.sh "iPad Pro 13-inch (M4)" screenshots_ipad  # iPad 13インチ

cp screenshots/*.png ios/fastlane/screenshots/ja/
for f in 01_home 02_input 03_result_futatsuna 04_result_zensei 05_result_nounai; do
  cp "screenshots_ipad/${f}.png" "ios/fastlane/screenshots/ja/${f}_ipad.png"
done
cd ios && bundle install && bundle exec fastlane ios compose_screenshots
```

自動化環境（CI/エージェント経由の非対話シェル）では常駐プロセスとの連携がうまくいかず
`screenshots/` が空になることがある。その場合は開発者本人のターミナルで直接実行すること。

1. `01_home` — ホーム画面（3カテゴリ選択）
2. `02_input` — 名前入力画面
3. `03_result_futatsuna` — 二つ名メーカーの結果画面
4. `04_result_zensei` — 前世メーカーの結果画面
5. `05_result_nounai` — 脳内メーカーの結果画面

見出し・サブ見出しの文言や背景色は `ios/fastlane/screenshots/Framefile.json` を編集する。
完成品は `ios/fastlane/screenshots/ja/*_framed.png`。
`bundle exec fastlane ios upload_metadata` でApp Store Connectへアップロードできるが、
**実際に反映されるため実行前に必ずユーザーへ確認すること**。

生成物（`screenshots/` `screenshots_ipad/` `ios/fastlane/screenshots/ja/*_framed.png`
`ios/fastlane/frame_assets/fonts/`）は `.gitignore` 済み。UI を変えたら撮り直すこと。

## 5. バージョン管理

`pubspec.yaml` の `version: 1.0.2+3` が iOS の `CFBundleShortVersionString` /
`CFBundleVersion`、Android の `versionName` / `versionCode` に反映される。
再提出のたびにビルド番号（`+1` の部分）を上げること。

## 6. 提出状況（2026-08-01時点）

### iOS（App Store Connect）

Apple Developer で Bundle ID `jp.pairof.netamaker` を登録し、App Store Connect にアプリ「ネタメーカー」
を作成済み（Apple ID: `6796881273`）。以下を入力・公開済み:

- スクリーンショット（6.9インチ、5枚）アップロード済み
- プロモーション用テキスト・概要（説明文）・キーワード・サポートURL 入力済み
- サブタイトル入力済み
- コンテンツ配信権（サードパーティ製コンテンツなし）設定済み
- 年齢制限指定アンケート回答済み → 算出結果 **4+**（想定どおり）
- 「Appのプライバシー」申告・公開済み（プライバシーポリシーURL、データタイプ=デバイスID・広告データ、
  いずれも「サードパーティ広告」目的・ユーザーに紐付けないで登録）

**ビルドのアップロードはApp Store Connect APIキー経由で完結できる（2026-08-02確認）:**

```sh
flutter build ipa --release
xcrun altool --upload-app --type ios -f build/ios/ipa/neta_maker.ipa \
  --apiKey 3URMU94JK9 --apiIssuer 1039c5ec-53b4-4125-b857-d5059f3f3e74
```

APIキー（`~/.appstoreconnect/private_keys/AuthKey_3URMU94JK9.p8`、キー名"IPA Upload"、
App Manager権限）は事前に用意済み。Issuer IDは App Store Connect の
「ユーザとアクセス」→「統合」→「App Store Connect API」ページで確認できる。
altoolはアップロード成功後の検証ステップで409エラーを返すことがあるが、
実際のビルドアップロード自体は成功しているため無視してよい（TestFlightページでビルドの
「処理中」ステータスを確認すること）。

2026-08-02に Version 1.0 (Build 1) をこの方法でアップロード済み。あわせて以下も完了済み:

- 「サインインが必要です」チェックを解除（本アプリはログイン不要のため）
- 審査メモ入力・保存済み（本ドキュメント「3. コンソール入力の下書き」の内容）
- 連絡先情報入力・保存済み（氏名・電話番号・メールはオーナーのもの。値は App Store Connect の画面で確かめる）
  — 電話番号は国コード付き・記号なしの形式（`+818012345678`）でないと保存エラーになる

2026-08-03、ビルド処理完了後に以下を完了し、審査へ提出済み（ステータス: **審査待ち**）:

- 配信ページの「ビルド」セクションでビルド1を選択
- 輸出コンプライアンス（アプリの暗号化書類）: 標準的な暗号化アルゴリズムのみ／フランスでの配信予定なし、を選択
  （フランス配信を「はい」にすると別途輸出コンプライアンス書類の提出が必要になるため、「いいえ」を選択）
- 著作権表記欄: `© 2026 Ryohei Ichinomiya`（neko_chemistry等の既存アプリと同じ書式）
- 「アプリ情報」でカテゴリ（プライマリ）を「エンターテインメント」に設定
- 「価格および配信状況」で価格を無料（$0.00、全175か国・地域）に設定
- iPad（13インチディスプレイ）用スクリーンショット5枚を撮影・アップロード
  （`./tool/screenshots.sh "iPad Pro 13-inch (M5)" screenshots_ipad` で撮影、解像度2064×2752）
  — 複数ファイルを一括アップロードすると非同期処理の完了順で並び替わり順序が崩れるため、
  1枚ずつ順番にアップロードすること
- 「審査用に追加」→ 提出物の下書きから「審査へ提出」で最終提出完了

審査完了までは最大48時間程度（App Store Connectの表示による）。完了するとメールで通知が届く。

### Android（Google Play Console）

Google Play Console でアプリ「ネタメーカー」を作成済み（パッケージ名 `jp.pairof.netamaker`、
App ID `4975121456073481916`）。以下を入力・保存済み:

- ストアの掲載情報（アプリ名・簡単な説明・詳しい説明・アプリのアイコン・フィーチャーグラフィック・
  携帯電話版スクリーンショット5枚）
- コンテンツのレーティング（IARCアンケート回答済み）
- ターゲットユーザーおよびコンテンツ（対象年齢13歳以上として申告）
- プライバシーポリシーURL（https://nullstead.com/apps/neta-maker/privacy）
- 広告の宣言（広告を表示するアプリとして申告）
- 広告ID宣言（使用する、目的は「広告、マーケティング」）
- データセーフティ（デバイスID・広告データを「サードパーティ広告」目的・ユーザーに紐付けないで申告）
- アプリのカテゴリ（エンタテインメント）
- 連絡先情報

**リリース署名鍵を生成済み（2026-08-03）**: `android/upload-keystore.keystore` +
`android/key.properties`（どちらもgit管理外）。`android/app/build.gradle.kts` に
signingConfigsを追加し、key.propertiesがあれば本番鍵、なければdebug鍵で署名する構成にした。

**AABアップロードもAndroid Publisher API経由で完結できる（2026-08-03確認）:**

1. Google Cloud プロジェクト `neta-maker-play-api` を作成し、Google Play Android Developer APIを有効化
2. サービスアカウント `play-publisher-upload@neta-maker-play-api.iam.gserviceaccount.com` を作成
   （キーは `gcloud iam service-accounts keys create` でローカルに直接出力すること —
   Play Consoleの「キーを追加」ボタン経由のダウンロードはブラウザ自動化環境では常にキャンセルされる）
3. Play Consoleの「ユーザーと権限」→「新しいユーザーを招待」でこのサービスアカウントのメールを招待し、
   対象アプリに「テスト版トラックとしてのアプリのリリース」権限を付与
4. `tool/upload_to_play.py`（要 `.play_upload_venv` に `google-api-python-client`/`google-auth`）で
   `edits.insert` → `edits.bundles.upload` → `edits.tracks.update` → `edits.commit` を実行

```sh
flutter build appbundle --release
source .play_upload_venv/bin/activate  # なければ python3 -m venv .play_upload_venv して pip install
python3 tool/upload_to_play.py jp.pairof.netamaker build/app/outputs/bundle/release/app-release.aab internal
```

2026-08-03にVersion 1.0.0 (versionCode 1) を内部テストトラックにアップロード・公開済み。

**残作業（開発者本人が行う必要がある）:**

- **Google Playの新規デベロッパーアカウント要件**: 本番環境（全ユーザー向け公開）へのアクセスを
  申請するには、クローズドテストを12人以上のテスターで14日間以上実施する必要がある
  （2026-08-03時点でテスターは0人、クローズドテストも未開始）。この条件を満たすまで審査提出はできない。
  内部テストは12人要件の対象外だが、本番アクセス申請には使えない。
- クローズドテストトラックを作成し、テスターを12人以上集めて14日間運用する
- 上記テストが完了したら「公開の概要」ページから「本番環境へのアクセスを申請」→ 審査提出

## 7. 次にやること

- iOS: Xcodeでのビルド作成・アップロードと審査提出（開発者本人の作業）
- Android: リリースビルドの作成・署名、テストトラックへのアップロード、
  クローズドテスト（12人以上×14日間）の実施、その後の本番リリース申請（開発者本人の作業）

## 8. 2026-09-24 追記: 1.0.2(3)

監査で見つかった不具合の修正と ASO 更新。ビルド・提出は ASC API（`scripts/asc/`）で実施。

- 前世の答え（最長26文字）を FittedBox で1行に縮めていて約11ptになっていた → 折り返し表示
- 脳内メーカーで「気持ちが悪いタイプ。」等の悪口が出うる組み合わせがあった（後半だけを独立抽選）→
  該当語と、前半 '' と組むと文にならない後半（「というタイプ。」等）を削除。重複語も整理。
  `test/vocabulary_lint_test.dart` で固定
- 脳内メーカーの3分類がバランス型 54% に偏っていた → 閾値を 0.44/0.53 に。分布テストを追加
- キーワードチップの「集中力 5%」は意味が伝わらないので「理｜集中力」「本｜食欲」に
- 結果画面のバナーが右端48pt切れていた → スロット幅で読み込む
- 入力画面がキーボード表示中に縦に溢れる（iPhone SE・大きな文字設定）→ スクロール可能に
- EEA/UK 向けの同意見直し導線が無かった → ホームの AppBar に追加（必要な地域のみ表示）
- UMP のタイムアウトがフォーム表示中も走り、その画面で広告が出なくなることがあった
- iPad の共有ポップオーバーの位置、iPad で横向きになる（`UIRequiresFullScreen`＋横向き削除）、
  SKAdNetworkItems 0件→50件、`ITSAppUsesNonExemptEncryption=false`、未使用の shared_preferences を削除、
  4+ 維持のため「お酒欲」を削除
- 注意: 語彙バンクを変えたので、同じ名前でも以前のバージョンとは結果が変わる（バージョン内では決定的）

## 2026-10-24 追記: 計測（Firebase）を入れた

- `app_insights` を配線した（Firebase Analytics・Crashlytics。Firebase の `ichinomiya-apps` にアプリを登録済み）。計測のために ATT は求めない（IDFA を使わない）
- プライバシーポリシーを更新した: nullstead.com の `/apps/neta-maker/privacy`（nullstead-web）と `docs/privacy-policy.md`。「いかなる情報も収集しない」「分析SDKは組み込んでいない」などの記述を直した
- アプリ側の `PrivacyInfo.xcprivacy` は変えない（Firebase の SDK が自分のマニフェストで収集データを申告する。sound_shield と同じ扱い）

**審査に出す前にやること（オーナー）**
1. App Store Connect →「App のプライバシー」に次を足す（[docs/analytics.md](../../../docs/analytics.md) の表のとおり。すべて「ユーザーに紐付けない」「トラッキング: いいえ」）:
   - 識別子 → デバイスID: 分析（広告の「サードパーティ広告」と両方にチェック）
   - 使用状況データ → 製品の操作: 分析
   - 診断 → クラッシュデータ・パフォーマンスデータ: 分析
2. AdMob の管理画面で、このアプリを Firebase にリンクする（広告収益が GA4 に入る。任意）
3. プライバシーポリシーの更新（nullstead-web）が本番に出ていることを確かめる


## 2026-12-08 追記: 1.1.0 をビルド 6 で審査に提出

- 12-08 にビルド 6 で提出。origin/main（c5970ac。召喚の「タップで飛ばす」など操作性の案 #138 を含む）から作り直し、版 `d927038b-…` のビルドを 5 から 6 に差し替えた。メタデータ・画像は 12-07 のまま、版に課金商品は付けていない
- 署名: `takken.keychain` が Bitwarden の `KEYCHAIN_PASSWORD` で開かないため、`DIST_P12_BASE64` から一時のキーチェーンを作って検索リストの先頭に置き、`flutter build ipa`（手動署名の ExportOptions）で書き出した。終わったら一時のキーチェーンは消した

## 2026-12-07 追記: 1.1.0（ビルド 5）を審査の手前まで用意

新機能: 二つ名カード（N・R・SR・SSR）、召喚の演出（効果音つき・サイレントモードで鳴らない）、画像で共有、パーティ診断（2〜4 人）。課金（`neta_maker.remove_ads`）は出さないので、版に IAP を付けていない。

- 版: `pubspec.yaml` を `1.1.0+5` に。ASC に 1.1.0（appStoreVersion `d927038b-1c3e-4490-99bf-a03d61c275f9`）を作り、ビルド 5 を添付・輸出コンプライアンス false。審査には出していない（reviewSubmission は作っていない）
- 名前・サブタイトル: 新しい版で出来た appInfo（`1a57aa9d-…`）側に入れた。文言と理由は `docs/store-listing.md` の「1.1.0 で入れた文」
- ホーム画面の表示名（`ios/Runner/Info.plist` の CFBundleDisplayName）を「ネタメーカー」→「二つ名」に。Android の `android:label` は未変更（Play は内部テストのみのため）
- マーケティング URL を https://nullstead.com/apps/neta-maker/ に（AdMob の app-ads.txt の確認に要る）。サポート URL は問い合わせ先の載った privacy のページのまま
- 説明文・キーワードから「無料」「アプリ内課金は一切なく」を外した（2.3.7）
- スクリーンショット: `tool/store_compose/out/` の iPhone 6.9・iPad 13 各 5 枚に入れ替え
- ビルド: ExportOptions は手動署名（プロファイル「Neta Maker App Store」）。専用キーチェーン `takken.keychain` を `bws-run` で開けてから `flutter build ipa`

**直しが要るもの（ASC Web・nullstead-web は親）**
- App のプライバシー（ASC）: 変更なし。最近の名前（6 件）と効果音の設定は端末内にだけ保存し送らないので、収集に当たらない
- Web のプライバシーポリシー（nullstead.com/apps/neta-maker/privacy）: 「診断結果は…保存も送信もされません（画面を離れると消えます）」を、`docs/privacy-policy.md` の 2026-12-07 の文（最近入力した名前 6 件と効果音の設定を端末内にだけ保存）に合わせる。あわせてアプリ名の表記「ネタメーカー」を「二つ名メーカー」に。「課金の仕組みはありません」は、課金を出す版まではそのままでよい
- 実機の確認: 効果音の聞こえ方と、サイレントモードで鳴らないこと（TestFlight のビルド 5 で）
