import 'dart:async';

import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../../data/purchase_repository.dart';
import '../../data/recent_names.dart';
import '../../logic/name_card.dart';
import '../../models/maker_result.dart';
import '../../theme/app_colors.dart';
import '../remove_ads_sheet.dart';
import '../widgets/card_reveal.dart';
import '../widgets/paper_background.dart';
import '../widgets/privacy_options_action.dart';
import '../widgets/summon_video.dart';
import '../widgets/trading_card.dart';
import 'card_screen.dart';
import 'party_input_screen.dart';
import 'result_screen.dart';

/// 何を引くか。
enum DrawKind { card, party, zensei, nounai }

extension on DrawKind {
  String get title => switch (this) {
    DrawKind.card => '二つ名カード',
    DrawKind.party => 'パーティ診断',
    DrawKind.zensei => '前世だけ',
    DrawKind.nounai => '脳内だけ',
  };

  String get sub => switch (this) {
    DrawKind.card => '二つ名・前世・脳内を 1 枚に',
    DrawKind.party => '友達 2〜4 人で',
    DrawKind.zensei => '時代・役職・逸話',
    DrawKind.nounai => '理性と本能の割合',
  };

  String get action => switch (this) {
    DrawKind.card => 'カードを引く',
    DrawKind.party => '仲間を入れる',
    DrawKind.zensei => '前世を見る',
    DrawKind.nounai => '脳内を見る',
  };
}

/// 最初の画面。名前を入れて、引くものを選ぶ。広告は置かない。
///
/// 入力欄は Flutter 標準の TextField（日本語入力・貼り付けがそのまま使える）。
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _controller = TextEditingController();
  DrawKind _kind = DrawKind.card;
  List<String> _recent = const [];
  int _emptyTries = 0;
  bool _showEmpty = false;

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  Future<void> _loadRecent() async {
    final names = await RecentNames.load();
    if (mounted) setState(() => _recent = names);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final name = _controller.text.trim();
    if (_kind != DrawKind.party && name.isEmpty) {
      setState(() {
        _showEmpty = true;
        _emptyTries++;
      });
      return;
    }
    FocusScope.of(context).unfocus();
    final navigator = Navigator.of(context);
    if (_kind == DrawKind.card) {
      // 召喚の動画の最初のコマを先に読んでおき、画面が入ってきた瞬間から見せる。
      final rarity = rarityFor(name);
      unawaited(
        precacheImage(AssetImage(SummonVideoLayout.poster(rarity)), context),
      );
    }
    if (_kind != DrawKind.party) await RecentNames.add([name]);
    final route = switch (_kind) {
      DrawKind.card => MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'card'),
        builder: (_) => CardScreen(name: name),
      ),
      DrawKind.party => MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'party_input'),
        builder: (_) => PartyInputScreen(firstName: name),
      ),
      DrawKind.zensei => MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'result'),
        builder: (_) =>
            ResultScreen(category: MakerCategory.zensei, input: name),
      ),
      DrawKind.nounai => MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'result'),
        builder: (_) =>
            ResultScreen(category: MakerCategory.nounai, input: name),
      ),
    };
    await navigator.push(route);
    // カードのあとは「友達も引く」ので、名前を空けて次の人を入れやすくする。
    if (_kind == DrawKind.card) _controller.clear();
    _loadRecent();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final adsRemoved = PurchaseScope.adsRemoved(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: colors.background,
        foregroundColor: colors.textPrimary,
        actions: [
          if (purchasesEnabled &&
              !adsRemoved &&
              PurchaseScope.maybeOf(context) != null)
            IconButton(
              tooltip: '広告を消す',
              icon: const Icon(Icons.block),
              onPressed: () => showRemoveAdsSheet(context),
            ),
          const SoundToggleButton(),
          const PrivacyOptionsAction(),
        ],
      ),
      body: PaperBackground(
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: readablePadding(
                    context,
                    const EdgeInsets.fromLTRB(24, 0, 24, 24),
                  ),
                  children: [
                    Text(
                      appDisplayName,
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 24),
                    _NameField(
                      controller: _controller,
                      error: _showEmpty,
                      shakeKey: _emptyTries,
                      onChanged: () {
                        if (_showEmpty) setState(() => _showEmpty = false);
                      },
                      onSubmit: _go,
                    ),
                    const SizedBox(height: 24),
                    GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 1.9,
                      children: [
                        for (final (i, kind) in DrawKind.values.indexed)
                          FadeSlideIn(
                            index: i,
                            child: _KindTile(
                              kind: kind,
                              selected: kind == _kind,
                              onTap: () => setState(() => _kind = kind),
                            ),
                          ),
                      ],
                    ),
                    if (_recent.isNotEmpty) ...[
                      const SizedBox(height: 22),
                      Text(
                        '最近の名前',
                        style: TextStyle(fontSize: 13, color: colors.textMuted),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final n in _recent)
                            ActionChip(
                              label: Text(n),
                              onPressed: () => setState(() {
                                _controller.text = n;
                                _showEmpty = false;
                              }),
                              shape: const StadiumBorder(),
                              side: BorderSide(color: colors.borderSoft),
                              backgroundColor: colors.background,
                              labelStyle: TextStyle(
                                color: colors.textPrimary,
                                fontSize: 15,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: readablePadding(
                  context,
                  const EdgeInsets.fromLTRB(24, 0, 24, 16),
                ),
                child: Pressable(
                  onTap: _go,
                  child: Container(
                    key: const Key('goButton'),
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    color: colors.accent,
                    alignment: Alignment.center,
                    child: Text(
                      _kind.action,
                      style: TextStyle(
                        color: colors.onAccent,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NameField extends StatelessWidget {
  const _NameField({
    required this.controller,
    required this.error,
    required this.shakeKey,
    required this.onChanged,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final bool error;
  final int shakeKey;
  final VoidCallback onChanged;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ShakeX(
      trigger: shakeKey,
      child: TextField(
        controller: controller,
        maxLength: 12,
        textInputAction: TextInputAction.done,
        onChanged: (_) => onChanged(),
        onSubmitted: (_) => onSubmit(),
        cursorColor: colors.accent,
        style: TextStyle(
          fontSize: 36,
          fontWeight: FontWeight.w900,
          color: colors.textPrimary,
        ),
        decoration: InputDecoration(
          labelText: '名前',
          hintText: 'ニックネームでも',
          errorText: error ? '名前を入れてください' : null,
          floatingLabelBehavior: FloatingLabelBehavior.always,
          labelStyle: TextStyle(
            color: colors.textSecondary,
            fontWeight: FontWeight.w700,
          ),
          hintStyle: TextStyle(color: colors.borderSoft),
          counterText: '',
          enabledBorder: UnderlineInputBorder(
            borderSide: BorderSide(color: colors.textPrimary, width: 3),
          ),
          focusedBorder: UnderlineInputBorder(
            borderSide: BorderSide(color: colors.accent, width: 3),
          ),
        ),
      ),
    );
  }
}

class _KindTile extends StatelessWidget {
  const _KindTile({
    required this.kind,
    required this.selected,
    required this.onTap,
  });

  final DrawKind kind;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fg = selected ? colors.onAccent : colors.textPrimary;
    return Semantics(
      selected: selected,
      button: true,
      child: Pressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? colors.accent : colors.surface,
            border: Border.all(
              color: selected
                  ? colors.accent
                  : kind == DrawKind.party
                  ? colors.decorativeAccent
                  : colors.textPrimary,
              width: 2,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  kind.title,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: fg,
                  ),
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  kind.sub,
                  style: TextStyle(
                    fontSize: 12,
                    color: selected
                        ? const Color(0xFFF2DFE6)
                        : colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
