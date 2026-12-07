import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../../data/custom_prompt_repository.dart';
import '../../data/situations.dart';
import '../../models/prompt.dart';
import '../theme.dart';
import '../widgets/dashed_border.dart';
import '../widgets/dot_pattern_background.dart';

/// カスタムお題の最大文字数。カードや共有文に収まる長さ。
const kCustomPromptMaxLength = 100;

class CustomPromptScreen extends StatefulWidget {
  const CustomPromptScreen({super.key});

  @override
  State<CustomPromptScreen> createState() => _CustomPromptScreenState();
}

class _CustomPromptScreenState extends State<CustomPromptScreen> {
  final _repository = CustomPromptRepository();
  List<Prompt> _all = [];
  String _selectedSituationId = kSituations.first.id;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final all = await _repository.load();
    if (!mounted) return;
    setState(() {
      _all = all;
      _loading = false;
    });
  }

  List<Prompt> get _filtered =>
      _all.where((p) => p.situationId == _selectedSituationId).toList();

  Future<void> _remove(Prompt prompt) async {
    final index = _all.indexWhere((p) => p.id == prompt.id);
    setState(() => _all.removeWhere((p) => p.id == prompt.id));
    await _repository.remove(prompt.id);
    if (!mounted) return;
    // 払うだけで消えるので、間違えたときに戻せるようにする。
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: const Text('ネタを消しました'),
        action: SnackBarAction(
          label: '元に戻す',
          onPressed: () => _restore(prompt, index),
        ),
      ),
    );
  }

  Future<void> _restore(Prompt prompt, int index) async {
    final all = await _repository.load();
    if (all.any((p) => p.id == prompt.id)) return;
    all.insert(index.clamp(0, all.length), prompt);
    await _repository.save(all);
    if (!mounted) return;
    setState(() => _all = all);
  }

  Future<void> _showAddDialog() async {
    final controller = TextEditingController();
    var situationId = _selectedSituationId;

    final text = await showDialog<String>(
      context: context,
      // 書きかけで外を押しても消えないように、閉じるのは「キャンセル」だけ。
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              // 小さい画面で文字を大きくし、キーボードが出ると中身が入りきらないので送れるようにする。
              scrollable: true,
              title: const Text('自分のネタを足す'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: controller,
                    autofocus: true,
                    maxLines: 3,
                    maxLength: kCustomPromptMaxLength,
                    decoration: const InputDecoration(hintText: 'ネタの内容'),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                  const SizedBox(height: 16),
                  DropdownButton<String>(
                    value: situationId,
                    isExpanded: true,
                    items: kSituations
                        .map(
                          (s) => DropdownMenuItem(
                            value: s.id,
                            child: Text(s.label),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value == null) return;
                      setDialogState(() => situationId = value);
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('キャンセル'),
                ),
                FilledButton(
                  onPressed: controller.text.trim().isEmpty
                      ? null
                      : () => Navigator.of(
                          dialogContext,
                        ).pop(controller.text.trim()),
                  child: const Text('追加'),
                ),
              ],
            );
          },
        );
      },
    );

    if (text == null || text.isEmpty) return;
    if (_all.any((p) => p.situationId == situationId && p.text == text)) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('同じネタがもうあります')));
      return;
    }

    final prompt = Prompt(
      id: 'custom-${DateTime.now().millisecondsSinceEpoch}',
      situationId: situationId,
      text: text,
      isCustom: true,
    );
    await _repository.add(prompt);
    if (!mounted) return;
    setState(() {
      _all.add(prompt);
      _selectedSituationId = situationId;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('自分のネタ')),
      body: DotPatternBackground(
        dotColor: colors.dotPattern,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  SizedBox(
                    height: 56,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      itemCount: kSituations.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final situation = kSituations[index];
                        return ChoiceChip(
                          label: Text(situation.label),
                          selected: _selectedSituationId == situation.id,
                          onSelected: (_) => setState(
                            () => _selectedSituationId = situation.id,
                          ),
                        );
                      },
                    ),
                  ),
                  Expanded(
                    child: _filtered.isEmpty
                        ? Center(
                            child: Text(
                              'この場面の自分のネタはまだありません。\n右下の＋で足せます',
                              style: Theme.of(context).textTheme.bodyMedium,
                              textAlign: TextAlign.center,
                            ),
                          )
                        : ListView.builder(
                            // 右下の＋で最後の行の端が隠れないよう、下を空ける。
                            padding: readablePadding(
                              context,
                              const EdgeInsets.fromLTRB(16, 16, 16, 96),
                            ),
                            itemCount: _filtered.length,
                            itemBuilder: (context, index) {
                              final prompt = _filtered[index];
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Dismissible(
                                  key: ValueKey(prompt.id),
                                  direction: DismissDirection.endToStart,
                                  background: Container(
                                    alignment: Alignment.centerRight,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.errorContainer,
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                    child: const Icon(Icons.delete_rounded),
                                  ),
                                  onDismissed: (_) => _remove(prompt),
                                  child: DashedBorderContainer(
                                    color: colors.textMuted.withValues(
                                      alpha: 0.5,
                                    ),
                                    fillColor: colors.cardBackground,
                                    borderRadius: 18,
                                    padding: const EdgeInsets.all(16),
                                    child: Text(
                                      prompt.text,
                                      style: handwritingStyle(
                                        context,
                                        fontSize: 18,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddDialog,
        child: const Icon(Icons.add_rounded),
      ),
    );
  }
}
