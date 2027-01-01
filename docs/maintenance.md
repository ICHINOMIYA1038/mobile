# 定期メンテナンス手順（月1回を目安）

2026-09-24 に全アプリの監査→修正→提出を一巡した。次回以降はこの手順で回す。
所要時間はアプリ1本あたり、監査＋修正＋提出で数時間。手を入れないアプリ（[`AGENTS.md`](../AGENTS.md)「各アプリの資料」）は外す。

## 1. 現状確認（5分）

```sh
python3 scripts/asc/asc.py          # 各アプリのバージョン状態・審査提出の状態
python3 scripts/asc/search_rank.py  # 主要キーワードの検索順位（KW を編集）
./scripts/check_all.sh              # 全アプリの analyze + test
```

`scripts/asc/` に鍵を渡す方法は [`ios-app-review-submission.md`](../ios-app-review-submission.md)「鍵」。

確認すること:

- 前回提出したバージョンが `READY_FOR_DISTRIBUTION` になっているか。`REJECTED` /
  `UNRESOLVED_ISSUES` なら、台帳の skill `app-store-review`（`~/ledger/skills/app-store-review/SKILL.md`）「却下されたら」
- 公開済みのアプリが **iTunes Lookup で見つかるか**（`search_rank.py` の先頭で確認）。
  見つからなければ、同じ skill の「承認のあとに確かめること」
- 評価・レビューが付いていれば内容を読む（`GET /v1/apps/{id}/customerReviews`）

## 2. 監査（アプリごと）

- 読み取り専用のエージェントに「バグ・欠陥を重大度順に file:line 付きで列挙、テストの穴、ASO の問題」を
  出させる。各アプリの `docs/app-store-submission.md` の追記に何を直したかがあるので、同じ観点で見る
- 見る観点: 通知（7日分の個別予約になっていないか）、タイマー（ティック数を数えていないか）、
  `RichText` の textScaler、`flutter_localizations`、縦画面固定、SKAdNetwork の件数、UMP の
  タイムアウト範囲、バナー広告の幅、PopScope、setState after dispose、ストア文言と実装のずれ

## 3. 修正 → 提出

各アプリの `docs/app-store-submission.md` を読んでから、`.claude/skills/ios-release/SKILL.md` の順番で出す
（版を上げる → `flutter build ipa` → `xcrun altool --upload-app` → `scripts/asc/attach_submit.py`）。
API の呼び方と鍵・署名は [`ios-app-review-submission.md`](../ios-app-review-submission.md)。

- リリースノート・キーワード・プロモーション文は `asc.send()` で（各アプリの `docs/store-listing.md` に控え）
- 審査への提出は、そのつどオーナーに確かめる（[`AGENTS.md`](../AGENTS.md)「リリース・審査提出」）

## 4. 季節要因

- **宅建**: 試験は毎年10月第3日曜。9月中に最後の更新を提出し、試験後〜翌春は需要が落ちる。
  試験日が過ぎたら、プロモーション文の試験日を翌年向けに書き換える（takken_simple の控え
  `apps/takken_simple/docs/store-listing.md` は、2026-12-31 時点で「2026年10月18日の本試験へ」のまま）
- **猫化学**: 定期テスト前（6月・11月・2月）と共通テスト前（12〜1月）
- **エチュード / ネタガチャ / ネタメーカー**: 季節性は薄い。新学期（4月・9月）に演劇部・配信の
  流入がやや増える

## 5. Apple からの警告メール

- `ITMS-90068 Deployment target too low`: 2026-09-24 に全アプリを iOS 15.0 に上げた。
  新規アプリは `scripts/create_app.sh` が設定する。古いブランチや `flutter create` 直後は要確認
- `ITMS-91053 Missing API declaration`: `PrivacyInfo.xcprivacy` の不足。今のところ未発生

## 6. 裏側のあるアプリ（takken_talk・fp1_talk）

裏側は pAIrOf 資格（shikaku.pairof.jp、リポジトリ `~/pairof-shikaku`）。AI の原価と回数の上限は
そのリポジトリの `docs/handoff.md`、教材の法改正は `docs/law-update.md`、課金の通知と費用は台帳 `~/ledger/apps/pairof-shikaku.md` で見る。アプリ側で月1回見るのは 1〜3 と同じ。

課金の審査用スクリーンショットの撮り方は台帳の skill `app-store-review`「課金商品・サブスク」、差し替えの API は
[`ios-app-review-submission.md`](../ios-app-review-submission.md)「課金商品を審査に出す」。

## 7. 広告を出すアプリの SKAdNetwork

AdMob を入れたアプリは `ios/Runner/Info.plist` の `SKAdNetworkItems` に、Google の需要パートナー
50件をすべて入れる。Google 本体の `cstr6suwn9.skadnetwork` だけだと、パートナー経由のインストールが
計測されず eCPM が落ちる。2026-09-26 に「シンプルに学ぶ宅建」だけ1件しか無いのを見つけて揃えた。

```sh
# 広告アプリの件数を並べて見る（全部 50 のはず）
for a in apps/*/; do
  [ "$(grep -cE '^  google_mobile_ads' "$a/pubspec.yaml" 2>/dev/null)" = "1" ] || continue
  printf '%-18s %s\n' "$(basename $a)" "$(grep -c SKAdNetworkIdentifier "$a/ios/Runner/Info.plist")"
done
```

足りないアプリがあれば、揃っているアプリの `SKAdNetworkItems` ブロックをそのまま移せばよい。

## 8. 配布用の署名

書き出しは手動署名（理由と ExportOptions の書き方は [`ios-app-review-submission.md`](../ios-app-review-submission.md)「署名」）。
Mac Studio の配布証明書（2026-12-26 発行、2027-12-25 まで）は専用キーチェーン `appstore-dist.keychain-db` にある。
p12 と各パスワードは Bitwarden Secrets Manager（プロジェクト `laptop`、名前の頭 `APPLE_SIGNING__STUDIO_`）にあり、
平文のファイルは置かない（名前の一覧は台帳 `~/ledger/secrets.md`「Apple 配布署名（Mac Studio）」）。

```sh
# 専用キーチェーンを開ける（ファイルに戻さずに使う）
bws-run --app APPLE_SIGNING laptop -- sh -c 'security unlock-keychain -p "$STUDIO_KEYCHAIN_PASSWORD" appstore-dist.keychain-db'
# キーチェーンを作り直すときは、p12 を一時ファイルに戻して入れ、終わったら消す
W=$(mktemp -d)
bws-run --app APPLE_SIGNING --write-file STUDIO_DIST_P12_BASE64 "$W/dist.p12" --base64 laptop
bws-run --app APPLE_SIGNING laptop -- sh -c 'security import "$0" -k appstore-dist.keychain-db -P "$STUDIO_P12_PASSWORD" -T /usr/bin/codesign -T /usr/bin/security -A' "$W/dist.p12"
rm -r "$W"
```

### 証明書を作り直すとき（期限切れ、「No signing certificate "iOS Distribution" found」）

Xcode にサインインし直さず、秘密鍵ごと作り直す（パスワード入力が要らない。2026-09-26 にこの手順で作った）。
作った秘密鍵・p12・パスワードは Bitwarden に入れ、作業用のファイルは消す。

```sh
# 1. 秘密鍵と CSR を作る（作業用の一時フォルダで）
cd "$(mktemp -d)"
openssl req -new -newkey rsa:2048 -nodes -keyout dist.key -out dist.csr \
  -subj "/emailAddress=<メール>/CN=<氏名（ローマ字）>/C=JP"

# 2. developer.apple.com > Certificates > + > Apple Distribution に dist.csr を上げる
#    ブラウザのダウンロードが動かないときは ASC API から取れる:
#    GET /v1/certificates の certificateContent を base64 デコードして dist.cer

# 3. 証明書と秘密鍵を1つにまとめる（-legacy がないと security import が MAC 検証で落ちる）
openssl x509 -inform DER -in dist.cer -out dist.pem
openssl pkcs12 -export -legacy -inkey dist.key -in dist.pem -out dist.p12 -passout pass:"$PW"

# 4. 専用キーチェーンに入れる。login キーチェーンだと codesign が GUI の許可待ちで
#    無言のまま固まる（49分待っても進まなかった）。専用キーチェーンなら自分で
#    パスワードを決められるので set-key-partition-list が通る。
security create-keychain -p "$KP" appstore-dist.keychain
security set-keychain-settings -lut 21600 appstore-dist.keychain
security unlock-keychain -p "$KP" appstore-dist.keychain
security import dist.p12 -k appstore-dist.keychain -P "$PW" -T /usr/bin/codesign -T /usr/bin/security -A
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$KP" appstore-dist.keychain
security list-keychains -d user -s appstore-dist.keychain ~/Library/Keychains/login.keychain-db

# 5. プロビジョニングプロファイルは ASC API で作れる（POST /v1/profiles, IOS_APP_STORE）。
#    profileContent を base64 デコードして ~/Library/MobileDevice/Provisioning Profiles/<uuid>.mobileprovision へ。
#    プロファイルは証明書ごとに要るので、証明書を作り直したら、出すアプリの分を作り直す。

# 6. ExportOptions.plist は signingStyle=manual にして、証明書名とプロファイル名を明記する。
#    アーカイブは API キーで通る（鍵のファイルの戻し方は ios-app-review-submission.md「鍵」）:
#    xcodebuild ... archive -allowProvisioningUpdates \
#      -authenticationKeyPath ~/.appstoreconnect/private_keys/AuthKey_<KEY_ID>.p8 \
#      -authenticationKeyID <KEY_ID> -authenticationKeyIssuerID <ISSUER_ID>
```
