import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/calc_problems.dart';
import '../../data/study_store.dart';
import '../pro.dart';
import '../theme.dart';
import '../widgets/cat_mascot.dart';
import '../widgets/neko_button.dart';
import '../widgets/tablet_zoom.dart';

/// 10²³ のような上付きの指数。
String superscript(int n) {
  const map = {
    '0': '⁰', '1': '¹', '2': '²', '3': '³', '4': '⁴', //
    '5': '⁵', '6': '⁶', '7': '⁷', '8': '⁸', '9': '⁹', '-': '⁻',
  };
  return n.toString().split('').map((c) => map[c] ?? c).join();
}

/// 計算トレーナーの一覧（分野ごと）。
class CalcScreen extends StatefulWidget {
  const CalcScreen({super.key});

  @override
  State<CalcScreen> createState() => _CalcScreenState();
}

class _CalcScreenState extends State<CalcScreen> {
  final _store = StudyStore();
  Set<String> _solved = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final solved = await _store.loadCalcSolved();
    if (mounted) setState(() => _solved = solved);
  }

  Future<void> _open(CalcCategory c) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        settings: const RouteSettings(name: 'calc_trainer'),
        builder: (_) => CalcTrainerScreen(category: c),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final pro = ProScope.isPro(context);
    return Scaffold(
      appBar: AppBar(title: const Text('計算トレーナー')),
      body: ListView(
        padding: readablePadding(context, const EdgeInsets.fromLTRB(20, 4, 20, 24)),
        children: [
          for (final (i, c) in kCalcCategories.indexed)
            FadeSlideIn(
              index: i,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _CategoryTile(
                  category: c,
                  solved: calcProblemsOf(
                    c.id,
                  ).where((p) => _solved.contains(p.id)).length,
                  total: calcProblemsOf(c.id).length,
                  pro: pro,
                  onTap: () => _open(c),
                ),
              ),
            ),
          const SizedBox(height: 8),
          Text(
            '式を選ぶ → 数を入れる → 計算 → 単位',
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.textPrimary.withValues(alpha: 0.6)),
          ),
        ],
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.category,
    required this.solved,
    required this.total,
    required this.pro,
    required this.onTap,
  });

  final CalcCategory category;
  final int solved;
  final int total;
  final bool pro;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      button: true,
      label: '${category.title} $solved / $total',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.cardBackground,
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              SizedBox(
                width: 52,
                height: 52,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: total == 0 ? 0 : solved / total,
                      strokeWidth: 5,
                      color: labMint,
                      backgroundColor: labMint.withValues(alpha: 0.15),
                    ),
                    Text(
                      '$solved',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                        color: colors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category.title,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      category.formula,
                      style: const TextStyle(
                        color: labMint,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              if (!pro)
                Text(
                  '$kFreeCalcPerCategory 問無料',
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.textPrimary.withValues(alpha: 0.5),
                  ),
                ),
              Icon(
                Icons.chevron_right,
                color: colors.textPrimary.withValues(alpha: 0.4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 1 分野の問題を順に解く。途中式を 4 段で組み立て、間違えた段を猫が指す。
class CalcTrainerScreen extends StatefulWidget {
  const CalcTrainerScreen({super.key, required this.category, this.store});

  final CalcCategory category;
  final StudyStore? store;

  @override
  State<CalcTrainerScreen> createState() => _CalcTrainerScreenState();
}

class _CalcTrainerScreenState extends State<CalcTrainerScreen> {
  late final StudyStore _store = widget.store ?? StudyStore();
  late final List<CalcProblem> _problems = calcProblemsOf(widget.category.id);

  int _index = 0;
  int _step = 0; // 0 関係・1 数・2 計算・3 単位・4 できた
  int? _relation;
  int? _substitution;
  String _input = '';
  String? _unit;
  int _wrong = 0;
  int _wrongStep = -1;
  String? _hint;
  bool _ready = false;

  CalcProblem get _p => _problems[_index];

  /// 段が進んだら、新しく出た段（できたあとの式のふりかえり）が下に隠れないよう送る。
  final _list = ScrollController();

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_list.hasClients) return;
      final end = _list.position.maxScrollExtent;
      if (MediaQuery.disableAnimationsOf(context)) {
        _list.jumpTo(end);
      } else {
        _list.animateTo(
          end,
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _store.loadCalcSolved().then((solved) {
      if (!mounted) return;
      final first = _problems.indexWhere((p) => !solved.contains(p.id));
      setState(() {
        _index = first < 0 ? 0 : first;
        _ready = true;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _guardLocked());
    });
  }

  bool _locked(CalcProblem p) => !isFreeCalc(p) && !ProScope.isPro(context);

  /// Pro の問題に来たら案内を出す。買わなければ一覧へ戻る。
  Future<void> _guardLocked() async {
    if (!mounted || !_locked(_p)) return;
    final bought = await showProSheet(context);
    if (!mounted) return;
    if (!bought && _locked(_p)) {
      Navigator.of(context).pop();
    } else {
      setState(() {});
    }
  }

  void _wrongAt(int step, String hint) {
    HapticFeedback.heavyImpact();
    setState(() {
      _wrong++;
      _wrongStep = step;
      _hint = hint;
    });
  }

  void _ok(int nextStep) {
    HapticFeedback.selectionClick();
    setState(() {
      _step = nextStep;
      _wrongStep = -1;
      _hint = null;
    });
    _scrollToEnd();
    if (nextStep == 4) {
      _store.markCalcSolved(_p.id);
      Celebration.burst(context, colors: const [nekoOrange, labMint]);
    }
  }

  void _pickRelation(int i) {
    _relation = i;
    if (i == _p.relation) {
      _ok(1);
    } else {
      _wrongAt(0, _p.relationHint);
    }
  }

  void _pickSubstitution(int i) {
    _substitution = i;
    if (i == _p.substitution) {
      _ok(2);
    } else {
      _wrongAt(1, _p.substitutionHint);
    }
  }

  void _key(String k) {
    setState(() {
      // 打ち直し始めたら、前の答えへの「もう一度計算してみて」を下げる
      // （_wrongStep は残す。変えると段が揺れ直すため）。
      if (_wrongStep == 2) _hint = null;
      if (k == '⌫') {
        if (_input.isNotEmpty) _input = _input.substring(0, _input.length - 1);
      } else if (k == '.') {
        if (!_input.contains('.')) _input = _input.isEmpty ? '0.' : '$_input.';
      } else if (_input.length < 8) {
        _input += k;
      }
    });
  }

  void _submitNumber() {
    final v = double.tryParse(_input);
    if (v == null) return;
    if (_p.accepts(v)) {
      _ok(3);
    } else {
      _wrongAt(2, '式をもう一度計算してみて');
    }
  }

  void _pickUnit(String u) {
    _unit = u;
    if (u == _p.unit) {
      _ok(4);
    } else {
      _wrongAt(3, _unitHint(_p.unit));
    }
  }

  String _unitHint(String unit) => switch (unit) {
    'mol' => '物質量の単位は mol',
    'g' => '質量だから g',
    'L' => '気体の体積は L',
    'mL' => '滴下した体積。問題と同じ mL で',
    '個' => '粒子の数は「個」',
    'mol/L' => 'mol を L で割ったから mol/L',
    _ => '単位を見直して',
  };

  Future<void> _next() async {
    if (_index + 1 >= _problems.length) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _index++;
      _step = 0;
      _relation = null;
      _substitution = null;
      _input = '';
      _unit = null;
      _wrongStep = -1;
      _hint = null;
    });
    if (_list.hasClients) _list.jumpTo(0);
    await _guardLocked();
  }

  String get _expSuffix => _p.exp == 0 ? '' : ' ×10${superscript(_p.exp)}';

  String get _say {
    if (_hint != null) return _hint!;
    return switch (_step) {
      0 => 'どの式を使う？',
      1 => '数を入れよう',
      2 => '計算してみて',
      3 => '単位は？',
      _ => 'できた！',
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    if (!_ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final p = _p;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.category.title),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text(
                '${_index + 1} / ${_problems.length}',
                style: TextStyle(
                  color: colors.textPrimary.withValues(alpha: 0.6),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        // iPad では出題カードと同じく、スマホの組み方のまま拡大して読みやすくする
        child: ReadableWidth(child: TabletZoom(child: Column(
          children: [
            Expanded(
              child: ListView(
                controller: _list,
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                children: [
                  Text(
                    p.question,
                    key: ValueKey('calc_q_${p.id}'),
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      height: 1.45,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _StepRow(
                    number: 1,
                    label: '使う関係を選ぶ',
                    state: _stateOf(0),
                    shake: _wrongStep == 0 ? _wrong : 0,
                    child: _Chips(
                      keyPrefix: 'rel',
                      options: p.relations,
                      picked: _step > 0 ? p.relation : _relation,
                      correct: _step > 0 ? p.relation : null,
                      wrong: _wrongStep == 0 ? _relation : null,
                      enabled: _step == 0,
                      onPick: _pickRelation,
                    ),
                  ),
                  if (_step >= 1)
                    _StepRow(
                      number: 2,
                      label: '数を入れる',
                      state: _stateOf(1),
                      shake: _wrongStep == 1 ? _wrong : 0,
                      child: _Chips(
                        keyPrefix: 'sub',
                        options: p.substitutions,
                        picked: _step > 1 ? p.substitution : _substitution,
                        correct: _step > 1 ? p.substitution : null,
                        wrong: _wrongStep == 1 ? _substitution : null,
                        enabled: _step == 1,
                        onPick: _pickSubstitution,
                      ),
                    ),
                  if (_step >= 2)
                    _StepRow(
                      number: 3,
                      label: '計算する',
                      state: _stateOf(2),
                      shake: _wrongStep == 2 ? _wrong : 0,
                      child: _Formula(
                        text: _step > 2
                            ? '= ${p.answerText}$_expSuffix'
                            : '= ${_input.isEmpty ? '　' : _input}$_expSuffix',
                        active: _step == 2,
                      ),
                    ),
                  if (_step >= 3)
                    _StepRow(
                      number: 4,
                      label: '単位をつける',
                      state: _stateOf(3),
                      shake: _wrongStep == 3 ? _wrong : 0,
                      child: _step > 3
                          ? _Formula(
                              text: '= ${p.answerText}$_expSuffix ${p.unit}',
                              active: false,
                            )
                          : _Chips(
                              keyPrefix: 'unit',
                              options: kCalcUnits,
                              picked: _unit,
                              wrong: _wrongStep == 3 ? _unitIndex(_unit) : null,
                              enabled: true,
                              onPick: (i) => _pickUnit(kCalcUnits[i]),
                              compact: true,
                            ),
                    ),
                  if (_step == 4) _Replay(problem: p, expSuffix: _expSuffix),
                ],
              ),
            ),
            _CatSays(text: _say, sad: _hint != null, happy: _step == 4),
            if (_step == 2)
              _Keypad(
                onKey: _key,
                onSubmit: _input.isEmpty ? null : _submitNumber,
              ),
            if (_step == 4)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: NekoButton(
                  key: const ValueKey('calc_next'),
                  label: _index + 1 >= _problems.length ? '一覧へ' : 'つぎへ',
                  onTap: _next,
                ),
              ),
          ],
        ))),
      ),
    );
  }

  int? _unitIndex(String? u) => u == null ? null : kCalcUnits.indexOf(u);

  _StepState _stateOf(int step) => _step > step
      ? _StepState.done
      : _step == step
      ? _StepState.active
      : _StepState.todo;
}

enum _StepState { todo, active, done }

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.number,
    required this.label,
    required this.state,
    required this.shake,
    required this.child,
  });

  final int number;
  final String label;
  final _StepState state;
  final int shake;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final done = state == _StepState.done;
    return FadeSlideIn(
      child: ShakeX(
        trigger: shake,
        child: Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.cardBackground,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: state == _StepState.active
                  ? nekoOrange.withValues(alpha: 0.6)
                  : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done ? labMint : nekoOrange,
                ),
                child: done
                    ? const Icon(Icons.check, size: 18, color: Colors.white)
                    : Text(
                        '$number',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.textPrimary.withValues(alpha: 0.6),
                      ),
                    ),
                    const SizedBox(height: 6),
                    child,
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Chips extends StatelessWidget {
  const _Chips({
    required this.keyPrefix,
    required this.options,
    required this.picked,
    required this.enabled,
    required this.onPick,
    this.correct,
    this.wrong,
    this.compact = false,
  });

  final String keyPrefix;
  final List<String> options;
  final Object? picked;
  final int? correct;
  final int? wrong;
  final bool enabled;
  final ValueChanged<int> onPick;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (i, o) in options.indexed)
          if (correct == null || correct == i)
            Semantics(
              button: enabled,
              label: wrong == i ? 'ちがう: $o' : o,
              excludeSemantics: true,
              child: Pressable(
                key: ValueKey('${keyPrefix}_$i'),
                onTap: enabled ? () => onPick(i) : null,
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 14 : 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: correct == i
                        ? labMint.withValues(alpha: 0.15)
                        : wrong == i
                        ? Colors.red.withValues(alpha: 0.1)
                        : colors.pageBackground,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: correct == i
                          ? labMint
                          : wrong == i
                          ? Colors.redAccent
                          : nekoOrange.withValues(alpha: 0.3),
                      width: 1.5,
                    ),
                  ),
                  child: Text(
                    o,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
  }
}

class _Formula extends StatelessWidget {
  const _Formula({required this.text, required this.active});
  final String text;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: active ? nekoOrange.withValues(alpha: 0.08) : null,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        key: const ValueKey('calc_formula'),
        style: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          color: AppColors.of(context).textPrimary,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// 解けたら、途中式を 1 行ずつ書き出して見せる。
class _Replay extends StatelessWidget {
  const _Replay({required this.problem, required this.expSuffix});
  final CalcProblem problem;
  final String expSuffix;

  @override
  Widget build(BuildContext context) {
    final p = problem;
    final lines = [
      p.relations[p.relation],
      '= ${p.substitutions[p.substitution]}',
      '= ${p.answerText}$expSuffix ${p.unit}',
    ];
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF2F4A3E),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, l) in lines.indexed)
                FadeSlideIn(
                  index: i * 3,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Text(
                      l,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const Positioned(
            right: -4,
            top: -26,
            child: PopIn(delay: Duration(milliseconds: 500), child: _Stamp()),
          ),
        ],
      ),
    );
  }
}

class _Stamp extends StatelessWidget {
  const _Stamp();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 64,
      height: 64,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        border: Border.all(color: const Color(0xFFD9433B), width: 3.5),
      ),
      // 文字を大きくする設定でも丸の中で割れないように縮める。
      child: const FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          'できた',
          style: TextStyle(
            color: Color(0xFFD9433B),
            fontWeight: FontWeight.w900,
            fontSize: 15,
          ),
        ),
      ),
    );
  }
}

class _CatSays extends StatelessWidget {
  const _CatSays({required this.text, required this.sad, required this.happy});
  final String text;
  final bool sad;
  final bool happy;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        children: [
          CustomPaint(
            size: const Size(60, 60),
            painter: CatPainter(
              tailWag: 0.3,
              happy: happy,
              correct: sad ? false : null,
              hugAmount: sad ? 0.6 : 0,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: PopIn(
              key: ValueKey(text),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: sad
                      ? Colors.red.withValues(alpha: 0.08)
                      : colors.cardBackground,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: sad
                        ? Colors.redAccent.withValues(alpha: 0.5)
                        : nekoOrange.withValues(alpha: 0.3),
                  ),
                ),
                child: Text(
                  text,
                  key: const ValueKey('cat_says'),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Keypad extends StatelessWidget {
  const _Keypad({required this.onKey, required this.onSubmit});
  final ValueChanged<String> onKey;
  final VoidCallback? onSubmit;

  static const _rows = [
    ['7', '8', '9'],
    ['4', '5', '6'],
    ['1', '2', '3'],
    ['.', '0', '⌫'],
  ];
  static const _keyHeight = 46.0;
  static const _gap = 6.0;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      color: colors.cardBackground,
      child: Row(
        children: [
          Expanded(
            child: Column(
              children: [
                for (final (r, row) in _rows.indexed)
                  Padding(
                    padding: EdgeInsets.only(top: r == 0 ? 0 : _gap),
                    child: Row(
                      children: [
                        for (final (c, k) in row.indexed)
                          Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(left: c == 0 ? 0 : _gap),
                              child: Semantics(
                                button: true,
                                label: k == '⌫' ? '1 文字消す' : k,
                                excludeSemantics: true,
                                child: Pressable(
                                  key: ValueKey('key_$k'),
                                  onTap: () => onKey(k),
                                  child: Container(
                                    height: _keyHeight,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: colors.pageBackground,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      k,
                                      style: TextStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w700,
                                        color: colors.textPrimary,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: _gap),
          SizedBox(
            width: 84,
            height: 4 * _keyHeight + 3 * _gap,
            child: Semantics(
              button: true,
              label: '決定',
              excludeSemantics: true,
              child: Pressable(
                key: const ValueKey('key_ok'),
                onTap: onSubmit,
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: onSubmit == null
                        ? nekoOrange.withValues(alpha: 0.4)
                        : nekoOrange,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    '決定',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
