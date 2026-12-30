import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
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
import '../../models/core.dart';
import 'building.dart';
import 'flyer.dart';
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
    return Theme(
      data: Town.theme(context),
      child: Scaffold(
        backgroundColor: Town.cream,
        body: b == null
            ? Center(
                child: state.loading ? const CircularProgressIndicator(color: Town.night) : LoadError(error: state.error ?? '読み込めませんでした', onRetry: () => state.refresh()),
              )
            : RefreshIndicator(
                color: Town.night,
                onRefresh: state.refreshQuietly,
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 20),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _front(context, days),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _score(context, TownScore.from(state.subjects, town)),
                                  const SizedBox(height: 18),
                                  _ticket(context, b, steps: steps, done: done, recall: recall, capped: capped),
                                  const SizedBox(height: 22),
                                  _shelf(context, town, b, i, state.subjects),
                                  const SizedBox(height: 8),
                                  TextButton(key: const ValueKey('town_more'), onPressed: () => _more(context), child: const Text('ほかの学び方')),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  /// 店先の絵。看板の文字はコードで重ねる（絵に文字は描いていない）
  Widget _front(BuildContext context, int? days) => LayoutBuilder(
    builder: (context, box) {
      final w = box.maxWidth, imgH = w * 1.5, h = (w * .74).clamp(230.0, 400.0);
      // 絵のうち、空・屋根・看板・窓のあたりを見せる（上の時計は空に重ねる）
      final offset = imgH * .09;
      return SizedBox(
        height: h,
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned(
              top: -offset,
              left: 0,
              width: w,
              height: imgH,
              child: Image.asset('assets/town/shop.webp', fit: BoxFit.fill, excludeFromSemantics: true),
            ),
            Positioned(
              top: imgH * .396 - offset - w * .032,
              left: 0,
              right: 0,
              child: Text(
                'マドミミ不動産',
                textAlign: TextAlign.center,
                textScaler: TextScaler.noScaling,
                style: Town.maru(w * .046, color: const Color(0xFF2A1C12), height: 1.3).copyWith(letterSpacing: w * .008),
              ),
            ),
            const Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 64,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00FDF0DA), Town.cream]),
                ),
              ),
            ),
            Positioned(right: 14, bottom: 0, child: Image.asset('assets/town/t_hello.webp', height: 92, excludeFromSemantics: true)),
            if (days != null && days >= 0)
              Positioned(
                left: 14,
                bottom: 6,
                child: _Tag(
                  child: Text.rich(
                    TextSpan(
                      style: Town.maru(14),
                      children: [
                        const TextSpan(text: '試験まで '),
                        TextSpan(text: '$days', style: Town.maru(24, height: 1.1)),
                        const TextSpan(text: ' 日'),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );

  /// いちばん気になる数字を先に。出し方は押すと読める
  Widget _score(BuildContext context, TownScore score) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      InkWell(
        key: const ValueKey('town_score'),
        onTap: () => _aboutScore(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 8,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('いま答えられる見込み', style: Town.maru(14, color: Town.inkSoft)),
              ),
              Text.rich(
                TextSpan(
                  style: Town.maru(16),
                  children: [
                    TextSpan(text: '${score.expected}', style: Town.maru(44, height: 1.05)),
                    TextSpan(text: ' / ${score.total} 問'),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Icon(Icons.info_outline, size: 18, color: Town.inkSoft),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 4),
      for (final r in score.rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Semantics(
            label: '${r.name}、${r.questions}問のうち見込み${(r.questions * r.ratio).floor()}問',
            excludeSemantics: true,
            child: Row(
              children: [
                SizedBox(
                  width: 104,
                  child: Text(
                    r.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, color: Town.ink),
                  ),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: LinearProgressIndicator(value: r.ratio, minHeight: 8, backgroundColor: const Color(0xFFE6DCC6), color: Town.night),
                  ),
                ),
                SizedBox(
                  width: 58,
                  child: Text(
                    '${(r.questions * r.ratio).floor()} / ${r.questions}',
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 13, color: Town.ink, fontFeatures: [FontFeature.tabularFigures()]),
                  ),
                ),
              ],
            ),
          ),
        ),
    ],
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
            Text('この数字の出し方', style: Town.maru(18)),
            const SizedBox(height: 10),
            const Text(
              '科目ごとに「本試験の問題数 × 答えられた論点の割合」を足した目安です。復習の時期が来た論点は、答えられた数に入れていません。当てずっぽうで当たる分も入れていません。\n\n'
              '実際の得点を約束するものではありません。本試験の合格点は年によって変わり、ここ10年ほどは50問中31〜38点でした。仕上げは模擬試験で確かめてください。',
              style: TextStyle(fontSize: 15, height: 1.75, color: Town.ink),
            ),
          ],
        ),
      ),
    ),
  );

  /// きょうの相談票。開いたら、これを1件受けるだけ
  Widget _ticket(BuildContext context, TownBuilding b, {required int steps, required bool done, required bool recall, required bool capped}) {
    final client = TownClient.of(b.chapter.id, b.name);
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Town.night, width: 7)),
        boxShadow: [BoxShadow(color: Color(0x14000000), offset: Offset(0, 3))],
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 6),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Town.ink, width: 1.5)),
            ),
            child: Row(
              children: [
                Expanded(child: Text(done ? 'きょうの相談　済' : 'きょうの相談', style: Town.maru(14))),
                if (!done && steps > 0)
                  Semantics(
                    label: '${TownDay.goal}のうち$steps',
                    child: Row(
                      children: [
                        for (var k = 0; k < TownDay.goal; k++)
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: WindowMark(color: k < steps ? Town.lamp : const Color(0xFFDCD6EC), size: 12, round: true),
                          ),
                      ],
                    ),
                  )
                else if (!done)
                  Text('約${TownDay.minutes}分', style: Town.maru(13, color: Town.inkSoft)),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(recall && !done ? '前に来たお客さんから、もう1件' : client.who, style: const TextStyle(fontSize: 14, color: Town.inkSoft)),
          const SizedBox(height: 2),
          Text(recall && !done ? '「前の件で、もう1つ聞きたい」' : '「${client.ask}」', style: Town.maru(19, height: 1.45)),
          const SizedBox(height: 14),
          if (capped)
            const CapNotice('今日話せる回数を使い切りました。明日の0時にまた話せます。', reason: 'home_cap')
          else
            FilledButton(key: const ValueKey('town_start'), onPressed: () => openTownTalk(context), child: Text(done ? 'もう少し話す' : (steps > 0 ? 'つづきを聞く' : '相談を受ける'))),
        ],
      ),
    );
  }

  /// 店頭の物件。いまの章のテーマを貼り出す
  Widget _shelf(BuildContext context, List<TownBuilding> town, TownBuilding b, int i, List<Subject> subjects) {
    final si = subjects.indexWhere((s) => s.chapterIds.contains(b.chapter.id));
    final color = FlyerCard.subjectColors[(si < 0 ? 0 : si) % FlyerCard.subjectColors.length];
    final all = town.fold(0, (n, t) => n + t.windows.length), doneAll = town.fold(0, (n, t) => n + t.doneCount);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: Text('店頭の物件　${b.name}', style: Town.maru(16))),
            Text('${b.doneCount} / ${b.windows.length} 件 成約', style: const TextStyle(fontSize: 13, color: Town.inkSoft)),
          ],
        ),
        const SizedBox(height: 10),
        Semantics(
          button: true,
          label: '${b.name}の物件の一覧を開く',
          child: Pressable(
            key: const ValueKey('town_shelf'),
            onTap: () => showBuilding(context, b, i),
            child: LayoutBuilder(
              builder: (context, box) {
                final cols = box.maxWidth >= 480 ? 6 : 4;
                final w = (box.maxWidth - (cols - 1) * 8) / cols;
                return Wrap(
                  spacing: 8,
                  runSpacing: 10,
                  children: [
                    for (final t in b.windows)
                      SizedBox(
                        width: w,
                        child: FlyerCard(window: t, color: color),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton(key: const ValueKey('town_map'), onPressed: () => _openMap(context), child: Text('すべての物件を見る（$doneAll / $all 件 成約）')),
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

/// 絵の上に置く札。背景が暗い所でも文字が読める
class _Tag extends StatelessWidget {
  const _Tag({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 44),
    padding: const EdgeInsets.symmetric(horizontal: 14),
    decoration: BoxDecoration(color: Town.paper.withValues(alpha: .92), borderRadius: BorderRadius.circular(99)),
    child: Align(widthFactor: 1, heightFactor: 1, child: child),
  );
}
