import 'dart:async';

import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/purchase_repository.dart';
import 'data/summon_prefs.dart';
import 'firebase_options.dart';
import 'theme/app_colors.dart';
import 'ui/screens/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 計測は失敗してもアプリを止めない作りなので、ここで待って問題ない。
  await AppInsights.initialize(options: DefaultFirebaseOptions.currentPlatform);
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  final purchases = PurchaseRepository();
  unawaited(purchases.init());
  unawaited(ReviewPrompter.instance.markLaunch());
  unawaited(SummonSound.load());
  runApp(NetaMakerApp(purchases: purchases));
}

class NetaMakerApp extends StatefulWidget {
  const NetaMakerApp({super.key, this.purchases});

  /// 省略時（テスト）はストアに触らない未購入の状態で動く。
  final PurchaseRepository? purchases;

  @override
  State<NetaMakerApp> createState() => _NetaMakerAppState();
}

class _NetaMakerAppState extends State<NetaMakerApp> {
  late final PurchaseRepository _purchases =
      widget.purchases ?? PurchaseRepository();

  @override
  void dispose() {
    if (widget.purchases == null) _purchases.dispose();
    super.dispose();
  }

  static ThemeData _themeFor(AppColors colors, Brightness brightness) {
    const seed = Color(0xFF5B1A2E);
    return ThemeData(
      brightness: brightness,
      colorScheme: ColorScheme.fromSeed(
        seedColor: seed,
        brightness: brightness,
      ),
      scaffoldBackgroundColor: colors.background,
      useMaterial3: true,
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      extensions: [colors],
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorObservers: AppInsights.navigatorObservers,
      title: '二つ名メーカー',
      debugShowCheckedModeBanner: false,
      // 明るい紙の地にカードの色を載せる見た目を保つため、ライト固定。
      themeMode: ThemeMode.light,
      theme: _themeFor(AppColors.light, Brightness.light),
      darkTheme: _themeFor(AppColors.light, Brightness.light),
      // 大きな文字設定でもレイアウトが壊れないよう、上限を設ける。
      // (視認性バグ対策の一環。neko_chemistry と同じ方針)
      builder: (context, child) {
        final clampedScaler = MediaQuery.textScalerOf(
          context,
        ).clamp(minScaleFactor: 1.0, maxScaleFactor: 1.6);
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: clampedScaler),
          child: PurchaseScope(repository: _purchases, child: child!),
        );
      },
      home: const HomeScreen(),
    );
  }
}
