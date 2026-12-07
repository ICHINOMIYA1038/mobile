import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Pro（¥480 の買い切り）。計算トレーナーの全問と、出し直しの全単元。
///
/// 非消費型（non-consumable）のため、購入は一度きりで、機種変更後は復元で戻せる。
/// App Store Connect 側にも同じ ID で商品を登録する（未登録でもアプリは壊れない）。
const proProductId = 'neko_chemistry.pro';

/// Pro（買い切り）を売るかどうか（2026-12-07 オーナー判断「課金モードはまだ早い」で false）。
/// false の間は購入・復元・Pro の案内・「3 問無料」を出さず、計算トレーナー全問と
/// 全単元からの出し直しを全員に開ける。ストアにも問い合わせない。
const kPurchasesEnabled = false;

/// テストで true の動きを確かめるための差し替え口。アプリの中では書き換えない。
@visibleForTesting
bool? debugPurchasesEnabled;

bool get purchasesEnabled => debugPurchasesEnabled ?? kPurchasesEnabled;

/// 購入処理の結果。UI はこれを見てメッセージを出し分ける。
enum PurchaseOutcome {
  purchased,
  restored,
  cancelled,
  pending,

  /// 復元を実行したが、このアカウントに復元できる購入が無かった。
  nothingToRestore,
  unavailable,
  productUnavailable,
  error,
}

/// 課金の状態管理。
///
/// ストアが使えない環境（テスト・シミュレータ・審査前）でも落ちないことを最優先にしている。
/// 購入済みフラグは端末にも保存し、起動直後からストア通信を待たずに Pro を使えるようにする。
class PurchaseRepository extends ChangeNotifier {
  PurchaseRepository({InAppPurchase? iap}) : _iapOverride = iap;

  static const _proKey = 'pro_unlocked_v1';

  final InAppPurchase? _iapOverride;

  /// テストでは差し込んだものを使う。本番の instance は init で初めて触る。
  InAppPurchase get _iap => _iapOverride ?? InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _subscription;

  bool _isPro = false;
  bool _storeAvailable = false;
  bool _purchasePending = false;
  ProductDetails? _product;

  /// 復元の結果待ち。purchaseStream から何か届いたら完了させる。
  Completer<void>? _restoreCompleter;

  /// 復元できる購入が無いとき、StoreKit は何も通知しないことがある。
  /// この時間待って何も来なければ「復元対象なし」とみなす。
  static const _restoreTimeout = Duration(seconds: 8);

  /// Pro を持っているか。売っていない間は全員が持っている扱い。
  bool get isPro => !purchasesEnabled || _isPro;

  bool get storeAvailable => _storeAvailable;
  bool get purchasePending => _purchasePending;

  /// ストアから取得した価格（例「¥480」）。取得前は null。
  String? get priceLabel => _product?.price;

  Future<void> init() async {
    if (!purchasesEnabled) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _isPro = prefs.getBool(_proKey) ?? false;
    } catch (_) {}
    notifyListeners();

    // ストアが無い環境（テスト等）ではここで静かに終わる。無料の範囲はそのまま使える。
    try {
      _storeAvailable = await _iap.isAvailable();
    } catch (_) {
      _storeAvailable = false;
    }
    if (!_storeAvailable) return;

    _subscription = _iap.purchaseStream.listen(
      _onPurchaseUpdated,
      onError: (_) {
        _purchasePending = false;
        notifyListeners();
      },
    );

    await _loadProduct();
  }

  Future<void> _loadProduct() async {
    try {
      final response = await _iap.queryProductDetails({proProductId});
      if (response.productDetails.isNotEmpty) {
        _product = response.productDetails.first;
      }
      if (kDebugMode && response.notFoundIDs.isNotEmpty) {
        debugPrint(
          'StoreKit product not found: ${response.notFoundIDs.join(', ')}',
        );
      }
      if (kDebugMode && response.error != null) {
        debugPrint('StoreKit product query failed: ${response.error}');
      }
      notifyListeners();
    } catch (error) {
      if (kDebugMode) debugPrint('StoreKit product query threw: $error');
      // 価格が出せないだけなので、アプリは通常どおり動かす。
    }
  }

  /// Pro を購入する。完了は purchaseStream 経由で通知される。
  Future<PurchaseOutcome> buyPro() async {
    if (_isPro) return PurchaseOutcome.purchased;
    if (!_storeAvailable) return PurchaseOutcome.unavailable;

    final product = _product;
    if (product == null) {
      await _loadProduct();
      // StoreKit は利用できているため、端末非対応ではない。商品が App Store
      // Connect で未提出・未承認の場合もここに来るので、別の結果として扱う。
      if (_product == null) return PurchaseOutcome.productUnavailable;
    }

    _purchasePending = true;
    notifyListeners();

    try {
      final started = await _iap.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: _product!),
      );
      if (!started) {
        _purchasePending = false;
        notifyListeners();
        return PurchaseOutcome.error;
      }
      return PurchaseOutcome.pending;
    } catch (_) {
      _purchasePending = false;
      notifyListeners();
      return PurchaseOutcome.error;
    }
  }

  /// 購入の復元。App Store の審査では「復元できること」が必須要件。
  Future<PurchaseOutcome> restore() async {
    if (_isPro) return PurchaseOutcome.restored;
    if (!_storeAvailable) return PurchaseOutcome.unavailable;
    if (_purchasePending) return PurchaseOutcome.pending;

    final completer = Completer<void>();
    _restoreCompleter = completer;
    _purchasePending = true;
    notifyListeners();
    try {
      await _iap.restorePurchases();
      // 復元対象が無いと purchaseStream には何も流れてこないため、
      // 「確認しています」のまま終わらないように上限を設けて待つ。
      await completer.future.timeout(_restoreTimeout, onTimeout: () {});
      return _isPro
          ? PurchaseOutcome.restored
          : PurchaseOutcome.nothingToRestore;
    } catch (_) {
      return PurchaseOutcome.error;
    } finally {
      _restoreCompleter = null;
      _purchasePending = false;
      notifyListeners();
    }
  }

  Future<void> _onPurchaseUpdated(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      switch (purchase.status) {
        case PurchaseStatus.pending:
          _purchasePending = true;

        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          if (purchase.productID == proProductId) {
            await _grantPro();
          }
          _purchasePending = false;

        case PurchaseStatus.error:
        case PurchaseStatus.canceled:
          _purchasePending = false;
      }

      // 保留のままにするとストアが購入を再通知し続けるため、必ず完了させる。
      if (purchase.pendingCompletePurchase) {
        await _iap.completePurchase(purchase);
      }
    }
    final restore = _restoreCompleter;
    if (restore != null && !restore.isCompleted) restore.complete();
    notifyListeners();
  }

  Future<void> _grantPro() async {
    _isPro = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_proKey, true);
  }

  /// テスト・デバッグ用。購入状態を直接切り替える。
  @visibleForTesting
  Future<void> debugSetPro(bool value) async {
    _isPro = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_proKey, value);
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
