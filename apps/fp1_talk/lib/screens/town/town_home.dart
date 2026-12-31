import 'package:app_insights/app_insights.dart';
import 'package:flutter/material.dart';

import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/teacher.dart';
import '../../today.dart';
import '../../ui_mode.dart';
import '../../widgets/cap_notice.dart';
import '../common/parts.dart';
import '../common/reminder_sheet.dart';
import '../home/today_section.dart';
import '../map_screen.dart';
import '../pro/analysis_screen.dart';
import '../pro/mock_screen.dart';
import 'town_data.dart';
import 'town_map.dart';
import 'town_talk.dart';
import 'town_theme.dart';
import '../../main.dart';
import '../../widgets/hanamaru.dart';

/// 会話を開く。chapterId が無ければ、前にまちがえた1問（あれば）→ いまの章の続き
Future<void> openTownTalk(BuildContext context, {String? chapterId, String? pointId}) async {
  // 開く前の取り直しを待つ間に、もう一度押されても 2 枚重ねない
  if (_openingTalk) return;
  _openingTalk = true;
  final state = AppScope.read(context);
  final nav = Navigator.of(context);
  final Future<void> closed;
  try {
    (closed,) = await _pushTownTalk(state, nav, chapterId: chapterId, pointId: pointId);
  } finally {
    _openingTalk = false;
  }
  await closed;
  await state.refreshQuietly();
  // 復習に答えた・終えたあとの状態で、通知を予約し直す
  await syncReminder(state);
}

bool _openingTalk = false;

/// 会話の画面を出し、閉じるのを待つ Future を返す（async の中で Future をそのまま返すと待ってしまうので、包んで返す）
Future<(Future<void>,)> _pushTownTalk(AppState state, NavigatorState nav, {String? chapterId, String? pointId}) async {
  // 裏に残ったまま日付が変わっていたら、きょうの状態（復習の1問・回数）を取り直してから開く
  if (((state.home?['study'] as Map?)?['day'] as String?) != jstDay()) await state.refreshQuietly();
  final place = state.api.userId == null ? null : await TownPlace.get(state.api.userId!);
  final home = state.home ?? const {};
  final study = (home['study'] as Map?)?.cast<String, dynamic>();
  final main = chapterId ?? (state.chapters.any((c) => c.id == place) ? place : null) ?? (home['resume'] as Map?)?['chapterId'] as String? ?? state.chapters.firstOrNull?.id ?? 'ch01';
  final recall = chapterId == null ? (study?['recall'] as Map?)?.cast<String, dynamic>() : null;
  AppInsights.logEvent('town_talk_open', parameters: {'recall': recall == null ? 0 : 1, 'from': chapterId == null ? 'home' : 'map'});
  final closed = nav.push<void>(
    MaterialPageRoute(
      settings: RouteSettings(name: 'town_talk_$main'),
      builder: (_) => TownTalkScreen(chapterId: main, startPointId: pointId, recall: recall, opening: (study?['opening'] as Map?)?.cast<String, dynamic>()),
    ),
  );
  return (closed,);
}

/// 新しいホーム。きょうの相談と、合格の目安までの距離
class TownHomeScreen extends StatefulWidget {
  const TownHomeScreen({super.key});

  @override
  State<TownHomeScreen> createState() => _TownHomeScreenState();
}

class _TownHomeScreenState extends State<TownHomeScreen> with RouteAware {
  TownDay? _day;
  List<String> _doneDays = const [];
  bool _openingToday = false;
  String? _place;
  String? _loadedFor;
  ModalRoute<void>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != _route) {
      if (_route != null) todayRouteObserver.unsubscribe(this);
      _route = route;
      if (route != null) todayRouteObserver.subscribe(this, route);
    }
    final key = '${AppScope.of(context).api.userId}/$_today';
    if (key != _loadedFor) {
      _loadedFor = key;
      _load();
    }
  }

  @override
  void initState() {
    super.initState();
    TownDay.changed.addListener(_onDaySaved);
  }

  void _onDaySaved() {
    if (mounted) _load();
  }

  @override
  void dispose() {
    TownDay.changed.removeListener(_onDaySaved);
    todayRouteObserver.unsubscribe(this);
    super.dispose();
  }

  @override
  void didPopNext() => _load();

  String get _today => ((AppScope.read(context).home?['study'] as Map?)?['day'] as String?) ?? jstDay();

  Future<void> _load() async {
    final state = AppScope.read(context);
    final id = state.api.userId;
    if (id == null) return;
    final d = await TownDay.load(id, _today, TownBuilding.litByTopic(TownBuilding.listFrom(state.home)));
    final place = await TownPlace.get(id);
    final doneDays = await Today.doneDays(id);
    if (mounted) {
      setState(() {
        _doneDays = doneDays;
        _day = d;
        _place = place;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final home = state.home ?? const {};
    final town = TownBuilding.listFrom(state.home);
    final currentId = (town.any((b) => b.chapter.id == _place) ? _place : null) ?? (home['resume'] as Map?)?['chapterId'] as String?;
    final at = town.indexWhere((b) => b.chapter.id == currentId);
    final i = at < 0 ? 0 : at;
    final b = town.elementAtOrNull(i);
    final recall = (home['study'] as Map?)?['recall'] != null;
    final days = (home['daysToExam'] as num?)?.toInt();
    final steps = _day?.steps ?? 0;
    final done = _day?.done ?? false;
    final capped = !state.unlimited && state.capToday > 0 && state.usedToday >= state.capToday;
    final score = TownScore.from(state.subjects, town);
    return TownFrame(
      child: Scaffold(
        body: b == null
            ? Center(
                child: state.loading ? const CircularProgressIndicator() : LoadError(error: state.error ?? '読み込めませんでした', onRetry: () => state.refresh()),
              )
            : SafeArea(
                bottom: false,
                child: RefreshIndicator(
                  onRefresh: state.refreshQuietly,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    children: [
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 520),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // これまでの画面と同じ名前を上に。毎日使っていた入口（今日の問題・模擬試験）へは、ここから1回で届く
                              Row(
                                children: [
                                  const Expanded(
                                    child: Text(
                                      'pAIrOf FP1級',
                                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Palette.ink),
                                    ),
                                  ),
                                  TextButton(key: const ValueKey('town_more'), onPressed: () => _more(context), child: const Text('ほかの学び方')),
                                ],
                              ),
                              const SizedBox(height: 4),
                              _ticket(context, b, steps: steps, done: done, recall: recall, capped: capped),
                              const SizedBox(height: 16),
                              ExamDays(days: days, date: home['examDate'] as String?),
                              const SizedBox(height: 12),
                              if (_today.isNotEmpty) WeekRow(today: _today, done: _doneDays),
                              const SizedBox(height: 16),
                              ScoreCard(score: score, onAbout: () => _aboutScore(context, score)),
                              const SizedBox(height: 16),
                              _book(context, town, b, i),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  /// 科目ごとの数と、数字の出し方。文字を大きくしていても最後まで読めるように、中を送れる
  void _aboutScore(BuildContext context, TownScore score) {
    final parts = score.parts;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Palette.paper,
      routeSettings: const RouteSettings(name: 'town_score'),
      builder: (c) => TownFrame(
        child: SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * .85),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('分野ごとの数', style: Town.maru(18)),
                  const SizedBox(height: 6),
                  for (final (i, r) in score.rows.indexed)
                    Semantics(
                      label: '${r.name}、${r.questions}問のうち${parts[i]}問',
                      excludeSemantics: true,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 5,
                              child: Text(r.name, style: const TextStyle(fontSize: 14, color: Palette.ink)),
                            ),
                            Expanded(flex: 4, child: ProgressBar(value: r.questions == 0 ? 0 : parts[i] / r.questions)),
                            SizedBox(
                              width: 62,
                              child: Text.rich(
                                textAlign: TextAlign.right,
                                TextSpan(
                                  style: Town.num(13, color: Palette.inkSoft, weight: FontWeight.w500),
                                  children: [
                                    TextSpan(text: '${parts[i]}', style: Town.num(15)),
                                    TextSpan(text: ' / ${r.questions}'),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Text('この数字の出し方', style: Town.maru(18)),
                  const SizedBox(height: 10),
                  Text(
                    '分野ごとに「基礎編の問題数 × 答えられた論点の割合」を足した目安です。復習の時期が来た論点は、答えられた数に入れていません。そのため、日がたつと数字が下がることがあります。当てずっぽうで当たる分も入れていません。\n\n'
                    '実際の得点を約束するものではありません。合格の基準は、基礎編と応用編を合わせた200点満点で120点以上です。この数字は基礎編（四答択一50問）だけの目安で、応用編の計算は入っていません。応用編は「本試験形式」の過去問で確かめてください。',
                    style: Town.gothic(15, height: 1.75),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// きょうの相談。相談に来た人のひと言と、始めるボタン1つ
  Widget _ticket(BuildContext context, TownBuilding b, {required int steps, required bool done, required bool recall, required bool capped}) {
    final client = TownClient.of(b.chapter.id, b.name);
    final again = recall && !done;
    const title = TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Palette.ink, height: 1.3);
    const sub = TextStyle(fontSize: 14, color: Palette.inkSoft);
    if (done) {
      return HomeCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const TeacherAvatar(mood: TeacherMood.joy, size: 52),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 幅のせまい端末でも1行に収める
                      const FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text('きょうのクイズ おわり', style: title),
                      ),
                      Text('$steps問に答えました', style: sub),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Hanamaru(size: 44),
              ],
            ),
            const SizedBox(height: 14),
            if (capped) const CapNotice('今日話せる回数を使い切りました。明日の0時にまた話せます。', reason: 'home_cap') else OutlinedButton(key: const ValueKey('town_start'), onPressed: () => openTownTalk(context), child: const Text('もう少し話す')),
          ],
        ),
      );
    }
    return HomeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('きょうのクイズ', style: title),
                    Text(steps > 0 ? '${TownDay.goal}問のうち $steps問まで' : '先生と話しながら ${TownDay.goal}問', style: sub),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const TeacherAvatar(mood: TeacherMood.hello, size: 52),
            ],
          ),
          const SizedBox(height: 12),
          // 黄色い箱は、相談に来た人の声（1日の終わりの画面と同じ組み）
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            decoration: BoxDecoration(color: Palette.highlightSoft, borderRadius: BorderRadius.circular(12)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(again ? '前にまちがえた問題' : client.who, style: const TextStyle(fontSize: 13, color: Palette.inkSoft)),
                const SizedBox(height: 2),
                Text(
                  again ? '先に1問だけ、もう一度聞きます。' : '「${client.ask}」',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, height: 1.55, color: Palette.ink),
                ),
              ],
            ),
          ),
          if (steps > 0) ...[const SizedBox(height: 12), ProgressBar(value: steps / TownDay.goal)],
          const SizedBox(height: 14),
          if (capped) const CapNotice('今日話せる回数を使い切りました。明日の0時にまた話せます。', reason: 'home_cap') else FilledButton(key: const ValueKey('town_start'), onPressed: () => openTownTalk(context), child: Text(steps > 0 ? 'つづきから' : 'はじめる')),
        ],
      ),
    );
  }

  /// いまの章のテーマ。題が最後まで読める行で
  Widget _book(BuildContext context, List<TownBuilding> town, TownBuilding b, int i) {
    final all = town.fold(0, (n, t) => n + t.windows.length), doneAll = town.fold(0, (n, t) => n + t.doneCount);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          label: '${b.name}のテーマを開く',
          child: GestureDetector(
            key: const ValueKey('town_shelf'),
            behavior: HitTestBehavior.opaque,
            onTap: () => showBuilding(context, b, i),
            child: HomeCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CardHead('第${b.chapter.order}章　${b.chapter.title}', trailing: ChapterCount(b)),
                  const SizedBox(height: 4),
                  for (final (n, t) in b.windows.indexed) TopicRow(t, last: n == b.windows.length - 1),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(key: const ValueKey('town_map'), onPressed: () => _openMap(context), child: Text('すべての章（花丸 $doneAll / $all）')),
        ),
      ],
    );
  }

  void _openMap(BuildContext context) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      settings: const RouteSettings(name: 'town_map'),
      builder: (_) => const TownMapScreen(),
    ),
  );

  /// 元の画面のホームにあった入口（今日の問題・模擬試験・苦手分析・学習の地図）
  Future<void> _more(BuildContext context) async {
    final state = AppScope.read(context);
    final size = await Today.size();
    if (!context.mounted) return;
    void go(Widget page, String name) => Navigator.of(context)
        .push<void>(
          MaterialPageRoute(
            settings: RouteSettings(name: name),
            builder: (_) => page,
          ),
        )
        .then((_) => state.refresh());
    final v = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Palette.paper,
      routeSettings: const RouteSettings(name: 'town_more'),
      builder: (c) => TownFrame(
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (key, icon, title, sub) in [
                  ('today', Icons.checklist, '今日の$size問', '本試験形式（四答択一）をまとめて解く'),
                  ('items', Icons.assignment_outlined, '本試験形式の過去問', '回ごと・章ごとに解く。応用編の計算は電卓つき'),
                  ('mock', Icons.timer_outlined, '模擬試験', '基礎編・応用編 各150分（Pro の機能）'),
                  ('analysis', Icons.insights, '苦手分析と学習プラン', 'Pro の機能'),
                  ('map', Icons.map_outlined, '学習の地図', '論点の一覧と進み具合'),
                  ('classic', Icons.swap_horiz, 'これまでの画面に切り替える', 'いつでも設定から戻せます'),
                ])
                  ListTile(
                    key: ValueKey('more_$key'),
                    minTileHeight: 60,
                    leading: Icon(icon, color: Palette.primary),
                    title: Text(title, style: Town.maru(16)),
                    subtitle: Text(sub, style: const TextStyle(fontSize: 13, color: Palette.inkSoft)),
                    onTap: () => Navigator.pop(c, key),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (v == null || !context.mounted) return;
    AppInsights.logEvent('town_more', parameters: {'item': v});
    switch (v) {
      case 'today':
        // 読み込みを待つ間にもう一度押されても、解く画面を 2 枚重ねない
        if (_openingToday) return;
        setState(() => _openingToday = true);
        final messenger = ScaffoldMessenger.of(context);
        // 初回は問題の読み込みに数秒かかる。押せたことが分かるように出す
        messenger.showSnackBar(const SnackBar(content: Text('今日の問題を用意しています'), duration: Duration(seconds: 20)));
        TodaySession? d;
        try {
          d = await loadToday(state);
        } catch (_) {
          d = null;
        } finally {
          messenger.hideCurrentSnackBar();
          if (mounted) setState(() => _openingToday = false);
        }
        if (!context.mounted) return;
        if (d == null) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('今日の問題を読み込めませんでした')));
          return;
        }
        await openToday(context, d);
        // 終えていれば、その日に花丸を付ける（これまでのホームと同じ記録）。お祝いは結果の画面で済んでいる
        if ((await TodaySession.stored(d.userId, d.day))?.complete ?? false) {
          await Today.markDone(d.userId, d.day);
          await Today.markCheered(d.userId, d.day);
        }
        await state.refreshQuietly();
        await syncReminder(state);
        if (mounted) _load();
      case 'items':
        Shell.select(context, 1);
      case 'mock':
        go(const MockIntroScreen(), 'pro_mock');
      case 'analysis':
        go(const AnalysisScreen(), 'pro_analysis');
      case 'map':
        go(const MapScreen(), 'map');
      case 'classic':
        await UiModeStore.set(UiMode.classic, from: 'town_more');
    }
  }
}
