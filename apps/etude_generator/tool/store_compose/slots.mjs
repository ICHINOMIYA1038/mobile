// App Store の画像の中身。scripts/store_compose/compose.mjs が読む（node scripts/store_compose/compose.mjs apps/etude_generator）。
// 見出し: [語] = マーカー、{語} = 1.3倍、改行は配列で。バッジの *数字* = 強調色で大きく。
// raw は screenshots/・screenshots_ipad/ の画面（tool/screenshots.sh で撮ったもの）。
// 数字の出典: 縛り 24 枚は lib/data/ties.dart の basicTies の件数（2026-12-07。上級 16 枚は買い切り）。「無料」は書かない（2.3.7）。
// 配色はアイコン（icon/source/icon.json）と同じ: 幕の赤・クリーム・金。
export const theme = { bg: '#8E2A2A', fg: '#FFF6E6', sub: '#F5D447', marker: '#3A1414', markerFg: '#F5D447', badgeBg: '#3A1414', badgeFg: '#FFF6E6', badgeNum: '#F5D447', dark: true };

const both = (raw) => ({ iphone: { raw }, ipad: { raw } });
export const slots = [
  { id: '01_plan', badge: '15・30・45分の稽古に', head: ['[即興演劇]の稽古を', '{進行表}で回す'], sub: '名前回しから振り返りまで時間つき', ...both('01_plan.png') },
  { id: '02_ties', badge: '縛り *24*枚から重ねる', head: ['お題に', '[縛り]を重ねる'], sub: '慣れた部員の稽古にも手ごたえ', ...both('02_ties.png') },
  { id: '03_show', badge: '大きな文字と幕', head: ['客席に向けて', '[公演モード]'], sub: '見せる即興もこの1台で', ...both('03_show.png') },
  { id: '04_role_draw', badge: '役ごとに目的と秘密', head: ['役を引いて', '[秘密]を知る'], sub: '情報のずれから対話が生まれる', ...both('04_role_draw.png') },
  { id: '05_reflection', badge: '振り返りの問い *3*つ', head: ['種明かしと', '[振り返り]まで'], sub: '気づきを言葉にして次の稽古へ', ...both('05_reflection.png') },
];
