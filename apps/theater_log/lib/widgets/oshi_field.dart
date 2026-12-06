import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../catalog/theater_log.dart';
import '../theme.dart';
import 'form_parts.dart';

/// 推し（出演者・劇団）の札。名前を書いて足し、× で外す。前に付けた名前は候補に出す
class OshiField extends StatefulWidget {
  const OshiField({super.key, required this.values, required this.onChanged, this.autofocus = false});
  final List<String> values;
  final ValueChanged<List<String>> onChanged;
  final bool autofocus;

  @override
  State<OshiField> createState() => _OshiFieldState();
}

class _OshiFieldState extends State<OshiField> {
  final _input = TextEditingController();
  late final _focus = FocusNode()..addListener(() => setState(() {}));

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add(String raw) {
    final name = raw.trim();
    _input.clear();
    if (name.isEmpty || widget.values.contains(name)) return setState(() {});
    widget.onChanged([...widget.values, name]);
  }

  @override
  Widget build(BuildContext context) {
    final recent = AppScope.of(context).log.recentOshi().where((n) => !widget.values.contains(n)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.values.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 2),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final n in widget.values)
                  InputChip(
                    key: Key('oshi-chip-$n'),
                    label: Text(n, style: const TextStyle(fontWeight: FontWeight.w800)),
                    backgroundColor: Palette.card,
                    side: const BorderSide(color: Palette.vermilion, width: 1.5),
                    deleteIconColor: Palette.ink,
                    onDeleted: () => widget.onChanged(widget.values.where((v) => v != n).toList()),
                  ),
              ],
            ),
          ),
        TextField(
          key: const Key('oshi-input'),
          controller: _input,
          focusNode: _focus,
          autofocus: widget.autofocus,
          style: fieldStyle,
          textInputAction: TextInputAction.done,
          onSubmitted: _add,
          decoration: lineDecoration(
            '出演者や劇団の名前',
            suffix: IconButton(key: const Key('oshi-add'), tooltip: '足す', icon: const Icon(Icons.add, color: Palette.ink), onPressed: () => _add(_input.text)),
          ),
        ),
        if (_focus.hasFocus || widget.autofocus) Suggestions(values: recent, onPick: _add),
      ],
    );
  }
}

/// 記録したあとで、推しだけを書き足すシート
class OshiSheet extends StatefulWidget {
  const OshiSheet({super.key, required this.entry});
  final TheaterLogEntry entry;

  static Future<void> open(BuildContext context, TheaterLogEntry entry) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    backgroundColor: Palette.paper,
    routeSettings: const RouteSettings(name: 'oshi_sheet'),
    builder: (_) => OshiSheet(entry: entry),
  );

  @override
  State<OshiSheet> createState() => _OshiSheetState();
}

class _OshiSheetState extends State<OshiSheet> {
  late List<String> _values = [...widget.entry.oshi];

  Future<void> _save() async {
    final log = AppScope.of(context).log;
    final nav = Navigator.of(context);
    final current = log.entries.where((e) => e.id == widget.entry.id).firstOrNull ?? widget.entry;
    await log.upsert(current.copyWithDetails(oshi: _values));
    nav.pop();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('推しは？', style: TextStyle(fontFamily: displayFont, fontWeight: FontWeight.w800, fontSize: 25, color: Palette.sumi)),
            OshiField(values: _values, autofocus: true, onChanged: (v) => setState(() => _values = v)),
            const SizedBox(height: 16),
            FilledButton(key: const Key('oshi-save'), style: FilledButton.styleFrom(backgroundColor: Palette.sumi, padding: const EdgeInsets.symmetric(vertical: 14)), onPressed: _save, child: const Text('付ける')),
          ],
        ),
      ),
    ),
  );
}
