import 'dart:async';

import 'package:neta_gacha/data/ad_service.dart';
import 'package:neta_gacha/data/purchase_repository.dart';
import 'package:neta_gacha/ui/gacha/gacha_fx.dart';

// flutter test はこのファイルを自動的に読み込み、testExecutable でこのディレクトリの
// 全テストをラップする。AdMob/UMP・StoreKit の実チャンネル呼び出しを単体テスト環境で
// 発火させないようにするための共通設定はここに一箇所だけ書けばよい。
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  AdService.disableForTests = true;
  PurchaseRepository.disableStoreForTests = true;
  GachaFxLibrary.disableForTests = true;
  await testMain();
}
