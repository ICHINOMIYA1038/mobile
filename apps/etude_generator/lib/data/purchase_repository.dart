import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 広告なし＋上級の縛りの買い切り（非消費型、¥300 の想定）。
///
/// App Store Connect に同じ ID の商品を作るまでは「購入できません」と出るだけで、
/// アプリのほかの動きは変わらない。
const removeAdsProductId = 'etude_generator.remove_ads';

/// 買い切りを売るかどうか（2026-12-07 オーナー判断「課金モードはまだ早い」で false）。
/// false の間は購入・復元・「広告を消す」・鍵の印を出さず、上級の縛りを全員に開ける。
/// 広告はこれまでどおり出し、ストアにも問い合わせない。
const kPurchasesEnabled = false;

/// テストで true の動きを確かめるための差し替え口。アプリの中では書き換えない。
@visibleForTesting
bool? debugPurchasesEnabled;

bool get purchasesEnabled => debugPurchasesEnabled ?? kPurchasesEnabled;

enum PurchaseOutcome {
  purchased,
  restored,
  cancelled,
  pending,
  nothingToRestore,
  unavailable,
  productUnavailable,
  error,
}

/// 課金の状態。ストアが使えない環境（テスト・シミュレーター・商品の作成前）でも落ちない。
/// 購入済みは端末にも保存し、起動直後からストアを待たずに広告を消す。
class PurchaseRepository extends ChangeNotifier {
  PurchaseRepository({InAppPurchase? iap}) : _iapOverride = iap;

  static const _adsRemovedKey = 'etude_ads_removed_v1';
  static const _restoreTimeout = Duration(seconds: 8);

  final InAppPurchase? _iapOverride;
  // InAppPurchase.instance はプラグインの無いテスト環境で例外を出すため、使うときまで触らない。
  InAppPurchase get _iap => _iapOverride ?? InAppPurchase.instance;

  StreamSubscription<List<PurchaseDetails>>? _subscription;
  bool _adsRemoved = false;
  bool _storeAvailable = false;
  bool _pending = false;
  ProductDetails? _product;
  Completer<void>? _restoreCompleter;

  /// true の間は広告を読み込まない。売っていない間は常に false（広告は出す）。
  bool get adsRemoved => purchasesEnabled && _adsRemoved;

  /// 上級の縛りを使えるか。売っていない間は全員が使える。
  bool get advancedUnlocked => !purchasesEnabled || _adsRemoved;
  bool get pending => _pending;

  /// ストアの価格表示（例「¥300」）。取れないうちは null。
  String? get priceLabel => _product?.price;

  Future<void> init() async {
    if (!purchasesEnabled) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _adsRemoved = prefs.getBool(_adsRemovedKey) ?? false;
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
      final response = await _iap.queryProductDetails({removeAdsProductId});
      if (response.productDetails.isNotEmpty) {
        _product = response.productDetails.first;
      }
      if (kDebugMode && response.notFoundIDs.isNotEmpty) {
        debugPrint('StoreKit product not found: ${response.notFoundIDs}');
      }
      notifyListeners();
    } catch (error) {
      if (kDebugMode) debugPrint('StoreKit product query threw: $error');
    }
  }

  Future<PurchaseOutcome> buy() async {
    if (_adsRemoved) return PurchaseOutcome.purchased;
    if (!_storeAvailable) return PurchaseOutcome.unavailable;
    if (_product == null) {
      await _loadProduct();
      if (_product == null) return PurchaseOutcome.productUnavailable;
    }
    _pending = true;
    notifyListeners();
    try {
      final started = await _iap.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: _product!),
      );
      if (!started) {
        _pending = false;
        notifyListeners();
        return PurchaseOutcome.error;
      }
      return PurchaseOutcome.pending;
    } catch (_) {
      _pending = false;
      notifyListeners();
      return PurchaseOutcome.error;
    }
  }

  /// 購入の復元（審査で必須）。
  Future<PurchaseOutcome> restore() async {
    if (_adsRemoved) return PurchaseOutcome.restored;
    if (!_storeAvailable) return PurchaseOutcome.unavailable;
    if (_pending) return PurchaseOutcome.pending;

    final completer = Completer<void>();
    _restoreCompleter = completer;
    _pending = true;
    notifyListeners();
    try {
      await _iap.restorePurchases();
      // 復元するものが無いと何も届かないことがあるので、上限を決めて待つ。
      await completer.future.timeout(_restoreTimeout, onTimeout: () {});
      return _adsRemoved
          ? PurchaseOutcome.restored
          : PurchaseOutcome.nothingToRestore;
    } catch (_) {
      return PurchaseOutcome.error;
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
          if (purchase.productID == removeAdsProductId) await _grant();
          _pending = false;
        case PurchaseStatus.error:
        case PurchaseStatus.canceled:
          _pending = false;
      }
      // 完了させないとストアが同じ購入を通知し続ける。
      if (purchase.pendingCompletePurchase) {
        await _iap.completePurchase(purchase);
      }
    }
    final restore = _restoreCompleter;
    if (restore != null && !restore.isCompleted) restore.complete();
    notifyListeners();
  }

  Future<void> _grant() async {
    _adsRemoved = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_adsRemovedKey, true);
  }

  @visibleForTesting
  Future<void> debugSetAdsRemoved(bool value) async {
    _adsRemoved = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_adsRemovedKey, value);
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}

/// 画面から購入状態を読むための入口。無いとき（単体の画面テストなど）は未購入として扱う。
class PurchaseScope extends InheritedNotifier<PurchaseRepository> {
  const PurchaseScope({
    super.key,
    required PurchaseRepository repository,
    required super.child,
  }) : super(notifier: repository);

  static PurchaseRepository? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PurchaseScope>()?.notifier;

  static bool adsRemoved(BuildContext context) =>
      maybeOf(context)?.adsRemoved ?? false;

  static bool advancedUnlocked(BuildContext context) =>
      maybeOf(context)?.advancedUnlocked ?? !purchasesEnabled;
}
