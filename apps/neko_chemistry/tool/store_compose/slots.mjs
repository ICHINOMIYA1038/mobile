// App Store の画像の中身。scripts/store_compose/compose.mjs が読む（node scripts/store_compose/compose.mjs apps/neko_chemistry）。
// 見出し: [語] = マーカー、{語} = 1.3倍、改行は配列で。バッジの *数字* = 強調色で大きく。
// raw は screenshots/・screenshots_ipad/ の画面（tool/screenshots.sh で撮ったもの）。
// 数字の出典（2026-12-07）: 510 問は assets/questions.json、mol 計算 25 問は lib/data/calc_problems.dart の kCalcProblems、
// 猫の段階 6 つは lib/logic/cat_growth.dart の stages。「無料」は書かない（2.3.7）。
// 検索の語（高校化学・化学基礎・mol 計算）を見出しかバッジに入れる。
// 配色はアイコン（icon/source/icon.json）と同じ: クリーム・焦げ茶・オレンジ。
export const theme = { bg: '#FFF4E4', fg: '#7A3E14', sub: '#9A5A2C', marker: '#F08A3C', markerFg: '#FFFFFF', badgeBg: '#7A3E14', badgeFg: '#FFF4E4', badgeNum: '#FFC27A', dark: false };

const both = (raw) => ({ iphone: { raw }, ipad: { raw } });
export const slots = [
  { id: '01_today', badge: '高校化学 *510*問', head: ['テストまでの日数から', '[今日の12問]'], sub: '間違えた問題は翌日・3日後・7日後に', ...both('01_today.png') },
  { id: '02_calc', badge: 'mol計算 *25*問', head: ['[mol計算]を', '4段で組み立てる'], sub: '式・数・計算・単位の順に1段ずつ', ...both('02_calc.png') },
  { id: '03_cat_room', badge: '猫は *6*段階に育つ', head: ['解くほど', '[猫が育つ]'], sub: '正解数と続けた日数で部屋もにぎやかに', ...both('03_cat_room.png') },
  { id: '04_correct', badge: '全問に解説つき', head: ['答えたら', 'すぐ[丸つけ]'], sub: '解説で、なぜそうなるかまで', ...both('04_correct.png') },
  { id: '05_range', badge: '化学基礎・化学 *17*単元', head: ['テストの日と', '[範囲]を選ぶだけ'], sub: '定期テストにも共通テストにも', ...both('05_range.png') },
];
