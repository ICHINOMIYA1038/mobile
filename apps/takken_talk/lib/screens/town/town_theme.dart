import 'package:flutter/material.dart';

import '../../widgets/teacher.dart';

/// 町の画面の色。場面の絵（assets/town/）と先生の絵から取った
class Town {
  Town._();
  static const night = Color(0xFF262262);
  static const nightSoft = Color(0xFF3D3A86);
  static const ink = Color(0xFF1F1B4D);
  static const inkSoft = Color(0xFF5D5987);
  static const skyTop = Color(0xFFF6B873);
  static const sky = Color(0xFFFBD9A8);
  static const cream = Color(0xFFFDF0DA);
  static const paper = Color(0xFFFFFDF8);
  static const ground = Color(0xFFE2B276);
  static const line = Color(0xFFE6D9C3);
  static const lamp = Color(0xFFFFB42C);
  static const fading = Color(0xFFB57A4A);
  static const dark = Color(0xFF4A4796);
  static const roof = Color(0xFF8A4A2A);
  static const door = Color(0xFFE8A55A);
  static const red = Color(0xFFD63A32);

  static const font = 'ZenMaruGothic';
  static TextStyle maru(double size, {Color color = ink, double height = 1.45}) => TextStyle(fontFamily: font, fontWeight: FontWeight.w700, fontSize: size, height: height, color: color);

  /// ボタンや入力欄を町の色にする（元の画面の部品を町の中で使うときも、これで包む）
  static ThemeData theme(BuildContext context) {
    final base = Theme.of(context);
    return base.copyWith(
      colorScheme: ColorScheme.fromSeed(seedColor: night, primary: night, surface: paper),
      scaffoldBackgroundColor: cream,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: night,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(58),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          textStyle: maru(18, color: Colors.white),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: paper,
          foregroundColor: ink,
          minimumSize: const Size.fromHeight(54),
          side: const BorderSide(color: night, width: 2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          textStyle: maru(17),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: ink, minimumSize: const Size(44, 44), textStyle: maru(15)),
      ),
    );
  }

  static String scene(String chapterId) => 'assets/town/$chapterId.webp';
}

/// 白い枠の無い先生の絵。cheer の切り抜きは無いので happy を使う
class TownTeacher extends StatelessWidget {
  const TownTeacher({super.key, required this.mood, this.height = 104});
  final TeacherMood mood;
  final double height;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220),
      child: Image.asset('assets/town/t_${mood == TeacherMood.cheer ? 'happy' : mood.name}.webp', key: ValueKey(mood), height: height, gaplessPlayback: true),
    ),
  );
}
