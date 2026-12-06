/// 計算トレーナーの問題。途中式を 4 段（関係を選ぶ・数を入れる・計算する・単位）で組み立てる。
///
/// 答えはすべて手で検算し、test/calc_problems_test.dart で [expr] を計算して
/// [answer] と合うことを確かめている。問題を足したら必ずテストを流すこと。
class CalcProblem {
  const CalcProblem({
    required this.id,
    required this.category,
    required this.question,
    required this.relations,
    required this.relation,
    required this.substitutions,
    required this.substitution,
    required this.expr,
    required this.answer,
    required this.answerText,
    this.exp = 0,
    required this.unit,
    required this.relationHint,
    required this.substitutionHint,
  });

  final String id;
  final String category;
  final String question;

  /// 段 1 の選択肢と正解の位置。
  final List<String> relations;
  final int relation;

  /// 段 2 の選択肢（数を入れた式）と正解の位置。
  final List<String> substitutions;
  final int substitution;

  /// 正解の式（検算用。数字と + - * / ( ) e だけ）。
  final String expr;

  /// 答え（×10^[exp] の係数）。
  final double answer;
  final String answerText;
  final int exp;
  final String unit;

  /// 段 1・段 2 で間違えたときに猫が言うこと。
  final String relationHint;
  final String substitutionHint;

  /// 入力した値が答えと合うか（有効数字の丸めを考えて ±1.5%）。
  bool accepts(double value) =>
      (value - answer).abs() <= answer.abs() * 0.015 + 1e-12;
}

/// 段 4 で選べる単位。
const kCalcUnits = ['mol', 'g', 'L', 'mL', '個', 'mol/L'];

class CalcCategory {
  const CalcCategory(this.id, this.title, this.formula);
  final String id;
  final String title;

  /// 一覧に出す代表の式。
  final String formula;
}

const kCalcCategories = [
  CalcCategory('particles', '粒子の数', 'N = n × 6.0×10²³'),
  CalcCategory('mass', '質量', 'n = m ÷ M'),
  CalcCategory('gas', '気体の体積', 'V = n × 22.4'),
  CalcCategory('conc', 'モル濃度', 'c = n ÷ V'),
  CalcCategory('neut', '中和', 'acV = bc′V′'),
];

/// 無料で解ける問題の数（各分野の最初から）。
const kFreeCalcPerCategory = 3;

const _na = 'アボガドロ定数は 6.0×10²³ /mol とする。';
const _stp = '標準状態（0℃・1.013×10⁵ Pa）とする。';

const kCalcProblems = <CalcProblem>[
  // ---- 粒子の数 ----
  CalcProblem(
    id: 'p1',
    category: 'particles',
    question: '水分子 0.50 mol は何個？\n$_na',
    relations: ['N = n × 6.0×10²³', 'N = n ÷ 6.0×10²³', 'N = 6.0×10²³ ÷ n'],
    relation: 0,
    substitutions: ['0.50 × 6.0×10²³', '0.50 × 22.4', '0.50 × 18'],
    substitution: 0,
    expr: '0.50*6.0e23',
    answer: 3.0,
    answerText: '3.0',
    exp: 23,
    unit: '個',
    relationHint: '1 mol は 6.0×10²³ 個。mol に掛ける',
    substitutionHint: '個数に使うのはアボガドロ定数',
  ),
  CalcProblem(
    id: 'p2',
    category: 'particles',
    question: '1.2×10²⁴ 個の分子は何 mol？\n$_na',
    relations: ['n = N × 6.0×10²³', 'n = N ÷ 6.0×10²³', 'n = 6.0×10²³ ÷ N'],
    relation: 1,
    substitutions: [
      '1.2×10²⁴ ÷ 6.0×10²³',
      '1.2×10²⁴ ÷ 22.4',
      '6.0×10²³ ÷ 1.2×10²⁴',
    ],
    substitution: 0,
    expr: '1.2e24/6.0e23',
    answer: 2.0,
    answerText: '2.0',
    unit: 'mol',
    relationHint: '個数から mol は、6.0×10²³ で割る',
    substitutionHint: '割られるのは個数のほう',
  ),
  CalcProblem(
    id: 'p3',
    category: 'particles',
    question: '二酸化炭素の分子 3.0×10²³ 個は何 mol？\n$_na',
    relations: ['n = N ÷ 6.0×10²³', 'n = N × 6.0×10²³', 'n = N ÷ 22.4'],
    relation: 0,
    substitutions: [
      '3.0×10²³ ÷ 44',
      '3.0×10²³ ÷ 6.0×10²³',
      '6.0×10²³ ÷ 3.0×10²³',
    ],
    substitution: 1,
    expr: '3.0e23/6.0e23',
    answer: 0.5,
    answerText: '0.50',
    unit: 'mol',
    relationHint: '個数から mol は、6.0×10²³ で割る',
    substitutionHint: '44 は分子量。個数の計算には使わない',
  ),
  CalcProblem(
    id: 'p4',
    category: 'particles',
    question: '鉄原子 2.5 mol は何個？\n$_na',
    relations: ['N = n ÷ 6.0×10²³', 'N = n × 56', 'N = n × 6.0×10²³'],
    relation: 2,
    substitutions: ['2.5 × 56', '2.5 × 6.0×10²³', '2.5 ÷ 6.0×10²³'],
    substitution: 1,
    expr: '2.5*6.0e23',
    answer: 1.5,
    answerText: '1.5',
    exp: 24,
    unit: '個',
    relationHint: 'mol から個数は、6.0×10²³ を掛ける',
    substitutionHint: '56 は鉄の原子量。個数には使わない',
  ),
  CalcProblem(
    id: 'p5',
    category: 'particles',
    question: 'アンモニア分子 9.0×10²² 個は何 mol？\n$_na',
    relations: ['n = N × 6.0×10²³', 'n = N ÷ 17', 'n = N ÷ 6.0×10²³'],
    relation: 2,
    substitutions: [
      '9.0×10²² ÷ 6.0×10²³',
      '9.0×10²³ ÷ 6.0×10²³',
      '9.0×10²² ÷ 17',
    ],
    substitution: 0,
    expr: '9.0e22/6.0e23',
    answer: 0.15,
    answerText: '0.15',
    unit: 'mol',
    relationHint: '個数から mol は、6.0×10²³ で割る',
    substitutionHint: '10 の何乗かをよく見る。10²² と 10²³',
  ),

  // ---- 質量 ----
  CalcProblem(
    id: 'm1',
    category: 'mass',
    question: '水 H₂O 36 g は何 mol？\n原子量 H = 1.0、O = 16',
    relations: ['n = m × M', 'n = m ÷ M', 'n = M ÷ m'],
    relation: 1,
    substitutions: ['36 ÷ 17', '36 ÷ 18', '36 ÷ 34'],
    substitution: 1,
    expr: '36/(2*1.0+16)',
    answer: 2.0,
    answerText: '2.0',
    unit: 'mol',
    relationHint: 'g から mol は、モル質量で割る',
    substitutionHint: 'H₂O = 1.0×2 + 16 = 18',
  ),
  CalcProblem(
    id: 'm2',
    category: 'mass',
    question: '水酸化ナトリウム NaOH 0.25 mol は何 g？\n原子量 H = 1.0、O = 16、Na = 23',
    relations: ['m = n ÷ M', 'm = M ÷ n', 'm = n × M'],
    relation: 2,
    substitutions: ['0.25 × 40', '0.25 × 39', '0.25 × 23'],
    substitution: 0,
    expr: '0.25*(23+16+1.0)',
    answer: 10,
    answerText: '10',
    unit: 'g',
    relationHint: 'mol から g は、モル質量を掛ける',
    substitutionHint: 'NaOH = 23 + 16 + 1.0 = 40',
  ),
  CalcProblem(
    id: 'm3',
    category: 'mass',
    question: '二酸化炭素 CO₂ 4.4 g は何 mol？\n原子量 C = 12、O = 16',
    relations: ['n = m ÷ M', 'n = m × M', 'n = m ÷ 22.4'],
    relation: 0,
    substitutions: ['4.4 ÷ 28', '4.4 ÷ 44', '4.4 ÷ 22.4'],
    substitution: 1,
    expr: '4.4/(12+2*16)',
    answer: 0.10,
    answerText: '0.10',
    unit: 'mol',
    relationHint: 'g から mol は、モル質量で割る',
    substitutionHint: 'CO₂ = 12 + 16×2 = 44',
  ),
  CalcProblem(
    id: 'm4',
    category: 'mass',
    question: 'メタン CH₄ 0.30 mol は何 g？\n原子量 H = 1.0、C = 12',
    relations: ['m = n × M', 'm = n ÷ M', 'm = n × 22.4'],
    relation: 0,
    substitutions: ['0.30 × 13', '0.30 × 16', '0.30 × 22.4'],
    substitution: 1,
    expr: '0.30*(12+4*1.0)',
    answer: 4.8,
    answerText: '4.8',
    unit: 'g',
    relationHint: 'mol から g は、モル質量を掛ける',
    substitutionHint: 'CH₄ = 12 + 1.0×4 = 16',
  ),
  CalcProblem(
    id: 'm5',
    category: 'mass',
    question: '硫酸 H₂SO₄ 9.8 g は何 mol？\n原子量 H = 1.0、O = 16、S = 32',
    relations: ['n = M ÷ m', 'n = m ÷ M', 'n = m × M'],
    relation: 1,
    substitutions: ['9.8 ÷ 98', '9.8 ÷ 82', '9.8 ÷ 49'],
    substitution: 0,
    expr: '9.8/(2*1.0+32+4*16)',
    answer: 0.10,
    answerText: '0.10',
    unit: 'mol',
    relationHint: 'g から mol は、モル質量で割る',
    substitutionHint: 'H₂SO₄ = 1.0×2 + 32 + 16×4 = 98',
  ),

  // ---- 気体の体積 ----
  CalcProblem(
    id: 'g1',
    category: 'gas',
    question: '44.8 L の気体は何 mol？\n$_stp',
    relations: ['n = V × 22.4', 'n = V ÷ 22.4', 'n = 22.4 ÷ V'],
    relation: 1,
    substitutions: ['44.8 ÷ 22.4', '22.4 ÷ 44.8', '44.8 ÷ 6.0×10²³'],
    substitution: 0,
    expr: '44.8/22.4',
    answer: 2.0,
    answerText: '2.0',
    unit: 'mol',
    relationHint: 'L から mol は 22.4 で割る',
    substitutionHint: '割られるのは体積のほう',
  ),
  CalcProblem(
    id: 'g2',
    category: 'gas',
    question: '酸素 O₂ 0.50 mol の体積は何 L？\n$_stp',
    relations: ['V = n ÷ 22.4', 'V = n × 22.4', 'V = n × 32'],
    relation: 1,
    substitutions: ['0.50 × 32', '0.50 × 22.4', '0.50 ÷ 22.4'],
    substitution: 1,
    expr: '0.50*22.4',
    answer: 11.2,
    answerText: '11.2',
    unit: 'L',
    relationHint: 'mol から L は 22.4 を掛ける',
    substitutionHint: '体積は気体の種類によらず 1 mol で 22.4 L',
  ),
  CalcProblem(
    id: 'g3',
    category: 'gas',
    question: '窒素 N₂ 5.6 L は何 mol？\n$_stp',
    relations: ['n = V ÷ 22.4', 'n = V × 22.4', 'n = V ÷ 28'],
    relation: 0,
    substitutions: ['5.6 ÷ 28', '22.4 ÷ 5.6', '5.6 ÷ 22.4'],
    substitution: 2,
    expr: '5.6/22.4',
    answer: 0.25,
    answerText: '0.25',
    unit: 'mol',
    relationHint: 'L から mol は 22.4 で割る',
    substitutionHint: '28 は分子量。体積には 22.4 を使う',
  ),
  CalcProblem(
    id: 'g4',
    category: 'gas',
    question: '水素 H₂ 1.5 mol の体積は何 L？\n$_stp',
    relations: ['V = n × 2.0', 'V = n × 22.4', 'V = n ÷ 22.4'],
    relation: 1,
    substitutions: ['1.5 × 22.4', '1.5 × 2.0', '22.4 ÷ 1.5'],
    substitution: 0,
    expr: '1.5*22.4',
    answer: 33.6,
    answerText: '33.6',
    unit: 'L',
    relationHint: 'mol から L は 22.4 を掛ける',
    substitutionHint: '1 mol で 22.4 L。1.5 mol ならその 1.5 倍',
  ),
  CalcProblem(
    id: 'g5',
    category: 'gas',
    question: '二酸化炭素 CO₂ 8.8 g の体積は何 L？\n原子量 C = 12、O = 16。$_stp',
    relations: ['V = m × 22.4', 'V = m ÷ M × 22.4', 'V = m × M ÷ 22.4'],
    relation: 1,
    substitutions: ['8.8 ÷ 44 × 22.4', '8.8 × 22.4', '8.8 ÷ 28 × 22.4'],
    substitution: 0,
    expr: '8.8/(12+2*16)*22.4',
    answer: 4.48,
    answerText: '4.48',
    unit: 'L',
    relationHint: 'g → mol → L の 2 段。まず M で割る',
    substitutionHint: 'CO₂ = 12 + 16×2 = 44',
  ),

  // ---- モル濃度 ----
  CalcProblem(
    id: 'c1',
    category: 'conc',
    question: 'NaOH 0.20 mol を水に溶かして 500 mL にした。モル濃度は？',
    relations: ['c = n × V', 'c = n ÷ V', 'c = V ÷ n'],
    relation: 1,
    substitutions: ['0.20 ÷ 500', '0.20 ÷ 0.500', '0.20 × 0.500'],
    substitution: 1,
    expr: '0.20/0.500',
    answer: 0.40,
    answerText: '0.40',
    unit: 'mol/L',
    relationHint: 'mol/L は mol を L で割る',
    substitutionHint: 'mL は 1000 で割って L に。500 mL = 0.500 L',
  ),
  CalcProblem(
    id: 'c2',
    category: 'conc',
    question: '0.10 mol/L の水溶液 200 mL に、溶質は何 mol ある？',
    relations: ['n = c ÷ V', 'n = c × V', 'n = V ÷ c'],
    relation: 1,
    substitutions: ['0.10 × 200', '0.10 ÷ 0.200', '0.10 × 0.200'],
    substitution: 2,
    expr: '0.10*0.200',
    answer: 0.020,
    answerText: '0.020',
    unit: 'mol',
    relationHint: 'mol = mol/L × L',
    substitutionHint: 'mL は 1000 で割って L に。200 mL = 0.200 L',
  ),
  CalcProblem(
    id: 'c3',
    category: 'conc',
    question: '塩化ナトリウム NaCl 5.85 g を水に溶かして 250 mL にした。モル濃度は？\n式量 NaCl = 58.5',
    relations: ['c = m ÷ V', 'c = m ÷ M ÷ V', 'c = m × M ÷ V'],
    relation: 1,
    substitutions: ['5.85 ÷ 58.5 ÷ 0.250', '5.85 ÷ 0.250', '5.85 ÷ 58.5 ÷ 250'],
    substitution: 0,
    expr: '5.85/58.5/0.250',
    answer: 0.40,
    answerText: '0.40',
    unit: 'mol/L',
    relationHint: 'g → mol にしてから L で割る',
    substitutionHint: '250 mL = 0.250 L。g は 58.5 で割って mol に',
  ),
  CalcProblem(
    id: 'c4',
    category: 'conc',
    question: '2.0 mol/L の塩酸 50 mL に、HCl は何 mol ある？',
    relations: ['n = c × V', 'n = c ÷ V', 'n = c × V × 1000'],
    relation: 0,
    substitutions: ['2.0 × 50', '2.0 × 0.050', '2.0 ÷ 0.050'],
    substitution: 1,
    expr: '2.0*0.050',
    answer: 0.10,
    answerText: '0.10',
    unit: 'mol',
    relationHint: 'mol = mol/L × L',
    substitutionHint: '50 mL = 0.050 L',
  ),
  CalcProblem(
    id: 'c5',
    category: 'conc',
    question:
        'グルコース C₆H₁₂O₆ 9.0 g を水に溶かして 500 mL にした。モル濃度は？\n分子量 C₆H₁₂O₆ = 180',
    relations: ['c = m ÷ M ÷ V', 'c = m ÷ V', 'c = M ÷ m ÷ V'],
    relation: 0,
    substitutions: ['9.0 ÷ 0.500', '9.0 ÷ 180 ÷ 500', '9.0 ÷ 180 ÷ 0.500'],
    substitution: 2,
    expr: '9.0/180/0.500',
    answer: 0.10,
    answerText: '0.10',
    unit: 'mol/L',
    relationHint: 'g → mol にしてから L で割る',
    substitutionHint: '500 mL = 0.500 L',
  ),

  // ---- 中和 ----
  CalcProblem(
    id: 'n1',
    category: 'neut',
    question: '0.10 mol/L の塩酸 20 mL をちょうど中和する、0.20 mol/L の水酸化ナトリウム水溶液は何 mL？',
    relations: ["V′ = c × V ÷ c′", "V′ = c′ × V ÷ c", "V′ = c × c′ ÷ V"],
    relation: 0,
    substitutions: ['0.10 × 20 ÷ 0.20', '0.20 × 20 ÷ 0.10', '0.10 × 0.20 ÷ 20'],
    substitution: 0,
    expr: '0.10*20/0.20',
    answer: 10,
    answerText: '10',
    unit: 'mL',
    relationHint: 'H⁺ の mol = OH⁻ の mol。どちらも 1 価',
    substitutionHint: '塩酸の c × V を、NaOH の濃度で割る',
  ),
  CalcProblem(
    id: 'n2',
    category: 'neut',
    question: '0.10 mol/L の硫酸 10 mL をちょうど中和する、0.10 mol/L の水酸化ナトリウム水溶液は何 mL？',
    relations: [
      "V′ = c × V ÷ c′",
      "V′ = 2 × c × V ÷ c′",
      "V′ = c × V ÷ (2 × c′)",
    ],
    relation: 1,
    substitutions: [
      '0.10 × 10 ÷ 0.10',
      '0.10 × 10 ÷ (2 × 0.10)',
      '2 × 0.10 × 10 ÷ 0.10',
    ],
    substitution: 2,
    expr: '2*0.10*10/0.10',
    answer: 20,
    answerText: '20',
    unit: 'mL',
    relationHint: '硫酸 H₂SO₄ は 2 価。H⁺ は 2 倍出る',
    substitutionHint: '価数の 2 は硫酸の側に掛ける',
  ),
  CalcProblem(
    id: 'n3',
    category: 'neut',
    question:
        '濃度のわからない塩酸 25 mL を、0.10 mol/L の水酸化ナトリウム水溶液で中和すると 15 mL 要った。塩酸の濃度は？',
    relations: ["c = c′ × V′ ÷ V", "c = c′ × V ÷ V′", "c = V′ ÷ (c′ × V)"],
    relation: 0,
    substitutions: ['0.10 × 25 ÷ 15', '0.10 × 15 ÷ 25', '15 ÷ (0.10 × 25)'],
    substitution: 1,
    expr: '0.10*15/25',
    answer: 0.060,
    answerText: '0.060',
    unit: 'mol/L',
    relationHint: 'c × V = c′ × V′ を c について解く',
    substitutionHint: '使った NaOH は 15 mL、塩酸は 25 mL',
  ),
  CalcProblem(
    id: 'n4',
    category: 'neut',
    question:
        '0.050 mol/L の水酸化カルシウム Ca(OH)₂ 水溶液 20 mL をちょうど中和する、0.10 mol/L の塩酸は何 mL？',
    relations: [
      "V = 2 × c′ × V′ ÷ c",
      "V = c′ × V′ ÷ c",
      "V = c′ × V′ ÷ (2 × c)",
    ],
    relation: 0,
    substitutions: [
      '0.050 × 20 ÷ 0.10',
      '2 × 0.050 × 20 ÷ 0.10',
      '0.050 × 20 ÷ (2 × 0.10)',
    ],
    substitution: 1,
    expr: '2*0.050*20/0.10',
    answer: 20,
    answerText: '20',
    unit: 'mL',
    relationHint: 'Ca(OH)₂ は 2 価の塩基。OH⁻ は 2 倍',
    substitutionHint: '価数の 2 は水酸化カルシウムの側に掛ける',
  ),
  CalcProblem(
    id: 'n5',
    category: 'neut',
    question:
        '食酢を薄めた液 10 mL を、0.10 mol/L の水酸化ナトリウム水溶液で中和すると 8.0 mL 要った。酢酸の濃度は？',
    relations: ["c = c′ × V′ ÷ V", "c = 2 × c′ × V′ ÷ V", "c = c′ × V ÷ V′"],
    relation: 0,
    substitutions: [
      '0.10 × 10 ÷ 8.0',
      '0.10 × 8.0 ÷ 10',
      '2 × 0.10 × 8.0 ÷ 10',
    ],
    substitution: 1,
    expr: '0.10*8.0/10',
    answer: 0.080,
    answerText: '0.080',
    unit: 'mol/L',
    relationHint: '酢酸 CH₃COOH は 1 価。c × V = c′ × V′',
    substitutionHint: '使った NaOH は 8.0 mL、酢酸は 10 mL',
  ),
];

List<CalcProblem> calcProblemsOf(String category) => [
  for (final p in kCalcProblems)
    if (p.category == category) p,
];

/// 無料で解ける問題か（各分野の最初の [kFreeCalcPerCategory] 問）。
bool isFreeCalc(CalcProblem p) =>
    calcProblemsOf(p.category).indexOf(p) < kFreeCalcPerCategory;
