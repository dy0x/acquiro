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
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AcquiroNativeTabBar") {
      registrar.register(NativeTabBarFactory(messenger: registrar.messenger()),
                         withId: "acquiro/native-tab-bar")
      registrar.register(GlassButtonFactory(messenger: registrar.messenger()),
                         withId: "acquiro/glass-button")
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AcquiroWordAudio") {
      WordAudioPlugin.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AcquiroAppleAI") {
      AppleAiPlugin.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AcquiroTranscription") {
      TranscriptionPlugin.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AcquiroGlassPresenter") {
      GlassPresenterPlugin.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AcquiroNativeSheet") {
      NativeSheetPlugin.register(with: registrar)
    }
  }
}

private final class NativeTabBarFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64,
              arguments args: Any?) -> FlutterPlatformView {
    NativeTabBarView(frame: frame, id: viewId, messenger: messenger,
                     configuration: args as? [String: Any] ?? [:])
  }
}

private final class NativeTabBarView: NSObject, FlutterPlatformView, UITabBarDelegate {
  private let tabBar: UITabBar
  private let channel: FlutterMethodChannel

  init(frame: CGRect, id: Int64, messenger: FlutterBinaryMessenger,
       configuration: [String: Any]) {
    tabBar = UITabBar(frame: frame)
    channel = FlutterMethodChannel(name: "acquiro/native-tab-bar/\(id)",
                                   binaryMessenger: messenger)
    super.init()
    tabBar.isTranslucent = true
    tabBar.items = [
      UITabBarItem(title: "Bible", image: UIImage(systemName: "book"),
                   selectedImage: UIImage(systemName: "book.fill")),
      UITabBarItem(title: "Search", image: UIImage(systemName: "magnifyingglass"), tag: 1),
      UITabBarItem(title: "Listen", image: UIImage(systemName: "ear"), tag: 2),
      UITabBarItem(title: "More", image: UIImage(systemName: "ellipsis"), tag: 3)
    ]
    tabBar.delegate = self
    update(configuration)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "update", let values = call.arguments as? [String: Any] else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.update(values)
      result(nil)
    }
  }

  deinit {
    channel.setMethodCallHandler(nil)
  }

  func view() -> UIView { tabBar }

  private func update(_ configuration: [String: Any]) {
    tabBar.isHidden = configuration["hidden"] as? Bool == true
    if let index = configuration["selectedIndex"] as? Int,
       let items = tabBar.items, items.indices.contains(index) {
      tabBar.selectedItem = items[index]
    }
    tabBar.overrideUserInterfaceStyle = configuration["dark"] as? Bool == true ? .dark : .light
    if let tint = configuration["tint"] as? NSNumber {
      tabBar.tintColor = color(tint.uint32Value)
    }
    if let muted = configuration["muted"] as? NSNumber {
      tabBar.unselectedItemTintColor = color(muted.uint32Value)
    }
  }

  private func color(_ argb: UInt32) -> UIColor {
    UIColor(red: CGFloat((argb >> 16) & 255) / 255,
            green: CGFloat((argb >> 8) & 255) / 255,
            blue: CGFloat(argb & 255) / 255,
            alpha: CGFloat((argb >> 24) & 255) / 255)
  }

  func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
    guard let index = tabBar.items?.firstIndex(of: item) else { return }
    channel.invokeMethod("select", arguments: index)
  }
}

private final class GlassButtonFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64,
              arguments args: Any?) -> FlutterPlatformView {
    GlassButtonView(frame: frame, id: viewId, messenger: messenger,
                    configuration: args as? [String: Any] ?? [:])
  }
}

/// A floating circular control drawn by UIKit so it gets Liquid Glass on
/// iOS 26 and a system material on earlier versions.
private final class GlassButtonView: NSObject, FlutterPlatformView {
  private let container: UIView
  private let button: UIButton
  private let channel: FlutterMethodChannel

  init(frame: CGRect, id: Int64, messenger: FlutterBinaryMessenger,
       configuration: [String: Any]) {
    container = UIView(frame: frame)
    button = UIButton(type: .system)
    channel = FlutterMethodChannel(name: "acquiro/glass-button/\(id)",
                                   binaryMessenger: messenger)
    super.init()
    container.backgroundColor = .clear
    var config = UIButton.Configuration.glass()
    config.cornerStyle = .capsule
    config.preferredSymbolConfigurationForImage =
      UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
    button.configuration = config
    button.frame = container.bounds
    button.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    button.addTarget(self, action: #selector(tapped), for: .primaryActionTriggered)
    container.addSubview(button)
    update(configuration)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "update", let values = call.arguments as? [String: Any] else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.update(values)
      result(nil)
    }
  }

  deinit {
    channel.setMethodCallHandler(nil)
  }

  func view() -> UIView { container }

  private func update(_ configuration: [String: Any]) {
    container.isHidden = configuration["hidden"] as? Bool == true
    if let symbol = configuration["symbol"] as? String {
      button.configuration?.image = UIImage(systemName: symbol)
    }
    if let label = configuration["label"] as? String {
      button.accessibilityLabel = label
    }
    button.isEnabled = configuration["enabled"] as? Bool ?? true
    container.overrideUserInterfaceStyle =
      configuration["dark"] as? Bool == true ? .dark : .light
    if let tint = configuration["tint"] as? NSNumber {
      let argb = tint.uint32Value
      button.tintColor = UIColor(red: CGFloat((argb >> 16) & 255) / 255,
                                 green: CGFloat((argb >> 8) & 255) / 255,
                                 blue: CGFloat(argb & 255) / 255,
                                 alpha: CGFloat((argb >> 24) & 255) / 255)
      button.configuration?.baseForegroundColor = button.tintColor
    }
  }

  @objc private func tapped() {
    channel.invokeMethod("tap", arguments: nil)
  }
}
