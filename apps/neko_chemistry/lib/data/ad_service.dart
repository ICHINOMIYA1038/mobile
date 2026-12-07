import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// 広告の設定・同意取得（UMP）・読み込み。
///
/// このアプリで広告を出してよいのは「今日の分」の結果画面と、用語集の一覧の下だけ。
/// 出題中・計算トレーナーの途中・初回（はじめの説明と最初の今日の分）には出さない。
class AdService {
  /// AdMob のテスト専用ユニットID。本番 ID が空の間はこちらが使われる。
  static const _testBannerIos = 'ca-app-pub-3940256099942544/2934735716';
  static const _testBannerAndroid = 'ca-app-pub-3940256099942544/6300978111';

  /// 本番のバナーID（AdMob で 2026-12-07 に発行）。Android は出していないのでテストIDのまま。
  static const _prodBannerIos = 'ca-app-pub-8691137965825158/8755777085';
  static const _prodBannerAndroid = '';

  static Future<void>? _initialization;

  /// widget テストでは true にして、AdMob/UMP の実チャンネルを呼ばない。
  /// `test/flutter_test_config.dart` で全テスト共通に設定している。
  @visibleForTesting
  static bool disableForTests = false;

  /// 読み込みに失敗したとき、待って読み直すか（テストではタイマーを残さないよう読み直さない）。
  static bool get retryOnFailure => !disableForTests;

  /// 動作の確かめで、本番の ID を使わずにテスト広告を出す（`--dart-define=TEST_ADS=true`）。
  static const _forceTestAds = bool.fromEnvironment('TEST_ADS');

  static String get bannerUnitId {
    if (Platform.isIOS) {
      return _prodBannerIos.isEmpty || _forceTestAds
          ? _testBannerIos
          : _prodBannerIos;
    }
    return _prodBannerAndroid.isEmpty ? _testBannerAndroid : _prodBannerAndroid;
  }

  /// EEA/UK 等での同意取得（UMP）と SDK 初期化。何度呼ばれても 1 回だけ実行される。
  static Future<void> ensureInitialized() {
    if (disableForTests) return _initialization ??= Future.value();
    return _initialization ??= _requestConsentThenInitialize();
  }

  static Future<void> _requestConsentThenInitialize() async {
    await _requestConsent();
    await MobileAds.instance.initialize();
  }

  static Future<void> _requestConsent() async {
    // タイムアウトは同意情報の取得だけに掛ける。フォームを読んでいる時間まで含めると
    // 10秒で打ち切られて canRequestAds が false のまま固定され、その画面では広告が出ない。
    final updated = Completer<bool>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () {
        if (!updated.isCompleted) updated.complete(true);
      },
      (_) {
        // 取得に失敗しても、広告なしでアプリは使える。
        if (!updated.isCompleted) updated.complete(false);
      },
    );
    final ok = await updated.future.timeout(
      const Duration(seconds: 10),
      onTimeout: () => false,
    );
    if (!ok) return;
    if (await ConsentInformation.instance.isConsentFormAvailable()) {
      await _loadAndShowConsentForm();
    }
  }

  static Future<void> _loadAndShowConsentForm() {
    final completer = Completer<void>();
    ConsentForm.loadAndShowConsentFormIfRequired((_) => completer.complete());
    return completer.future;
  }

  /// 同意が必要な地域で未取得のままなら、広告を出さない。
  static Future<bool> canRequestAds() {
    if (disableForTests) return Future.value(false);
    return ConsentInformation.instance.canRequestAds();
  }

  /// 設定画面に「広告のプライバシー設定」を出す必要があるか（EEA/UK など）。
  static Future<bool> isPrivacyOptionsRequired() async {
    if (disableForTests) return false;
    await ensureInitialized();
    final status = await ConsentInformation.instance
        .getPrivacyOptionsRequirementStatus();
    return status == PrivacyOptionsRequirementStatus.required;
  }

  static Future<void> showPrivacyOptionsForm() {
    if (disableForTests) return Future.value();
    final completer = Completer<void>();
    ConsentForm.showPrivacyOptionsForm((_) => completer.complete());
    return completer.future;
  }

  /// バナーを読み込む。失敗しても null を返すだけで、画面は通常どおり出る。
  Future<BannerAd?> loadBanner({required int width}) async {
    if (kIsWeb) return null;
    if (!Platform.isIOS && !Platform.isAndroid) return null;

    await ensureInitialized();
    if (!(await canRequestAds())) return null;

    final size =
        await AdSize.getLargeAnchoredAdaptiveBannerAdSizeWithOrientation(
          Orientation.portrait,
          width,
        );
    if (size == null) return null;

    final completer = Completer<BannerAd?>();
    final banner = BannerAd(
      adUnitId: bannerUnitId,
      size: size,
      // 常に非パーソナライズ広告にする（ATT の許可ダイアログを出さず、広告IDで追跡しない）。
      request: const AdRequest(nonPersonalizedAds: true),
      listener: BannerAdListener(
        onAdLoaded: (ad) => completer.complete(ad as BannerAd),
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          completer.complete(null);
        },
      ),
    );

    try {
      await banner.load();
    } catch (_) {
      banner.dispose();
      return null;
    }
    return completer.future;
  }
}
