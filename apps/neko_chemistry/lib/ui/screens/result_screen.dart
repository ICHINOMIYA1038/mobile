import 'dart:async';

import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/progress_repository.dart';
import '../../logic/quiz_controller.dart';
import '../theme.dart';
import '../widgets/ad_banner_slot.dart';
import '../widgets/cat_mascot.dart' show CatAccessory;
import '../widgets/result_cat_show.dart';
import 'quiz_screen.dart';

class ResultScreen extends StatefulWidget {
  const ResultScreen({
    super.key,
    required this.controller,
    this.accessory = CatAccessory.none,
  });

  final QuizController controller;
  final CatAccessory accessory;

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  /// 下にバナーを出すか。今日の分の結果だけで、はじめての今日の分では出さない。
  bool _showAd = false;

  Future<void> _decideAd() async {
    final answered = await ProgressRepository().loadTotalAnswered();
    // 今日の分を 1 回終えただけ（＝初回）なら、解いた数は今日の分の数以下。
    final firstTime = answered <= widget.controller.dailyTotal;
    if (!firstTime && mounted) setState(() => _showAd = true);
  }

  @override
  void initState() {
    super.initState();
    if (widget.controller.isDaily) {
      unawaited(_decideAd());
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Celebration.burst(context, colors: const [nekoOrange, labMint]);
        // 今日の 12 問を終えた直後。紙吹雪が落ち着いてから頼む。
        Future.delayed(const Duration(milliseconds: 1400), () {
          unawaited(ReviewPrompter.instance.recordWin());
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final total = controller.totalCount;
    final score = controller.score;
    final ratio = total == 0 ? 0.0 : score / total;
    final daily = controller.isDaily;

    return Scaffold(
      appBar: AppBar(
        title: Text(daily ? '今日の分' : '結果'),
        automaticallyImplyLeading: !daily,
      ),
      bottomNavigationBar: _showAd ? const AdBannerSlot() : null,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: readablePadding(context, const EdgeInsets.symmetric(horizontal: 24)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ResultCatShow(ratio: ratio, accessory: widget.accessory),
                const SizedBox(height: 24),
                if (daily)
                  PopIn(
                    child: Text(
                      'できた！',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(color: nekoOrange, fontSize: 36),
                    ),
                  ),
                Text(
                  '$score / $total 問正解!',
                  style: daily
                      ? Theme.of(context).textTheme.titleLarge
                      : Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  _comment(score, total),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 32),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () {
                        SharePlus.instance.share(
                          ShareParams(
                            text: '「猫と学ぶ高校化学」で$score/$total問正解しました!🐱',
                            subject: '猫と学ぶ高校化学の結果',
                          ),
                        );
                      },
                      icon: const Icon(Icons.share, size: 18),
                      label: const Text('シェア'),
                    ),
                    const SizedBox(width: 12),
                    if (daily)
                      ElevatedButton(
                        key: const ValueKey('daily_home'),
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('ホームへ'),
                      )
                    else
                      ElevatedButton(
                        onPressed: () {
                          // クイズ画面は結果画面に置き換わっている(スタックに無い)ので、
                          // pop するとホームに戻ってしまう。クイズ画面を積み直す。
                          controller.restart();
                          Navigator.of(context).pushReplacement(
                            MaterialPageRoute(
                              settings: const RouteSettings(name: 'quiz'),
                              builder: (_) => QuizScreen(
                                key: UniqueKey(),
                                controller: controller,
                              ),
                            ),
                          );
                        },
                        child: const Text('もう一度'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _comment(int score, int total) {
    final ratio = total == 0 ? 0 : score / total;
    if (widget.controller.isDaily && ratio < 1) {
      return 'まちがえた問題は、また明日出すね';
    }
    if (ratio >= 0.8) return 'にゃんと素晴らしい!化学マスターだね';
    if (ratio >= 0.5) return 'いい調子!もう少しで完璧';
    return 'にゃー、次はもっと解けるはず';
  }
}
