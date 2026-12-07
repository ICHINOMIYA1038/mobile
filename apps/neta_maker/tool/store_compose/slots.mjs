// App Store の画像の中身。scripts/store_compose/compose.mjs が読む（node scripts/store_compose/compose.mjs apps/neta_maker）。
// 見出し: [語] = マーカー、{語} = 1.3倍、改行は配列で。バッジの *数字* = 強調色で大きく。
// 「無料」は書かない（2.3.7）。「脳内メーカー」は他社のアプリ名なので使わない。
// 配色はアイコン（icon/source/icon.json）と同じ: えんじ・金・ベージュ。
export const theme = { bg: '#5A1A26', fg: '#F2D27A', sub: '#E9DCC0', marker: '#E9DCC0', markerFg: '#5A1A26', badgeBg: '#E9DCC0', badgeFg: '#5A1A26', badgeNum: '#8E2A2A', dark: true };

const both = (raw) => ({ iphone: { raw }, ipad: { raw } });
// 04 の float は共有で渡すのと同じ画像（テストが書き出す 04_share_image.png）を端末の横に浮かせる。
// iPad の 05 は中身が 640 幅で上に寄るので、カードを拡大パネルで重ねる。
// 素材は tool/screenshots.sh で撮ったもの。02 は続けて撮った 02_circle_a〜d から虹の陣が見えるコマを選び 02_circle.png に写す。
export const slots = [
  { id: '01_ssr_card', badge: '*SSR*', head: ['名前で決まる', '[二つ名]カード'], sub: '同じ名前なら、いつも同じ1枚', ...both('01_ssr_card.png') },
  { id: '02_circle', badge: 'N・R・SR・*SSR*', head: ['名前で召喚', '[レア度]が決まる'], sub: '虹の陣が出たら SSR', ...both('02_circle.png') },
  { id: '03_party', badge: '*2〜4*人', head: ['友達と', '[パーティ診断]'], sub: '役割と相性がわかる', ...both('03_party.png') },
  { id: '04_share', badge: '画像で保存', head: ['カードを', '[画像でシェア]'], sub: '保存して SNS に載せられる', iphone: { raw: '04_share.png', float: { src: '04_share_image.png', w: 700, x: 'right', y: 1480, rotate: 4 } }, ipad: { raw: '04_share.png', float: { src: '04_share_image.png', w: 820, x: 'right', y: 1500, rotate: 4 } } },
  { id: '05_zensei', badge: '前世', head: ['名前で', '[前世]を診断'], sub: '時代・役職・逸話つき', iphone: { raw: '05_zensei.png' }, ipad: { raw: '05_zensei.png', zoom: { crop: [420, 190, 1224, 580], w: 1800, x: 'center', y: 1500 } } },
];
