# Repository-wide documentation

全アプリに共通するリリース方針、命名規則、運用の資料を置きます。作業の入口は [`../AGENTS.md`](../AGENTS.md) です。
アプリ固有の審査資料やプライバシーポリシーは各 `apps/<app>/docs/` に置きます。

- [analytics.md](analytics.md) — ダウンロード数・利用状況・クラッシュの計測方針、
  イベント命名規約、ストアのプライバシー申告に書く内容
- [console-runbook.md](console-runbook.md) — CLI では済まずブラウザ操作が必要な作業の手順
  （GA4 のリンク、ストアのプライバシー申告、AdMob 連携）
- [maintenance.md](maintenance.md) — 月1回を目安にした監査 → 修正 → 提出、季節要因、
  SKAdNetwork、配布用の署名
- [screenshot-guidelines.md](screenshot-guidelines.md) — 売れているアプリのスクリーン
  ショット調査と、fastlane `frameit` での見出し合成の手順
- `*-research-2026-08.md`・`*-needs-2026-08.md`・`*-plan.md`・`*-brief.md` — その時点の調査と計画の記録
