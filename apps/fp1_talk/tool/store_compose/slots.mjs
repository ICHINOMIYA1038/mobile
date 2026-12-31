// App Store の画像の中身（文言・素材・拡大パネル）。compose.mjs が読む。
// 見出しの書き方: [語] = マーカー、{語} = 1.3倍、改行は配列で。バッジの *数字* = 金色で大きく。
// raw は raw/iphone|ipad/ の画面（integration_test/store_shots_test.dart で撮ったもの）。zoom は同じ画面の切り抜き（元画像の px）。
//   zoom.w = パネルの幅（キャンバスの px）。倍率はそこから決まる。x/y = パネルの左上（キャンバスの px）、x は 'right' 'left' 'center' も可。
// 1〜4 枚目は 2026-12-07 の新しい画面（今日の N 問・赤ペン・なぜ？・花丸）。docs/store-listing.md「4-2」と同じ文言。
// 数字は教材から数えたもの（2026-10-23。過去問 710問 = 2023年5月〜2026年9月の11回、○× 2,881問、図解 480枚）。教材が増えたら直す。

export const slots = [
  // 2.0 の新しい画面「きょうのクイズ」（2026-12-31 撮影。初めての人が最初に見る画面なので、先頭の 3 枚にする）
  // ストアに出す 10 枚と順番は docs/store-listing.md「4-3」。01_today・04_result・07_hero は 2.0 では出さない（合成はする）
  {
    id: '20_quiz',
    bg: 'gold',
    badge: '*2027*年1月試験対応',
    head: ['先生が[1問ずつ]', '聞いてくれる'],
    sub: '答えは、ボタンを押すだけ',
    iphone: { raw: 'town_first.png', zoom: { x: 'center', y: 2560, w: 1200, crop: [40, 2290, 1240, 220] } },
    ipad: { raw: 'town_first.png', zoom: { x: 'auto', y: 'auto', crop: [360, 2385, 1344, 166] } },
  },
  {
    id: '21_reply',
    bg: 'navy',
    head: ['答えたら、', '[すぐ]理由がわかる'],
    sub: '先生が短く返してくれる',
    iphone: { raw: 'town_reply.png', zoom: { x: 'center', y: 1672, w: 1200, crop: [40, 1055, 1240, 205] } }, // 先生の返事の文だけを大きくする
    ipad: { raw: 'town_reply.png', zoom: { x: 'auto', y: 1392, crop: [376, 766, 1100, 82] } }, // 先生の返事の文だけを大きくする
  },
  {
    id: '22_home',
    bg: 'gold',
    head: ['[1日6問]で、', 'きょうの分はおわり'],
    sub: '試験日まで、毎日つづけられる',
    iphone: { raw: 'town_home.png', zoom: { x: 'center', y: 'auto', w: 1200, crop: [40, 340, 1240, 505] } },
    ipad: { raw: 'town_home.png', zoom: { x: 'auto', y: 'auto', crop: [496, 162, 1072, 346] } },
  },
  {
    id: '01_today',
    bg: 'gold',
    head: ['今日やる[10問]が、', 'もう決まっている'],
    sub: '試験日から逆算',
    iphone: { raw: 'today.png', zoom: { x: 'center', y: 'auto', w: 1180, crop: [50, 925, 1215, 585] } },
    ipad: { raw: 'today.png', zoom: { x: 'auto', y: 'auto', crop: [300, 480, 1460, 440] } },
  },
  {
    id: '02_why',
    bg: 'navy',
    head: ['まちがえたら、', '先生に「[なぜ？]」'],
    sub: '聞く文は考えなくていい',
    iphone: { raw: 'why.png', zoom: { x: 'center', y: 'auto', w: 1200, crop: [30, 600, 1260, 900] } },
    ipad: { raw: 'why.png', zoom: { x: 'auto', y: 'auto', crop: [280, 600, 1600, 800] } },
  },
  {
    id: '03_redpen',
    bg: 'gold',
    head: ['四答択一は、', '[赤ペン]で丸つけ'],
    sub: '選択肢ごとに、なぜ○か×か',
    iphone: { raw: 'redpen.png', zoom: { x: 'center', y: 'auto', w: 1200, crop: [40, 2380, 1240, 480] } },
    ipad: { raw: 'redpen.png', zoom: { x: 'auto', y: 'auto', crop: [330, 440, 1660, 1300] } },
  },
  {
    id: '04_result',
    bg: 'gold',
    head: ['10問おわったら', '[花丸]がつく'],
    sub: 'まちがえた問は、あとの日にもう一度',
    iphone: { raw: 'today_result.png', zoom: { x: 'center', y: 'auto', w: 1100, crop: [150, 380, 1020, 780] } },
    ipad: { raw: 'today_result.png', zoom: { x: 'auto', y: 'auto', crop: [430, 120, 1200, 620] } },
  },
  {
    id: '05_calc',
    bg: 'gold',
    head: ['応用編の計算も', '[電卓つき]で練習'],
    sub: '計算過程の途中の値まで答え合わせ',
    iphone: { raw: 'ouyou_calc.png', zoom: { x: 'center', y: 'auto', w: 1180, crop: [10, 1590, 1300, 340] } },
    ipad: { raw: 'ouyou_calc.png', zoom: { x: 'auto', y: 'auto', crop: [560, 1880, 1480, 300] } },
  },
  {
    id: '06_kakomon',
    bg: 'gold',
    badge: '過去問 *710*問',
    head: ['本試験の形式で', '[11回分]を解く'],
    sub: '2023年5月〜2026年9月の学科試験から',
    iphone: { raw: 'kiso_question.png', zoom: { x: 'center', y: 'auto', w: 1180, crop: [40, 480, 1240, 690] } },
    ipad: { raw: 'kiso_question.png', zoom: { x: 'auto', y: 'auto', crop: [180, 300, 1700, 560] } },
  },
  {
    id: '07_hero',
    bg: 'gold',
    badge: '*2027*年1月試験対応',
    head: ['[AIの先生]と話して', 'FP1級がわかる'],
    sub: 'つまずいた所で何度でも聞ける',
    iphone: { raw: 'chat_question.png', zoom: { x: 'center', y: 'auto', w: 1180, crop: [40, 560, 1240, 980] } },
    ipad: { raw: 'chat_question.png', zoom: { x: 'auto', y: 'auto', crop: [320, 420, 1420, 640] } },
  },
  {
    id: '08_figure',
    bg: 'gold',
    badge: '図解 *480*枚',
    head: ['計算の手順も', '[図で]スッと入る'],
    sub: '会話の中に図解が出てくる',
    iphone: { raw: 'chat_figure_view.png', zoom: { x: 'center', y: 'auto', w: 1150, crop: [40, 590, 1240, 1080] } },
  },
  {
    id: '09_forecast',
    bg: 'navy',
    pro: true,
    head: ['いまの実力を', '200点満点で[予測]'],
    sub: '基礎編・応用編、分野ごとにあと何点か',
    note: '※予測は目安です。応用編の配点は推定',
    iphone: { raw: 'analysis_top.png', zoom: { x: 'center', y: 'auto', w: 1180, crop: [40, 400, 1250, 770] } },
    ipad: { raw: 'analysis_top.png', zoom: { x: 'auto', y: 'auto', crop: [350, 200, 1360, 540] } },
  },
  {
    id: '10_mock',
    bg: 'navy',
    pro: true,
    head: ['本試験と同じ', '[150分]の模擬試験'],
    sub: '基礎編50問・応用編5設例',
    iphone: { raw: 'mock_kiso.png', zoom: { x: 'center', y: 'auto', w: 1180, crop: [20, 230, 1290, 780] } },
    ipad: { raw: 'mock_kiso.png', zoom: { x: 'auto', y: 'auto', crop: [100, 90, 1940, 440] } },
  },
];
