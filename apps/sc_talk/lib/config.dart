/// ビルド時に差し替える設定。`--dart-define=API_BASE=http://localhost:5173` で手元のサイトに向けられる。
class AppConfig {
  AppConfig._();

  /// 裏側はサイト（shikaku.pairof.jp）と同じ。教材・会話・記録はすべてここから取る（docs/app-plan.md はサイトのリポジトリ）
  static const apiBase = String.fromEnvironment('API_BASE', defaultValue: 'https://shikaku.pairof.jp');
  static const exam = 'sc';

  /// RevenueCat の公開キー(クライアント埋め込み前提。秘密鍵ではない)。未設定なら課金UIは「準備中」表示になる。
  /// 支援士アプリは RevenueCat に未登録なので空（購入は「準備中」）。登録したら、このアプリの公開キーを入れる（ほかのアプリの鍵は使わない）。
  static const revenueCatPublicApiKey = String.fromEnvironment('RC_KEY', defaultValue: '');

  /// Pro 月額の商品 ID（仮。App Store Connect に未登録）。サイトは exam.json の app.proProductPrefix
  /// （jp.pairof.sc.talk.pro）で 支援士 の Pro と見分ける
  static const proProductId = 'jp.pairof.sc.talk.pro.monthly';

  /// Pro の学習ツール（苦手分析と学習プラン・模擬試験）を出すか。サイトの /api/v1/sc/pro/… が 支援士 の本試験形式
  /// （科目A-2 四択25問40分・科目B 事例2つ150分。予測点は200点満点で120点が目安）を返すので出す
  static const proTools = true;

  static const privacyPolicyUrl = 'https://shikaku.pairof.jp/privacy';
  static const termsUrl = 'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/';
  /// サポートのページ（仮。App Store Connect のサポート URL と同じものを用意する）
  static const supportUrl = 'https://nullstead.com/apps/sc-talk';
}
