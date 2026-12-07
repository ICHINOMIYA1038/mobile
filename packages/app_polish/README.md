# app_polish

全アプリ共通の見栄えの部品と、App Store のレビュー依頼。依存は Flutter 標準と in_app_review / shared_preferences / package_info_plus だけ。
動きの部品はすべて、端末の「視差効果を減らす」（`MediaQuery.disableAnimationsOf`）が有効なら動かさずにそのまま表示する。

```yaml
dependencies:
  app_polish:   # workspace 内なので version 指定なしで解決される
```

```dart
import 'package:app_polish/app_polish.dart';

// レビュー依頼: 起動時に1回、うまくいった瞬間に recordWin
await ReviewPrompter.instance.markLaunch();
await ReviewPrompter.instance.recordWin();            // 勝ち3回・初回から2日・前回から120日・同じバージョンで未依頼なら依頼
await ReviewPrompter.instance.recordWin(threshold: 5); // この呼び出しだけ閾値を変える

Pressable(onTap: start, child: card);                  // 押すと 0.96 倍に縮み、離すと弾んで戻る（haptic: false で振動なし）
FadeSlideIn(index: i, child: tile);                    // 下から 12px 上がりながら登場。index ごとに 40ms ずれる（10 個まで）
Celebration.burst(context);                            // 紙吹雪と振動。origin: Offset(...) で出す位置、colors: [...] で色
CountUp(value: score, style: textStyle, format: (v) => '$v 点'); // 値が変わると数え上がる
PopIn(child: stamp);                                   // 0→1.15→1.0 に弾み、傾きが戻りながら現れる
ShakeX(trigger: wrongCount, child: answerCard);        // trigger が変わるたびに横に揺れる

// iPad で中身が横に間延びしないよう 640 幅に収める（スマホ幅では何もしない）
ListView(padding: readablePadding(context, const EdgeInsets.all(20)), children: [...]);
ReadableWidth(child: column);                           // padding で包めない中身用
```

```dart
// 広告バナーなど、失敗（null）したら少し待って読み直す（既定は 5 秒後と 20 秒後の 2 回だけ）
final banner = await loadWithRetry(() => AdService().loadBanner(width: w), shouldStop: () => !mounted);
// テストではタイマーを残さないよう delays: const [] にする
```
