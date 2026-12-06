import 'package:flutter/foundation.dart';

/// 下のタブの番号（0 半券帳・1 予定・2 まとめ・3 みんな）。ほかの画面からタブを切り替えるのに使う
final shellTab = ValueNotifier<int>(0);
