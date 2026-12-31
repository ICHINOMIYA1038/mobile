import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/teacher.dart';
import '../common/parts.dart';
import '../home/today_section.dart';
import 'town_data.dart';
import '../../widgets/hanamaru.dart';

/// 新しい画面の色と文字。これまでの画面（theme.dart の Palette）と同じ物を使う
class Town {
  Town._();
  static const night = Palette.primary;
  static const ink = Palette.ink;
  static const inkSoft = Palette.inkSoft;
  static const sky = Palette.primarySoft;
  static const cream = Palette.desk;
  static const paper = Palette.paper;
  static const line = Palette.line;

  /// 見出し・ボタン・先生の言葉
  static TextStyle maru(double size, {Color color = ink, double height = 1.45}) => TextStyle(fontWeight: FontWeight.w700, fontSize: size, height: height, color: color);
  static TextStyle gothic(double size, {Color color = ink, double height = 1.5, FontWeight weight = FontWeight.w400}) => TextStyle(fontSize: size, height: height, color: color, fontWeight: weight);

  /// 数字は幅をそろえる
  static TextStyle num(double size, {Color color = ink, FontWeight weight = FontWeight.w800}) => TextStyle(fontSize: size, height: 1.1, color: color, fontWeight: weight, fontFeatures: const [FontFeature.tabularFigures()]);

  /// 画面いっぱいの幅のボタンにする。色と形は、これまでの画面のまま
  static ThemeData theme(BuildContext context) {
    final base = Theme.of(context);
    return base.copyWith(
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(56),
          textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: Palette.paper,
          foregroundColor: Palette.primary,
          minimumSize: const Size.fromHeight(54),
          side: const BorderSide(color: Palette.primary, width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: Palette.primary,
          minimumSize: const Size(44, 44),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

/// 白い枠の無い先生の絵。cheer の切り抜きは無いので happy を使う
class TownTeacher extends StatelessWidget {
  const TownTeacher({super.key, required this.mood, this.height = 104});
  final TeacherMood mood;
  final double height;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220),
      child: Image.asset('assets/town/t_${mood == TeacherMood.cheer ? 'happy' : mood.name}.webp', key: ValueKey(mood), height: height, gaplessPlayback: true),
    ),
  );
}

/// カードの中の小さな見出し。右に数字などを置ける
class CardHead extends StatelessWidget {
  const CardHead(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Expanded(
        child: Text(
          title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Palette.ink, height: 1.4),
        ),
      ),
      ?trailing,
    ],
  );
}

/// テーマ1つの行。論点を全部答えられたら赤ペンの花丸。復習の時期なら「復習」
class TopicRow extends StatelessWidget {
  const TopicRow(this.window, {super.key, this.fresh = false, this.last = false});
  final TownWindow window;

  /// いま進んだばかり。花丸を弾ませる
  final bool fresh;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final w = window;
    final again = w.isLit && w.isFading;
    return Semantics(
      label: '${w.title}。論点${w.points}のうち${w.lit}。${w.isDone ? '全部答えられた' : (w.isLit ? '途中' : 'これから')}${again ? '、復習の時期' : ''}',
      excludeSemantics: true,
      child: Container(
        decoration: BoxDecoration(
          border: last ? null : const Border(bottom: BorderSide(color: Palette.line)),
        ),
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      text: w.title,
                      style: TextStyle(fontSize: 15, height: 1.45, color: w.isLit ? Palette.ink : Palette.inkSoft),
                      children: [
                        if (again)
                          const TextSpan(
                            text: '　復習',
                            style: TextStyle(fontSize: 13, color: Palette.warning, fontWeight: FontWeight.w700),
                          ),
                      ],
                    ),
                  ),
                  if (w.isLit && !w.isDone) ...[const SizedBox(height: 6), ProgressBar(value: w.glow, color: again ? Palette.warning : Palette.primary, height: 4)],
                ],
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 44,
              child: Align(
                alignment: Alignment.centerRight,
                child: w.isDone
                    ? (fresh ? const PopIn(child: Hanamaru(size: 26)) : const Hanamaru(size: 26))
                    : Text.rich(
                        TextSpan(
                          style: Town.num(13, color: Palette.inkSoft, weight: FontWeight.w500),
                          children: [
                            TextSpan(
                              text: '${w.lit}',
                              style: Town.num(16, color: w.isLit ? Palette.primary : Palette.inkSoft),
                            ),
                            TextSpan(text: ' / ${w.points}'),
                          ],
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 新しい画面の包み。色とボタンの形（Town.theme）をそろえ、文字の拡大は 2 倍までにする。
/// それより大きいと、小さい iPhone で題や数字が 1 字ずつ折れて読めなくなる（iPhone SE のいちばん大きい設定で確かめた）
class TownFrame extends StatelessWidget {
  const TownFrame({super.key, required this.child});
  final Widget child;

  static const maxTextScale = 2.0;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: maxTextScale,
    child: Builder(
      builder: (context) => Theme(data: Town.theme(context), child: child),
    ),
  );
}

/// 基礎編50問のうち、いま答えられる見込み。合格の基準の6割（30問）から上を黄色の帯で重ねる。
/// FP1級の学科は基礎編と応用編の合計（200点満点で120点以上）で決まり、年ごとの合格点の幅は無い
class PassBar extends StatelessWidget {
  const PassBar({super.key, required this.score});
  final TownScore score;

  /// 6割にあたる問題の数（基礎編50問なら30問）
  static int line(int total) => (total * 0.6).ceil();

  @override
  Widget build(BuildContext context) {
    final total = score.total == 0 ? 50 : score.total;
    final low = line(total);
    return Semantics(
      label: '合格の基準は200点満点で120点以上。基礎編$total問では、$low問が6割',
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth;
          final x0 = w * low / total;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 14,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    Positioned(
                      left: x0,
                      right: 0,
                      top: 0,
                      bottom: 0,
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: Palette.highlight, borderRadius: BorderRadius.circular(3)),
                      ),
                    ),
                    ProgressBar(value: score.expected / total, height: 8),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '黄色は6割（$low問）から。合否は応用編との合計で決まります',
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 12, height: 1.4, color: Palette.inkSoft),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// 「いま答えられる問題」のカード。ホームと1日の終わりで同じ物を出す。
/// 1問分に届くまでは大きな 0 を出さず、答えられた論点の数で進みを見せる
class ScoreCard extends StatelessWidget {
  const ScoreCard({super.key, required this.score, this.onAbout});
  final TownScore score;

  /// 数字の出し方を開く（ホームだけ）
  final VoidCallback? onAbout;

  @override
  Widget build(BuildContext context) {
    final none = score.expected == 0;
    return HomeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardHead(
            '基礎編で、いま答えられる問題',
            trailing: none
                ? null
                : MediaQuery.withNoTextScaling(
                    child: Text.rich(
                      TextSpan(
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Palette.inkSoft),
                        children: [
                          TextSpan(
                            text: '${score.expected}',
                            style: Town.num(40, color: Palette.primary, weight: FontWeight.w900),
                          ),
                          TextSpan(text: ' / ${score.total}問'),
                        ],
                      ),
                    ),
                  ),
          ),
          if (none)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(score.firm > 0 ? '答えられた論点は ${score.firm}つ。基礎編の1問分に届くと、ここに数字が出ます。' : '会話で論点に答えると、ここが動きます。', style: const TextStyle(fontSize: 15, height: 1.6, color: Palette.ink)),
            ),
          const SizedBox(height: 10),
          PassBar(score: score),
          const SizedBox(height: 8),
          const Text('基礎編（四答択一50問）について、会話で答えた論点から出した目安です。実際の得点ではありません。復習の時期が来た論点の分は下がります。', style: TextStyle(fontSize: 12, height: 1.6, color: Palette.inkSoft)),
          if (onAbout != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const ValueKey('town_score'),
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: onAbout,
                child: const Text('分野ごとの数と、数字の出し方'),
              ),
            ),
        ],
      ),
    );
  }
}

/// 章のカードの右上。花丸の数と、押すと開く印
class ChapterCount extends StatelessWidget {
  const ChapterCount(this.building, {super.key});
  final TownBuilding building;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        '${building.doneCount} / ${building.windows.length}',
        style: Town.num(14, color: Palette.inkSoft, weight: FontWeight.w600),
      ),
      const Icon(Icons.chevron_right, size: 20, color: Palette.inkSoft),
    ],
  );
}
