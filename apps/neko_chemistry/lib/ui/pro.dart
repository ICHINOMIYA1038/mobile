import 'package:flutter/material.dart';

import '../data/purchase_repository.dart';
import 'theme.dart';
import 'widgets/cat_mascot.dart';
import 'widgets/neko_button.dart';

/// 課金の状態を画面ツリーに配る。
class ProScope extends InheritedNotifier<PurchaseRepository> {
  const ProScope({
    super.key,
    required PurchaseRepository purchases,
    required super.child,
  }) : super(notifier: purchases);

  /// 見つからない（単体の画面テストなど）ときは null。無料として扱う（売っていない間は Pro 扱い）。
  static PurchaseRepository? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ProScope>()?.notifier;

  static bool isPro(BuildContext context) =>
      maybeOf(context)?.isPro ?? !purchasesEnabled;
}

/// 定価。ストアから価格が取れないときの表示に使う。
const kProFallbackPrice = '¥480';

/// Pro の案内。計算トレーナーの 4 問目などから開く。買えたら true を返す。
Future<bool> showProSheet(BuildContext context) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    routeSettings: const RouteSettings(name: 'pro_sheet'),
    showDragHandle: true,
    builder: (_) => const _ProSheet(),
  );
  return result ?? false;
}

class _ProSheet extends StatefulWidget {
  const _ProSheet();

  @override
  State<_ProSheet> createState() => _ProSheetState();
}

class _ProSheetState extends State<_ProSheet> {
  String? _message;

  Future<void> _run(Future<PurchaseOutcome> Function() action) async {
    setState(() => _message = null);
    final outcome = await action();
    if (!mounted) return;
    final repo = ProScope.maybeOf(context);
    if (repo?.isPro ?? false) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _message = switch (outcome) {
        PurchaseOutcome.pending => null,
        PurchaseOutcome.cancelled => null,
        PurchaseOutcome.nothingToRestore => '復元できる購入はありませんでした',
        PurchaseOutcome.unavailable ||
        PurchaseOutcome.productUnavailable => 'いまは購入できません。時間をおいてお試しください',
        _ => 'うまくいきませんでした。もう一度お試しください',
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = ProScope.maybeOf(context);
    final colors = AppColors.of(context);
    final pending = repo?.purchasePending ?? false;
    final price = repo?.priceLabel ?? kProFallbackPrice;

    if (repo?.isPro ?? false) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).maybePop(true);
      });
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                CustomPaint(
                  size: const Size(72, 72),
                  painter: CatPainter(tailWag: 0.4, happy: true),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pro',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          color: colors.textPrimary,
                        ),
                      ),
                      Text(
                        '$price・買い切り',
                        style: const TextStyle(
                          color: nekoOrange,
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const _Perk(icon: Icons.calculate_outlined, text: '計算トレーナー 全 25 問'),
            const _Perk(icon: Icons.replay, text: '苦手の出し直しを全単元から'),
            const SizedBox(height: 20),
            NekoButton(
              key: const ValueKey('buy_pro'),
              label: '$price で Pro にする',
              busy: pending,
              onTap: repo == null ? null : () => _run(repo.buyPro),
            ),
            TextButton(
              onPressed: pending || repo == null
                  ? null
                  : () => _run(repo.restore),
              child: const Text('購入を復元'),
            ),
            if (_message != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  _message!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: colors.textPrimary.withValues(alpha: 0.7),
                    fontSize: 13,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Perk extends StatelessWidget {
  const _Perk({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: labMint.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: labMint, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.of(context).textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
