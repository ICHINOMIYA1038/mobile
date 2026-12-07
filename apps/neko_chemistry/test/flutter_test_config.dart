import 'dart:async';

import 'package:neko_chemistry/data/ad_service.dart';

// flutter test はこのファイルで全テストを包む。AdMob/UMP の実チャンネルを単体テストで呼ばない。
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  AdService.disableForTests = true;
  await testMain();
}
