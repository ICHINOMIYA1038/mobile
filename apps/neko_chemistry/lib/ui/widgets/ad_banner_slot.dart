import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../../data/ad_service.dart';

/// 画面の下に置く控えめなバナー（Scaffold.bottomNavigationBar か、一覧の下）。
///
/// **このウィジェットを「今日の分」の結果画面と用語集の一覧以外に置かないこと。****
/// `test/no_ads_during_activity_test.dart` がこの約束を確かめている。
///
/// 読み込めなかったときは高さ 0 で消える。失敗したら少し待って 2 回まで読み直す。
class AdBannerSlot extends StatefulWidget {
  const AdBannerSlot({super.key});

  @override
  State<AdBannerSlot> createState() => _AdBannerSlotState();
}

class _AdBannerSlotState extends State<AdBannerSlot> {
  BannerAd? _banner;
  bool _requested = false;

  Future<void> _load(int width) async {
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
    return SafeArea(
      top: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // 画面幅ではなく、この枠に実際に与えられた幅で広告の大きさを決める。
          if (!_requested && constraints.maxWidth.isFinite) {
            _requested = true;
            _load(constraints.maxWidth.truncate());
          }
          final banner = _banner;
          if (banner == null) return const SizedBox(width: double.infinity);
          return Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 広告と中身の境目をはっきりさせる。誤タップ狙いの配置はしない。
                Text(
                  '広告',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.outline,
                  ),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  width: banner.size.width.toDouble(),
                  height: banner.size.height.toDouble(),
                  child: AdWidget(ad: banner),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
