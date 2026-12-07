import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'inspection_repository.dart';

/// 内見パック(買い切り・非消耗型)。物件の比較(3 件以上)と内見レポートの PDF が使える。
/// App Store Connect に同じ ID で商品を作ること。商品が無くても、アプリは無料の範囲で動く。
const viewingPackProductId = 'sound_shield.viewing_pack';

/// 内見パックが無くても並べて比べられる件数。
const freeCompareLimit = 2;

/// 内見パックを売るかどうか（2026-12-07 オーナー判断「課金モードはまだ早い」で false）。
/// false の間は購入・復元・案内・鍵の印を出さず、比較（3 件目以降）と PDF を全員に開ける。
/// ストアにも問い合わせない。
const kPurchasesEnabled = false;

/// テストで true の動きを確かめるための差し替え口。アプリの中では書き換えない。
@visibleForTesting
bool? debugPurchasesEnabled;

bool get purchasesEnabled => debugPurchasesEnabled ?? kPurchasesEnabled;

enum PackOutcome {
  purchased,
  restored,
  cancelled,
  pending,
  nothingToRestore,
  unavailable,
  productUnavailable,
  error,
}

/// 内見パックの持ち主かどうか。
///
/// 1.2 より前から使っている人(診断か対策の記録が端末にある人)は、比較と PDF が無料だった
/// ので、そのまま使えるようにする([grandfatherIfNeeded])。判定は最初の 1 回だけで、
/// その後に記録を消しても取り消さない。
class ViewingPack extends ChangeNotifier {
  ViewingPack({InAppPurchase Function()? iap, this.storeEnabled = true})
    : _iapFactory = iap ?? (() => InAppPurchase.instance);

  /// ストアにつながない(テスト・プレビュー用)。
  ViewingPack.offline() : this(storeEnabled: false);

  static const ownedKey = 'viewing_pack_owned_v1';
  static const legacyKey = 'viewing_pack_legacy_user_v1';
  static const legacyCheckedKey = 'viewing_pack_legacy_checked_v1';

  /// 復元できる購入が無いと StoreKit は何も返さないことがある。この時間で打ち切る。
  static const _restoreTimeout = Duration(seconds: 8);

  final bool storeEnabled;
  final InAppPurchase Function() _iapFactory;
  InAppPurchase? _iap;
  StreamSubscription<List<PurchaseDetails>>? _subscription;

  bool _owned = false;
  bool _legacy = false;
  bool _storeAvailable = false;
  bool _busy = false;
  ProductDetails? _product;
  Completer<void>? _restoreCompleter;

  /// 比較(3 件以上)と PDF が使えるか。売っていない間は全員が使える。
  bool get unlocked => !purchasesEnabled || _owned || _legacy;
  bool get owned => _owned;

  /// 以前から使っていて無料のまま残した人。
  bool get legacyUser => _legacy;
  bool get busy => _busy;
  bool get storeAvailable => _storeAvailable;

  /// ストアの価格(例「¥800」)。取れなければ null。
  String? get priceLabel => _product?.price;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    // grandfatherIfNeeded と同時に走っても、先に立てた印を消さない。
    _owned = _owned || (prefs.getBool(ownedKey) ?? false);
    _legacy = _legacy || (prefs.getBool(legacyKey) ?? false);
    notifyListeners();
    if (!storeEnabled || !purchasesEnabled) return;

    try {
      final iap = _iapFactory();
      _storeAvailable = await iap.isAvailable();
      _iap = iap;
    } catch (_) {
      _storeAvailable = false;
    }
    if (!_storeAvailable) return;

    _subscription = _iap!.purchaseStream.listen(
      _onPurchases,
      onError: (_) {
        _busy = false;
        notifyListeners();
      },
    );
    await _loadProduct();
  }

  /// 起動して保存データを読んだ直後に 1 回だけ呼ぶ。[hadData] はこの版の前からの記録があるか。
  Future<void> grandfatherIfNeeded({required bool hadData}) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(legacyCheckedKey) ?? false) return;
    await prefs.setBool(legacyCheckedKey, true);
    if (!hadData) return;
    _legacy = true;
    await prefs.setBool(legacyKey, true);
    notifyListeners();
  }

  /// 課金を出さない間([kPurchasesEnabled] が false)に診断か対策の記録を作った人にも、
  /// 前から使っている人と同じ印を付ける。のちに売り始めても、比較と PDF は無料のまま。
  Future<void> markFreePeriodUserIfNeeded({required bool hasData}) async {
    if (purchasesEnabled || !hasData || _legacy) return;
    _legacy = true;
    await (await SharedPreferences.getInstance()).setBool(legacyKey, true);
    notifyListeners();
  }

  /// 起動時に読み終えた記録で判定し、その後に記録が増えたときも印を付ける。
  Future<void> followRecords(InspectionRepository inspections) async {
    bool hasData() =>
        inspections.inspections.isNotEmpty || inspections.records.isNotEmpty;
    await grandfatherIfNeeded(hadData: hasData());
    await markFreePeriodUserIfNeeded(hasData: hasData());
    inspections.addListener(
      () => markFreePeriodUserIfNeeded(hasData: hasData()),
    );
  }

  Future<void> _loadProduct() async {
    try {
      final response = await _iap!.queryProductDetails({viewingPackProductId});
      if (response.productDetails.isNotEmpty) {
        _product = response.productDetails.first;
      }
      if (kDebugMode && response.notFoundIDs.isNotEmpty) {
        debugPrint(
          'StoreKit product not found: ${response.notFoundIDs.join(', ')}',
        );
      }
      notifyListeners();
    } catch (error) {
      // 価格が出せないだけ。無料の範囲はそのまま使える。
      if (kDebugMode) debugPrint('StoreKit product query threw: $error');
    }
  }

  Future<PackOutcome> buy() async {
    if (unlocked) return PackOutcome.purchased;
    if (!_storeAvailable || _iap == null) return PackOutcome.unavailable;
    if (_product == null) {
      await _loadProduct();
      if (_product == null) return PackOutcome.productUnavailable;
    }
    _busy = true;
    notifyListeners();
    try {
      final started = await _iap!.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: _product!),
      );
      if (!started) {
        _busy = false;
        notifyListeners();
        return PackOutcome.error;
      }
      return PackOutcome.pending;
    } catch (_) {
      _busy = false;
      notifyListeners();
      return PackOutcome.error;
    }
  }

  Future<PackOutcome> restore() async {
    if (_owned) return PackOutcome.restored;
    if (!_storeAvailable || _iap == null) return PackOutcome.unavailable;
    if (_busy) return PackOutcome.pending;
    final completer = Completer<void>();
    _restoreCompleter = completer;
    _busy = true;
    notifyListeners();
    try {
      await _iap!.restorePurchases();
      await completer.future.timeout(_restoreTimeout, onTimeout: () {});
      return _owned ? PackOutcome.restored : PackOutcome.nothingToRestore;
    } catch (_) {
      return PackOutcome.error;
    } finally {
      _restoreCompleter = null;
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> _onPurchases(List<PurchaseDetails> purchases) async {
    for (final p in purchases) {
      switch (p.status) {
        case PurchaseStatus.pending:
          _busy = true;
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          if (p.productID == viewingPackProductId) await _grant();
          _busy = false;
        case PurchaseStatus.error:
        case PurchaseStatus.canceled:
          _busy = false;
      }
      // 完了させないとストアが同じ購入を通知し続ける。
      if (p.pendingCompletePurchase) await _iap?.completePurchase(p);
    }
    final restore = _restoreCompleter;
    if (restore != null && !restore.isCompleted) restore.complete();
    notifyListeners();
  }

  Future<void> _grant() async {
    _owned = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(ownedKey, true);
  }

  @visibleForTesting
  Future<void> debugSetOwned(bool value) async {
    _owned = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(ownedKey, value);
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
