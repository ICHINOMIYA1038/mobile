---
name: ios-release
description: このリポジトリの iOS アプリをリリースするときの手順と落とし穴。pubspec のビルド番号（+N）を上げる、flutter build ipa、altool で App Store Connect にアップロード、ビルドの VALID 待ち、審査提出（attach_submit.py / fastlane ios submit_review）、審査状態の確認、却下後の再提出、承認後に App Store に出ているか（配信地域）の確認をするときに使う。
---

# iOS リリース〜審査提出

App Store Connect（ASC）への書き込み（アップロード・バージョン作成・メタデータ・審査提出・キャンセル）は
実際に反映される。ユーザーが頼んだアプリ・バージョンの範囲だけで行う。Android / Google Play は対象外。

鍵: Bitwarden Secrets Manager にあり、台帳の `bin/bws-run` で渡す（Mac Studio に鍵のファイルは置かない。渡し方は
`ios-app-review-submission.md`「鍵」）。Key ID / Issuer ID は `scripts/asc/asc.py` の `KEY_ID` / `ISS` を使う
（値をコマンド例・ドキュメント・コミットに書き写さない）。共通手順の原本は `ios-app-review-submission.md`
「App Store Connect API だけで提出する」、アプリ固有の事情は `apps/<app>/docs/app-store-submission.md`。

却下の型と通し方、提出の前に確かめること、API で出来ること／Web でしか出来ないこと、オーナーの了承が要る操作は、
どのアプリにも当てはまるので台帳の skill `app-store-review`（`~/ledger/skills/app-store-review/SKILL.md`）にある。
審査への提出は、そのつどオーナーに確かめる（`AGENTS.md`「リリース・審査提出」）。

## 手順

1. **現状確認**（リポジトリのルートで）
   ```sh
   bws-run --app ASC shared -- python3 scripts/asc/asc.py   # 全アプリの appId・バージョン状態・reviewSubmission の状態
   ```
   対象アプリに `UNRESOLVED_ISSUES` や `READY_FOR_REVIEW` の提出が残っていないか見る（→ 落とし穴 1）。
   鍵が要る `scripts/asc/` のコマンド（`asc.py`・`attach_submit.py`）は、どれも同じく `bws-run --app ASC shared --` を前に付ける。

2. **ビルド番号を上げる**: `apps/<app>/pubspec.yaml` の `version: X.Y.Z+N`。N は ASC にアップロード済みの
   最大ビルド番号より大きくする。マーケティングバージョンを変えるなら X.Y.Z も。

3. **ASC 側にバージョンを用意**（新しいマーケティングバージョンのとき）: `asc.send()` で
   `POST /v1/appStoreVersions`（platform IOS, versionString, relationships.app）→ `PATCH /v1/appStoreVersionLocalizations/{id}`
   で whatsNew・keywords・description・promotionalText。name / subtitle は `PATCH /v1/appInfoLocalizations/{id}` だが、
   配信中（READY_FOR_DISTRIBUTION）側の appInfo は 409 になるので、新バージョン作成で出来る PREPARE_FOR_SUBMISSION 側に対して行う。
   文言の控えは `apps/<app>/docs/store-listing.md` に残す。fastlane で出すアプリ（sound_shield）は `ios/fastlane/metadata/` を更新する。

4. **ビルド**
   ```sh
   cd apps/<app>
   flutter build ipa --release --export-options-plist=build/ios/ipa/ExportOptions.plist
   ls build/ios/ipa/*.ipa        # ファイル名は CFBundleDisplayName（日本語のことがある）
   ```
   - 書き出しは手動署名（Xcode プロジェクトの設定は Automatic のまま）。`ExportOptions.plist` が無ければほかのアプリの物を写し、
     Bundle ID とプロファイル名を替える（プロファイルはアプリごと。書き方は `ios-app-review-submission.md`「署名」）
   - `flutter build ipa` が Mac Studio で止まるとき（macOS の確認の窓）は、`ios-app-review-submission.md`
     「App Store Connect API だけで提出する」の末尾の順（config-only → `xcodebuild archive` → `-exportArchive`）で作る
   - `--dart-define` が要るアプリがある（例: doremi_scan は `OMR_API_URL` と `APP_KEY`。無いとリリースビルドが例外で止まる。
     `~/.secrets/doremi/` は Mac Studio に無いので、作る前に鍵の置き場を確かめる）。各アプリの app-store-submission.md / README を見る

5. **アップロード**
   ```sh
   xcrun altool --upload-app -f build/ios/ipa/<名前>.ipa -t ios --apiKey "$KEY_ID" --apiIssuer "$ISSUER_ID"
   ```
   `KEY_ID` / `ISSUER_ID` はシェル変数で渡す（asc.py から取る）。altool は鍵のファイルが要るので、このときだけ
   `ios-app-review-submission.md`「鍵」のとおりに戻し、使い終わったら消す。`UPLOAD SUCCEEDED` の後に 90068
   `MinimumOSVersion too low` が出ても、アップロードは成功している。全アプリの最低ターゲットは 15.0 なので、出たら
   そのアプリのターゲットを 15.0 に上げる（`AGENTS.md`「新しいアプリ」）。

6. **VALID 待ち → 審査提出**（どちらか）
   - 標準（全アプリ）: `python3 scripts/asc/attach_submit.py <appId> <appStoreVersionId> <N>`
     — ビルドの processingState が VALID になるまで最大約20分ポーリング → 輸出コンプライアンス false → ビルド添付 →
     reviewSubmission 作成（または既存を再利用）→ item 追加 → submitted=true
   - fastlane の `submit_review` レーンがあるアプリ（今は sound_shield だけ）: VALID を確認してから
     `cd apps/<app>/ios && bundle exec fastlane ios submit_review version:X.Y.Z build:N`
     （deliver でメタデータ+スクショ反映・ビルド紐付け・提出・承認後自動リリースまで一括）。
     VALID 確認は `asc.get('/v1/builds', {'filter[app]': APP_ID, 'filter[version]': 'N'})` の `processingState`

7. **提出確認**: `asc.py`（手順 1 と同じ流し方）でバージョンが `WAITING_FOR_REVIEW` になっていること。
   `apps/<app>/docs/app-store-submission.md` に「何を直して何日に提出したか」を追記する。

8. **承認後の確認（毎回）**: `READY_FOR_DISTRIBUTION` になったら、実際にストアに出ているかを
   `python3 scripts/asc/search_rank.py`（先頭で iTunes Lookup）か `https://itunes.apple.com/lookup?id=<appId>&country=jp` で確かめる。
   出ていないときの原因と直し方は skill `app-store-review`「承認のあとに確かめること」。

## 落とし穴

1. **却下済みの提出が新規提出をブロックする**（なぜ残るか・却下の理由の読み方・同じビルドでの再提出は skill `app-store-review`
   「却下されたら」）: `attach_submit.py` は `UNRESOLVED_ISSUES` の提出も再利用しようとするので、先にキャンセルする:
   Spaceship の `ReviewSubmission#cancel_submission`、または
   `asc.send('PATCH', '/v1/reviewSubmissions/<id>', {'data': {'type': 'reviewSubmissions', 'id': '<id>', 'attributes': {'canceled': True}}})`。
2. **承認されたのにストアに無い**: 配信地域の未設定 → skill `app-store-review`「承認のあとに確かめること」。
3. **Crashlytics のスクリプトで ARCHIVE FAILED**（`Could not find the Crashlytics upload symbols script`）:
   `flutter build ipa` は Swift パッケージを `<app>/build/ios/SourcePackages/` に置くが、flutterfire の Run Script は
   DerivedData しか見ない。`apps/takken_simple` / `apps/sound_shield` の `project.pbxproj` にある
   `$SRCROOT/../build/ios/SourcePackages` を先に探す分岐をコピーする。
4. **配布証明書が無い**（`No signing certificate "iOS Distribution" found`）: docs/maintenance.md「8. 配布用の署名」の手順で作り直す。
   login キーチェーンに入れると codesign が GUI の許可待ちで無言で固まるので専用キーチェーンにする。
   この API キー（App Manager 権限）では `-exportArchive` のクラウド署名が通らないため手動署名。
5. **新規アプリ・初回課金のとき**: アプリの価格の未設定、初めての IAP / サブスクの「審査用に追加」、RevenueCat のキーの検証は
   skill `app-store-review`「提出の前に確かめること」の「課金商品・サブスク」と「却下の型」2.1(b)。API の呼び方で残るのは次の 2 つ
   - IAP・価格の作成 API はこのキーでは 403。審査用スクリーンショットの差し替えは API でできる（`ios-app-review-submission.md`「課金商品を審査に出す」）
   - 年齢制限を API でコピーするときは `ageRatingOverride` を落とす（`ageRatingOverrideV2` と衝突して 409）
6. **スクショ起因の却下**（「無料」の文言、iPad のスクリーンショット）: skill `app-store-review`「提出の前に確かめること」の「ストアの掲載」。
8. **評価のリセットは API に無い**（`/v1/resetRatingsRequests` は 404。2026-12-31 takken_talk 2.0.0）。版のページの「評価をリセット」を
   ASC Web で選んで保存する。リセットすると決まっている版は、提出の前に Chrome の ASC がサインイン済みかを確かめる。
   入れられないまま提出するときは、公開方法を `MANUAL` にして、リセットを画面で確かめてから公開する
   （リセットせずに公開すると、次の版まで選び直せない）
7. **ASC Web をブラウザで操作するとき**: フォームは React なので、実際のタイピングか native setter + input/change イベントで値を入れ、
   ダイアログ自身の「保存」を押す。プログラムからの `.click()` だけでは選択が反映されないことがある。
