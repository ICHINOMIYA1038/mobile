import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../../data/ad_service.dart';
import '../../data/purchase_repository.dart';
import '../screens/settings_screen.dart';

/// ガチャ画面の下に置く控えめなバナー。広告除去を買った人には出さない。
///
/// 読み込めなかった場合は高さ0で消える(枠だけ残して場所を取らない)。
class AdBannerSlot extends StatefulWidget {
  const AdBannerSlot({super.key});

  @override
  State<AdBannerSlot> createState() => _AdBannerSlotState();
}

class _AdBannerSlotState extends State<AdBannerSlot> {
  BannerAd? _banner;
  bool _requested = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 画面幅が確定してからでないとアダプティブサイズを決められないためここで読む。
    if (_requested) return;
    _requested = true;
    _load();
  }

  Future<void> _load() async {
    final width = MediaQuery.of(context).size.width.truncate();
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
  void initState() {
    super.initState();
    PurchaseRepository.instance.addListener(_onPurchase);
  }

  void _onPurchase() {
    if (!PurchaseRepository.instance.adsRemoved || !mounted) return;
    setState(() {
      _banner?.dispose();
      _banner = null;
    });
  }

  @override
  void dispose() {
    PurchaseRepository.instance.removeListener(_onPurchase);
    _banner?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final banner = _banner;
    // 広告が無いときも、ホームバーの分の余白だけは残す（画面の下端に部品が付かないように）。
    if (banner == null) {
      return const SafeArea(
        top: false,
        child: SizedBox(width: double.infinity),
      );
    }

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '広告',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.outline,
                ),
              ),
              // 課金を出していない間は、設定に「広告を消す」が無いので案内しない。
              if (purchasesEnabled) ...[
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      settings: const RouteSettings(name: 'settings'),
                      builder: (_) => const SettingsScreen(),
                    ),
                  ),
                  child: Text(
                    '広告を消す',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ],
            ],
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
  }
}
