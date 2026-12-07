import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:neta_maker/data/purchase_repository.dart';
import 'package:neta_maker/data/summon_prefs.dart';
import 'package:neta_maker/main.dart';
import 'package:neta_maker/ui/share_image.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ストア掲載用のスクリーンショットを撮る。
///
///   ./tool/screenshots.sh
///
/// 実行すると screenshots/ に書き出される。
///
/// 撮影方法について: `binding.takeScreenshot()` は使わない。
/// iOS + Impeller ではこの API が実際の描画内容を無視して単色の背景しか返さない
/// 不具合があるうえ、`flutter drive` の拡張ドライバは screenshot をテスト完了後に
/// まとめて回収する仕組みのため、各ショットのタイミングと画面遷移が一致しない
/// （全ショットが最後の画面になる）。そこで、シミュレータの tmp
/// ディレクトリ（ホストからも同じパスで見える）にマーカーファイルを置き、
/// `tool/screenshots.sh` 側の常駐プロセスが `xcrun simctl io screenshot` で
/// 実画面をそのタイミングで撮る方式にしている（etude_generatorと同じ方式）。
///
/// 見本の名前は架空のもの。いちか・とうまは SSR、ゆうと・こはるは SR になる名前
/// （レア度は名前だけで決まる。lib/logic/name_card.dart の rarityFor）。
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  /// 画面を落ち着かせずにそのまま撮る（召喚の動画の途中を撮るため）。
  Future<void> shootNow(String name) async {
    final dir = Directory.systemTemp;
    final request = File('${dir.path}/shot_$name.request');
    final done = File('${dir.path}/shot_$name.done');
    if (done.existsSync()) done.deleteSync();
    request.writeAsStringSync('go');

    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (!done.existsSync() && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  Future<void> shoot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    await shootNow(name);
  }

  /// 実時間で待つ（動画はホスト側で進むので、テストの時計ではなく本当の時間で待つ）。
  Future<void> wait(WidgetTester tester, int ms) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 50));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  Future<void> start(WidgetTester tester, String kind, String name) async {
    await tester.tap(find.text(kind));
    // enterText は前の名前に戻ることがあるので、入力欄に直接入れる。
    tester.widget<TextField>(find.byType(TextField)).controller!.text = name;
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await tester.tap(find.byKey(const Key('goButton')));
  }

  Future<void> back(WidgetTester tester) async {
    await tester.pageBack();
    await tester.pumpAndSettle();
  }

  testWidgets('ストア用スクリーンショット', (tester) async {
    // 広告除去を買った状態にする（テスト広告を写さない）。見たカードの記録も消し、
    // 召喚の動画を最初から流す。
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setBool('neta_maker_ads_removed_v1', true);
    // 撮影中に Mac で召喚の音を鳴らさない。
    await prefs.setBool('neta_maker_summon_sound_v1', false);
    await SummonSound.load();
    final purchases = PurchaseRepository();
    await purchases.init();
    expect(purchases.adsRemoved, isTrue);

    await tester.pumpWidget(NetaMakerApp(purchases: purchases));
    await tester.pumpAndSettle();

    // 3枚目: パーティ診断。
    await start(tester, 'パーティ診断', 'とうま');
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('partyName1')), 'ゆうと');
    await tester.enterText(find.byKey(const Key('partyName2')), 'こはる');
    await tester.enterText(find.byKey(const Key('partyName3')), 'さくら');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.tap(find.byKey(const Key('partyGo')));
    await wait(tester, 3000);
    await shoot(tester, '03_party');
    await back(tester);
    await back(tester);

    // 5枚目: 前世だけ。
    await start(tester, '前世だけ', 'はると');
    await wait(tester, 4000);
    await shoot(tester, '05_zensei');
    await back(tester);

    // 2枚目: 召喚の魔法陣（SSR の虹の陣）。動画の 2.0〜2.3 秒あたり。
    // どのコマが撮れるかは揺れるので、続けて何枚か撮って良いものを選ぶ。
    await start(tester, '二つ名カード', 'いちか');
    await wait(tester, 1300);
    for (final s in ['a', 'b', 'c', 'd', 'e', 'f']) {
      await shootNow('02_circle_$s');
    }

    // 1枚目: 止まった SSR のカード（虹の箔の上に名前と二つ名）。
    expect(find.byKey(const Key('summonStage')), findsOneWidget);
    await wait(tester, 6000);
    expect(find.text('いちか の二つ名'), findsWidgets);
    await shoot(tester, '01_ssr_card');

    // 共有で渡すのと同じ画像を書き出す（tool/screenshots.sh が screenshots/ へ写す）。
    RenderObject? r = tester.renderObject(find.byKey(const Key('tradingCard')));
    while (r is! RenderRepaintBoundary) {
      r = r!.parent;
    }
    final png = await tester.runAsync(
      () => renderBoundaryPng(r! as RenderRepaintBoundary),
    );
    // 書きかけを写されないよう、書き終えてから名前を変える。
    File('${Directory.systemTemp.path}/share_image.part')
      ..writeAsBytesSync(png!)
      ..renameSync('${Directory.systemTemp.path}/export_04_share_image.png');

    // 4枚目: 画像で保存・共有。共有シートはアプリの外の UI で閉じられないので最後に撮る。
    await tester.tap(find.text('画像で保存・共有'));
    await wait(tester, 3000);
    await shootNow('04_share');
  });
}
