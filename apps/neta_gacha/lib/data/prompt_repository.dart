import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/prompt.dart';

/// 同梱お題はシチュエーションごとに別ファイル(assets/prompts/以下、シチュエーションIDと
/// 同じ名前のjson)に分けている。1ファイルに全シチュエーション分をまとめると、
/// コンテンツを増やすたびに無関係なシチュエーションの分まで毎回読み込むことになり
/// 無駄が大きいため。
///
/// 「無言になった」「締め」のような困りごと別の場面は、ほかの場面のお題も使い回す。
/// その分は json の `refs` に元の ID を並べる（文を写さないので、「話した」の印が
/// どちらの場面から引いても同じお題に付く）。
class PromptRepository {
  final Map<String, List<Prompt>> _cache = {};
  final Map<String, List<String>> _refs = {};

  Future<List<Prompt>> _loadOwn(String situationId) async {
    final cached = _cache[situationId];
    if (cached != null) return cached;
    final raw = await rootBundle.loadString(
      'assets/prompts/$situationId.json',
    );
    final json = jsonDecode(raw) as Map<String, dynamic>;
    final list = (json['prompts'] as List)
        .map((e) => Prompt.fromJson(e as Map<String, dynamic>))
        .toList();
    _refs[situationId] = (json['refs'] as List? ?? const []).cast<String>();
    return _cache[situationId] = list;
  }

  Future<List<Prompt>> loadForSituation(String situationId) async {
    final own = await _loadOwn(situationId);
    final refs = _refs[situationId] ?? const [];
    if (refs.isEmpty) return own;

    final borrowed = <Prompt>[];
    final bySource = <String, List<String>>{};
    for (final id in refs) {
      final source = id.substring(0, id.lastIndexOf('-'));
      bySource.putIfAbsent(source, () => []).add(id);
    }
    for (final entry in bySource.entries) {
      final list = await _loadOwn(entry.key);
      borrowed.addAll(list.where((p) => entry.value.contains(p.id)));
    }
    return [...own, ...borrowed];
  }
}
