import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 広告を出してよい画面を固定する。診断の結果と比較の画面だけ。計測中・内見の途中には出さない。
/// テスト環境では AdMob が動かず「出ない」が常に真になるため、ソースで確かめる。
void main() {
  test('AdBannerSlot を置いているのは決めた画面だけ', () {
    final used = <String>{};
    for (final f in Directory(
      'lib/ui/screens',
    ).listSync(recursive: true).whereType<File>()) {
      if (f.path.endsWith('.dart') &&
          f.readAsStringSync().contains('AdBannerSlot(')) {
        used.add(f.uri.pathSegments.last);
      }
    }
    expect(used, {
      'inspection_list_screen.dart',
      'inspection_result_screen.dart',
    });
  });

  test('途中の画面は広告を参照していない', () {
    for (final name in [
      'measuring_screen.dart',
      'inspection_flow_screen.dart',
      'calibration_screen.dart',
      'ar_map_screen.dart',
      'before_after_screen.dart',
      'meter_screen.dart',
    ]) {
      final source = File('lib/ui/screens/$name').readAsStringSync();
      expect(source.contains('AdBannerSlot'), isFalse, reason: name);
      expect(source.contains('google_mobile_ads'), isFalse, reason: name);
    }
  });

  test('割り込み広告（全画面・リワード・起動時）を使っていない', () {
    final banned = ['InterstitialAd', 'RewardedAd', 'AppOpenAd'];
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));
    for (final file in files) {
      final source = file.readAsStringSync();
      for (final type in banned) {
        expect(
          source.contains(type),
          isFalse,
          reason: '${file.path} が $type を使っています',
        );
      }
    }
  });

  test('本番IDの定数にテストIDが入っていない・アプリIDが Info.plist にある', () {
    final source = File('lib/data/ad_service.dart').readAsStringSync();
    final prodIos = RegExp(
      r"_prodBannerIos = '([^']*)'",
    ).firstMatch(source)!.group(1)!;
    expect(prodIos, startsWith('ca-app-pub-'));
    expect(prodIos, isNot(contains('3940256099942544')));
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    expect(plist, contains('GADApplicationIdentifier'));
    expect(plist, isNot(contains('3940256099942544')));
    expect(plist, contains('SKAdNetworkItems'));
  });
}
