import 'dart:async';

/// 広告バナーの読み直しの間隔の既定。1 回目は 5 秒後、2 回目は 20 秒後。
/// 失敗の多くは「在庫が無い」「通信が一瞬切れた」なので、すぐ何度も頼まず少し待つ。
const kBannerRetryDelays = [Duration(seconds: 5), Duration(seconds: 20)];

/// [load] が null（失敗）を返したら、[delays] の間隔で読み直す。読み直すのは delays の数だけ。
///
/// [shouldStop] が true を返したら（画面を閉じた・広告を消す買い切りを持っているなど）、
/// それ以上は読み直さずに null を返す。テストでは delays を空にするとタイマーが残らない。
Future<T?> loadWithRetry<T extends Object>(
  Future<T?> Function() load, {
  List<Duration> delays = kBannerRetryDelays,
  bool Function()? shouldStop,
}) async {
  var result = await load();
  for (final delay in delays) {
    if (result != null) return result;
    if (shouldStop?.call() ?? false) return null;
    await Future<void>.delayed(delay);
    if (shouldStop?.call() ?? false) return null;
    result = await load();
  }
  return result;
}
