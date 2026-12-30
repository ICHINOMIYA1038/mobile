import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import 'town_data.dart';
import 'town_theme.dart';

/// 挿絵。白地で描いてあるので、紙の色に掛け合わせてなじませる
class Spot extends StatelessWidget {
  const Spot(this.name, {super.key, this.height, this.alignment = Alignment.center, this.paper = Town.cream});
  final String name;
  final double? height;
  final Alignment alignment;
  final Color paper;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/town/s_$name.webp',
    height: height,
    fit: BoxFit.contain,
    alignment: alignment,
    color: paper,
    colorBlendMode: BlendMode.multiply,
    excludeFromSemantics: true,
    errorBuilder: (_, _, _) => SizedBox(height: height),
  );
}

/// 帳簿の見出し。上は太い線、下は細い線
class LedgerHead extends StatelessWidget {
  const LedgerHead(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      border: Border(
        top: BorderSide(color: Town.ink, width: 2),
        bottom: BorderSide(color: Town.ink, width: 1),
      ),
    ),
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(child: Text(title, style: Town.mincho(16))),
        ?trailing,
      ],
    ),
  );
}

/// 帳簿の1行。下に細い線
class LedgerRow extends StatelessWidget {
  const LedgerRow({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: Town.rule, width: 1)),
    ),
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: child,
  );
}

/// 数字は幅をそろえて右に寄せる
TextStyle ledgerNum(double size, {Color color = Town.ink}) => Town.mincho(size, color: color, height: 1.2).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

/// 朱の丸印。押したばかりのときは、上から押す動きを見せる
class Seal extends StatelessWidget {
  const Seal(this.text, {super.key, this.size = 30, this.fresh = false});
  final String text;
  final double size;
  final bool fresh;

  @override
  Widget build(BuildContext context) {
    final seal = Transform.rotate(
      angle: -.16,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Town.red, width: size / 14),
        ),
        child: Text(
          text,
          textScaler: TextScaler.noScaling,
          style: Town.mincho(size * .5, color: Town.red, height: 1.1, weight: FontWeight.w700),
        ),
      ),
    );
    return fresh ? PopIn(child: seal) : seal;
  }
}

/// 物件台帳の1行。テーマ1つ。論点を全部答えられたら、数の欄に朱の「済」。復習の時期なら「再相談」
class TopicRow extends StatelessWidget {
  const TopicRow(this.window, {super.key, this.fresh = false});
  final TownWindow window;
  final bool fresh;

  @override
  Widget build(BuildContext context) {
    final w = window;
    final again = w.isLit && w.isFading;
    return Semantics(
      label: '${w.title}。論点${w.points}のうち${w.lit}。${w.isDone ? '成約済' : (w.isLit ? '相談中' : 'これから')}${again ? '、再相談' : ''}',
      excludeSemantics: true,
      child: LedgerRow(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  text: w.title,
                  style: Town.gothic(15, color: w.isLit ? Town.ink : Town.inkSoft),
                  children: [
                    if (again)
                      TextSpan(
                        text: '　再相談',
                        style: Town.gothic(13, color: Town.red, weight: FontWeight.w700),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            if (w.isDone)
              Seal('済', fresh: fresh)
            else
              Text.rich(
                TextSpan(
                  style: ledgerNum(13, color: Town.inkSoft),
                  children: [
                    TextSpan(
                      text: '${w.lit}',
                      style: ledgerNum(17, color: w.isLit ? Town.ink : Town.inkSoft),
                    ),
                    TextSpan(text: ' / ${w.points}'),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 相談票。来た人と、その人の言葉（手書きふう）。済なら朱の印
class Ticket extends StatelessWidget {
  const Ticket({super.key, required this.who, required this.ask, this.label = 'ご相談', this.note, this.done = false, this.fresh = false});
  final String who;
  final String ask;
  final String label;
  final String? note;
  final bool done;
  final bool fresh;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Town.paper,
      border: Border.all(color: Town.ink, width: 1.5),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: Town.ink, width: 1)),
          ),
          padding: const EdgeInsets.fromLTRB(14, 7, 14, 7),
          child: Row(
            children: [
              Expanded(child: Text(label, style: Town.mincho(14))),
              if (note != null)
                Text(
                  note!,
                  style: Town.mincho(13, color: Town.inkSoft, weight: FontWeight.w300),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(who, style: Town.gothic(13, color: Town.inkSoft)),
                  const SizedBox(height: 4),
                  Padding(
                    padding: EdgeInsets.only(right: done ? 58 : 0),
                    child: Text(ask, style: Town.pen(22)),
                  ),
                ],
              ),
              if (done) Positioned(right: 0, bottom: -4, child: Seal('済', size: 54, fresh: fresh)),
            ],
          ),
        ),
      ],
    ),
  );
}
