import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'account/auth_service.dart';
import 'account/log_sync.dart';
import 'app_scope.dart';

import 'package:gikyoku_catalog/gikyoku_catalog.dart';
import 'catalog/theater_log.dart';
import 'catalog/theater_plans.dart';
import 'firebase_options.dart';
import 'gakuya_pass.dart';
import 'catalog/productions.dart';
import 'plan_notifications.dart';
import 'pon_sound.dart';
import 'screens/feed_screen.dart';
import 'screens/log_screen.dart';
import 'screens/plan_screen.dart';
import 'screens/summary_screen.dart';
import 'shell_tab.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 計測は失敗してもアプリを止めない作りなので、ここで待って問題ない。
  await AppInsights.initialize(options: DefaultFirebaseOptions.currentPlatform);
  final repository = CatalogRepository();
  final catalog = await repository.load();
  final log = TheaterLog();
  await log.load();
  final plans = TheaterPlans();
  await plans.load();
  final auth = AuthService();
  await auth.restore();
  ReviewPrompter.instance.markLaunch();
  // 楽屋パス。ストアにつながらなくても、商品がまだ無くても起動は止めない
  final pass = GakuyaPass();
  pass.init();
  runApp(App(repository: repository, catalog: catalog, log: log, auth: auth, plans: plans, pass: pass));
}

class App extends StatefulWidget {
  const App({super.key, required this.repository, required this.catalog, required this.log, required this.auth, this.plans, this.pass});
  final CatalogRepository repository;
  final Catalog catalog;
  final TheaterLog log;
  final AuthService auth;

  /// 観る予定。渡さなければ空から始める（撮影やテスト）
  final TheaterPlans? plans;

  /// 楽屋パス。渡さなければ未購入のまま（撮影やテスト）
  final GakuyaPass? pass;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  late Catalog _catalog = widget.catalog;
  late final LogSync _sync = LogSync(auth: widget.auth, log: widget.log);
  late final TheaterPlans _plans = widget.plans ?? TheaterPlans();
  late final GakuyaPass _pass = widget.pass ?? GakuyaPass();
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    PonSound.prepare();
    ProductionStore.instance.load();
    widget.log.onDirty = _sync.run;
    // 予定が変わるたびに通知を予約し直す。起動のたびにも（過ぎたものを落とす）
    _plans.onChanged = PlanNotifications.instance.reschedule;
    if (widget.plans != null) {
      PlanNotifications.instance.init().then((_) => PlanNotifications.instance.reschedule(_plans.all));
    }
    _lifecycle = AppLifecycleListener(onResume: _sync.run);
    _sync.run();
    widget.auth.refreshProfile();
    widget.repository.refresh().then((fresh) {
      if (fresh != null && mounted) setState(() => _catalog = fresh);
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppScope(
    catalog: _catalog,
    log: widget.log,
    auth: widget.auth,
    sync: _sync,
    plans: _plans,
    child: PassScope(
      pass: _pass,
      child: MaterialApp(
      title: 'ゲキポン',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: const Locale('ja'),
      supportedLocales: const [Locale('ja')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // 画面遷移を screen_view として記録する。RouteSettings.name を付けたルートだけが記録される
      navigatorObservers: AppInsights.navigatorObservers,
      home: const Shell(),
      ),
    ),
  );
}

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  static const _names = ['log', 'plans', 'summary', 'feed'];
  static const _feed = 3;
  int get _tab => shellTab.value;

  @override
  void initState() {
    super.initState();
    shellTab.value = 0;
    shellTab.addListener(_changed);
    AppInsights.logScreen(_names[0]);
    PlanNotifications.instance.tapped.addListener(_openFromNotification);
    WidgetsBinding.instance.addPostFrameCallback((_) => _openFromNotification());
  }

  @override
  void dispose() {
    shellTab.removeListener(_changed);
    PlanNotifications.instance.tapped.removeListener(_openFromNotification);
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    AppInsights.logScreen(_names[_tab]);
    if (_tab == _feed) FeedScreen.opened.value++;
  }

  /// 観劇の翌朝の通知から開いたら、予定のタブでその予定をポンする
  void _openFromNotification() {
    final payload = PlanNotifications.instance.tapped.value;
    if (payload == null || !mounted) return;
    PlanNotifications.instance.tapped.value = null;
    shellTab.value = 1;
    if (payload.startsWith('pon:')) {
      final plan = AppScope.of(context).plans.byId(payload.substring(4));
      if (plan != null && plan.canPon(DateTime.now())) PonPlanSheet.open(context, plan);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _tab, children: const [LogScreen(), PlanScreen(), SummaryScreen(inShell: true), FeedScreen()]),
      bottomNavigationBar: ValueListenableBuilder<bool>(
        valueListenable: LogScreen.immersive,
        builder: (context, immersive, _) => _CurtainNavigation(
          dark: immersive && _tab == 0,
          selectedIndex: _tab,
          onDestinationSelected: (i) {
            // みんなを開き直したら読み直す
            if (i == _tab && i == _feed) FeedScreen.opened.value++;
            shellTab.value = i;
          },
          destinations: const [
            NavigationDestination(icon: Icon(Icons.local_activity_outlined), selectedIcon: Icon(Icons.local_activity), label: '半券帳'),
            NavigationDestination(icon: Icon(Icons.event_note_outlined), selectedIcon: Icon(Icons.event_note), label: '予定'),
            NavigationDestination(icon: Icon(Icons.verified_outlined), selectedIcon: Icon(Icons.verified), label: 'まとめ'),
            NavigationDestination(icon: Icon(Icons.forum_outlined), selectedIcon: Icon(Icons.forum), label: 'みんな'),
          ],
        ),
      ),
    );
  }
}

/// 下のタブ。選んでいるタブの上に、定式幕の縞を引く
class _CurtainNavigation extends StatelessWidget {
  const _CurtainNavigation({required this.dark, required this.selectedIndex, required this.onDestinationSelected, required this.destinations});
  /// 半券帳の写真表示の下では、黒い帯にして写真から続けて見せる
  final bool dark;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<NavigationDestination> destinations;

  @override
  Widget build(BuildContext context) {
    final bar = NavigationBar(selectedIndex: selectedIndex, onDestinationSelected: onDestinationSelected, destinations: destinations);
    if (dark) {
      final theme = Theme.of(context);
      return Theme(
        data: theme.copyWith(
          navigationBarTheme: theme.navigationBarTheme.copyWith(
            backgroundColor: Colors.black,
            surfaceTintColor: Colors.transparent,
            iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? Colors.white : Colors.white54)),
            labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: s.contains(WidgetState.selected) ? Colors.white : Colors.white54)),
          ),
        ),
        child: bar,
      );
    }
    return _light(bar);
  }

  Widget _light(Widget bar) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Divider(height: 1, thickness: 1),
      LayoutBuilder(
        builder: (_, c) {
          final w = c.maxWidth / destinations.length;
          return SizedBox(
            height: 4,
            child: Stack(
              children: [
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  left: w * selectedIndex + w * 0.28,
                  width: w * 0.44,
                  top: 0,
                  bottom: 0,
                  child: const JoshikiStripe(),
                ),
              ],
            ),
          );
        },
      ),
      bar,
    ],
  );
}
