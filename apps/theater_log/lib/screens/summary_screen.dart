import 'dart:io';
import 'dart:ui' as ui;

import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app_scope.dart';
import '../catalog/achievements.dart';
import '../catalog/log_export.dart';
import '../catalog/summary_stats.dart';
import '../catalog/theater_plans.dart';
import '../catalog/venue_stamps.dart';
import '../gakuya_pass.dart';
import '../shell_tab.dart';
import '../theme.dart';
import 'gakuya_pass_sheet.dart';
import 'log_stats_screen.dart';
import 'recap_screen.dart';
import 'stamp_book_screen.dart';

enum _View { year, oshi }

/// まとめのタブ。年ごと（本数・劇場・観劇費・月ごとの棒）と推しごと（回数・劇場・観劇費）。その下にスタンプ帳
class SummaryScreen extends StatefulWidget {
  const SummaryScreen({super.key, this.inShell = false});

  /// 下のタブの中にある。開かれるまで数字を 0 にしておき、開いたときに数え上げる
  final bool inShell;

  /// まとめのタブの番号
  static const tab = 2;

  @override
  State<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends State<SummaryScreen> {
  int _year = DateTime.now().year;
  _View _view = _View.year;

  /// false の間は数字を 0 で出す。タブを開くたびに 0 から数え上がる
  bool _revealed = false;

  /// 下の方にある劇場スタンプ。1 画面目の入口から送る先
  final _stampsKey = GlobalKey();
  final _scroll = ScrollController();

  Future<void> _toStamps() async {
    AppInsights.logEvent('summary_to_stamps');
    final still = MediaQuery.disableAnimationsOf(context);
    final duration = still ? Duration.zero : const Duration(milliseconds: 450);
    // 一覧は見える所しか作らないので、まだ作られていなければ下の端まで送ってから合わせる
    if (_stampsKey.currentContext == null && _scroll.hasClients) {
      await _scroll.animateTo(_scroll.position.maxScrollExtent, duration: duration, curve: Curves.easeOutCubic);
    }
    final target = _stampsKey.currentContext;
    if (target == null || !target.mounted) return;
    await Scrollable.ensureVisible(target, duration: duration, curve: Curves.easeOutCubic);
  }

  @override
  void initState() {
    super.initState();
    shellTab.addListener(_tabChanged);
    if (!widget.inShell || shellTab.value == SummaryScreen.tab) _reveal();
  }

  @override
  void dispose() {
    shellTab.removeListener(_tabChanged);
    _scroll.dispose();
    super.dispose();
  }

  void _tabChanged() {
    if (shellTab.value == SummaryScreen.tab) {
      _reveal();
    } else if (_revealed && widget.inShell) {
      setState(() => _revealed = false);
    }
  }

  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && !_revealed) setState(() => _revealed = true);
  });

  void _switch(VoidCallback change) {
    setState(() {
      change();
      _revealed = false;
    });
    _reveal();
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final thisYear = DateTime.now().year;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: Listenable.merge([scope.log, scope.plans]),
          builder: (context, _) {
            final entries = scope.log.entries;
            final years = yearsOf(entries, thisYear);
            final i = years.indexOf(_year);
            return ListView(
              key: const Key('summary-list'),
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text('まとめ', style: TextStyle(fontFamily: displayFont, fontWeight: FontWeight.w800, fontSize: 28, height: 1.1, color: Palette.sumi)),
                    ),
                    IconButton(key: const Key('summary-prev-year'), tooltip: '前の年', onPressed: i < years.length - 1 ? () => _switch(() => _year = years[i + 1]) : null, icon: const Icon(Icons.chevron_left)),
                    Text('$_year年', key: const Key('summary-year'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Palette.ink)),
                    IconButton(key: const Key('summary-next-year'), tooltip: '次の年', onPressed: i > 0 ? () => _switch(() => _year = years[i - 1]) : null, icon: const Icon(Icons.chevron_right)),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    _ViewTab(key: const Key('summary-view-year'), text: '年', selected: _view == _View.year, onTap: () => _switch(() => _view = _View.year)),
                    _ViewTab(key: const Key('summary-view-oshi'), text: '推しごと', selected: _view == _View.oshi, onTap: () => _switch(() => _view = _View.oshi)),
                  ],
                ),
                const Divider(height: 1, thickness: 1.5, color: Palette.ink),
                const SizedBox(height: 20),
                if (_view == _View.year)
                  _YearView(year: _year, revealed: _revealed, stampEntry: _StampEntry(onTap: _toStamps))
                else ...[
                  _StampEntry(onTap: _toStamps),
                  const SizedBox(height: 18),
                  _OshiView(year: _year, revealed: _revealed),
                ],
                const SizedBox(height: 34),
                const Divider(height: 1, thickness: 1.5, color: Palette.ink),
                const SizedBox(height: 18),
                StampBookSection(key: _stampsKey),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ViewTab extends StatelessWidget {
  const _ViewTab({super.key, required this.text, required this.selected, required this.onTap});
  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.fromLTRB(2, 10, 2, 8),
      margin: const EdgeInsets.only(right: 22),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: selected ? Palette.sumi : Colors.transparent, width: 3))),
      child: Text(text, style: TextStyle(fontSize: 17, fontWeight: selected ? FontWeight.w800 : FontWeight.w500, color: selected ? Palette.sumi : Palette.inkSoft)),
    ),
  );
}

const _big = TextStyle(fontFamily: displayFont, fontWeight: FontWeight.w800, fontSize: 44, height: 1.05, color: Palette.sumi);
const _unit = TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Palette.ink);

/// 年の数字：本数・劇場・都府県・観劇費と、月ごとの棒
class _YearView extends StatelessWidget {
  const _YearView({required this.year, required this.revealed, required this.stampEntry});
  final int year;
  final bool revealed;

  /// 年の数字のすぐ下に置く、劇場スタンプへの入口
  final Widget stampEntry;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final prefs = {for (final v in scope.catalog.venues) v.name: v.prefecture};
    final s = YearSummary.of(scope.log.entries, year, prefs);
    int v(int n) => revealed ? n : 0;
    Widget stat(int i, String key, int value, String unit, {String Function(int)? format}) => FadeSlideIn(
      index: i,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          CountUp(key: Key(key), value: v(value), style: _big, format: format),
          const SizedBox(width: 6),
          Text(unit, style: _unit),
        ],
      ),
      ),
    );
    final bySpend = s.spend > 0;
    final bars = bySpend ? s.monthlySpend : s.monthlyCount;
    final owned = PassScope.owned(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        stat(0, 'summary-count', s.count, '本'),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(child: stat(1, 'summary-venues', s.venueCount, '劇場')),
            Expanded(child: stat(2, 'summary-prefs', s.prefectureCount, '都道府県')),
          ],
        ),
        const SizedBox(height: 6),
        stat(3, 'summary-spend', s.spend, '観劇費', format: yen),
        const SizedBox(height: 12),
        stampEntry,
        const SizedBox(height: 22),
        Text(bySpend ? '月ごとの観劇費' : '月ごとの本数', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Palette.ink)),
        const SizedBox(height: 10),
        MonthBars(key: const Key('summary-bars'), values: bars, revealed: revealed, highlight: year == DateTime.now().year ? DateTime.now().month - 1 : null),
        const SizedBox(height: 18),
        if (s.count > 0)
          OutlinedButton.icon(
            key: const Key('open-recap'),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
            onPressed: () => RecapScreen.open(context),
            icon: const Icon(Icons.ios_share, size: 18),
            label: const Text('1 枚の画像にする'),
          ),
        const SizedBox(height: 8),
        _Row(key: const Key('open-stats'), title: 'よく行く劇場・よく観る劇団', onTap: () => LogStatsScreen.open(context)),
        _Row(
          key: const Key('open-breakdown'),
          title: '観劇費の内訳',
          locked: !owned,
          onTap: () => owned ? SpendBreakdownScreen.open(context, year) : GakuyaPassSheet.open(context, from: 'breakdown'),
        ),
        _Row(
          key: const Key('open-lottery'),
          title: '当選率と申込の履歴',
          locked: !owned,
          onTap: () => owned ? LotteryHistoryScreen.open(context, year) : GakuyaPassSheet.open(context, from: 'lottery'),
        ),
        _Row(
          key: const Key('export-csv'),
          title: '表（CSV）で書き出す',
          locked: !owned,
          onTap: () => owned ? exportCsv(context) : GakuyaPassSheet.open(context, from: 'csv'),
        ),
      ],
    );
  }
}

/// 1 月〜12 月の棒。開くたびに下から伸びる
class MonthBars extends StatelessWidget {
  const MonthBars({super.key, required this.values, required this.revealed, this.highlight, this.color = Palette.sumi, this.height = 110});
  final List<int> values;
  final bool revealed;
  final int? highlight;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final top = values.fold(1, (a, b) => a > b ? a : b);
    final still = MediaQuery.disableAnimationsOf(context);
    return SizedBox(
      height: height + 18,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var m = 0; m < 12; m++)
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  // 文字を大きくしても棒の方が縮んで収まる
                  Expanded(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: revealed ? values[m] / top : 0),
                      duration: still ? Duration.zero : Duration(milliseconds: 420 + m * 30),
                      curve: Curves.easeOutCubic,
                      builder: (_, f, _) => Align(
                        alignment: Alignment.bottomCenter,
                        child: FractionallySizedBox(
                          heightFactor: (f * 0.98 + 0.02).clamp(0.0, 1.0),
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              color: values[m] == 0 ? Palette.line : (m == highlight ? Palette.vermilion : color),
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(2)),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text('${m + 1}', style: TextStyle(fontSize: 10.5, fontWeight: m == highlight ? FontWeight.w800 : FontWeight.w400, color: Palette.inkSoft)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 1 画面目に置く、下の方の劇場スタンプとスタンプ帳への入口。押すとその場所まで送る
class _StampEntry extends StatelessWidget {
  const _StampEntry({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final venues = venueStamps(scope.catalog.venues, scope.log.entries).values.fold(0, (a, b) => a + b.count);
    final items = achievementsOf(scope.log.entries);
    final earned = items.where((a) => a.earned).length;
    const label = TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Palette.ink);
    const number = TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Palette.vermilion);
    return Material(
      color: Palette.card,
      shape: const RoundedRectangleBorder(side: BorderSide(color: Palette.ink, width: 1.2), borderRadius: BorderRadius.all(Radius.circular(6))),
      child: InkWell(
        key: const Key('summary-to-stamps'),
        onTap: onTap,
        customBorder: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(6))),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
            child: Row(
              children: [
                const Icon(Icons.approval, size: 20, color: Palette.vermilion),
                const SizedBox(width: 8),
                // 文字を大きくしたときは 2 つの間で折り返し、数の途中では割らない
                Expanded(
                  child: Wrap(
                    spacing: 14,
                    children: [
                      Text.rich(TextSpan(children: [const TextSpan(text: '劇場スタンプ ', style: label), TextSpan(text: '$venues', style: number)])),
                      Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(text: 'スタンプ帳 ', style: label),
                            TextSpan(text: '$earned', style: number),
                            TextSpan(text: '/${items.length}', style: label),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.keyboard_arrow_down, color: Palette.ink),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 罫線で区切った 1 行の入口。楽屋パスのものは錠の印
class _Row extends StatelessWidget {
  const _Row({super.key, required this.title, required this.onTap, this.locked = false});
  final String title;
  final VoidCallback onTap;
  final bool locked;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Palette.line))),
      child: Row(
        children: [
          Expanded(child: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Palette.ink))),
          if (locked) ...[
            const Icon(Icons.lock_outline, size: 15, color: Palette.kaki),
            const SizedBox(width: 3),
            const Text('楽屋パス', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Palette.kaki)),
            const SizedBox(width: 4),
          ],
          const Icon(Icons.chevron_right, color: Palette.ink),
        ],
      ),
    ),
  );
}

/// 推しの札の色。並び順で決める
const oshiColors = [Palette.vermilion, Palette.moegi, Palette.kaki, Color(0xFF3D5A80), Color(0xFF8E5B9E), Palette.kincha];

/// 推しごとの回数・劇場・観劇費。無料は 1 人目まで、2 人目からは楽屋パス
class _OshiView extends StatelessWidget {
  const _OshiView({required this.year, required this.revealed});
  final int year;
  final bool revealed;

  @override
  Widget build(BuildContext context) {
    final list = oshiSummaries(AppScope.of(context).log.entries, year);
    if (list.isEmpty) return const _OshiEmpty();
    final owned = PassScope.owned(context);
    final top = list.first.count;
    final open = owned ? list : list.take(1).toList();
    final closed = owned ? const <OshiSummary>[] : list.skip(1).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, o) in open.indexed) FadeSlideIn(index: i, child: _OshiRow(o: o, color: oshiColors[i % oshiColors.length], top: top, revealed: revealed)),
        if (closed.isNotEmpty)
          Stack(
            key: const Key('oshi-locked'),
            children: [
              // 2 人目からはぼかして見せる。記録そのものは閉じない
              ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                child: Column(
                  children: [for (final (i, o) in closed.take(3).indexed) _OshiRow(o: o, color: oshiColors[(i + 1) % oshiColors.length], top: top, revealed: revealed)],
                ),
              ),
              Positioned.fill(
                child: Center(
                  child: FilledButton.icon(
                    key: const Key('oshi-unlock'),
                    style: FilledButton.styleFrom(backgroundColor: Palette.kaki),
                    onPressed: () => GakuyaPassSheet.open(context, from: 'oshi'),
                    icon: const Icon(Icons.lock_open, size: 18),
                    label: Text('ほか ${closed.length} 人　楽屋パスで'),
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _OshiRow extends StatelessWidget {
  const _OshiRow({required this.o, required this.color, required this.top, required this.revealed});
  final OshiSummary o;
  final Color color;
  final int top;
  final bool revealed;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final sub = [if (o.venueCount > 0) '${o.venueCount} 劇場', if (o.spend > 0) yen(o.spend), '初めて観たのは ${o.firstSeen.year}年${o.firstSeen.month}月'].join('・');
    return Padding(
      key: Key('oshi-${o.name}'),
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Container(width: 10, height: 10, margin: const EdgeInsets.only(right: 8), color: color),
              Expanded(
                child: Text(o.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Palette.ink)),
              ),
              CountUp(value: revealed ? o.count : 0, style: const TextStyle(fontFamily: displayFont, fontWeight: FontWeight.w800, fontSize: 30, color: Palette.sumi)),
              const SizedBox(width: 4),
              const Text('回', style: _unit),
            ],
          ),
          const SizedBox(height: 4),
          LayoutBuilder(
            builder: (_, c) => TweenAnimationBuilder<double>(
              tween: Tween(end: revealed ? o.count / top : 0),
              duration: still ? Duration.zero : const Duration(milliseconds: 520),
              curve: Curves.easeOutCubic,
              builder: (_, f, _) => Container(height: 8, width: c.maxWidth * f, color: color),
            ),
          ),
          const SizedBox(height: 4),
          Text(sub, style: const TextStyle(fontSize: 12, color: Palette.inkSoft)),
        ],
      ),
    );
  }
}

/// まだ推しの札が無いとき。絵で見せて、どこで付けるかを 1 行で
class _OshiEmpty extends StatelessWidget {
  const _OshiEmpty();

  @override
  Widget build(BuildContext context) => Column(
    key: const Key('oshi-empty'),
    children: [
      const SizedBox(height: 8),
      Opacity(
        opacity: 0.35,
        child: Column(
          children: [
            for (final (i, (name, n)) in const [('推しの名前', 5), ('劇団の名前', 3)].indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    Container(width: 10, height: 10, margin: const EdgeInsets.only(right: 8), color: oshiColors[i]),
                    Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    const Spacer(),
                    Text('$n 回', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 6),
      const Text('半券を開いて「推し」を付けると、ここで数えます', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: Palette.inkSoft)),
    ],
  );
}

/// 記録を表（CSV）で書き出して共有する（楽屋パス）
Future<void> exportCsv(BuildContext context) async {
  final box = context.findRenderObject() as RenderBox?;
  final origin = box == null || !box.hasSize ? null : box.localToGlobal(Offset.zero) & box.size;
  final entries = AppScope.of(context).log.entries;
  final file = File('${(await getTemporaryDirectory()).path}/gekipon_${DateTime.now().year}.csv');
  await file.writeAsString(logsToCsv(entries), flush: true);
  AppInsights.logEvent('csv_export', parameters: {'rows': entries.length});
  await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'text/csv')], sharePositionOrigin: origin));
}

/// 観劇費の内訳（楽屋パス）。チケット・遠征・グッズと、月ごとの表
class SpendBreakdownScreen extends StatelessWidget {
  const SpendBreakdownScreen({super.key, required this.year});
  final int year;

  static Future<void> open(BuildContext context, int year) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => SpendBreakdownScreen(year: year), settings: const RouteSettings(name: 'spend_breakdown')),
  );

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final entries = scope.log.entries;
    final s = YearSummary.of(entries, year, const {});
    final parts = [('チケット', s.ticket, Palette.sumi), ('遠征', s.travel, Palette.moegi), ('グッズ', s.goods, Palette.kaki)];
    final total = s.spend == 0 ? 1 : s.spend;
    final rows = [
      for (var m = 1; m <= 12; m++)
        if (entries.any((e) => e.watchedOn.year == year && e.watchedOn.month == m)) YearSummary.of(entries.where((e) => e.watchedOn.month == m), year, const {}),
    ];
    const head = TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Palette.inkSoft);
    const cell = TextStyle(fontSize: 13, color: Palette.ink, fontFeatures: [FontFeature.tabularFigures()]);
    return Scaffold(
      appBar: AppBar(title: Text('$year年の観劇費')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          CountUp(value: s.spend, format: yen, style: _big),
          const SizedBox(height: 14),
          // 帯グラフ。3 つの割合
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: SizedBox(
              height: 16,
              child: Row(
                children: [
                  for (final (_, v, c) in parts)
                    if (v > 0) Expanded(flex: v, child: ColoredBox(color: c)),
                  if (s.spend == 0) const Expanded(child: ColoredBox(color: Palette.line)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          for (final (label, v, c) in parts)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Container(width: 10, height: 10, color: c, margin: const EdgeInsets.only(right: 8)),
                  Expanded(child: Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
                  Text(yen(v), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  SizedBox(width: 52, child: Text('${(v * 100 / total).round()}%', textAlign: TextAlign.end, style: const TextStyle(fontSize: 12, color: Palette.inkSoft))),
                ],
              ),
            ),
          const SizedBox(height: 22),
          Table(
            key: const Key('breakdown-table'),
            columnWidths: const {0: FlexColumnWidth(0.9), 1: FlexColumnWidth(0.7)},
            border: const TableBorder(horizontalInside: BorderSide(color: Palette.line)),
            children: [
              const TableRow(children: [Text('月', style: head), Text('本数', style: head), Text('チケット', style: head), Text('遠征', style: head), Text('グッズ', style: head)]),
              for (final r in rows)
                TableRow(
                  children: [
                    for (final t in ['${r.monthlyCount.indexWhere((n) => n > 0) + 1}月', '${r.count}', yen(r.ticket), yen(r.travel), yen(r.goods)])
                      Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(t, style: cell)),
                  ],
                ),
            ],
          ),
          if (s.travel == 0 && s.goods == 0)
            const Padding(
              padding: EdgeInsets.only(top: 14),
              child: Text('遠征とグッズは、半券を開いて「写真・座席・チケット代」から足せます', style: TextStyle(fontSize: 12, color: Palette.inkSoft)),
            ),
        ],
      ),
    );
  }
}

/// 当選率と申込の履歴（楽屋パス）
class LotteryHistoryScreen extends StatelessWidget {
  const LotteryHistoryScreen({super.key, required this.year});
  final int year;

  static Future<void> open(BuildContext context, int year) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => LotteryHistoryScreen(year: year), settings: const RouteSettings(name: 'lottery_history')),
  );

  @override
  Widget build(BuildContext context) {
    final plans = AppScope.of(context).plans;
    final (won, applied) = plans.lotteryOf(year);
    final list = plans.all.where((p) => p.trackedLottery && p.watchOn.year == year && (p.lost || p.done > PlanStage.lottery.index)).toList()
      ..sort((a, b) => a.watchOn.compareTo(b.watchOn));
    return Scaffold(
      appBar: AppBar(title: Text('$year年の申込')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              const Text('当選 ', style: _unit),
              CountUp(key: const Key('lottery-won'), value: won, style: _big),
              Text(' / 申込 $applied', style: _unit),
              const Spacer(),
              if (applied > 0) Text('${(won * 100 / applied).round()}%', style: const TextStyle(fontFamily: displayFont, fontWeight: FontWeight.w800, fontSize: 24, color: Palette.vermilion)),
            ],
          ),
          const SizedBox(height: 16),
          if (list.isEmpty) const Text('予定のタブで「当選した」「落選」を押すと、ここに残ります', style: TextStyle(fontSize: 13, color: Palette.inkSoft)),
          for (final (i, p) in list.indexed)
            FadeSlideIn(
              index: i,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Palette.line))),
                child: Row(
                  children: [
                    SizedBox(width: 54, child: Text('${p.watchOn.month}/${p.watchOn.day}', style: const TextStyle(fontSize: 13, color: Palette.inkSoft))),
                    Expanded(child: Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
                    Text(p.lost ? '落' : '当', style: TextStyle(fontFamily: sealFont, fontSize: 18, fontWeight: FontWeight.w800, color: p.lost ? Palette.inkSoft : Palette.vermilion)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
