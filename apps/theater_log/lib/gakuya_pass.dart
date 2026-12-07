import 'dart:async';

import 'package:app_insights/app_insights.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 楽屋パス（非消費型の買い切り、¥980 の想定）。推しを何人でも・観劇費の内訳・当選の履歴・表の書き出し。
///
/// App Store Connect に同じ ID の商品を作るまでは「いまは購入できません」と出るだけで、
/// 記録・予定・通知・スタンプ・年のまとめは今までどおり使える。
const gakuyaPassProductId = 'theater_log.gakuya_pass';

/// 楽屋パスを売るかどうか（2026-12-07 オーナー判断「課金モードはまだ早い」で false）。
/// false の間は購入・復元・案内・鍵の印を出さず、楽屋パスの中身を全員に開ける。ストアにも問い合わせない
const kPurchasesEnabled = false;

/// テストで true の動きを確かめるための差し替え口。アプリの中では書き換えない
@visibleForTesting
bool? debugPurchasesEnabled;

bool get purchasesEnabled => debugPurchasesEnabled ?? kPurchasesEnabled;

enum PassOutcome { purchased, restored, pending, nothingToRestore, unavailable, productUnavailable, error }

/// 課金の状態。ストアが使えない環境（テスト・シミュレーター・商品の作成前）でも落ちない。
/// 買ったことは端末にも保存し、起動直後からストアを待たずに開ける
class GakuyaPass extends ChangeNotifier {
  GakuyaPass({InAppPurchase? iap}) : _iapOverride = iap;

  static const _ownedKey = 'gakuya_pass_owned_v1';
  static const _restoreTimeout = Duration(seconds: 8);

  final InAppPurchase? _iapOverride;
  // InAppPurchase.instance はプラグインの無いテスト環境で例外を出すため、使うときまで触らない
  InAppPurchase get _iap => _iapOverride ?? InAppPurchase.instance;

  StreamSubscription<List<PurchaseDetails>>? _subscription;
  bool _owned = false;
  bool _storeAvailable = false;
  bool _pending = false;
  ProductDetails? _product;
  Completer<void>? _restoreCompleter;

  /// 売っていない間は全員が持っている扱い
  bool get owned => !purchasesEnabled || _owned;
  bool get pending => _pending;

  /// ストアの価格（例「¥980」）。取れないうちは null
  String? get priceLabel => _product?.price;

  Future<void> init() async {
    if (!purchasesEnabled) return;
    try {
      _owned = (await SharedPreferences.getInstance()).getBool(_ownedKey) ?? false;
      notifyListeners();
    } catch (_) {}
    try {
      _storeAvailable = await _iap.isAvailable();
    } catch (_) {
      _storeAvailable = false;
    }
    if (!_storeAvailable) return;
    _subscription = _iap.purchaseStream.listen(
      _onPurchaseUpdated,
      onError: (_) {
        _pending = false;
        notifyListeners();
      },
    );
    await _loadProduct();
  }

  Future<void> _loadProduct() async {
    try {
      final response = await _iap.queryProductDetails({gakuyaPassProductId});
      if (response.productDetails.isNotEmpty) _product = response.productDetails.first;
      notifyListeners();
    } catch (error) {
      if (kDebugMode) debugPrint('StoreKit product query threw: $error');
    }
  }

  Future<PassOutcome> buy() async {
    if (_owned) return PassOutcome.purchased;
    if (!_storeAvailable) return PassOutcome.unavailable;
    if (_product == null) {
      await _loadProduct();
      if (_product == null) return PassOutcome.productUnavailable;
    }
    _pending = true;
    notifyListeners();
    AppInsights.logEvent('pass_buy_start');
    try {
      final started = await _iap.buyNonConsumable(purchaseParam: PurchaseParam(productDetails: _product!));
      if (!started) {
        _pending = false;
        notifyListeners();
        return PassOutcome.error;
      }
      return PassOutcome.pending;
    } catch (_) {
      _pending = false;
      notifyListeners();
      return PassOutcome.error;
    }
  }

  /// 購入の復元（審査で必須）
  Future<PassOutcome> restore() async {
    if (_owned) return PassOutcome.restored;
    if (!_storeAvailable) return PassOutcome.unavailable;
    if (_pending) return PassOutcome.pending;
    final completer = Completer<void>();
    _restoreCompleter = completer;
    _pending = true;
    notifyListeners();
    try {
      await _iap.restorePurchases();
      // 復元するものが無いと何も届かないことがあるので、上限を決めて待つ
      await completer.future.timeout(_restoreTimeout, onTimeout: () {});
      return _owned ? PassOutcome.restored : PassOutcome.nothingToRestore;
    } catch (_) {
      return PassOutcome.error;
    } finally {
      _restoreCompleter = null;
      _pending = false;
      notifyListeners();
    }
  }

  Future<void> _onPurchaseUpdated(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      switch (purchase.status) {
        case PurchaseStatus.pending:
          _pending = true;
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          if (purchase.productID == gakuyaPassProductId) {
            await _grant();
            AppInsights.logEvent(purchase.status == PurchaseStatus.purchased ? 'pass_purchased' : 'pass_restored');
          }
          _pending = false;
        case PurchaseStatus.error:
        case PurchaseStatus.canceled:
          _pending = false;
      }
      // 完了させないとストアが同じ購入を通知し続ける
      if (purchase.pendingCompletePurchase) await _iap.completePurchase(purchase);
    }
    final restore = _restoreCompleter;
    if (restore != null && !restore.isCompleted) restore.complete();
    notifyListeners();
  }

  Future<void> _grant() async {
    _owned = true;
    await (await SharedPreferences.getInstance()).setBool(_ownedKey, true);
  }

  @visibleForTesting
  Future<void> debugSetOwned(bool value) async {
    _owned = value;
    await (await SharedPreferences.getInstance()).setBool(_ownedKey, value);
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}

/// 画面から楽屋パスを読む入口。無いとき（単体の画面テストなど）は未購入として扱う（売っていない間は開ける）
class PassScope extends InheritedNotifier<GakuyaPass> {
  const PassScope({super.key, required GakuyaPass pass, required super.child}) : super(notifier: pass);

  static GakuyaPass? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<PassScope>()?.notifier;

  static bool owned(BuildContext context) => maybeOf(context)?.owned ?? !purchasesEnabled;
}
