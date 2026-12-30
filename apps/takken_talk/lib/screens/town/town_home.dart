import 'package:app_insights/app_insights.dart';
import 'package:flutter/material.dart';

import '../../state/app_state.dart';
import '../../today.dart';
import '../../ui_mode.dart';
import '../../widgets/cap_notice.dart';
import '../common/parts.dart';
import '../common/reminder_sheet.dart';
import '../home/today_section.dart';
import '../map_screen.dart';
import '../pro/analysis_screen.dart';
import '../pro/mock_screen.dart';
import 'ledger.dart';
import 'town_data.dart';
import 'town_map.dart';
import 'town_talk.dart';
import 'town_theme.dart';

/// 会話を開く。chapterId が無ければ、前にまちがえた1問（あれば）→ いまの章の続き
Future<void> openTownTalk(BuildContext context, {String? chapterId, String? pointId}) async {
  final state = AppScope.read(context);
  final nav = Navigator.of(context);
  // 裏に残ったまま日付が変わっていたら、きょうの状態（復習の1問・回数）を取り直してから開く
  if (((state.home?['study'] as Map?)?['day'] as String?) != jstDay()) await state.refreshQuietly();
  final place = state.api.userId == null ? null : await TownPlace.get(state.api.userId!);
  final home = state.home ?? const {};
  final study = (home['study'] as Map?)?.cast<String, dynamic>();
  final main = chapterId ?? (state.chapters.any((c) => c.id == place) ? place : null) ?? (home['resume'] as Map?)?['chapterId'] as String? ?? state.chapters.firstOrNull?.id ?? 'ch01';
  final recall = chapterId == null ? (study?['recall'] as Map?)?.cast<String, dynamic>() : null;
  AppInsights.logEvent('town_talk_open', parameters: {'recall': recall == null ? 0 : 1, 'from': chapterId == null ? 'home' : 'map'});
  await nav.push<void>(
    MaterialPageRoute(
      settings: RouteSettings(name: 'town_talk_$main'),
      builder: (_) => TownTalkScreen(chapterId: main, startPointId: pointId, recall: recall, opening: (study?['opening'] as Map?)?.cast<String, dynamic>()),
    ),
  );
  await state.refreshQuietly();
  // 復習に答えた・終えたあとの状態で、通知を予約し直す
  await syncReminder(state);
}

/// 町のホーム。いまの章の建物と、ボタン1つ
class TownHomeScreen extends StatefulWidget {
  const TownHomeScreen({super.key});

  @override
  State<TownHomeScreen> createState() => _TownHomeScreenState();
}

class _TownHomeScreenState extends State<TownHomeScreen> with RouteAware {
  TownDay? _day;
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
  void dispose() {
    todayRouteObserver.unsubscribe(this);
    super.dispose();
  }

  @override
  void didPopNext() => _load();

  String get _today => ((AppScope.read(context).home?['study'] as Map?)?['day'] as String?) ?? '';

  Future<void> _load() async {
    final state = AppScope.read(context);
    final id = state.api.userId;
    if (id == null) return;
    final d = await TownDay.load(id, _today, TownBuilding.litByTopic(TownBuilding.listFrom(state.home)));
    final place = await TownPlace.get(id);
    if (mounted) {
      setState(() {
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
    return Theme(
      data: Town.theme(context),
      child: Scaffold(
        backgroundColor: Town.cream,
        body: b == null
            ? Center(
                child: state.loading ? const CircularProgressIndicator(color: Town.night) : LoadError(error: state.error ?? '読み込めませんでした', onRetry: () => state.refresh()),
              )
            : SafeArea(
                bottom: false,
                child: RefreshIndicator(
                  color: Town.night,
                  onRefresh: state.refreshQuietly,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
                    children: [
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 520),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _letterhead(context, days),
                              const SizedBox(height: 26),
                              _ticket(context, b, steps: steps, done: done, recall: recall, capped: capped),
                              const SizedBox(height: 34),
                              _score(context, score),
                              const SizedBox(height: 34),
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

  /// 店の便箋の頭。屋号と、試験までの日数
  Widget _letterhead(BuildContext context, int? days) => Container(
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: Town.ink, width: 3)),
    ),
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        const Spot('shop', height: 72),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text('マドミミ不動産', maxLines: 1, style: Town.mincho(24, height: 1.2).copyWith(letterSpacing: 3)),
              ),
              if (days != null && days >= 0)
                Semantics(
                  label: '試験まで$days日',
                  excludeSemantics: true,
                  child: Text.rich(
                    TextSpan(
                      style: Town.mincho(13, color: Town.inkSoft),
                      children: [
                        const TextSpan(text: '宅建試験まで '),
                        TextSpan(text: '$days', style: ledgerNum(22)),
                        const TextSpan(text: ' 日'),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  /// いちばん気になる数字。帳簿の形で、科目ごとに。出し方は押すと読める
  Widget _score(BuildContext context, TownScore score) => InkWell(
    key: const ValueKey('town_score'),
    onTap: () => _aboutScore(context),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LedgerHead(
          'いま答えられる問題',
          trailing: Text.rich(
            TextSpan(
              style: Town.mincho(13, color: Town.inkSoft),
              children: [
                TextSpan(text: '${score.expected}', style: ledgerNum(30)),
                TextSpan(text: ' / ${score.total} 問'),
              ],
            ),
          ),
        ),
        for (final r in score.rows)
          Semantics(
            label: '${r.name}、${r.questions}問のうち${(r.questions * r.ratio).floor()}問',
            excludeSemantics: true,
            child: LedgerRow(
              child: Row(
                children: [
                  Expanded(flex: 5, child: Text(r.name, style: Town.gothic(15))),
                  Expanded(
                    flex: 4,
                    child: Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        Container(height: 1, color: Town.rule),
                        FractionallySizedBox(
                          widthFactor: r.ratio.clamp(0, 1),
                          child: Container(height: 5, color: Town.ink),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 70,
                    child: Text.rich(
                      textAlign: TextAlign.right,
                      TextSpan(
                        style: ledgerNum(13, color: Town.inkSoft),
                        children: [
                          TextSpan(text: '${(r.questions * r.ratio).floor()}', style: ledgerNum(17)),
                          TextSpan(text: ' / ${r.questions}'),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            '数字の出し方を読む',
            style: Town.gothic(13, color: Town.inkSoft).copyWith(decoration: TextDecoration.underline),
          ),
        ),
      ],
    ),
  );

  void _aboutScore(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: Town.paper,
    routeSettings: const RouteSettings(name: 'town_score'),
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('この数字の出し方', style: Town.mincho(18)),
            const SizedBox(height: 10),
            Text(
              '科目ごとに「本試験の問題数 × 答えられた論点の割合」を足した目安です。復習の時期が来た論点は、答えられた数に入れていません。当てずっぽうで当たる分も入れていません。\n\n'
              '実際の得点を約束するものではありません。本試験の合格点は年によって変わり、ここ10年ほどは50問中31〜38点でした。仕上げは模擬試験で確かめてください。',
              style: Town.gothic(15, height: 1.75),
            ),
          ],
        ),
      ),
    ),
  );

  /// きょうの相談票。先生が紙の角からのぞく
  Widget _ticket(BuildContext context, TownBuilding b, {required int steps, required bool done, required bool recall, required bool capped}) {
    final client = TownClient.of(b.chapter.id, b.name);
    final again = recall && !done;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            Ticket(label: 'きょうのご相談', note: done ? null : (steps > 0 ? '${TownDay.goal}問のうち $steps問' : '約${TownDay.minutes}分'), who: again ? '前に来たお客さんから、もう1件' : client.who, ask: again ? '「前の件で、もう1つ聞きたい」' : '「${client.ask}」', done: done),
            if (!done) Positioned(right: 6, top: -34, child: IgnorePointer(child: Image.asset('assets/town/t_hello.webp', height: 66, excludeFromSemantics: true))),
          ],
        ),
        const SizedBox(height: 12),
        if (capped)
          const CapNotice('今日話せる回数を使い切りました。明日の0時にまた話せます。', reason: 'home_cap')
        else
          FilledButton(key: const ValueKey('town_start'), onPressed: () => openTownTalk(context), child: Text(done ? 'もう少し話す' : (steps > 0 ? 'つづきを聞く' : '相談を受ける'))),
      ],
    );
  }

  /// 物件台帳。いまの章のテーマを、題が最後まで読める行で
  Widget _book(BuildContext context, List<TownBuilding> town, TownBuilding b, int i) {
    final all = town.fold(0, (n, t) => n + t.windows.length), doneAll = town.fold(0, (n, t) => n + t.doneCount);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          label: '${b.name}の物件台帳を開く',
          child: InkWell(
            key: const ValueKey('town_shelf'),
            onTap: () => showBuilding(context, b, i),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LedgerHead(
                  '物件台帳　${b.name}',
                  trailing: Text('成約 ${b.doneCount} / ${b.windows.length}', style: Town.mincho(13, color: Town.inkSoft)),
                ),
                for (final t in b.windows) TopicRow(t),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          children: [
            TextButton(key: const ValueKey('town_map'), onPressed: () => _openMap(context), child: Text('すべての物件（成約 $doneAll / $all）')),
            TextButton(key: const ValueKey('town_more'), onPressed: () => _more(context), child: const Text('ほかの学び方')),
          ],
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
      backgroundColor: Town.paper,
      routeSettings: const RouteSettings(name: 'town_more'),
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (key, icon, title, sub) in [
                ('today', Icons.checklist, '今日の$size問', '○×だけをまとめて解く'),
                ('mock', Icons.edit_note, '模擬試験', state.me?['pro'] == true ? '4択・50問・2時間' : '4択・50問・2時間（1回無料）'),
                ('analysis', Icons.insights, '苦手分析と学習プラン', 'Pro の機能'),
                ('map', Icons.map_outlined, '学習の地図', '論点の一覧と進み具合'),
                ('classic', Icons.swap_horiz, 'これまでの画面に切り替える', 'いつでも設定から戻せます'),
              ])
                ListTile(
                  key: ValueKey('more_$key'),
                  minTileHeight: 60,
                  leading: Icon(icon, color: Town.night),
                  title: Text(title, style: Town.maru(16)),
                  subtitle: Text(sub, style: const TextStyle(fontSize: 13, color: Town.inkSoft)),
                  onTap: () => Navigator.pop(c, key),
                ),
            ],
          ),
        ),
      ),
    );
    if (v == null || !context.mounted) return;
    AppInsights.logEvent('town_more', parameters: {'item': v});
    switch (v) {
      case 'today':
        final d = await Today.load(state.api, state.home).catchError((_) => null);
        if (!context.mounted) return;
        if (d == null) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('今日の問題を読み込めませんでした')));
          return;
        }
        await openToday(context, d);
        await state.refreshQuietly();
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
