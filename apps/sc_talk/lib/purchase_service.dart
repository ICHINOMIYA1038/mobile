import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import 'config.dart';

class PurchaseCancelledException implements Exception {}

/// RevenueCat。app_user_id にはバックエンドの匿名ユーザーIDをそのまま使う。
/// これで Webhook がどの匿名ユーザーの購入か判別できる。
class PurchaseService {
  PurchaseService._();
  static bool _configured = false;
  static bool get isAvailable => AppConfig.revenueCatPublicApiKey.isNotEmpty;

  static Future<void> ensureConfigured(String appUserId) async {
    if (!isAvailable) return;
    if (_configured) {
      await Purchases.logIn(appUserId);
      return;
    }
    await Purchases.configure(
      PurchasesConfiguration(AppConfig.revenueCatPublicApiKey)..appUserID = appUserId,
    );
    _configured = true;
  }

  @visibleForTesting
  static Future<Offerings?> Function()? offeringsForTest;

  static Future<Offerings?> offerings(String appUserId) async {
    if (offeringsForTest != null) return offeringsForTest!();
    if (!isAvailable) return null;
    await ensureConfigured(appUserId);
    return Purchases.getOfferings();
  }

  static Future<void> purchase(String appUserId, Package package) async {
    await ensureConfigured(appUserId);
    try {
      await Purchases.purchase(PurchaseParams.package(package));
    } on PlatformException catch (e) {
      if (PurchasesErrorHelper.getErrorCode(e) == PurchasesErrorCode.purchaseCancelledError) {
        throw PurchaseCancelledException();
      }
      rethrow;
    }
  }

  @visibleForTesting
  static Future<bool> Function(String productId)? introEligibleForTest;

  /// その商品の導入オファー（無料体験）をこの人が使えるか。分からないとき（unknown）は使えない扱いにする
  /// （使えない人に「無料」と見せると、押したら請求されることになるため）
  static Future<bool> introEligible(String appUserId, String productId) async {
    if (introEligibleForTest != null) return introEligibleForTest!(productId);
    if (!isAvailable) return false;
    await ensureConfigured(appUserId);
    final m = await Purchases.checkTrialOrIntroductoryPriceEligibility([productId]);
    return m[productId]?.status == IntroEligibilityStatus.introEligibilityStatusEligible;
  }

  /// Guideline 3.1.1: 明示的な「購入を復元」ボタンからのみ呼ぶ。
  static Future<CustomerInfo?> restore(String appUserId) async {
    if (!isAvailable) return null;
    await ensureConfigured(appUserId);
    return Purchases.restorePurchases();
  }
}

/// 無料体験の長さの表示（「7日間」など）。無料でない・長さが分からないときは null
String? freeTrialLength(IntroductoryPrice? p) {
  if (p == null || p.price != 0) return null;
  final n = p.periodNumberOfUnits * (p.cycles < 1 ? 1 : p.cycles);
  if (n < 1) return null;
  return switch (p.periodUnit) {
    PeriodUnit.day => '$n日間',
    PeriodUnit.week => '${n * 7}日間',
    PeriodUnit.month => '$nか月',
    PeriodUnit.year => '$n年',
    PeriodUnit.unknown => null,
  };
}
