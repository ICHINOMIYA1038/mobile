import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../data/ad_service.dart';
import '../data/custom_prompt_repository.dart';
import '../data/favorites_repository.dart';
import '../data/history_repository.dart';
import '../data/ng_settings_repository.dart';
import '../data/prompt_repository.dart';
import '../data/talked_repository.dart';
import '../models/prompt.dart';
import '../models/rarity.dart';

/// ガチャの抽選を司る。ガチャ画面と配信モードで同じ 1 個を使う。
///
/// プール構築(同梱+カスタム、NGタグでフィルタ) → 抽選(話していないお題 → 直近に出して
/// いないお題の順に優先) → 履歴記録 → 「話した」・お気に入りの状態の追跡までを担当する。
/// 全画面広告の回数カウンタはアプリセッション内で共有するため static で持つ。
class GachaController extends ChangeNotifier {
  GachaController({
    this._situationId = 'opening',
    PromptRepository? promptRepository,
    CustomPromptRepository? customPromptRepository,
    FavoritesRepository? favoritesRepository,
    HistoryRepository? historyRepository,
    NgSettingsRepository? ngSettingsRepository,
    TalkedRepository? talkedRepository,
    AdService? adService,
    Random? random,
    DateTime Function()? clock,
  }) : _promptRepository = promptRepository ?? PromptRepository(),
       _customPromptRepository =
           customPromptRepository ?? CustomPromptRepository(),
       _favoritesRepository = favoritesRepository ?? FavoritesRepository(),
       _historyRepository = historyRepository ?? HistoryRepository(),
       _ngSettingsRepository = ngSettingsRepository ?? NgSettingsRepository(),
       _talkedRepository = talkedRepository ?? TalkedRepository(),
       _adService = adService ?? AdService(),
       _random = random ?? Random(),
       _clock = clock ?? DateTime.now;

  final PromptRepository _promptRepository;
  final CustomPromptRepository _customPromptRepository;
  final FavoritesRepository _favoritesRepository;
  final HistoryRepository _historyRepository;
  final NgSettingsRepository _ngSettingsRepository;
  final TalkedRepository _talkedRepository;
  final AdService _adService;
  final Random _random;
  final DateTime Function() _clock;

  static const _interstitialInterval = 5;

  /// 全画面広告どうしの間はこれ以上あける（5 回引いても 60 秒たっていなければ次に回す）。
  static const interstitialMinGap = Duration(seconds: 60);
  static int _drawsSinceInterstitial = 0;

  /// 前回全画面広告の番が来た（または出した）時刻。まだなら、この起動で最初に引いた時刻。
  static DateTime? _lastInterstitialAt;

  /// テストの間で回数と時刻を持ち越さないようにする。
  @visibleForTesting
  static void resetInterstitialPacing() {
    _drawsSinceInterstitial = 0;
    _lastInterstitialAt = null;
  }

  bool get _minGapPassed {
    final last = _lastInterstitialAt;
    return last == null || _clock().difference(last) >= interstitialMinGap;
  }

  String _situationId;
  String get situationId => _situationId;

  bool isLoading = true;
  Prompt? currentPrompt;

  /// 今のお題を引いた場面（札に出す名前に使う）。
  String? currentSituationId;
  bool currentIsFavorite = false;

  /// 今の札のレア度。引くたびに抽選する（[Rarity] の説明を参照）。
  Rarity currentRarity = Rarity.n;

  /// 抽選のたびに増える通し番号。0 はまだ引いていない。演出の再生の合図に使う。
  int drawSequence = 0;

  List<Prompt> _pool = [];
  Set<String> _favoriteIds = {};
  Map<String, TalkedEntry> _talked = {};

  /// 配信モードで引いた回数。閉じたときに全画面広告を 1 回だけ出すかの判断に使う。
  int _liveDraws = 0;

  int get poolSize => _pool.length;

  /// この場面でまだ話していないお題の数（残り数のメーター）。
  int get remainingCount =>
      _pool.where((p) => !_talked.containsKey(p.id)).length;

  bool get currentIsTalked =>
      currentPrompt != null && _talked.containsKey(currentPrompt!.id);

  /// 今日「話した」を付けたお題。新しい順。
  List<TalkedEntry> get todayTalked {
    final now = _clock();
    return _talked.values
        .where(
          (e) =>
              e.at.year == now.year &&
              e.at.month == now.month &&
              e.at.day == now.day,
        )
        .toList()
      ..sort((a, b) => b.at.compareTo(a.at));
  }

  Future<void> load() async {
    isLoading = true;
    notifyListeners();
    _talked = await _talkedRepository.load();
    final favorites = await _favoritesRepository.load();
    _favoriteIds = favorites.map((f) => f.id).toSet();
    await _loadPool();
    isLoading = false;
    notifyListeners();
    // 全画面広告は事前読み込みしておき、表示のタイミングは画面側が決める。
    unawaited(_adService.preloadInterstitial());
  }

  Future<void> _loadPool() async {
    final bundled = await _promptRepository.loadForSituation(_situationId);
    final custom = await _customPromptRepository.load();
    final disabledTags = await _ngSettingsRepository.loadDisabledTagIds();
    _pool = [
      ...bundled,
      ...custom.where((p) => p.situationId == _situationId),
    ].where((p) => p.tags.every((tag) => !disabledTags.contains(tag))).toList();
  }

  /// 設定やカスタムお題を変えて戻ってきたときに、今の場面のまま読み直す。
  Future<void> reload() async {
    _talked = await _talkedRepository.load();
    final favorites = await _favoritesRepository.load();
    _favoriteIds = favorites.map((f) => f.id).toSet();
    currentIsFavorite =
        currentPrompt != null && _favoriteIds.contains(currentPrompt!.id);
    await _loadPool();
    notifyListeners();
  }

  /// 場面を切り替える。出ている札はそのまま残す（話している途中で消さない）。
  Future<void> selectSituation(String id) async {
    if (id == _situationId) return;
    _situationId = id;
    notifyListeners();
    await _loadPool();
    notifyListeners();
  }

  bool _interstitialDue = false;

  /// 直近の抽選で全画面広告を出す番になったか。画面側が演出の後に取り出して表示する。
  bool takeInterstitialDue() {
    final due = _interstitialDue;
    _interstitialDue = false;
    return due;
  }

  /// 配信モードを閉じたとき、全画面広告を 1 回出してよいか（配信中は 1 回も出さない）。
  bool takeLiveCloseInterstitial() {
    final due = _liveDraws >= _interstitialInterval && _minGapPassed;
    _liveDraws = 0;
    if (due) {
      _drawsSinceInterstitial = 0;
      _lastInterstitialAt = _clock();
    }
    return due;
  }

  /// 事前読み込み済みの全画面広告を表示する(画面がまだ表示中のときだけ呼ぶこと)。
  Future<bool> showInterstitial() async {
    final shown = await _adService.showInterstitial();
    if (shown) _lastInterstitialAt = _clock();
    return shown;
  }

  /// お題を1件抽選する。プールが空(NG設定で全滅した等)ならfalseを返す。
  ///
  /// [live] は配信モードからの抽選。全画面広告の番を進めない。
  Future<bool> draw({bool live = false}) async {
    if (_pool.isEmpty) return false;

    final recentIds = await _historyRepository.recentIdsFor(_situationId);
    final notTalked = _pool.where((p) => !_talked.containsKey(p.id)).toList();
    // 話していない・最近出していない → 話していない → 最近出していない → 全部 の順に絞る。
    var candidates = notTalked.where((p) => !recentIds.contains(p.id)).toList();
    if (candidates.isEmpty) candidates = notTalked;
    if (candidates.isEmpty) {
      candidates = _pool.where((p) => !recentIds.contains(p.id)).toList();
    }
    if (candidates.isEmpty) candidates = _pool;

    final picked = candidates[_random.nextInt(candidates.length)];
    currentPrompt = picked;
    currentSituationId = _situationId;
    currentIsFavorite = _favoriteIds.contains(picked.id);
    currentRarity = Rarity.roll(_random);
    drawSequence++;
    await _historyRepository.recordShown(_situationId, picked.id);
    notifyListeners();

    _lastInterstitialAt ??= _clock();
    if (live) {
      _liveDraws++;
    } else {
      _drawsSinceInterstitial++;
      // 5 回目でも前回から 60 秒たっていなければ出さず、たった後の次の抽選で出す。
      if (_drawsSinceInterstitial >= _interstitialInterval && _minGapPassed) {
        _drawsSinceInterstitial = 0;
        _interstitialDue = true;
        _lastInterstitialAt = _clock();
      }
    }
    return true;
  }

  /// 今のお題の「話した」を付け外しする。付けたら true。
  Future<bool> toggleTalked() async {
    final prompt = currentPrompt;
    if (prompt == null) return false;
    if (_talked.containsKey(prompt.id)) {
      _talked.remove(prompt.id);
      notifyListeners();
      await _talkedRepository.unmark(prompt.id);
      return false;
    }
    final now = _clock();
    _talked[prompt.id] = TalkedEntry(id: prompt.id, text: prompt.text, at: now);
    notifyListeners();
    await _talkedRepository.mark(prompt, now: now);
    return true;
  }

  Future<void> toggleFavorite() async {
    final prompt = currentPrompt;
    if (prompt == null) return;
    final isFavorite = await _favoritesRepository.toggle(prompt);
    currentIsFavorite = isFavorite;
    if (isFavorite) {
      _favoriteIds.add(prompt.id);
    } else {
      _favoriteIds.remove(prompt.id);
    }
    notifyListeners();
  }
}
