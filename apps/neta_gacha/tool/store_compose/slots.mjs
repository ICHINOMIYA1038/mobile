// App Store の画像の中身。scripts/store_compose/compose.mjs が読む（node scripts/store_compose/compose.mjs apps/neta_gacha）。
// 見出し: [語] = マーカー、{語} = 1.3倍、改行は配列で。バッジの *数字* = 強調色で大きく。
// raw は screenshots/・screenshots_ipad/ の画面（tool/screenshots.sh で撮ったもの）。landscape は横長の画面。zoom は同じ画面の切り抜き（元画像の px）。
// 見出しは検索の語（話題ガチャ・お題ガチャ・配信ネタ）を入れて短く（2026-12-07）。
// 数字の出典: ネタ 1,042 個・場面 10 個は assets/prompts/*.json と lib/data/situations.dart の件数（2026-12-07）。「無料」は書かない（2.3.7）。
// 配色はアイコン（icon/source/icon.json）と同じ: 朱色・白・紫。
export const theme = { bg: '#FF6B4A', fg: '#FFFFFF', sub: '#2A1F6B', marker: '#3D2B8F', markerFg: '#FFFFFF', badgeBg: '#3D2B8F', badgeFg: '#FFFFFF', badgeNum: '#FFD166', dark: false };

const both = (raw, extra = {}) => ({ iphone: { raw, ...extra }, ipad: { raw, ...extra } });
export const slots = [
  { id: '01_ssr', badge: 'ネタ *1,042*個', head: ['[話題ガチャ]で', '次のネタを1回で'], sub: 'SSR は虹色の演出', ...both('01_ssr.png') },
  { id: '02_scenes', badge: '場面 *10*個', head: ['無言になったら', '[お題ガチャ]'], sub: 'コメントが来ない・締めにも', ...both('02_scenes.png') },
  { id: '03_live', badge: '緑の地は OBS で抜ける', head: ['[配信ネタ]を', 'そのまま画面に'], sub: '配信モードは緑の地にネタだけ', 
    iphone: { raw: '03_live.png', landscape: true, devTop: 1260, zoom: { x: 'center', y: 1960, w: 1240, crop: [250, 720, 1820, 490] } },
    ipad: { raw: '03_live.png', zoom: { x: 'center', y: 1980, w: 1880, crop: [40, 2430, 1640, 270] } } }, // iPad は縦のまま開く（画面分割に対応しているため向きの指定が効かない）
  { id: '04_talked', badge: '話したら朱の印', head: ['同じネタが', '[また出ない]'], sub: '残りはメーターでひと目', 
    iphone: { raw: '04_talked.png', zoom: { x: 'center', y: 'auto', w: 1240, crop: [30, 2380, 1260, 420] } },
    ipad: { raw: '04_talked.png', zoom: { x: 'center', y: 'auto', w: 1600, crop: [400, 2440, 1260, 270] } } },
];
