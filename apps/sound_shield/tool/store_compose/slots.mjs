// App Store の画像の中身。scripts/store_compose/compose.mjs が読む:
//   node scripts/store_compose/compose.mjs apps/sound_shield --out apps/sound_shield/tool/store_compose/out
// 見出し: [語] = マーカー、{語} = 1.3倍、改行は配列で。バッジの *数字* = 強調色で大きく。
// raw は screenshots/・screenshots_ipad/ の画面（tool/screenshots.sh で撮ったもの）。
// 並び（docs/store-listing.md）: 1 枚目は間取り図と点数。メーター・dB の数字は 1 枚目に置かない（4.3(a)）。
// 騒音計は最後に 1 枚だけ。「無料」は書かない（2.3.7）。
// iPad は中身が 640pt 幅に収まって小さく見えるので、1・2 枚目は同じ画面の拡大パネルを重ねる（crop は元画像の px）。
// 配色はアプリの紙と墨（lib/ui/theme.dart）に、比較の札の朱の印。
export const theme = {
  bg: '#EFEAE0',
  fg: '#2B2820',
  sub: '#5E584A',
  marker: '#C23B2A',
  markerFg: '#FFFFFF',
  badgeBg: '#2B2820',
  badgeFg: '#FBF8F1',
  badgeNum: '#F2B35C',
  dark: false,
};

const both = (raw) => ({ iphone: { raw }, ipad: { raw } });
export const slots = [
  { id: '01_result', badge: '内見のその場で *3*分', head: ['この部屋、', '[壁は薄い？]'], sub: '防音の点数と、弱い場所が間取り図に',
    iphone: { raw: '01_inspection_result.png' },
    ipad: { raw: '01_inspection_result.png', zoom: { x: 'auto', y: 'auto', zmax: 1.6, crop: [382, 170, 1300, 1230] } } },
  { id: '02_compare', badge: '回った部屋を静かな順に', head: ['どの部屋が', '[静か]か比べる'], sub: '物件の札で並べて、いちばんに印',
    iphone: { raw: '02_compare.png' },
    ipad: { raw: '02_compare.png', zoom: { x: 'auto', y: 'auto', zmax: 1.6, crop: [382, 240, 1300, 720] } } },
  { id: '03_report', badge: '内見レポート（PDF）', head: ['比べた結果を', '[1枚]にまとめる'], sub: '家族や不動産会社にそのまま渡せる', ...both('03_report.png') },
  { id: '04_simulator', badge: 'カーテン・内窓・隙間テープ', head: ['対策の効き目を', '[買う前に]予測'], sub: '効かない対策は、効かないと出す', ...both('04_simulator.png') },
  { id: '05_before_after', badge: '対策の前と後', head: ['本当に下がったか', '[測って]確かめる'], sub: '予測との差も記録に残る', ...both('05_before_after.png') },
  { id: '06_meter', badge: '騒音計つき', head: ['今の音も', '[その場で]測れる'], sub: '音の種類と、高い音・低い音の内訳', ...both('06_meter_result.png') },
];
