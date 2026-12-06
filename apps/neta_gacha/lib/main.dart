import 'dart:async';

import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'firebase_options.dart';
import 'data/notification_service.dart';
import 'data/purchase_repository.dart';
import 'ui/screens/gacha_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 計測は失敗してもアプリを止めない作りなので、ここで待って問題ない。
  await AppInsights.initialize(options: DefaultFirebaseOptions.currentPlatform);
  // ガチャ画面は縦で作っている。横にするのは配信モードの画面を開いている間だけ。
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // 広告除去を買っていれば、最初のバナーを読み込む前に分かるよう先に読む。
  unawaited(PurchaseRepository.instance.init());
  unawaited(ReviewPrompter.instance.markLaunch());
  // リマインダーは毎日繰り返す1件の予約だが、OSの都合で消えることがあるため
  // 起動のたびに予約し直す(設定画面を開かない人でも止まらないように)。
  unawaited(NotificationService().rescheduleIfEnabled());
  runApp(const NetaGachaApp());
}

class NetaGachaApp extends StatelessWidget {
  const NetaGachaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorObservers: AppInsights.navigatorObservers,
      title: 'ネタガチャ',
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
      home: const GachaScreen(),
    );
  }
}
