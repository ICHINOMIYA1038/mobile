import 'package:flutter/material.dart';

import '../../theme.dart';

/// 鉛筆の色（マークシートの塗り）
const pencil = Color(0xFF2F3437);

/// マークシートの楕円 1 つ。塗ると鉛筆の色が左から右へ広がる（動きを減らす設定では、すぐ塗った形）。
/// mine / right を渡すと結果の色（正しい肢は緑の枠、選んでまちがえた肢は赤）
class MarkOval extends StatelessWidget {
  const MarkOval({super.key, required this.n, required this.marked, this.onTap, this.right = false, this.wrong = false, this.width = 40, this.height = 26});
  final int n;
  final bool marked;
  final VoidCallback? onTap;

  /// 結果で、正しい肢
  final bool right;

  /// 結果で、選んでまちがえた肢
  final bool wrong;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final fill = wrong ? Palette.danger : pencil;
    final border = right ? Palette.success : (wrong ? Palette.danger : (marked ? pencil : Palette.inkFaint));
    final oval = TweenAnimationBuilder<double>(
      tween: Tween(end: marked ? 1 : 0),
      duration: still ? Duration.zero : const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      builder: (context, t, _) => Container(
        width: width,
        height: height,
        decoration: ShapeDecoration(
          shape: StadiumBorder(side: BorderSide(color: border, width: right ? 2.5 : 1.4)),
          color: Palette.paper,
        ),
        child: ClipPath(
          clipper: const ShapeBorderClipper(shape: StadiumBorder()),
          child: Stack(
            children: [
              Positioned.fill(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(widthFactor: t, heightFactor: 1, child: ColoredBox(color: fill.withValues(alpha: 0.92))),
                ),
              ),
              Center(
                // 楕円の大きさは決まっているので、文字の拡大を効かせると数字が下にはみ出す。高さに合わせて固定する
                child: Text(
                  '$n',
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontSize: height * 0.55,
                    fontWeight: FontWeight.w700,
                    color: t > 0.5 ? Colors.white : (right ? Palette.success : Palette.inkSoft),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (onTap == null) return oval;
    return Semantics(
      button: true,
      selected: marked,
      label: '肢$n${marked ? ' マーク済み' : ''}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        // 押せる範囲は 44pt 以上
        child: Padding(padding: EdgeInsets.symmetric(horizontal: 2, vertical: (44 - height) / 2), child: oval),
      ),
    );
  }
}

/// 解答用紙の 1 行（問の番号と 1〜4 の楕円、見直しの印）
class MarkRow extends StatelessWidget {
  const MarkRow({super.key, required this.no, required this.choice, required this.onMark, this.onNumber, this.flagged = false, this.current = false});
  final int no;
  final int? choice;
  final ValueChanged<int>? onMark;
  final VoidCallback? onNumber;
  final bool flagged;
  final bool current;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: current ? Palette.highlightSoft : null, borderRadius: BorderRadius.circular(6)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              button: onNumber != null,
              label: '問$no${flagged ? ' 見直し' : ''}',
              excludeSemantics: true,
              child: InkWell(
                key: ValueKey('mark_no_$no'),
                onTap: onNumber,
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Text('$no', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: choice == null ? Palette.danger : Palette.ink, fontFeatures: const [FontFeature.tabularFigures()])),
                      if (flagged) const Positioned(right: 2, top: 4, child: Icon(Icons.flag, size: 13, color: Palette.warning)),
                    ],
                  ),
                ),
              ),
            ),
            for (var i = 1; i <= 4; i++) MarkOval(key: ValueKey('mark_${no}_$i'), n: i, marked: choice == i, onTap: onMark == null ? null : () => onMark!(i)),
          ],
        ),
      );
}
