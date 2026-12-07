import 'dart:io';

import 'package:etude_generator/data/purchase_repository.dart';
import 'package:etude_generator/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ストア掲載用のスクリーンショットを撮る。
///
///   ./tool/screenshots.sh
///
/// 実行すると screenshots/ に書き出される。撮り直しが要るたびに手作業で撮ると、
/// 端末サイズごとに揃えるのが苦痛になり、更新もされなくなるため自動化している。
///
/// 撮影方法について: `binding.takeScreenshot()` は使わない。
/// iOS + Impeller ではこの API が実際の描画内容を無視して単色の背景しか返さない
/// 不具合があるうえ、`flutter drive` の拡張ドライバは screenshot をテスト完了後に
/// まとめて回収する仕組みのため、各ショットのタイミングと画面遷移が一致しない
/// （全ショットが最後の画面になる）。そこで、シミュレータの tmp
/// ディレクトリ（ホストからも同じパスで見える）にマーカーファイルを置き、
/// `tool/screenshots.sh` 側の常駐プロセスが `xcrun simctl io screenshot` で
/// 実画面をそのタイミングで撮る方式にしている。
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  /// `tool/screenshots.sh` の常駐プロセスへ、今の画面を撮るよう頼む。
  ///
  /// システムの tmp ディレクトリはシミュレータでもホスト側から同じパスで
  /// 見えるため、マーカーファイルの置き場所として使える。相手が
  /// `<name>.request` を見つけて `xcrun simctl io screenshot` を実行し、
  /// `<name>.done` を置いたら完了とみなす。応答がなければ最大5秒で諦める
  /// （手元で `flutter test` 単体を動かす場合など、常駐プロセスがいなくても
  /// テスト自体は失敗させない）。
  Future<void> shoot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();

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

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  /// 役を全員分引いて、配役を終える。1 人目の役が出た所で [firstShot] を撮る。
  Future<void> drawAllRoles(WidgetTester tester, {String? firstShot}) async {
    if (find.text('わかりました').evaluate().isNotEmpty) {
      await tapText(tester, 'わかりました');
    }
    for (var i = 0; i < 4; i++) {
      final draw = find.textContaining('の役を引く');
      if (draw.evaluate().isEmpty) break;
      await tester.tap(draw);
      await tester.pumpAndSettle();
      if (i == 0 && firstShot != null) await shoot(tester, firstShot);
      final next = find.text('次の人へ').evaluate().isNotEmpty ? '次の人へ' : '配役完了';
      await tapText(tester, next);
    }
  }

  testWidgets('ストア用スクリーンショット', (tester) async {
    // 1枚目: 稽古の進行表（30分）。名前回しが済み、ワンワードの時間が動いている所。
    // ストアの画像にテスト広告を写さないため、広告を消した状態で撮る。
    final purchases = PurchaseRepository();
    await purchases.debugSetAdsRemoved(true);
    await tester.pumpWidget(EtudeApp(purchases: purchases));
    await tester.pumpAndSettle();
    await tapText(tester, '始める：名前回し');
    await tapText(tester, '済んだ：次へ');
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tapText(tester, '始める：ワンワード・ストーリー');
    await tester.pump(const Duration(seconds: 2));
    await shoot(tester, '01_plan');

    // 2枚目: お題に縛りのテープを 2 枚重ねた所。
    await tapText(tester, '済んだ：次へ');
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tapText(tester, '次へ：A組のお題を引く');
    await tapText(tester, '＋ 縛りをもう 1 枚');
    await tapText(tester, '＋ 縛りをもう 1 枚');
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await shoot(tester, '02_ties');

    // 4枚目: 役を引く画面（目的と秘密）。
    await tapText(tester, '役を配る');
    await drawAllRoles(tester, firstShot: '04_role_draw');

    // 3枚目: 公演モード。幕を開けて時間が動いている所。
    await tapText(tester, '公演モードで始める');
    await tapText(tester, '幕を開けてスタート');
    await tester.pump(const Duration(seconds: 3));
    await shoot(tester, '03_show');

    // 5枚目: B組を普通の実演で回し、振り返りの画面。
    await tapText(tester, '次の組');
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tapText(tester, '次へ：B組のお題を引く');
    await tapText(tester, '役を配る');
    await drawAllRoles(tester);
    await tester.ensureVisible(find.text('エチュードを始める'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('エチュードを始める'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.text('終了する'));
    await tester.pumpAndSettle();
    await shoot(tester, '05_reflection');
  });
}
