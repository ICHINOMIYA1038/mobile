import 'package:app_insights/app_insights.dart';
import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../data/purchase_repository.dart';
import '../theme/app_colors.dart';

/// 広告なしの買い切りを見せるシート。商品がまだ無くても「いまは購入できません」と出るだけ。
Future<void> showRemoveAdsSheet(BuildContext context) {
  final repository = PurchaseScope.maybeOf(context);
  if (repository == null) return Future.value();
  AppInsights.logEvent('remove_ads_view');
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    routeSettings: const RouteSettings(name: 'remove_ads'),
    backgroundColor: context.colors.background,
    builder: (_) => _RemoveAdsSheet(repository: repository),
  );
}

/// 結果の画面の広告の下に置く小さな入口。購入済みなら何も出さない。
class RemoveAdsLink extends StatelessWidget {
  const RemoveAdsLink({super.key});

  @override
  Widget build(BuildContext context) {
    final repository = PurchaseScope.maybeOf(context);
    if (!purchasesEnabled || repository == null || repository.adsRemoved) {
      return const SizedBox.shrink();
    }
    return TextButton(
      onPressed: () => showRemoveAdsSheet(context),
      style: TextButton.styleFrom(foregroundColor: context.colors.textMuted),
      child: const Text('広告を消す'),
    );
  }
}

class _RemoveAdsSheet extends StatelessWidget {
  const _RemoveAdsSheet({required this.repository});

  final PurchaseRepository repository;

  String _message(PurchaseOutcome outcome) => switch (outcome) {
    PurchaseOutcome.purchased => '購入済みです',
    PurchaseOutcome.restored => '購入を復元しました',
    PurchaseOutcome.nothingToRestore => '復元できる購入が見つかりませんでした',
    PurchaseOutcome.unavailable => 'いまはストアに接続できません',
    PurchaseOutcome.productUnavailable => 'いまは購入できません。時間をおいてお試しください',
    PurchaseOutcome.error => '購入を始められませんでした',
    PurchaseOutcome.cancelled || PurchaseOutcome.pending => '',
  };

  Future<void> _run(
    BuildContext context,
    Future<PurchaseOutcome> Function() action,
  ) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final outcome = await action();
    final text = _message(outcome);
    if (text.isNotEmpty) {
      messenger?.showSnackBar(SnackBar(content: Text(text)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ListenableBuilder(
      listenable: repository,
      builder: (context, _) {
        final owned = repository.adsRemoved;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.block, color: colors.accent, size: 28),
                    const SizedBox(width: 10),
                    Text(
                      '広告なし',
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '買い切りです。結果の画面の広告が消えます',
                  style: TextStyle(color: colors.textSecondary, fontSize: 13),
                ),
                const SizedBox(height: 20),
                if (owned)
                  PopIn(
                    child: Center(
                      child: Text(
                        '購入済みです',
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  )
                else ...[
                  FilledButton(
                    onPressed: repository.pending
                        ? null
                        : () => _run(context, repository.buy),
                    style: FilledButton.styleFrom(
                      backgroundColor: colors.accent,
                      foregroundColor: colors.onAccent,
                      minimumSize: const Size.fromHeight(56),
                      shape: const RoundedRectangleBorder(),
                    ),
                    child: repository.pending
                        ? SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: colors.onAccent,
                            ),
                          )
                        : Text(
                            repository.priceLabel == null
                                ? '購入する'
                                : '${repository.priceLabel} で購入する',
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                  ),
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: repository.pending
                        ? null
                        : () => _run(context, repository.restore),
                    style: TextButton.styleFrom(
                      foregroundColor: colors.textSecondary,
                    ),
                    child: const Text('購入を復元'),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
