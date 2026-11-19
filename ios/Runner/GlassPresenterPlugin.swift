import Flutter
import UIKit

// Presents UIKit alerts, action sheets and menu buttons for Flutter and
// returns what was chosen. Flutter decides what is shown and what happens next.

private func interfaceStyle(_ dark: Any?) -> UIUserInterfaceStyle {
  dark as? Bool == true ? .dark : .light
}

private func tintColor(_ argb: Any?) -> UIColor? {
  guard let value = (argb as? NSNumber)?.uint32Value else { return nil }
  return UIColor(red: CGFloat((value >> 16) & 255) / 255,
                 green: CGFloat((value >> 8) & 255) / 255,
                 blue: CGFloat(value & 255) / 255,
                 alpha: CGFloat((value >> 24) & 255) / 255)
}

final class GlassPresenterPlugin: NSObject, FlutterPlugin {
  private var pending: FlutterResult?
  private weak var presented: UIAlertController?

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "acquiro/presenter",
                                       binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(GlassPresenterPlugin(), channel: channel)
    registrar.register(MenuButtonFactory(messenger: registrar.messenger()),
                       withId: "acquiro/menu-button")
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    dispatchPrecondition(condition: .onQueue(.main))
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "showAlert": present(args, style: .alert, result: result)
    case "showActionSheet": present(args, style: .actionSheet, result: result)
    case "dismissCurrent": dismissCurrent(result: result)
    default: result(FlutterMethodNotImplemented)
    }
  }

  /// Completes the pending call exactly once.
  private func finish(_ value: Any?) {
    let result = pending
    pending = nil
    presented = nil
    result?(value)
  }

  private func present(_ args: [String: Any], style: UIAlertController.Style,
                       result: @escaping FlutterResult) {
    guard pending == nil else {
      result(FlutterError(code: "busy", message: "Another alert is still open", details: nil))
      return
    }
    let window = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows)
      .first(where: \.isKeyWindow)
    var top = window?.rootViewController
    while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
    guard let window, let top else {
      result(FlutterError(code: "present-failed", message: "No window to present from",
                          details: nil))
      return
    }

    let controller = UIAlertController(title: args["title"] as? String,
                                       message: args["message"] as? String,
                                       preferredStyle: style)
    for action in args["actions"] as? [[String: Any]] ?? [] {
      guard let id = action["id"] as? String, let title = action["title"] as? String else {
        continue
      }
      let actionStyle: UIAlertAction.Style = switch action["style"] as? String {
      case "cancel": .cancel
      case "destructive": .destructive
      default: .default
      }
      controller.addAction(UIAlertAction(title: title, style: actionStyle) { [weak self] _ in
        self?.finish(["id": id])
      })
    }
    controller.overrideUserInterfaceStyle = interfaceStyle(args["dark"])
    if let tint = tintColor(args["tint"]) { controller.view.tintColor = tint }
    if let popover = controller.popoverPresentationController {
      popover.sourceView = window
      popover.sourceRect = CGRect(x: window.bounds.midX, y: window.bounds.midY, width: 0, height: 0)
      popover.permittedArrowDirections = []
    }

    pending = result
    presented = controller
    var appeared = false
    top.present(controller, animated: true) { appeared = true }
    // UIKit silently drops a presentation while another one is mid-transition.
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self, weak controller] in
      guard !appeared, let self, let controller, self.presented === controller,
            controller.presentingViewController == nil else { return }
      self.finish(FlutterError(code: "present-failed", message: "UIKit did not show the alert",
                               details: nil))
    }
  }

  private func dismissCurrent(result: @escaping FlutterResult) {
    guard let controller = presented, controller.presentingViewController != nil else {
      result(nil)
      return
    }
    controller.dismiss(animated: true) { [weak self] in
      self?.finish(["cancelled": true])
      result(nil)
    }
  }
}

private final class MenuButtonFactory: NSObject, FlutterPlatformViewFactory {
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
    MenuButtonView(id: viewId, messenger: messenger,
                   configuration: args as? [String: Any] ?? [:])
  }
}

/// A glass capsule showing the selected item; tapping it opens a UIMenu.
private final class MenuButtonView: NSObject, FlutterPlatformView {
  private let button = UIButton(type: .system)
  private let channel: FlutterMethodChannel

  init(id: Int64, messenger: FlutterBinaryMessenger, configuration: [String: Any]) {
    channel = FlutterMethodChannel(name: "acquiro/menu-button/\(id)",
                                   binaryMessenger: messenger)
    super.init()
    var config = UIButton.Configuration.glass()
    config.cornerStyle = .capsule
    config.image = UIImage(systemName: "chevron.up.chevron.down")
    config.imagePlacement = .trailing
    config.imagePadding = 6
    config.preferredSymbolConfigurationForImage =
      UIImage.SymbolConfiguration(textStyle: .footnote)
    config.titleLineBreakMode = .byTruncatingTail
    config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
      var outgoing = incoming
      outgoing.font = UIFont.preferredFont(forTextStyle: .body)
      return outgoing
    }
    button.configuration = config
    button.showsMenuAsPrimaryAction = true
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

  func view() -> UIView { button }

  private func update(_ configuration: [String: Any]) {
    let items = configuration["items"] as? [[String: Any]] ?? []
    let selected = items.first { $0["selected"] as? Bool == true }?["title"] as? String
    button.configuration?.title = selected
    button.accessibilityLabel = configuration["label"] as? String
    button.accessibilityValue = selected
    button.isEnabled = configuration["enabled"] as? Bool ?? true
    button.overrideUserInterfaceStyle = interfaceStyle(configuration["dark"])
    if let tint = tintColor(configuration["tint"]) {
      button.tintColor = tint
      button.configuration?.baseForegroundColor = tint
    }
    button.menu = UIMenu(children: items.compactMap { item in
      guard let id = item["id"] as? String, let title = item["title"] as? String else {
        return nil
      }
      let action = UIAction(title: title,
                            image: (item["symbol"] as? String).flatMap { UIImage(systemName: $0) }) {
        [weak self] _ in
        self?.channel.invokeMethod("select", arguments: ["id": id])
      }
      action.state = item["selected"] as? Bool == true ? .on : .off
      return action
    })
  }
}
