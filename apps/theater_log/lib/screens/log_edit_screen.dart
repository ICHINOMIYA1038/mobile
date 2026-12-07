import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../account/community_api.dart';
import '../account/ng_words.dart';
import '../app_scope.dart';
import '../catalog/log_photos.dart';
import 'package:gikyoku_catalog/gikyoku_catalog.dart';
import '../catalog/theater_log.dart';
import '../theme.dart';
import '../widgets/community_widgets.dart';
import '../widgets/form_parts.dart';
import '../widgets/oshi_field.dart';
import 'account_screen.dart';
import 'venue_stamps_screen.dart';

class LogEditScreen extends StatefulWidget {
  const LogEditScreen({super.key, this.entry, this.play, this.draft, this.productionLabel});
  final TheaterLogEntry? entry;
  final Play? play;

  /// 入力の途中から続けるときの下書き。まだ保存されていない
  final TheaterLogEntry? draft;
  final String? productionLabel;

  static Future<void> open(BuildContext context, {TheaterLogEntry? entry, Play? play, TheaterLogEntry? draft, String? productionLabel}) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => LogEditScreen(entry: entry, play: play, draft: draft, productionLabel: productionLabel), fullscreenDialog: true, settings: const RouteSettings(name: 'log_edit')),
  );

  @override
  State<LogEditScreen> createState() => _LogEditScreenState();
}

class _LogEditScreenState extends State<LogEditScreen> {
  TheaterLogEntry? get _seed => widget.entry ?? widget.draft;
  late final _group = TextEditingController(text: _seed?.group);
  late final _venue = TextEditingController(text: _seed?.venue);
  late final _note = TextEditingController(text: _seed?.note);
  late DateTime _date = _seed?.watchedOn ?? DateUtils.dateOnly(DateTime.now());
  late int? _rating = _seed?.rating;
  late Play? _play = widget.play;
  late final _seat = TextEditingController(text: _seed?.seat);
  late final _price = TextEditingController(text: _seed?.price?.toString());
  late final _travel = TextEditingController(text: _seed?.travel?.toString());
  late final _goods = TextEditingController(text: _seed?.goods?.toString());
  late List<String> _oshi = [...?_seed?.oshi];
  late String? _showTime = _seed?.showTime;
  late bool _public = widget.entry?.visibility == 'public';
  late int? _productionId = _seed?.productionId;
  late String? _productionLabel = widget.productionLabel;
  late final List<String> _photos = [...?widget.entry?.photos];
  // 保存せずに閉じたら消す写真
  final List<String> _added = [];
  bool _saved = false;
  TextEditingController? _title;

  /// 開いたときの中身。閉じるときに比べて、直しかけなら確かめる
  late final String _opened = _signature(_seed?.title ?? widget.play?.title ?? '');

  String _signature([String? title]) => [
    title ?? _title?.text.trim() ?? '',
    _group.text.trim(),
    _venue.text.trim(),
    _note.text.trim(),
    _date.toIso8601String(),
    _rating,
    _seat.text.trim(),
    _price.text.trim(),
    _travel.text.trim(),
    _goods.text.trim(),
    _oshi.join('|'),
    _showTime,
    _public,
    _productionId,
    _photos.join('|'),
  ].join('\u0001');

  @override
  void initState() {
    super.initState();
    _opened;
  }

  /// 保存せずに閉じようとしたとき。何も変えていなければそのまま閉じる
  Future<void> _leave() async {
    if (_saved || _signature() == _opened) {
      Navigator.of(context).pop();
      return;
    }
    final quit = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('保存せずに閉じますか？'),
        content: const Text('直した内容は保存されません。'),
        actions: [
          TextButton(key: const Key('edit-discard'), onPressed: () => Navigator.pop(c, true), child: const Text('閉じる')),
          TextButton(key: const Key('edit-keep'), onPressed: () => Navigator.pop(c, false), child: const Text('続ける')),
        ],
      ),
    );
    if (quit == true && mounted) Navigator.of(context).pop();
  }

  // 劇団と劇場の候補は、その欄を触っている間だけ出す
  late final _groupFocus = FocusNode()..addListener(_focusChanged);
  late final _venueFocus = FocusNode()..addListener(_focusChanged);
  void _focusChanged() => setState(() {});

  @override
  void dispose() {
    _group.dispose();
    _venue.dispose();
    _groupFocus.dispose();
    _venueFocus.dispose();
    _note.dispose();
    _seat.dispose();
    _price.dispose();
    _travel.dispose();
    _goods.dispose();
    if (!_saved) {
      for (final name in _added) {
        LogPhotos.delete(name);
      }
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(1970), lastDate: DateTime(now.year + 1, 12, 31), locale: const Locale('ja'));
    if (picked != null) setState(() => _date = picked);
  }

  String? _text(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  static int? _yen(TextEditingController c) => int.tryParse(c.text.replaceAll(RegExp(r'[,，円¥￥\s]'), ''));

  bool _saving = false;

  Future<void> _save() async {
    // 2 回押しても 1 回だけ保存する（2 回目の pop で下の画面まで閉じないように）
    if (_saving) return;
    final title = _title?.text.trim() ?? '';
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('作品名を入れてください')));
      return;
    }
    // 作品名を書き換えたら、前に選んだ作品とのつながりは外す
    final play = _play?.title == title ? _play : null;
    final old = widget.entry;
    final linkedId = play?.id ?? (old?.title == title ? old?.playId : null);
    // 公開させない言葉やリンクを含む感想は、非公開で保存して理由を伝える（サーバーも同じ決まりで弾く）
    final held = _public ? ngReason(_note.text) : null;
    if (held != null) {
      _public = false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(held == 'link' ? 'リンクを含む感想は公開できないため、非公開で保存しました' : '公開できない言葉が含まれているため、非公開で保存しました')),
      );
    }
    _saving = true;
    await AppScope.of(context).log.upsert(
      TheaterLogEntry(
        id: old?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
        title: title,
        watchedOn: _date,
        playId: linkedId,
        author: play?.author ?? (old?.title == title ? old?.author : null),
        group: _text(_group),
        venue: _text(_venue),
        rating: _rating,
        note: _note.text.trim(),
        showTime: _showTime,
        seat: _text(_seat),
        price: _yen(_price),
        oshi: _oshi,
        travel: _yen(_travel),
        goods: _yen(_goods),
        photos: _photos,
        productionId: _productionId,
        visibility: _public ? 'public' : 'private',
        hidden: old?.hidden ?? false,
      ),
    );
    _saved = true;
    for (final name in _removed) {
      await LogPhotos.delete(name);
    }
    if (mounted) Navigator.of(context).pop();
  }

  final List<String> _removed = [];

  bool _adding = false;

  /// 残りの枚数まで、まとめて選べる
  Future<void> _addPhotos() async {
    final room = LogPhotos.maxPerEntry - _photos.length;
    if (room <= 0 || _adding) return;
    setState(() => _adding = true);
    try {
      final picked = room == 1
          ? [?await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2000, imageQuality: 85)]
          : await ImagePicker().pickMultiImage(maxWidth: 2000, imageQuality: 85, limit: room);
      final names = <String>[];
      for (final x in picked.take(room)) {
        names.add(await LogPhotos.save(File(x.path)));
      }
      if (!mounted) {
        for (final n in names) {
          LogPhotos.delete(n);
        }
        return;
      }
      setState(() {
        _photos.addAll(names);
        _added.addAll(names);
      });
      if (picked.length > room && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('写真は 1 つの記録に ${LogPhotos.maxPerEntry} 枚までです。先の $room 枚を入れました')));
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('写真を読み込めませんでした。写真へのアクセスを許可しているか確かめてください')));
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  void _removePhoto(String name) => setState(() {
    _photos.remove(name);
    // 今回足した写真はすぐ消す。保存済みの写真は、保存を押すまで残す
    if (_added.remove(name)) {
      LogPhotos.delete(name);
    } else {
      _removed.add(name);
    }
  });

  /// 押した写真を 1 枚目（半券帳の表紙）にする
  void _makeCover(String name) => setState(() {
    _photos
      ..remove(name)
      ..insert(0, name);
  });

  Future<void> _togglePublic(bool on) async {
    if (!on) return setState(() => _public = false);
    final scope = AppScope.of(context);
    if (!scope.auth.signedIn) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('公開にはログインが必要です'),
          content: const Text('感想を公開するにはログインしてください。'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('やめる')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ログイン')),
          ],
        ),
      );
      if (go != true || !mounted) return;
      await AccountScreen.open(context);
      if (!mounted || !scope.auth.signedIn) return;
    }
    if (scope.auth.user?.banned == true) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('運営の判断により、感想の公開を止めています。記録は引き続き使えます')));
      return;
    }
    if (await CommunityRules.confirm(context) && mounted) setState(() => _public = true);
  }

  Future<void> _pickProduction() async {
    final picked = await showModalBottomSheet<Production>(
      context: context,
      isScrollControlled: true,
      routeSettings: const RouteSettings(name: 'production_pick'),
      builder: (_) => ProductionPicker(initialQuery: _play?.title ?? _title?.text ?? '', postId: _play?.id),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _productionId = picked.id;
      _productionLabel = picked.label;
      if (_title != null && _title!.text.trim().isEmpty) _title!.text = picked.title;
      if (picked.groupName != null) _group.text = picked.groupName!;
      if (picked.venueName != null) _venue.text = picked.venueName!;
    });
  }

  Future<void> _delete() async {
    final log = AppScope.of(context).log;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('この記録を削除しますか'),
        content: Text(widget.entry!.photos.isEmpty ? '元に戻せません。' : '写真 ${widget.entry!.photos.length} 枚も一緒に消え、元に戻せません。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('やめる')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('削除')),
        ],
      ),
    );
    if (yes == true) {
      await log.remove(widget.entry!.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  // × で閉じるときは、直しかけなら確かめる（保存と削除は自分で閉じる）
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _leave();
    },
    child: _page(context),
  );

  Widget _page(BuildContext context) {
    final plays = AppScope.of(context).catalog.plays;
    final initialTitle = _seed?.title ?? widget.play?.title ?? '';
    final log = AppScope.of(context).log;
    const gap = SizedBox(height: 24);
    void pickInto(TextEditingController c, String v) {
      setState(() => c.text = v);
      FocusManager.instance.primaryFocus?.unfocus();
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.entry == null ? '観劇を記録' : '記録を編集'),
        actions: [TextButton(key: const Key('log-save'), onPressed: _save, child: const Text('保存', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)))],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          const FieldLabel('作品名'),
          Autocomplete<Play>(
            initialValue: TextEditingValue(text: initialTitle),
            displayStringForOption: (p) => p.title,
            optionsBuilder: (v) {
              final q = v.text.trim().toLowerCase();
              if (q.isEmpty) return const Iterable<Play>.empty();
              return plays.where((p) => p.title.toLowerCase().contains(q) || p.author.toLowerCase().contains(q)).take(8);
            },
            onSelected: (p) => setState(() => _play = p),
            optionsViewBuilder: (context, onSelected, options) => Align(
              alignment: Alignment.topLeft,
              child: Material(
                color: Palette.card,
                elevation: 2,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280, maxWidth: 340),
                  child: ListView(
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    children: [
                      for (final p in options) ListTile(dense: true, title: Text(p.title, style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text(p.author), onTap: () => onSelected(p)),
                    ],
                  ),
                ),
              ),
            ),
            fieldViewBuilder: (context, controller, focusNode, onSubmit) {
              _title = controller;
              return TextField(
                key: const Key('log-title'),
                controller: controller,
                focusNode: focusNode,
                style: fieldStyle,
                decoration: lineDecoration('作品名（必須）', helper: '戯曲図書館の作品を選ぶと、台本につながります'),
              );
            },
          ),
          gap,
          if (AppScope.of(context).auth.signedIn) ...[
            const FieldLabel('公演'),
            LineRow(
              key: const Key('log-production'),
              icon: Icons.confirmation_number_outlined,
              text: _productionLabel ?? (_productionId == null ? '公演を選ぶ、または登録する' : '公演を選択済み'),
              placeholder: _productionLabel == null && _productionId == null,
              onTap: _pickProduction,
              trailing: _productionId == null
                  ? null
                  : IconButton(
                      tooltip: '公演を外す',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => setState(() {
                        _productionId = null;
                        _productionLabel = null;
                      }),
                    ),
            ),
            const Padding(padding: EdgeInsets.only(top: 4), child: Text('同じ公演を観た人の感想とつながります', style: TextStyle(fontSize: 12, color: Palette.inkSoft))),
            gap,
          ],
          const FieldLabel('観た日'),
          LineRow(key: const Key('log-date'), text: '${_date.year}年${_date.month}月${_date.day}日', action: '変える', onTap: _pickDate),
          gap,
          const FieldLabel('劇団・団体'),
          TextField(key: const Key('log-group'), controller: _group, focusNode: _groupFocus, style: fieldStyle, decoration: lineDecoration('劇団名')),
          // 同じ作品を別の劇団が上演することがあるので、自動では入れない。触っているときだけ候補を出す
          if (_groupFocus.hasFocus)
            (_play != null && _play!.groups.isNotEmpty)
                ? Suggestions(caption: 'この作品を上演した劇団', values: _play!.groups.take(8).toList(), onPick: (v) => pickInto(_group, v))
                : Suggestions(values: log.recent((e) => e.group), onPick: (v) => pickInto(_group, v)),
          gap,
          const FieldLabel('劇場'),
          TextField(
            key: const Key('log-venue'),
            controller: _venue,
            focusNode: _venueFocus,
            style: fieldStyle,
            decoration: lineDecoration(
              '劇場名',
              suffix: IconButton(
                key: const Key('log-venue-pick'),
                tooltip: '劇場を探す',
                icon: const Icon(Icons.search, color: Palette.ink),
                onPressed: () async {
                  final v = await VenuePickerSheet.open(context);
                  if (v != null && mounted) setState(() => _venue.text = v.name);
                },
              ),
            ),
          ),
          if (_venueFocus.hasFocus) Suggestions(values: log.recent((e) => e.venue), onPick: (v) => pickInto(_venue, v)),
          gap,
          const FieldLabel('評価'),
          Row(
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  key: Key('star-$i'),
                  tooltip: '$i',
                  iconSize: 36,
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _rating = _rating == i ? null : i),
                  icon: Icon((_rating ?? 0) >= i ? Icons.star : Icons.star_border, color: Palette.vermilion),
                ),
            ],
          ),
          gap,
          const FieldLabel('推し（出演者・劇団）'),
          OshiField(values: _oshi, onChanged: (v) => setState(() => _oshi = v)),
          gap,
          const FieldLabel('ひとこと・感想'),
          CustomPaint(
            painter: const RuledPainter(lineHeight: 30, lines: 5),
            child: TextField(
              key: const Key('log-note'),
              controller: _note,
              maxLines: null,
              minLines: 5,
              maxLength: 2000,
              style: const TextStyle(fontSize: 16, height: 30 / 16, color: Palette.ink),
              decoration: const InputDecoration(
                hintText: '心に残った場面や役者のこと',
                hintStyle: TextStyle(fontSize: 16, height: 30 / 16, color: Color(0xFFA3A39D)),
                filled: false,
                isDense: true,
                counterText: '',
                contentPadding: EdgeInsets.zero,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            key: const Key('log-public'),
            contentPadding: EdgeInsets.zero,
            title: const Text('感想をみんなに公開する'),
            subtitle: Text(_public ? 'このアプリの「みんな」と作品のページに、感想、評価、劇団、劇場、観た月、公開の名前が出ます。写真、座席、チケット代は出ません。' : '自分だけが見られます。', style: const TextStyle(fontSize: 12)),
            value: _public,
            onChanged: _togglePublic,
          ),
          const SizedBox(height: 8),
          ExpansionTile(
            key: const Key('log-details'),
            tilePadding: EdgeInsets.zero,
            initiallyExpanded: _showTime != null || _seat.text.isNotEmpty || _price.text.isNotEmpty || _travel.text.isNotEmpty || _goods.text.isNotEmpty || _photos.isNotEmpty,
            title: const Text('写真・座席・チケット代（任意）', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: SegmentedButton<String>(
                  emptySelectionAllowed: true,
                  showSelectedIcon: false,
                  segments: const [ButtonSegment(value: 'matinee', label: Text('昼公演')), ButtonSegment(value: 'soiree', label: Text('夜公演'))],
                  selected: {?_showTime},
                  onSelectionChanged: (v) => setState(() => _showTime = v.isEmpty ? null : v.first),
                ),
              ),
              const SizedBox(height: 12),
              TextField(controller: _seat, style: fieldStyle, decoration: lineDecoration('座席（例: C列12番）')),
              const SizedBox(height: 12),
              TextField(key: const Key('log-price'), controller: _price, keyboardType: TextInputType.number, style: fieldStyle, decoration: lineDecoration('チケット代（円）')),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: TextField(key: const Key('log-travel'), controller: _travel, keyboardType: TextInputType.number, style: fieldStyle, decoration: lineDecoration('遠征（交通・宿）'))),
                  const SizedBox(width: 16),
                  Expanded(child: TextField(key: const Key('log-goods'), controller: _goods, keyboardType: TextInputType.number, style: fieldStyle, decoration: lineDecoration('グッズ'))),
                ],
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _photos.length < 2 ? '写真（${LogPhotos.maxPerEntry} 枚まで）' : '写真 ${_photos.length} / ${LogPhotos.maxPerEntry} 枚　押すと表紙にできます',
                  style: const TextStyle(fontSize: 12, color: Palette.inkSoft),
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (i, name) in _photos.indexed)
                    SizedBox(
                      key: Key('edit-photo-$i'),
                      width: 84,
                      height: 84,
                      child: Stack(
                        children: [
                          // 写真が読めなくても（消えていても）押せるようにする
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: i == 0 ? null : () => _makeCover(name),
                            child: ClipRRect(borderRadius: BorderRadius.circular(6), child: LogPhotoImage(name: name, size: 84)),
                          ),
                          if (i == 0 && _photos.length > 1)
                            Positioned(
                              left: 4,
                              bottom: 4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(3)),
                                child: const Text('表紙', style: TextStyle(fontSize: 10, color: Colors.white)),
                              ),
                            ),
                          // 指で押しやすいよう、見た目より広く取る
                          Positioned(
                            right: -6,
                            top: -6,
                            child: IconButton(
                              key: Key('edit-photo-remove-$i'),
                              tooltip: '写真を外す',
                              onPressed: () => _removePhoto(name),
                              icon: const CircleAvatar(radius: 11, backgroundColor: Colors.black54, child: Icon(Icons.close, size: 14, color: Colors.white)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (_photos.length < LogPhotos.maxPerEntry)
                    SizedBox(
                      width: 84,
                      height: 84,
                      child: OutlinedButton(
                        key: const Key('edit-photo-add'),
                        onPressed: _adding ? null : _addPhotos,
                        style: OutlinedButton.styleFrom(padding: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))),
                        child: _adding ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.add_a_photo_outlined),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
          if (widget.entry != null) ...[
            const SizedBox(height: 16),
            TextButton(onPressed: _delete, child: const Text('この記録を削除', style: TextStyle(color: Palette.vermilion))),
          ],
        ],
      ),
    );
  }
}
