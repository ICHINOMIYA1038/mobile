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
import 'building.dart';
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
        body: DecoratedBox(
          // 遠くの町。会話の場面と同じ絵の具の絵を敷き、手前に建物を描く
          decoration: const BoxDecoration(
            color: Town.cream,
            image: DecorationImage(image: AssetImage('assets/town/ch07.webp'), fit: BoxFit.fitWidth, alignment: Alignment.topCenter, opacity: .55),
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Town.skyTop, Town.sky, Town.cream], stops: [0, .35, .62]),
          ),
          child: b == null
              ? Center(
                  child: state.loading ? const CircularProgressIndicator(color: Town.night) : LoadError(error: state.error ?? '読み込めませんでした', onRetry: () => state.refresh()),
                )
              : LayoutBuilder(
                  builder: (context, box) => Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Column(
                        children: [
                          SafeArea(bottom: false, child: _top(context, days)),
                          Expanded(child: _street(town, i, box.maxWidth.clamp(0, 560))),
                          // 文字を大きくしていても、下のボタンに届くように
                          ConstrainedBox(
                            constraints: BoxConstraints(maxHeight: box.maxHeight * .72),
                            child: SingleChildScrollView(
                              child: _dock(context, b, steps: steps, done: done, recall: recall, capped: capped),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _top(BuildContext context, int? days) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
    child: SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 8,
        runSpacing: 6,
        children: [
          if (days != null && days >= 0)
            _Tag(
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
          _Tag(
            child: TextButton.icon(
              onPressed: () => _openMap(context),
              icon: const Icon(Icons.location_city, size: 20),
              label: const Text('町を見る'),
              style: TextButton.styleFrom(foregroundColor: Town.ink, padding: EdgeInsets.zero, textStyle: Town.maru(15)),
            ),
          ),
        ],
      ),
    ),
  );

  /// いまの建物を真ん中に大きく、両どなりを端に少しだけ
  Widget _street(List<TownBuilding> town, int i, double width) => LayoutBuilder(
    builder: (context, box) {
      final b = town[i];
      double fit(TownBuilding b, double w, double h) => BuildingView.heightFor(b.windows.length, w) > h ? w * h / BuildingView.heightFor(b.windows.length, w) : w;
      final w = fit(b, width * .6, box.maxHeight - 26);
      final side = width * .36;
      return ClipRect(
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.bottomCenter,
          children: [
            if (i > 0)
              Positioned(
                left: -side * .62,
                bottom: 22,
                child: Opacity(
                  opacity: .8,
                  child: BuildingView(windows: town[i - 1].windows, index: i - 1, width: fit(town[i - 1], side, box.maxHeight * .7)),
                ),
              ),
            if (i < town.length - 1)
              Positioned(
                right: -side * .62,
                bottom: 22,
                child: Opacity(
                  opacity: .8,
                  child: BuildingView(windows: town[i + 1].windows, index: i + 1, width: fit(town[i + 1], side, box.maxHeight * .7)),
                ),
              ),
            Positioned(
              bottom: 12,
              child: Semantics(
                button: true,
                label: '${b.name}。テーマの一覧を開く',
                child: Pressable(
                  onTap: () => showBuilding(context, b, i),
                  child: BuildingView(windows: b.windows, index: i, width: w),
                ),
              ),
            ),
            Positioned(bottom: 0, right: (width - w) / 2 - 58, child: Image.asset('assets/town/t_full.webp', height: 118, excludeFromSemantics: true)),
          ],
        ),
      );
    },
  );

  Widget _dock(BuildContext context, TownBuilding b, {required int steps, required bool done, required bool recall, required bool capped}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
    decoration: const BoxDecoration(
      color: Town.paper,
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(b.name, style: Town.maru(22, height: 1.3)),
        const SizedBox(height: 4),
        if (done)
          Text('きょうの分は、おわりました', style: Town.maru(14, color: Town.inkSoft))
        else if (steps > 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                for (var k = 0; k < TownDay.goal; k++)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: WindowMark(color: k < steps ? Town.lamp : const Color(0xFFDCD6EC), glow: k < steps, size: 14, round: true),
                  ),
              ],
            ),
          )
        else
          Text(recall ? '約${TownDay.minutes}分・はじめに、前にまちがえた1問' : '約${TownDay.minutes}分・${b.windows.length}の窓のうち${b.litCount}が灯っています', style: Town.maru(14, color: Town.inkSoft)),
        const SizedBox(height: 14),
        if (capped)
          const CapNotice('今日話せる回数を使い切りました。明日の0時にまた話せます。', reason: 'home_cap')
        else
          FilledButton(key: const ValueKey('town_start'), onPressed: () => openTownTalk(context), child: Text(done ? 'もう少し話す' : (steps > 0 ? 'つづきを話す' : 'きょうの分を話す'))),
        TextButton(key: const ValueKey('town_more'), onPressed: () => _more(context), child: const Text('ほかの学び方')),
      ],
    ),
  );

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
