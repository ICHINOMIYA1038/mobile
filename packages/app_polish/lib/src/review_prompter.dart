import 'package:flutter/foundation.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// OS 標準のレビュー依頼を出す関数。出せたら true。
typedef ReviewRequester = Future<bool> Function();

/// App Store のレビュー依頼を「うまくいった瞬間」にだけ出す。
///
/// 独自ダイアログで星の数を聞くようなレビューゲーティングはしない
/// （ガイドライン違反になるため、OS 標準の依頼だけを使う）。
class ReviewPrompter {
  ReviewPrompter({
    this.winThreshold = 3,
    this.minInstallAge = const Duration(days: 2),
    this.cooldown = const Duration(days: 120),
    DateTime Function()? clock,
    Future<SharedPreferences> Function()? prefs,
    ReviewRequester? requester,
    Future<String> Function()? appVersion,
  }) : _clock = clock ?? DateTime.now,
       _prefs = prefs ?? SharedPreferences.getInstance,
       _requester = requester ?? _defaultRequester,
       _appVersion = appVersion ?? _defaultAppVersion;

  /// アプリ全体で使う既定の 1 個。テストでは差し替えてよい。
  static ReviewPrompter instance = ReviewPrompter();

  /// 勝ちの累計がこの数以上で依頼の候補になる。
  final int winThreshold;

  /// 初回起動からこの期間が過ぎるまでは依頼しない。
  final Duration minInstallAge;

  /// 前回の依頼からこの期間が過ぎるまでは依頼しない。
  final Duration cooldown;

  final DateTime Function() _clock;
  final Future<SharedPreferences> Function() _prefs;
  final ReviewRequester _requester;
  final Future<String> Function() _appVersion;

  @visibleForTesting
  static const keyWins = 'app_polish.review.wins';
  @visibleForTesting
  static const keyFirstSeen = 'app_polish.review.first_seen_ms';
  @visibleForTesting
  static const keyLastRequest = 'app_polish.review.last_request_ms';
  @visibleForTesting
  static const keyLastVersion = 'app_polish.review.last_version';

  /// 初回起動の日時を記録する。起動時に呼んでおくと「初回から 2 日」が正確になる。
  /// 呼ばなくても、最初の [recordWin] の時点を初回として扱う。
  Future<void> markLaunch() async {
    try {
      await _ensureFirstSeen(await _prefs());
    } catch (_) {
      // 記録に失敗しても本体の動作には影響させない。
    }
  }

  /// うまくいった瞬間に呼ぶ。勝ちを 1 つ数え、条件を満たせば依頼を出す。
  /// [threshold] を渡すとこの呼び出しだけ閾値を変えられる。依頼を出したら true。
  Future<bool> recordWin({int? threshold}) async {
    try {
      final prefs = await _prefs();
      await _ensureFirstSeen(prefs);
      await prefs.setInt(keyWins, (prefs.getInt(keyWins) ?? 0) + 1);
      if (!await shouldRequest(threshold: threshold)) return false;
      return await requestReview();
    } catch (_) {
      return false;
    }
  }

  /// 今依頼してよいか（勝ちの数・初回からの日数・前回からの日数・同じバージョンで未依頼）。
  Future<bool> shouldRequest({int? threshold}) async {
    final prefs = await _prefs();
    final now = _clock();
    if ((prefs.getInt(keyWins) ?? 0) < (threshold ?? winThreshold)) {
      return false;
    }
    final firstSeen = prefs.getInt(keyFirstSeen);
    if (firstSeen == null ||
        now.difference(DateTime.fromMillisecondsSinceEpoch(firstSeen)) <
            minInstallAge) {
      return false;
    }
    final last = prefs.getInt(keyLastRequest);
    if (last != null &&
        now.difference(DateTime.fromMillisecondsSinceEpoch(last)) < cooldown) {
      return false;
    }
    if (prefs.getString(keyLastVersion) == await _appVersion()) return false;
    return true;
  }

  /// 条件を見ずに OS の依頼を出し、日時とバージョンを記録する。出せたら true。
  /// 通常は [recordWin] から呼ばれる。
  Future<bool> requestReview() async {
    try {
      final shown = await _requester();
      if (shown) {
        final prefs = await _prefs();
        await prefs.setInt(keyLastRequest, _clock().millisecondsSinceEpoch);
        await prefs.setString(keyLastVersion, await _appVersion());
      }
      return shown;
    } catch (_) {
      return false;
    }
  }

  Future<void> _ensureFirstSeen(SharedPreferences prefs) async {
    if (prefs.getInt(keyFirstSeen) == null) {
      await prefs.setInt(keyFirstSeen, _clock().millisecondsSinceEpoch);
    }
  }

  static Future<bool> _defaultRequester() async {
    final review = InAppReview.instance;
    if (!await review.isAvailable()) return false;
    await review.requestReview();
    return true;
  }

  static Future<String> _defaultAppVersion() async {
    // ビルド番号は含めない（同じバージョンの作り直しで再度依頼しないため）。
    return (await PackageInfo.fromPlatform()).version;
  }
}
