import 'package:flutter/material.dart';

/// 配信のシチュエーション（場面）。ガチャ画面のチップ・お題の分類軸になる。
class Situation {
  const Situation({
    required this.id,
    required this.label,
    required this.short,
    required this.description,
    required this.icon,
  });

  final String id;
  final String label;

  /// ガチャ画面のチップと札に出す短い名前。
  final String short;
  final String description;
  final IconData icon;
}

/// 並びは配信の流れ順（始まり → 困ったとき → 相手別 → 終わり）。
const kSituations = [
  Situation(
    id: 'opening',
    label: 'オープニング',
    short: '開始',
    description: '配信開始の挨拶ネタ',
    icon: Icons.wb_sunny_rounded,
  ),
  Situation(
    id: 'silence',
    label: '無言になった',
    short: '無言になった',
    description: 'ひとりで話せるつなぎのネタ',
    icon: Icons.volume_off_rounded,
  ),
  Situation(
    id: 'no_comments',
    label: 'コメントが来ない',
    short: 'コメントが来ない',
    description: '一言で返せる軽いお題',
    icon: Icons.chat_bubble_outline_rounded,
  ),
  Situation(
    id: 'newcomer',
    label: '初見さん向け',
    short: '初見さん',
    description: '自己紹介・アイスブレイク',
    icon: Icons.emoji_people_rounded,
  ),
  Situation(
    id: 'regular',
    label: '常連さん向け',
    short: '常連さん',
    description: '固定リスナー向けの小ネタ',
    icon: Icons.favorite_rounded,
  ),
  Situation(
    id: 'game_bridge',
    label: 'ゲーム実況つなぎ',
    short: 'ゲームの合間',
    description: 'プレイの合間の一言ネタ',
    icon: Icons.videogame_asset_rounded,
  ),
  Situation(
    id: 'collab',
    label: 'コラボ配信',
    short: 'コラボ',
    description: '他の配信者とのアイスブレイク',
    icon: Icons.groups_rounded,
  ),
  Situation(
    id: 'endurance',
    label: '耐久・長時間配信',
    short: '耐久',
    description: 'ストックが尽きないロングテールネタ',
    icon: Icons.hourglass_bottom_rounded,
  ),
  Situation(
    id: 'audience_participation',
    label: 'リスナー参加型',
    short: 'リスナー参加',
    description: '投票・質問形式のお題',
    icon: Icons.how_to_vote_rounded,
  ),
  Situation(
    id: 'closing',
    label: '締め',
    short: '締め',
    description: '配信の終わり際のネタ',
    icon: Icons.nightlight_round,
  ),
];

/// 困ったときにすぐ押せるよう、チップで目立たせる場面。
const kHotSituationIds = {'silence', 'no_comments'};

Situation situationById(String id) => kSituations.firstWhere(
  (s) => s.id == id,
  orElse: () => kSituations.first,
);
