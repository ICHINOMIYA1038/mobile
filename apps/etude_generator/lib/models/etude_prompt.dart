import 'dart:convert';

class EtudePrompt {
  const EtudePrompt({
    required this.id,
    required this.players,
    required this.genre,
    required this.durationMinutes,
    required this.characters,
    required this.relationship,
    required this.place,
    required this.situation,
    required this.secret,
    required this.constraint,
    this.reflectionQuestions = const [],
    this.ties = const [],
  });

  final String id;
  final int players;
  final String genre;
  final int durationMinutes;
  final List<String> characters;
  final String relationship;
  final String place;
  final String situation;
  final String secret;
  final String constraint;
  final List<String> reflectionQuestions;

  /// 縛りの画面で重ねた追加の縛り（テープ）。[constraint] とは別に持つ。
  final List<String> ties;

  EtudePrompt withTies(List<String> value) => EtudePrompt(
    id: id,
    players: players,
    genre: genre,
    durationMinutes: durationMinutes,
    characters: characters,
    relationship: relationship,
    place: place,
    situation: situation,
    secret: secret,
    constraint: constraint,
    reflectionQuestions: reflectionQuestions,
    ties: List.unmodifiable(value),
  );

  /// カードや実演画面の見出し。場所の末尾の句点は落とす。
  /// 以前は「場所で、状況」を連結していたが、状況が2〜3文ある題材が半数を占め、
  /// 見出しが100〜290字の太字段落になっていたため場所だけにした。
  String get title => place.replaceFirst(RegExp(r'[。．]+$'), '');

  Map<String, Object> toJson() => {
    'id': id,
    'players': players,
    'genre': genre,
    'durationMinutes': durationMinutes,
    'characters': characters,
    'relationship': relationship,
    'place': place,
    'situation': situation,
    'secret': secret,
    'constraint': constraint,
    'reflectionQuestions': reflectionQuestions,
    'ties': ties,
  };

  factory EtudePrompt.fromJson(Map<String, dynamic> json) => EtudePrompt(
    id: json['id'] as String,
    players: json['players'] as int,
    genre: json['genre'] as String,
    durationMinutes: json['durationMinutes'] as int,
    characters: (json['characters'] as List).cast<String>(),
    relationship: json['relationship'] as String,
    place: json['place'] as String,
    situation: json['situation'] as String,
    secret: json['secret'] as String,
    constraint: json['constraint'] as String,
    reflectionQuestions:
        (json['reflectionQuestions'] as List?)?.cast<String>() ?? const [],
    ties: (json['ties'] as List?)?.cast<String>() ?? const [],
  );

  String encode() => jsonEncode(toJson());

  static EtudePrompt decode(String source) =>
      EtudePrompt.fromJson(jsonDecode(source) as Map<String, dynamic>);
}
