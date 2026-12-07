import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
// Orientation を使うため widgets も取る。
import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// 広告の設定と読み込み。
///
/// **このアプリで広告を出してよいのは結果画面だけ**。
/// 競合の最大の不満が「広告が邪魔で集中できない」であり、
/// 出題中・解説中に広告を出した時点でこのアプリの存在理由が消える。
/// バナーを増やしたくなったら、まずその前提を疑うこと。
class AdService {
  AdService({this.isEnabled = true});

  /// 広告削除を購入済みなら false。以後 AdService は一切の広告を読み込まない。
  final bool isEnabled;

  /// AdMob のテスト専用ユニットID。
  /// **本番リリース前に、必ず AdMob で発行した実IDへ差し替えること。**
  /// テストIDのまま公開すると収益が発生せず、実IDでテストするとポリシー違反になる。
  static const _testBannerIos = 'ca-app-pub-3940256099942544/2934735716';
  static const _testBannerAndroid = 'ca-app-pub-3940256099942544/6300978111';

  /// 本番のバナーID。空文字の間はテストIDが使われる。
  /// AdMob（アプリ「シンプルに学ぶ宅建」/広告ユニット「結果画面バナー」）で発行済み。
  static const _prodBannerIos = 'ca-app-pub-8691137965825158/6343377604';
  static const _prodBannerAndroid = 'ca-app-pub-8691137965825158/2819065567';

  static Future<void>? _initialization;

  /// widget テストでは true にして、AdMob/UMP の実チャンネルを呼ばない。
  /// `test/flutter_test_config.dart` で全テスト共通に設定している。
  @visibleForTesting
  static bool disableForTests = false;

  /// 読み込みに失敗したとき、待って読み直すか（テストではタイマーを残さないよう読み直さない）。
  static bool get retryOnFailure => !disableForTests;

  /// 実IDが未設定ならテストIDを返す。差し替え忘れても事故らないようにするため。
  static String get bannerUnitId {
    if (Platform.isIOS) {
      return _prodBannerIos.isEmpty ? _testBannerIos : _prodBannerIos;
    }
    return _prodBannerAndroid.isEmpty ? _testBannerAndroid : _prodBannerAndroid;
  }

  /// 実IDが入っているか。false ならテスト広告が表示される。
  static bool get isUsingTestAds =>
      Platform.isIOS ? _prodBannerIos.isEmpty : _prodBannerAndroid.isEmpty;

  /// EEA/UK 等での同意取得（UMP）と SDK 初期化。何度呼ばれても 1 回だけ実行される。
  /// 広告を出さない場合は呼ばない（＝SDKを起動しない）。
  static Future<void> ensureInitialized() {
    if (disableForTests) return _initialization ??= Future.value();
    return _initialization ??= _requestConsentThenInitialize();
  }

  static Future<void> _requestConsentThenInitialize() async {
    try {
      await _requestConsent();
      await MobileAds.instance.initialize();
    } catch (_) {
      // 初期化に失敗しても広告が出ないだけ。次に結果画面を開いたときにやり直す。
      // ここで投げると未捕捉の非同期例外として Crashlytics に「クラッシュ」で記録される。
      _initialization = null;
    }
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
        // 取得に失敗しても、広告なしで学習は続けられる。
        if (!updated.isCompleted) updated.complete(false);
      },
    );
    final ok = await updated.future.timeout(
      const Duration(seconds: 10),
      onTimeout: () => false,
    );
    if (!ok) return;
    if (await ConsentInformation.instance.isConsentFormAvailable()) {
      final shown = Completer<void>();
      ConsentForm.loadAndShowConsentFormIfRequired((_) => shown.complete());
      await shown.future;
    }
  }

  /// 同意が必要な地域で未取得のままなら、広告を出さない。
  static Future<bool> canRequestAds() {
    if (disableForTests) return Future.value(false);
    return ConsentInformation.instance.canRequestAds();
  }

  /// 「広告のプライバシー設定」を出す必要があるか（EEA/UK など）。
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

  /// 結果画面用のバナーを読み込む。失敗しても null を返すだけで、画面は通常どおり出る。
  Future<BannerAd?> loadResultBanner({required int width}) async {
    if (!isEnabled) return null;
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
      // 常に非パーソナライズ広告にする。
      // これにより iOS のトラッキング許可ダイアログ（ATT）を出す必要がなくなり、
      // 端末の広告IDを追跡目的で使わずに済む。データを外に出さないという方針と揃える。
      // 収益を優先してパーソナライズ広告に変えるなら、ATT の許可ダイアログが別途必要。
      request: const AdRequest(nonPersonalizedAds: true),
      listener: BannerAdListener(
        onAdLoaded: (ad) => completer.complete(ad as BannerAd),
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          // 広告が出ないこと自体は障害ではない。学習は続けられる。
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
