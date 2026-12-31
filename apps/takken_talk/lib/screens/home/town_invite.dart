import 'package:flutter/material.dart';

import '../../ui_mode.dart';
import '../town/town_theme.dart';

/// 元の画面を使っている人への、新しい画面の案内。閉じたら二度と出さない
class TownInvite extends StatefulWidget {
  const TownInvite({super.key});

  @override
  State<TownInvite> createState() => _TownInviteState();
}

class _TownInviteState extends State<TownInvite> {
  bool _show = false;

  @override
  void initState() {
    super.initState();
    UiModeStore.inviteClosed().then((closed) {
      if (mounted && !closed) setState(() => _show = true);
    }, onError: (_) {});
  }

  void _close() {
    setState(() => _show = false);
    UiModeStore.closeInvite();
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox.shrink();
    // 文字を大きくしている人には、絵をはずして文の幅を取る（絵と閉じるボタンに挟まれて、数文字ずつ折れていた）。拡大は新しい画面と同じ 2 倍まで
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: MediaQuery.withClampedTextScaling(maxScaleFactor: TownFrame.maxTextScale, child: _banner(big)),
    );
  }

  Widget _banner(bool big) {
    return Padding(
      padding: EdgeInsets.zero,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
        decoration: BoxDecoration(color: Town.sky, borderRadius: BorderRadius.circular(16)),
        child: Row(
          children: [
            if (!big) ...[Image.asset('assets/town/t_hello.webp', height: 64, excludeFromSemantics: true), const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('短く話せる画面ができました', style: Town.maru(16)),
                  TextButton(
                    key: const ValueKey('town_invite'),
                    style: TextButton.styleFrom(foregroundColor: Town.night, padding: EdgeInsets.zero, minimumSize: const Size(44, 40), textStyle: Town.maru(15)),
                    onPressed: () {
                      _close();
                      UiModeStore.set(UiMode.town, from: 'invite');
                    },
                    child: const Text('試してみる（いつでも戻せます）'),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: '閉じる',
              onPressed: _close,
              icon: const Icon(Icons.close, color: Town.inkSoft),
            ),
          ],
        ),
      ),
    );
  }
}
