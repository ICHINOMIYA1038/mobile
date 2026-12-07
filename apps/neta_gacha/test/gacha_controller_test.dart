import 'package:flutter_test/flutter_test.dart';
import 'package:neta_gacha/data/ng_settings_repository.dart';
import 'package:neta_gacha/data/prompt_repository.dart';
import 'package:neta_gacha/data/situations.dart';
import 'package:neta_gacha/data/talked_repository.dart';
import 'package:neta_gacha/logic/gacha_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GachaController.resetInterstitialPacing();
  });

  test('直近に出したお題は繰り返さない(履歴の上限まで)', () async {
    final controller = GachaController(situationId: 'opening');
    await controller.load();
    final seen = <String>[];
    for (var i = 0; i < 50; i++) {
      expect(await controller.draw(), isTrue);
      seen.add(controller.currentPrompt!.id);
    }
    expect(seen.toSet().length, seen.length, reason: '50回以内で同じお題が出た');
  });

  test('表示しないテーマのお題はプールから外れる', () async {
    final before = GachaController(situationId: 'regular');
    await before.load();
    await NgSettingsRepository().toggleTag('religion');
    final after = GachaController(situationId: 'regular');
    await after.load();
    expect(after.poolSize, lessThan(before.poolSize));
  });

  test('すべての場面のお題が読める（使い回しの refs も含む）', () async {
    final repo = PromptRepository();
    for (final s in kSituations) {
      final prompts = await repo.loadForSituation(s.id);
      expect(prompts.length, greaterThanOrEqualTo(20), reason: s.id);
      expect(prompts.map((p) => p.id).toSet().length, prompts.length);
    }
    final closing = await repo.loadForSituation('closing');
    expect(closing.any((p) => p.id == 'endurance-138'), isTrue);
  });

  test('「話した」を付けたお題は残り数から減り、次からは出ない', () async {
    final controller = GachaController(situationId: 'closing');
    await controller.load();
    final total = controller.poolSize;
    expect(controller.remainingCount, total);

    await controller.draw();
    final first = controller.currentPrompt!;
    expect(await controller.toggleTalked(), isTrue);
    expect(controller.currentIsTalked, isTrue);
    expect(controller.remainingCount, total - 1);
    expect(controller.todayTalked.single.id, first.id);

    // 端末に残る。
    final stored = await TalkedRepository().load();
    expect(stored.containsKey(first.id), isTrue);

    // 履歴を消しても、話したお題は（話していないお題がある限り）出ない。
    for (var i = 0; i < total - 1; i++) {
      await controller.draw();
      expect(controller.currentPrompt!.id, isNot(first.id));
    }

    // もう一度押すと外れる。
    await controller.draw();
    final again = controller.currentPrompt!;
    await controller.toggleTalked();
    expect(await controller.toggleTalked(), isFalse);
    expect(controller.todayTalked.any((e) => e.id == again.id), isFalse);
  });

  test('ぜんぶ話し終えても抽選は止まらない', () async {
    final controller = GachaController(situationId: 'closing');
    await controller.load();
    for (var i = 0; i < controller.poolSize; i++) {
      await controller.draw();
      if (!controller.currentIsTalked) await controller.toggleTalked();
    }
    expect(controller.remainingCount, 0);
    expect(await controller.draw(), isTrue);
  });

  test('配信モードの抽選では全画面広告の番が来ない。閉じたときに 1 回まで', () async {
    var now = DateTime(2026, 12, 7, 20);
    final controller = GachaController(
      situationId: 'opening',
      clock: () => now,
    );
    await controller.load();
    controller.takeInterstitialDue();
    controller.takeLiveCloseInterstitial();
    for (var i = 0; i < 12; i++) {
      await controller.draw(live: true);
      now = now.add(const Duration(seconds: 10));
      expect(controller.takeInterstitialDue(), isFalse);
    }
    expect(controller.takeLiveCloseInterstitial(), isTrue);
    expect(controller.takeLiveCloseInterstitial(), isFalse);
  });

  test('全画面広告は 5 回ごと、かつ前回から 60 秒以上あいたときだけ', () async {
    var now = DateTime(2026, 12, 7, 20);
    final controller = GachaController(
      situationId: 'opening',
      clock: () => now,
    );
    await controller.load();

    Future<bool> drawAfter(int seconds) async {
      now = now.add(Duration(seconds: seconds));
      await controller.draw();
      return controller.takeInterstitialDue();
    }

    // 最初に引いてから 5 回目でも、60 秒たっていなければ出さない。
    expect(await drawAfter(0), isFalse);
    for (var i = 0; i < 3; i++) {
      expect(await drawAfter(5), isFalse);
    }
    expect(await drawAfter(5), isFalse, reason: '5 回目だが 20 秒しかたっていない');
    expect(await drawAfter(5), isFalse);
    // 60 秒をこえた次の抽選で出す。
    expect(await drawAfter(40), isTrue);
    // 出したあとは数え直し。5 回引いても 60 秒たつまで出さない。
    for (var i = 0; i < 5; i++) {
      expect(await drawAfter(3), isFalse);
    }
    expect(await drawAfter(60), isTrue);
  });
}
