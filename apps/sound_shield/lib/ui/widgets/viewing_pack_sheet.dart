import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../../data/app_scope.dart';
import '../../data/viewing_pack.dart';

/// 内見パックが要る操作の前に呼ぶ。持っていれば true をすぐ返し、無ければ案内を出す。
/// [from] は計測用の呼び出し元(compare / pdf など)。
Future<bool> ensureViewingPack(
  BuildContext context, {
  required String from,
}) async {
  final pack = AppScope.of(context).viewingPack;
  if (pack.unlocked) return true;
  await AppInsights.logEvent('pack_sheet_shown', parameters: {'from': from});
  if (!context.mounted) return false;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    routeSettings: const RouteSettings(name: 'viewing_pack'),
    builder: (_) => ViewingPackSheet(pack: pack),
  );
  return pack.unlocked;
}

/// 内見パックの案内。中身は絵で見せ、文字は最小限。
class ViewingPackSheet extends StatelessWidget {
  const ViewingPackSheet({super.key, required this.pack});

  final ViewingPack pack;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: pack,
      builder: (context, _) {
        if (pack.unlocked) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 40),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                PopIn(
                  child: Icon(
                    Icons.verified,
                    size: 64,
                    color: scheme.secondary,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '内見パックが使えます',
                  style: text.titleLarge?.copyWith(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('とじる'),
                ),
              ],
            ),
          );
        }
        final price = pack.priceLabel;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '内見パック',
                  style: text.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '買い切り',
                  style: text.bodyMedium?.copyWith(color: scheme.outline),
                ),
                const SizedBox(height: 20),
                const Row(
                  children: [
                    Expanded(
                      child: _Perk(icon: _CardsIcon(), title: '何件でも比べる'),
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: _Perk(icon: _PdfIcon(), title: '内見レポート PDF'),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: pack.busy || price == null
                      ? null
                      : () => _buy(context),
                  child: pack.busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          price == null ? 'ただいま購入できません' : '$price で使えるようにする',
                        ),
                ),
                TextButton(
                  onPressed: pack.busy ? null : () => _restore(context),
                  child: const Text('購入を復元'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _buy(BuildContext context) async {
    final outcome = await pack.buy();
    await AppInsights.logEvent(
      'pack_buy_tapped',
      parameters: {'outcome': outcome.name},
    );
    if (!context.mounted) return;
    final message = switch (outcome) {
      PackOutcome.unavailable ||
      PackOutcome.productUnavailable => 'ただいま購入できません。時間をおいてお試しください。',
      PackOutcome.error => '購入を始められませんでした。',
      _ => null,
    };
    if (message != null) _snack(context, message);
  }

  Future<void> _restore(BuildContext context) async {
    final outcome = await pack.restore();
    if (!context.mounted) return;
    final message = switch (outcome) {
      PackOutcome.restored => null,
      PackOutcome.nothingToRestore => '復元できる購入はありませんでした。',
      PackOutcome.unavailable => 'ただいま App Store に接続できません。',
      _ => '復元できませんでした。',
    };
    if (message != null) _snack(context, message);
  }

  void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _Perk extends StatelessWidget {
  const _Perk({required this.icon, required this.title});

  final Widget icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border.all(color: scheme.onSurface, width: 1.5),
      ),
      child: Column(
        children: [
          SizedBox(height: 72, child: icon),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
          ),
        ],
      ),
    );
  }
}

/// 物件の札が 3 枚重なった絵。
class _CardsIcon extends StatelessWidget {
  const _CardsIcon();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget card(String score, Color color) => Container(
      width: 64,
      height: 20,
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border.all(color: scheme.onSurface, width: 1.5),
      ),
      child: Row(
        children: [
          Container(
            width: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(
                right: BorderSide(color: scheme.onSurface, width: 1.5),
              ),
            ),
            child: Text(
              score,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        card('81', scheme.secondary),
        const SizedBox(height: 4),
        card('72', scheme.onSurface),
        const SizedBox(height: 4),
        card('48', scheme.tertiary),
      ],
    );
  }
}

/// A4 の紙の絵。
class _PdfIcon extends StatelessWidget {
  const _PdfIcon();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget line(double w) => Container(
      width: w,
      height: 3,
      margin: const EdgeInsets.only(top: 5),
      color: scheme.outline.withValues(alpha: 0.5),
    );
    return Container(
      width: 52,
      height: 72,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border.all(color: scheme.onSurface, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(height: 4, width: 30, color: scheme.onSurface),
          const SizedBox(height: 4),
          Container(
            height: 16,
            decoration: BoxDecoration(
              border: Border.all(color: scheme.onSurface),
            ),
          ),
          line(36),
          line(28),
          line(34),
        ],
      ),
    );
  }
}
