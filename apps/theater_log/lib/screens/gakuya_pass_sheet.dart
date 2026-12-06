import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../gakuya_pass.dart';
import '../theme.dart';
import '../widgets/pon_stamp.dart';

/// 楽屋パスを見せるシート。記録・予定・通知・スタンプ・年のまとめは無料のまま
class GakuyaPassSheet extends StatelessWidget {
  const GakuyaPassSheet({super.key, required this.pass});
  final GakuyaPass pass;

  /// [from] はどこから開いたか（計測用）
  static Future<void> open(BuildContext context, {required String from}) {
    final pass = PassScope.maybeOf(context);
    AppInsights.logEvent('pass_view', parameters: {'from': from});
    if (pass == null) return Future.value();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      showDragHandle: true,
      backgroundColor: Palette.paper,
      routeSettings: const RouteSettings(name: 'gakuya_pass'),
      builder: (_) => GakuyaPassSheet(pass: pass),
    );
  }

  static const _perks = [
    (Icons.people_alt_outlined, '推しを何人でも'),
    (Icons.pie_chart_outline, '観劇費の内訳（チケット・遠征・グッズ）'),
    (Icons.how_to_vote_outlined, '当選率と申込の履歴'),
    (Icons.table_view_outlined, '記録を表（CSV）で書き出す'),
  ];

  String _message(PassOutcome o) => switch (o) {
    PassOutcome.purchased => '購入済みです',
    PassOutcome.restored => '購入を復元しました',
    PassOutcome.nothingToRestore => '復元できる購入が見つかりませんでした',
    PassOutcome.unavailable => 'いまはストアに接続できません',
    PassOutcome.productUnavailable => 'いまは購入できません。時間をおいてお試しください',
    PassOutcome.error => '購入を始められませんでした',
    PassOutcome.pending => '',
  };

  Future<void> _run(BuildContext context, Future<PassOutcome> Function() action) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final text = _message(await action());
    if (text.isNotEmpty) messenger?.showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: pass,
    builder: (context, _) {
      final owned = pass.owned;
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('楽屋パス', style: TextStyle(fontFamily: displayFont, fontSize: 28, fontWeight: FontWeight.w800, color: Palette.sumi)),
                        const SizedBox(height: 2),
                        Text(owned ? 'ご購入ありがとうございます' : '買い切り', style: const TextStyle(fontSize: 13, color: Palette.inkSoft)),
                      ],
                    ),
                  ),
                  // 買ったら「済」の印が押される
                  owned
                      ? const PopIn(child: PonSeal(key: Key('pass-owned'), size: 64, label: '済', fontSize: 26))
                      : Transform.rotate(angle: -0.12, child: const PonSeal(size: 64, label: '楽屋', fontSize: 18, color: Palette.kaki)),
                ],
              ),
              const SizedBox(height: 10),
              const JoshikiStripe(),
              const SizedBox(height: 14),
              for (final (i, (icon, text)) in _perks.indexed)
                FadeSlideIn(
                  index: i,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        Icon(icon, size: 22, color: Palette.ink),
                        const SizedBox(width: 12),
                        Expanded(child: Text(text, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Palette.ink))),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              const Text('記録・予定と通知・スタンプ・年のまとめは、これまでどおり無料です。', style: TextStyle(fontSize: 12, height: 1.5, color: Palette.inkSoft)),
              const SizedBox(height: 18),
              if (!owned) ...[
                FilledButton(
                  key: const Key('pass-buy'),
                  onPressed: pass.pending ? null : () => _run(context, pass.buy),
                  style: FilledButton.styleFrom(backgroundColor: Palette.vermilion, minimumSize: const Size.fromHeight(54)),
                  child: pass.pending
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                      : Text(pass.priceLabel == null ? '購入する' : '${pass.priceLabel} で購入する', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(height: 4),
                TextButton(key: const Key('pass-restore'), onPressed: pass.pending ? null : () => _run(context, pass.restore), child: const Text('購入を復元')),
              ] else
                FilledButton(onPressed: () => Navigator.of(context).pop(), style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)), child: const Text('閉じる')),
            ],
          ),
        ),
      );
    },
  );
}
