import 'package:flutter/material.dart';

import '../theme.dart';

/// 先生の表情。絵は assets/teacher/<name>.png
enum TeacherMood { hello, explain, happy, cheer }

/// 先生の顔（丸い枠）。会話の返答の頭・ホームに出す
class TeacherAvatar extends StatelessWidget {
  const TeacherAvatar({super.key, this.mood = TeacherMood.hello, this.size = 40});
  final TeacherMood mood;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: Palette.paper, shape: BoxShape.circle, border: Border.all(color: Palette.lineStrong)),
      child: Image.asset(
        'assets/teacher/${mood.name}.png',
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => const Icon(Icons.school, color: Palette.primary),
      ),
    ),
  );
}

/// 会話で、先生の返答の頭に付ける顔と名前
class TeacherLabel extends StatelessWidget {
  const TeacherLabel({super.key, this.mood = TeacherMood.explain, this.size = 40});
  final TeacherMood mood;
  final double size;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220),
        child: TeacherAvatar(key: ValueKey(mood), mood: mood, size: size),
      ),
      const SizedBox(width: 10),
      const Text(
        '先生',
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Palette.primaryStrong),
      ),
    ],
  );
}
