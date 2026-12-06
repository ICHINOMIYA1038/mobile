import 'dart:async';

import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'firebase_options.dart';
import 'data/notification_service.dart';
import 'data/progress_repository.dart';
import 'data/purchase_repository.dart';
import 'ui/pro.dart';
import 'ui/screens/onboarding_screen.dart';
import 'ui/theme.dart';
import 'ui/widgets/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 計測は失敗してもアプリを止めない作りなので、ここで待って問題ない。
  await AppInsights.initialize(options: DefaultFirebaseOptions.currentPlatform);
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  // リマインダーは毎日繰り返す1件の予約だが、OSの都合で消えることがあるため
  // 起動のたびに予約し直す。
  unawaited(_rescheduleReminderIfEnabled());
  unawaited(ReviewPrompter.instance.markLaunch());
  runApp(const NekoChemistryApp());
}

Future<void> _rescheduleReminderIfEnabled() async {
  try {
    final repo = ProgressRepository();
    if (!await repo.loadNotificationsEnabled()) return;
    final minutes = await repo.loadReminderMinutes();
    await NotificationService().scheduleDailyReminder(
      hour: minutes ~/ 60,
      minute: minutes % 60,
    );
  } catch (_) {
    // 起動を止めない。
  }
}

class NekoChemistryApp extends StatefulWidget {
  const NekoChemistryApp({super.key, this.purchases});

  /// テストから差し込む課金。null ならアプリが作って初期化する。
  final PurchaseRepository? purchases;

  @override
  State<NekoChemistryApp> createState() => _NekoChemistryAppState();
}

class _NekoChemistryAppState extends State<NekoChemistryApp> {
  late final PurchaseRepository _purchases;
  late final bool _ownsPurchases;

  @override
  void initState() {
    super.initState();
    _ownsPurchases = widget.purchases == null;
    _purchases = widget.purchases ?? PurchaseRepository();
    if (_ownsPurchases) unawaited(_purchases.init());
  }

  @override
  void dispose() {
    if (_ownsPurchases) _purchases.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ProScope(purchases: _purchases, child: _app());
  }

  Widget _app() {
    return MaterialApp(
      navigatorObservers: AppInsights.navigatorObservers,
      title: '猫と学ぶ高校化学',
      debugShowCheckedModeBanner: false,
      // 時刻ピッカー等の標準ウィジェットを日本語にする。
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('ja')],
      locale: const Locale('ja'),
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      home: const _AppRoot(),
      builder: (context, child) {
        // 端末の文字サイズ設定を尊重しつつ、レイアウトが壊れる倍率までは許さない。
        final scale = MediaQuery.textScalerOf(
          context,
        ).clamp(minScaleFactor: 1.0, maxScaleFactor: 1.6);
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: scale),
          child: child!,
        );
      },
    );
  }
}

/// 初回起動かどうかでオンボーディングかメイン画面のどちらを見せるか決める。
class _AppRoot extends StatelessWidget {
  const _AppRoot();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: ProgressRepository().hasSeenOnboarding(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        return snapshot.data! ? const AppShell() : const OnboardingScreen();
      },
    );
  }
}
