# App Store 提出メモ

観た舞台を半券にして集める観劇記録アプリ。戯曲図書館のアプリから 2026-11-05 に分離した。サーバー、DB、戯曲 ID、運営画面は戯曲図書館と共通。

## 状態
| 項目 | 状態 |
|---|---|
| Bundle ID | `com.gikyokutosyokan.theaterlog` |
| ログインの戻り先 | `gikyokutheaterlog://auth-callback`（戯曲 ID の許可リストに登録済み） |
| Firebase のアプリ登録 | 済（`ichinomiya-apps`） |
| アプリの名前 | ゲキポン（ストアの名前は「ゲキポン - 観劇記録スタンプラリー」、サブタイトルは「観た舞台を残して、全国の劇場をめぐる」） |
| ASC のアプリ登録、TestFlight | 済（App ID 6830914655、内部グループ「開発」） |
| ストアの資料 | 未（プライバシー申告と審査メモは下に用意） |
| 楽屋パス（買い切り） | **今回は出さない**（2026-12-07 オーナー判断「課金モードはまだ早い」）。`lib/gakuya_pass.dart` の `kPurchasesEnabled = false` で、推しごと・内訳・当選の履歴・CSV は全員に無料で開き、購入・復元・鍵の印は出ず、ストアにも問い合わせない。売るときは true にして、ASC で商品 ID `theater_log.gakuya_pass`（非消費型、¥980 の想定）を作る |

対応端末は iPhone のみ。サーバー側の確認は gikyoku_tosyokan の `scripts/test-app-api.mjs`。

## App のプライバシー（ASC に入れる答え）
アプリの中の `ios/Runner/PrivacyInfo.xcprivacy` と同じ内容にそろえています。トラッキングはしません。

| データの種類 | ユーザーに結び付けるか | 目的 |
|---|---|---|
| 連絡先情報：メールアドレス（戯曲 ID） | する | アプリの機能 |
| 連絡先情報：名前（公開の名前） | する | アプリの機能 |
| ユーザーコンテンツ：その他（作品名、観た日、劇団、劇場、座席、チケット代、評価、感想） | する | アプリの機能 |
| 識別子：ユーザー ID | する | アプリの機能 |
| 使用状況データ：製品の操作（Firebase Analytics） | しない | 分析 |
| 診断：クラッシュデータ（Crashlytics） | しない | アプリの機能 |

写真とチケットの写真は端末の中だけに保存し、送らないので申告しません。ログインしない人の記録も端末の中だけです。

## 審査メモ（App Review への情報）
審査用のアカウントは要りません。ログインしなくても記録できます。ログインは「Appleでサインイン」で試せます。

```
ゲキポンは、観た舞台を記録する観劇ノートです。ログインしなくても記録できます。
・記録：下の「観た！」（初回は「最初の半券を切る」）から。チケットの読み取りは端末の中で行い（iOS 16 以降）、画像は送信しません。
・ログイン：アカウント（右上の人のアイコン）から「Appleでサインイン」。ログインすると記録を同期し、感想を公開できます。
・感想の公開：記録の編集で「感想をみんなに公開する」をオン。初回に利用規約とプライバシーポリシーへの同意を求めます。
・投稿の制限：公開にする感想に罵倒・差別語・露骨な性的表現・宣伝のリンクがあると、サーバーが公開せず非公開で保存します。公開の名前にも使えません。
・通報とブロック：「みんな」タブの各感想の「…」から。通報は運営に通知され、24 時間以内に確認します。2 人から通報された感想は自動で非公開になり、運営は投稿者の公開を止められます。
・アカウントの削除：アカウント画面の「アカウントを削除」から、戯曲 ID の削除ページへ直接移ります。観劇の記録と公開した感想も消えます。
・予定：「予定」タブで観る予定の公演を入れると、申込の締切・当落の日・入金の期限・観劇の前日と翌朝に通知します。通知は端末の中で予約するローカル通知で、予定はサーバーへ送りません。
・劇場スタンプは、このアプリの楽しみ方で、各劇場とは関係ありません。
```
（楽屋パスを売る版では、上の審査メモに次の 1 行を足す：「・楽屋パス（買い切り）：「まとめ」タブの「推しごと」の 2 人目以降、「観劇費の内訳」「当選率と申込の履歴」「表（CSV）で書き出す」を開きます。記録・予定・通知・スタンプ・年のまとめは無料です。購入の復元は、楽屋パスの画面の「購入を復元」から。」）

## 提出前の手作業（ASC）
- 価格（無料）と配信地域
- App 内課金：今回は作らない（楽屋パスは出さないので元のまま。売る版で、非消費型 `theater_log.gakuya_pass`「楽屋パス」¥980 を作り、審査用のスクリーンショットを付けて版と一緒に提出する）
- 年齢制限の質問（ユーザーが作るコンテンツあり、広告なし、アプリ内ブラウザなし）
- 6.9 インチの iPhone のスクリーンショット
- サポート URL（`https://gikyokutosyokan.com/support/contact`）とプライバシーポリシーの URL（`https://gikyokutosyokan.com/support/privacy-policy`）
- 上の「App のプライバシー」と「審査メモ」

## 2026-12-07 1.1.0 を審査の手前まで用意（release/gekipon-1-1-0）

- ASC に版 1.1.0（`f4f8a31c-e84c-481f-acd1-f5b1feecc95a`、PREPARE_FOR_SUBMISSION、承認後に自動公開、著作権「© 2026 戯曲図書館」）を作った。ビルドは 1.1.0+27
- 新しい appInfo `8d4dc31f-9bf2-4531-b869-f54549e9d773` 側で、名前「ゲキポン - 観劇記録・舞台の半券ノート」、サブタイトル「チケットを撮って記録、劇場スタンプを集める」（見直し案どおり）
- キーワード・説明文・プロモーション用テキスト・新機能は store-listing.md の「1.1.0 で入れた文面」。「無料」「課金なし」は書いていない（2.3.7）
- マーケティング URL は https://gikyokutosyokan.com/ のまま。ゲキポンは広告を出さない（オーナー判断）ので app-ads.txt の確認は要らず、nullstead.com にゲキポンのページも無い。サポート URL も gikyokutosyokan.com のまま
- スクリーンショットを `tool/store_compose/out/` の 8 枚（iPhone 6.9）に入れ替えた。iPhone 専用なので iPad は無し。課金・広告・「無料」の写り込みが無いことを確かめた
- 課金商品は付けていない（楽屋パスは `kPurchasesEnabled = false`。推しごと・内訳・当選の履歴・CSV も全員が使える）
- 審査メモ（英語、3,864 字。上限 4,000 字）を 1.1.0 用に差し替えた。1.0 の 2.1（情報不足）の却下で求められた「目的・使い方・外部サービス・地域差」の形はそのまま残し、次を足した: 新しいタブの場所、予定の 5 段と押し方、通知はローカル通知で許可は最初の予定を足した直後に 1 回だけ聞く・拒否しても予定は使える・予定は端末の中だけ、まとめの年と推しごと、初めての記録の 2 問、広告と課金が無いこと
- **通知の確かめ**: 通知は `flutter_local_notifications` のローカル通知だけ（リモート通知・プッシュのサーバー無し、宣伝の通知無し。4.5.4 に当たらない）。許可はシステムの画面で、最初の予定を足した 0.7 秒後に 1 回だけ（`PlanNotifications.askOnce`）。iOS のローカル通知に Info.plist の利用目的の文言は要らない。Push Notifications の entitlement も要らない
- **App のプライバシー**: 直し不要。予定・推し・遠征とグッズの額は端末の中だけで、サーバーに送る項目（`toServerJson`）は 1.0 と同じ。新しい計測のイベント（`plan_add`・`plan_stamp` など）は段の名前だけで中身を送らず、申告済みの「製品の操作」に入る。`PrivacyInfo.xcprivacy` も変更なし。Web のプライバシーポリシーも直し不要（端末の外に出るデータが増えていない）
- 年齢制限の答えも変更なし（広告なし、課金なし）

### 残り（オーナー）
- **実機の画面収録を撮り直して添付する**（1.0 の却下で求められたもの。1.0 の収録 `gekipon-review-recording.mp4` は 1.0 の版にだけ付いていて、新しい版には付いていない。手元にファイルも無い）。2 分ほどで: 起動 → 2 問の初回記録とポン → 予定タブで予定を足す → 通知の許可 → 段を押す → まとめ（年・推しごと・スタンプ帳）→ Appleでサインイン → 感想の公開 → みんなで通報とブロック → アカウントを削除の手前まで。ASC の「App Review に関する情報」の添付に入れ、審査メモの先頭に 1 行「Screen recording (iPhone, build 1.1.0 (27)): attached in App Review Information.」を足す（残りは約 130 字）
- 実機で通知が届くこと（申込の締切・観劇の前日・翌朝）を TestFlight で確かめる
- 確認のあと審査に提出

### 1.1.0 の審査メモ（ASC に入れた全文）

```
New in 1.1.0: tabs are now 半券帳 (Stubs) / 予定 (Plans) / まとめ (Summary) / みんな (Everyone); Plans with local reminders; yearly and per-favorite-performer summary; next-show countdown; a 2-question first record. No ads, no in-app purchases, no login required.

1. Purpose and audience
A theater-going journal for people in Japan who watch plays, musicals and fringe theater. It keeps ticket stubs, dates, venues and impressions in one place, and helps users not miss ticket lottery deadlines (application, result, payment). Users log shows (title, date, venue, rating, note, photos), get a date stamp on a digital stub, track planned shows, collect venue stamps on a map of Japan and see yearly summaries. Optionally they publish short reviews read by others in the "みんな" tab.

2. How to use (no login or sample files needed)
- First record: on first launch tap "最初の半券を切る", answer what you saw (any title, e.g. "東京ノート") and when; the stub is stamped.
- Record a show: "観た！" button in the 半券帳 tab. Optional ticket scan: tap the ticket slot and photograph a paper ticket. Text is recognized on-device (Apple Vision); the image is never uploaded.
- Plans: 2nd tab "予定" > "観る予定を入れる" (or "予定を足す"). Enter a title and show date; optionally application deadline, result date, payment deadline. Each plan has five steps (申込 apply, 当落 result, 入金 payment, 発券 ticket, 観劇 show); the button under a plan stamps the next step (e.g. "当選した" / "落選"; finally "観た！ ポンと押す" makes it a stub).
- Notifications: the permission prompt appears once, right after the first plan is added. They are LOCAL notifications scheduled on the device (no push server, no marketing): application deadline, result day, payment deadline, the day before the show, and the morning after ("record it as a stub?"). Plans work fully if permission is denied. Plans stay on the device.
- Next show: top of the 半券帳 tab shows the next plan and days left.
- Summary: 3rd tab "まとめ". "年" (shows, venues, spending by month) and "推しごと" (per favorite performer, entered under "推しは？" in a record). The stamp book and venue map are below. Recap image: "1 枚の画像にする".
- Login (optional, for sync and publishing): Account icon (top right) > "Appleでサインイン" or "Googleでサインイン". This creates a 戯曲 ID account, our own account service shared with gikyokutosyokan.com; the Apple sheet shows "Gikyoku ID". No demo account needed.
- Publish a review: open a record > Edit > turn on "感想をみんなに公開する" > "保存". The first time, the user agrees to the Terms of Use and Privacy Policy.
- Report / block: "みんな" tab (4th) > "…" on a review > "通報する" (report) or "この人をブロック" (block). Reports notify the operator, who reviews within 24 hours. A review reported by two users (accounts older than 3 days) is hidden automatically. Reviews and names with abusive words or links are saved as private by the server. A review by "ゲキポン運営（見本）" (our sample account) is always shown so you can try report and block.
- Account deletion: Account screen > "アカウントを削除" opens the 戯曲 ID deletion page (id.gikyokutosyokan.com/delete); confirming there deletes the account, synced records and published reviews.

3. External services
- 戯曲 ID / gikyokutosyokan.com (our server on Cloudflare Workers + PostgreSQL): login, sync, reviews, reports, blocks.
- Sign in with Apple, Google Sign-In: identity providers for 戯曲 ID.
- Firebase Analytics and Crashlytics: anonymous usage stats and crash reports.
- Apple Vision (on-device) for ticket text; local notifications (UNUserNotificationCenter) for plan reminders.
No AI, advertising, push or payment services.

4. Regional differences
None. Same in all regions; content (plays, venues) is Japanese.

5. Regulated industry / third-party material
Not applicable. The play catalog is from our own site 戯曲図書館. Venue stamps are not affiliated with the theaters. No paid content or in-app purchases; all features are available to everyone.
```
