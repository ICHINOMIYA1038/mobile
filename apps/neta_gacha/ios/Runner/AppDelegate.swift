import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    // ガチャ演出の効果音を、マナーモードでは鳴らさず、配信の BGM など他のアプリの音も止めないようにする。
    // video_player は読み込むと playback（マナーモードでも鳴る）に変えるので、Dart から戻す。
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "NetaGachaAudioSession")
    else { return }
    let channel = FlutterMethodChannel(
      name: "neta_gacha/audio_session", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      guard call.method == "useAmbient" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let session = AVAudioSession.sharedInstance()
      if session.category != .ambient {
        try? session.setCategory(.ambient, options: [])
      }
      result(nil)
    }
  }
}
