# iOS App Store 審査提出メモ（全アプリ共通の細かい所）

手順の順番と落とし穴は [`.claude/skills/ios-release/SKILL.md`](.claude/skills/ios-release/SKILL.md) にある。
この紙には、そこに無い細かい所（鍵・署名・API の呼び方）だけを書く。アプリごとの事情は
`apps/<app>/docs/app-store-submission.md`、してよい範囲は [`AGENTS.md`](AGENTS.md)「リリース・審査提出」。
却下の型と通し方・提出の前に確かめること（どのアプリにも当てはまる分）は、台帳の skill `app-store-review`
（`~/ledger/skills/app-store-review/SKILL.md`）。

- Team ID: `SZFUZ58P49`
- Key ID / Issuer ID は `scripts/asc/asc.py` の `KEY_ID` / `ISS`。この紙やコマンド例に値を書き写さない

## 鍵

**キー本体は秘密情報なのでリポジトリには絶対に含めない。** Mac Studio には鍵のファイルを置かず、
Bitwarden Secrets Manager から台帳の `bin/bws-run` で渡す。

| キー | 置き場（Bitwarden Secrets Manager） | 備考 |
| --- | --- | --- |
| `AuthKey_<KEY_ID>.p8`（アップロードと審査提出。App Manager 権限） | `shared`、`ASC__AUTHKEY_<KEY_ID>_P8` | `scripts/asc/` が使う。2026-08-18 から全アプリの提出に使っている |
| `AuthKey_B9H23HBRM7.p8` | `shared`、`ASC__AUTHKEY_B9H23HBRM7_P8` | |
| `AuthKey_QPR5F336K4.p8` | `laptop`、`TOMOSHIBI__AUTHKEY_QPR5F336K4_P8` | |
| `SubscriptionKey_NV27Q8657Q.p8` | `laptop`、`TOMOSHIBI__SUBSCRIPTIONKEY_NV27Q8657Q_P8` | 用途は未確認（名前からは、サブスクリプションの状態通知・レシート検証用）。`AuthKey_*` とは別の用途と思われるので、使う前に確かめる |

```sh
# scripts/asc/ は環境変数から鍵を受け取る
bws-run --app ASC shared -- python3 scripts/asc/asc.py

# altool・xcodebuild のように鍵のファイルが要る道具のときだけ、標準の置き場に戻す。使い終わったら消す
bws-run --app ASC --write-file AUTHKEY_<KEY_ID>_P8 ~/.appstoreconnect/private_keys/AuthKey_<KEY_ID>.p8 --no-newline shared
rm ~/.appstoreconnect/private_keys/AuthKey_<KEY_ID>.p8
```

## 署名

- 書き出し（`-exportArchive`）は**手動署名**。この API キー（App Manager 権限）ではクラウド署名が通らない
  （"Cloud signing permission error"）。Xcode プロジェクトの `CODE_SIGN_STYLE` は Automatic のままでよい（アーカイブは API キーで通る）
- `build/ios/ipa/ExportOptions.plist` は `method: app-store-connect`、`signingStyle: manual`、`teamID`、証明書（Apple Distribution）、
  アプリごとのプロファイル名を書く。`build/` はリポジトリに入らないので、無ければほかのアプリの物を写し、Bundle ID と
  プロファイル名を替える
- 証明書は専用キーチェーンに入れてある（login キーチェーンだと codesign が GUI の許可待ちで止まる）。Mac Studio では
  `appstore-dist.keychain-db`（2026-12-26 発行、2027-12-25 まで）。開け方と作り直し方は
  [`docs/maintenance.md`](docs/maintenance.md)「8. 配布用の署名」
- プロファイルは証明書ごとに要る。Mac Studio の証明書で作ってあるのは takken_talk の「Takken Talk App Store Studio」
  （2026-12-30 の提出で使用）。ほかのアプリは、出すときに ASC API（`POST /v1/profiles`、`IOS_APP_STORE`）で作る

## 最低対応 OS の警告（90068）

`altool` の `UPLOAD SUCCEEDED` のあとに `MinimumOSVersion too low`（90068）が出ても、アップロードは成功している。
ただし全アプリの最低ターゲットは 15.0 にしてある（2026-09-24）ので、出たらそのアプリのターゲットが 15.0 未満に
なっている。[`AGENTS.md`](AGENTS.md)「新しいアプリ」のとおり 15.0 に上げる。

## 課金商品を審査に出す

決まりと落とし穴（版と同じ提出に入れる、初めての商品は Web の「審査用に追加」、`MISSING_METADATA` の間はアプリから
読めない、審査用スクリーンショットの撮り方、サブスクの価格）は、台帳の skill `app-store-review`「提出の前に確かめること」の
「課金商品・サブスク」。この紙には API の呼び方だけを書く。

- 審査用スクリーンショットの差し替えは API でできる（古い物を DELETE →
  `POST /v1/inAppPurchaseAppStoreReviewScreenshots` または `/v1/subscriptionAppStoreReviewScreenshots` → アップロード → PATCH）
- シミュレーターに Sandbox アカウントを入れて審査用スクリーンショットを撮れるかは未確認（実機で撮る）

### RevenueCat の "Could not check"

RevenueCatの商品詳細ページ(Products > 該当商品)で `Store Status: Could not check` と出ることがあるが、これはRevenueCat自体のApp Store Connect API連携(RevenueCatダッシュボード内の別設定)が未設定なだけで、実際の審査提出状況とは無関係。気になる場合はRevenueCatの Project Settings → Integrations → App Store Connect でAPIキーを登録する。

## App Store Connect API だけで提出する

ブラウザ操作なしで「バージョン作成 → メタデータ → ビルド添付 → 輸出コンプライアンス → 審査提出」まで
できる（2026-09-24 から）。スクリプトは `scripts/asc/`（`pyjwt` が必要）。鍵は上の「鍵」のとおり渡す。

```sh
cd apps/<app>
flutter build ipa --release --export-options-plist=build/ios/ipa/ExportOptions.plist
xcrun altool --upload-app -f "build/ios/ipa/<表示名>.ipa" -t ios \
  --apiKey "$KEY_ID" --apiIssuer "$ISSUER_ID"
# ipa のファイル名は CFBundleDisplayName（日本語名のことがある）。ls build/ios/ipa/*.ipa で確認。

python3 scripts/asc/asc.py                      # appId・バージョンID・状態の一覧
# バージョン作成とローカライズ更新は asc.send() を使う（例は git log の 2026-09-24 のコミット参照）:
#   POST  /v1/appStoreVersions {platform: IOS, versionString, relationships.app}
#   PATCH /v1/appStoreVersionLocalizations/{id} {keywords, promotionalText, description, whatsNew}
#   PATCH /v1/appInfoLocalizations/{id} {name, subtitle}
#         ← READY_FOR_DISTRIBUTION 側の appInfo は 409 INVALID_STATE になる。
#           PREPARE_FOR_SUBMISSION 側（新バージョンを作ると出来る）に対して行う。
#   promotionalText は配信中バージョンにも即時反映できる（審査不要）。
python3 scripts/asc/attach_submit.py <appId> <appStoreVersionId> <buildNumber>
#   ビルド処理（数分）を待ち → usesNonExemptEncryption=false → 添付 → reviewSubmission 作成 →
#   reviewSubmissionItems 追加 → submitted=true。最後に WAITING_FOR_REVIEW になれば完了。
```

`flutter build ipa` が Mac Studio で止まるとき（Flutter の部品に macOS の確認の窓が出る）は、
`flutter build ios --release --config-only` → `xcodebuild archive` → `-exportArchive` の順に作る
（`apps/takken_talk/docs/app-store-submission.md` の 2026-12-30）。

落とし穴（Crashlytics のスクリプトで ARCHIVE FAILED、却下済みの提出が残る、配信地域の未設定 ほか）は
`.claude/skills/ios-release/SKILL.md`「落とし穴」。
