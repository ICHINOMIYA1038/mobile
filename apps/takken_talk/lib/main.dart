import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ads/ad_service.dart';
import 'api/client.dart';
import 'daily_reminder.dart';
import 'firebase_options.dart';
import 'screens/figure_library_screen.dart';
import 'screens/common/reminder_sheet.dart';
import 'screens/home/today_section.dart';
import 'screens/home_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/kakomon_screen.dart';
import 'screens/review_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/town/town_home.dart';
import 'screens/town/town_theme.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'today.dart';
import 'ui_mode.dart';
import 'widgets/refresh_on_resume.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 計測は失敗してもアプリを止めない作りなので、ここで待って問題ない。
  await AppInsights.initialize(options: DefaultFirebaseOptions.currentPlatform);
  // 起動してすぐは全画面広告を出さないため、時刻だけ覚える（広告の SDK は最初の広告まで起動しない）
  AdService.instance.markLaunched();
  // レビュー依頼の「初回から2日」を数える起点
  ReviewPrompter.instance.markLaunch();
  // 毎日の通知を押して起動したかを、最初の画面より先に知る
  await DailyReminder.instance.init();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const ['Zen Maru Gothic'], await rootBundle.loadString('assets/fonts/OFL.txt'));
    yield LicenseEntryWithLineBreaks(const ['Klee One'], await rootBundle.loadString('assets/fonts/OFL-KleeOne.txt'));
  });
  final state = AppState(ApiClient());
  runApp(AppScope(state: state, child: const App()));
  state.init();
}

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'pAIrOf 宅建',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      // 画面遷移を screen_view として記録する。RouteSettings.name を付けたルートだけが
      // 記録されるので、画面を追加したら名前も必ず付けること。
      navigatorObservers: [...AppInsights.navigatorObservers, todayRouteObserver],
      home: const _Root(),
    );
  }
}

class _Root extends StatefulWidget {
  const _Root();

  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  /// 一度ホームを読めたら、学習データの削除などで取り直しているあいだもタブを出したままにする（知らせが消えないように）
  bool _ready = false;

  /// 初回の画面（試験日 → 1日の量 → 1問目 → 花丸）を見せるか。null は確かめ中
  bool? _onboarding;
  bool _checking = false;

  Future<void> _decideOnboarding(AppState state) async {
    final home = state.home ?? const {};
    final seen = ((home['progress'] as Map?)?['seen'] as num?)?.toInt() ?? 0;
    // もう解いたことのある人（前の版から使っている人）には出さない
    final fresh = seen == 0 && home['resume'] == null;
    var show = false;
    try {
      show = fresh && !await Today.onboarded();
      if (!fresh) await Today.markOnboarded();
    } catch (_) {}
    // 新しい画面で始まるのは、初めて開いた人だけ。前からの人は元の画面のまま
    await UiModeStore.decide(newcomer: show, off: home['town'] == false);
    if (mounted) {
      setState(() {
        _onboarding = show;
        _checking = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (state.home != null) _ready = true;
    if (!_ready) {
      return Scaffold(
        body: Center(
          child: state.error != null && !state.loading
              ? Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.cloud_off, size: 40),
                      const SizedBox(height: 12),
                      const Text('サーバーに接続できませんでした。\n通信環境を確認してもう一度お試しください。', textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      FilledButton(onPressed: state.init, child: const Text('再試行')),
                    ],
                  ),
                )
              : const CircularProgressIndicator(),
        ),
      );
    }
    if (_onboarding == null) {
      if (!_checking) {
        _checking = true;
        _decideOnboarding(state);
      }
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_onboarding == true) {
      return OnboardingScreen(
        onDone: () {
          Today.markOnboarded();
          setState(() => _onboarding = false);
        },
      );
    }
    return const RefreshOnResume(child: Shell());
  }
}

/// 下のタブ: 学ぶ / 過去問 / 復習 / 図解 / 設定（サイトの試験のメニューと同じ並び。学習の地図は「学ぶ」から開く）
class Shell extends StatefulWidget {
  const Shell({super.key});

  /// ほかの画面からタブを切り替える（例: 復習の「過去問を解く」）
  static void select(BuildContext context, int index) => context.findAncestorStateOfType<_ShellState>()?.select(index);

  /// 上に重ねた画面（苦手分析など、タブの外）からタブを切り替える。重ねた画面は閉じる（例: 予定の「復習」）
  static void show(BuildContext context, int index) {
    Navigator.of(context).popUntil((r) => r.isFirst);
    _live?.select(index);
  }

  static _ShellState? _live;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;
  static const _names = ['home', 'kakomon', 'review', 'figures', 'settings'];

  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    Shell._live = this;
    DailyReminder.instance.tapped.addListener(_openFromNotification);
    // 開くたびに毎日の通知を予約し直す（その日に終えたら鳴らさない・休みが続けば週1回に）
    _lifecycle = AppLifecycleListener(onResume: () => syncReminder(AppScope.read(context)));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      syncReminder(AppScope.read(context));
      _openFromNotification();
    });
  }

  @override
  void dispose() {
    if (Shell._live == this) Shell._live = null;
    DailyReminder.instance.tapped.removeListener(_openFromNotification);
    _lifecycle.dispose();
    super.dispose();
  }

  /// 毎日の通知を押したら、ホームに戻して今日の N 問を開く
  Future<void> _openFromNotification() async {
    if (DailyReminder.instance.tapped.value != 'today' || !mounted) return;
    DailyReminder.instance.tapped.value = null;
    AppInsights.logEvent('reminder_open');
    Navigator.of(context).popUntil((r) => r.isFirst);
    if (_tab != 0) select(0);
    final state = AppScope.read(context);
    if (UiModeStore.isTown) return openTownTalk(context);
    final d = await Today.load(state.api, state.home).catchError((_) => null);
    if (d == null || !mounted) return;
    await openToday(context, d);
  }

  void select(int i) {
    setState(() => _tab = i);
    AppInsights.logEvent('tab', parameters: {'name': _names[i]});
    // 復習・ホームは開くたびに新しい記録で描く
    if (i == 0 || i == 2) AppScope.read(context).refresh();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(valueListenable: UiModeStore.mode, builder: (context, mode, _) => _shell(context, mode == UiMode.town));

  /// どちらの画面でも、変わるのは1つ目のタブだけ。ほかの4つは同じもの
  Widget _shell(BuildContext context, bool town) {
    return Scaffold(
      body: IndexedStack(index: _tab, children: [town ? const TownHomeScreen() : const HomeScreen(), const KakomonScreen(), const ReviewScreen(), const FigureLibraryScreen(), const SettingsScreen()]),
      bottomNavigationBar: NavigationBar(
        indicatorColor: town ? Town.sky : null,
        selectedIndex: _tab,
        onDestinationSelected: select,
        destinations: [
          town
              ? const NavigationDestination(icon: Icon(Icons.storefront_outlined), selectedIcon: Icon(Icons.storefront), label: '店')
              : const NavigationDestination(icon: Icon(Icons.forum_outlined), selectedIcon: Icon(Icons.forum), label: '学ぶ'),
          const NavigationDestination(icon: Icon(Icons.fact_check_outlined), selectedIcon: Icon(Icons.fact_check), label: '過去問'),
          const NavigationDestination(icon: Icon(Icons.replay_outlined), selectedIcon: Icon(Icons.replay), label: '復習'),
          const NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: '図解'),
          const NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: '設定'),
        ],
      ),
    );
  }
}
