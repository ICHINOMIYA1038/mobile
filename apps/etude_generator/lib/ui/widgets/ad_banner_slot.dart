import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../../data/ad_service.dart';
import '../../data/purchase_repository.dart';
import '../../theme/app_colors.dart';

/// 実演画面・振り返り画面の中に置く控えめなバナー。
///
/// **このウィジェットを他の画面（タイトル・生成・役引き・お気に入り）に置かないこと。**
/// 役を引く画面は他人に見せてはいけない内容が映るため、広告表示の対象にしない。
/// `test/no_ads_during_activity_test.dart` がこの約束を検証している。
///
/// 読み込めなかった場合は高さ0で消える（枠だけ残して場所を取らない）。
/// 広告を消す買い切りを持っている人には、読み込みもしない。
class AdBannerSlot extends StatefulWidget {
  const AdBannerSlot({super.key});

  /// 広告の読み込みを頼んだ回数。テストで「買った人には頼まない」を確かめる。
  @visibleForTesting
  static int debugLoadRequests = 0;

  @override
  State<AdBannerSlot> createState() => _AdBannerSlotState();
}

class _AdBannerSlotState extends State<AdBannerSlot> {
  BannerAd? _banner;
  bool _requested = false;

  Future<void> _load(int width) async {
    AdBannerSlot.debugLoadRequests++;
    // 失敗したら少し待って 2 回まで読み直す（在庫切れ・通信の一瞬の途切れを拾う）。
    final banner = await loadWithRetry(
      () => AdService().loadBanner(width: width),
      delays: AdService.retryOnFailure ? kBannerRetryDelays : const [],
      shouldStop: () => !mounted,
    );
    if (!mounted) {
      banner?.dispose();
      return;
    }
    setState(() => _banner = banner);
  }

  @override
  void dispose() {
    _banner?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (PurchaseScope.adsRemoved(context)) {
      // 画面を開いたまま買った場合も、出ていた広告をその場で外す。
      _banner?.dispose();
      _banner = null;
      return const SizedBox.shrink();
    }
    // 画面幅ではなく、このスロットに実際に与えられた幅でアダプティブサイズを決める。
    // 親のListViewに左右22ptの余白があるため、画面幅で要求すると右端が44pt
    // 切れた状態で描画されていた（AdMobの視認性ポリシー上もまずい）。
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!_requested && constraints.maxWidth.isFinite) {
          _requested = true;
          _load(constraints.maxWidth.truncate());
        }
        final banner = _banner;
        if (banner == null) return const SizedBox.shrink();

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 広告とコンテンツの境目を明示する。誤タップ狙いの配置はしない。
            Text(
              '広告',
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: context.colors.textMuted),
            ),
            const SizedBox(height: 4),
            Center(
              child: SizedBox(
                width: banner.size.width.toDouble(),
                height: banner.size.height.toDouble(),
                child: AdWidget(ad: banner),
              ),
            ),
          ],
        );
      },
    );
  }
}
