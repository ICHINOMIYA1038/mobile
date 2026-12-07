import 'package:app_polish/app_polish.dart';
import 'package:flutter/material.dart';

import '../../data/recent_names.dart';
import '../../logic/party.dart';
import '../../theme/app_colors.dart';
import '../widgets/action_button.dart';
import '../widgets/paper_background.dart';
import 'party_screen.dart';

/// パーティの仲間の名前を入れる画面。広告は置かない。
class PartyInputScreen extends StatefulWidget {
  const PartyInputScreen({super.key, this.firstName = ''});

  final String firstName;

  @override
  State<PartyInputScreen> createState() => _PartyInputScreenState();
}

class _PartyInputScreenState extends State<PartyInputScreen> {
  late final List<TextEditingController> _fields = List.generate(
    partyMaxMembers,
    (i) => TextEditingController(text: i == 0 ? widget.firstName.trim() : ''),
  );
  List<String> _recent = const [];

  @override
  void initState() {
    super.initState();
    for (final f in _fields) {
      f.addListener(_refresh);
    }
    RecentNames.load().then((names) {
      if (mounted) setState(() => _recent = names);
    });
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    for (final f in _fields) {
      f.dispose();
    }
    super.dispose();
  }

  List<String> get _names => cleanPartyNames(_fields.map((f) => f.text));

  void _fillNext(String name) {
    if (_names.contains(name)) return;
    for (final f in _fields) {
      if (f.text.trim().isEmpty) {
        f.text = name;
        return;
      }
    }
  }

  Future<void> _go() async {
    final names = _names;
    if (names.length < partyMinMembers) return;
    FocusScope.of(context).unfocus();
    final navigator = Navigator.of(context);
    await RecentNames.add(names.reversed);
    await navigator.push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'party'),
        builder: (_) => PartyScreen(names: names),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final ready = _names.length >= partyMinMembers;
    final chips = _recent.where((n) => !_names.contains(n)).toList();
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: colors.background,
        foregroundColor: colors.textPrimary,
        title: const Text(
          'パーティ診断',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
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
                    const EdgeInsets.fromLTRB(24, 8, 24, 24),
                  ),
                  children: [
                    for (var i = 0; i < partyMaxMembers; i++) ...[
                      TextField(
                        key: Key('partyName$i'),
                        controller: _fields[i],
                        maxLength: 12,
                        textInputAction: i == partyMaxMembers - 1
                            ? TextInputAction.done
                            : TextInputAction.next,
                        cursorColor: colors.accent,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: colors.textPrimary,
                        ),
                        decoration: InputDecoration(
                          labelText: i < partyMinMembers
                              ? '${i + 1} 人目'
                              : '${i + 1} 人目（なくても可）',
                          counterText: '',
                          labelStyle: TextStyle(color: colors.textSecondary),
                          enabledBorder: UnderlineInputBorder(
                            borderSide: BorderSide(
                              color: colors.textPrimary,
                              width: 2,
                            ),
                          ),
                          focusedBorder: UnderlineInputBorder(
                            borderSide: BorderSide(
                              color: colors.accent,
                              width: 3,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (chips.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        '最近の名前',
                        style: TextStyle(fontSize: 13, color: colors.textMuted),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final n in chips)
                            ActionChip(
                              label: Text(n),
                              onPressed: () => _fillNext(n),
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
                child: AnimatedOpacity(
                  opacity: ready ? 1 : 0.4,
                  duration: const Duration(milliseconds: 150),
                  child: ActionButton(
                    key: const Key('partyGo'),
                    label: 'パーティを組む',
                    primary: true,
                    onTap: _go,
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
