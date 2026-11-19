import Flutter
import UIKit

// Slice 4 proof of concept (disposable). Presents UIKit alerts and menus for
// Flutter and returns typed results. No app-specific logic lives here.

private func presenterColor(_ value: Any?) -> UIColor? {
  guard let number = value as? NSNumber else { return nil }
  let argb = number.uint32Value
  return UIColor(red: CGFloat((argb >> 16) & 255) / 255,
                 green: CGFloat((argb >> 8) & 255) / 255,
                 blue: CGFloat(argb & 255) / 255,
                 alpha: CGFloat((argb >> 24) & 255) / 255)
}

private func presenterStyle(_ value: Any?) -> UIUserInterfaceStyle {
  value as? Bool == true ? .dark : .light
}

private func presenterMenu(_ rawItems: Any?, onSelect: @escaping (String) -> Void) -> UIMenu {
  let items = rawItems as? [[String: Any]] ?? []
  let actions: [UIAction] = items.map { item in
    let id = item["id"] as? String ?? ""
    let symbol = item["symbol"] as? String
    let action = UIAction(title: item["title"] as? String ?? id,
                          image: symbol.flatMap { UIImage(systemName: $0) }) { _ in
      onSelect(id)
    }
    if item["selected"] as? Bool == true { action.state = .on }
    if item["destructive"] as? Bool == true { action.attributes = .destructive }
    return action
  }
  return UIMenu(children: actions)
}

private func presenterKeyWindow() -> UIWindow? {
  UIApplication.shared.connectedScenes
    .compactMap { $0 as? UIWindowScene }
    .flatMap(\.windows)
    .first { $0.isKeyWindow }
}

/// A UIButton that reports when its menu opens and closes.
private final class MenuProbeButton: UIButton {
  var onMenuShown: (() -> Void)?
  var onMenuEnded: ((UIContextMenuInteractionAnimating?) -> Void)?

  override func contextMenuInteraction(
    _ interaction: UIContextMenuInteraction,
    willDisplayMenuFor configuration: UIContextMenuConfiguration,
    animator: UIContextMenuInteractionAnimating?
  ) {
    super.contextMenuInteraction(interaction, willDisplayMenuFor: configuration, animator: animator)
    onMenuShown?()
  }

  override func contextMenuInteraction(
    _ interaction: UIContextMenuInteraction,
    willEndFor configuration: UIContextMenuConfiguration,
    animator: UIContextMenuInteractionAnimating?
  ) {
    super.contextMenuInteraction(interaction, willEndFor: configuration, animator: animator)
    onMenuEnded?(animator)
  }
}

final class GlassPresenterPlugin: NSObject, FlutterPlugin {
  private var pending: FlutterResult?
  private weak var alert: UIAlertController?
  private var menuButton: MenuProbeButton?
  private var menuShown = false
  private var menuOpenedVia: String?
  private var currentAttempt: String?

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "acquiro/presenter",
                                       binaryMessenger: registrar.messenger())
    let instance = GlassPresenterPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
    registrar.register(MenuButtonFactory(messenger: registrar.messenger()),
                       withId: "acquiro/menu-button")
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "showAlert": showAlert(args, result: result)
    case "showMenuAtAnchor": showMenu(args, result: result)
    case "dismissCurrent": dismissCurrent(result: result)
    default: result(FlutterMethodNotImplemented)
    }
  }

  private func finish(_ value: [String: Any]) {
    var value = value
    if let via = menuOpenedVia { value["openedVia"] = via }
    menuOpenedVia = nil
    currentAttempt = nil
    let callback = pending
    pending = nil
    alert = nil
    menuButton?.removeFromSuperview()
    menuButton = nil
    menuShown = false
    callback?(value)
  }

  private func topViewController() -> UIViewController? {
    var top = presenterKeyWindow()?.rootViewController
    while let next = top?.presentedViewController, !next.isBeingDismissed {
      top = next
    }
    return top
  }

  // MARK: Alert

  private func showAlert(_ args: [String: Any], result: @escaping FlutterResult) {
    guard pending == nil else {
      result(["error": "busy", "detail": "a presentation from this bridge is still open"])
      return
    }
    guard let top = topViewController() else {
      result(["error": "no-window", "detail": "no key window or root view controller"])
      return
    }
    if top is UIAlertController {
      result(["error": "busy", "detail": "another alert is on screen"])
      return
    }
    let controller = UIAlertController(title: args["title"] as? String,
                                       message: args["message"] as? String,
                                       preferredStyle: .alert)
    for action in args["actions"] as? [[String: Any]] ?? [] {
      let id = action["id"] as? String ?? ""
      let style: UIAlertAction.Style
      switch action["style"] as? String {
      case "cancel": style = .cancel
      case "destructive": style = .destructive
      default: style = .default
      }
      controller.addAction(UIAlertAction(title: action["title"] as? String ?? id,
                                         style: style) { [weak self] _ in
        self?.finish(["id": id])
      })
    }
    controller.overrideUserInterfaceStyle = presenterStyle(args["dark"])
    if let tint = presenterColor(args["tint"]) { controller.view.tintColor = tint }
    pending = result
    alert = controller
    top.present(controller, animated: true)
    // UIKit drops a presentation silently if another one is mid-transition.
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self, weak controller] in
      guard let self, let controller, self.alert === controller,
            controller.presentingViewController == nil else { return }
      self.finish(["error": "present-failed",
                   "detail": "UIKit did not present the alert from \(type(of: top))"])
    }
  }

  // MARK: Menu (approach B)

  private func showMenu(_ args: [String: Any], result: @escaping FlutterResult) {
    guard pending == nil else {
      result(["error": "busy", "detail": "a presentation from this bridge is still open"])
      return
    }
    guard let window = presenterKeyWindow() else {
      result(["error": "no-window", "detail": "no key window"])
      return
    }
    let anchor = args["anchor"] as? [String: Any] ?? [:]
    func number(_ key: String) -> CGFloat { CGFloat((anchor[key] as? NSNumber)?.doubleValue ?? 0) }
    let rect = CGRect(x: number("x"), y: number("y"),
                      width: max(number("width"), 1), height: max(number("height"), 1))

    let button = MenuProbeButton(frame: rect)
    button.backgroundColor = .clear
    button.isAccessibilityElement = false
    button.overrideUserInterfaceStyle = presenterStyle(args["dark"])
    if let tint = presenterColor(args["tint"]) { button.tintColor = tint }
    button.menu = presenterMenu(args["items"]) { [weak self] id in self?.finish(["id": id]) }
    button.showsMenuAsPrimaryAction = true
    button.onMenuShown = { [weak self] in
      self?.menuShown = true
      // Credit the attempt that was running, or a tap if none was.
      self?.menuOpenedVia = self?.currentAttempt ?? "user tap"
    }
    button.onMenuEnded = { [weak self, weak button] animator in
      // A chosen item's handler can run after the close animation ends, so a
      // cancel is only reported once the animation has finished.
      let reportCancel = {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
          guard let self, let button, self.menuButton === button else { return }
          self.finish(["cancelled": true])
        }
      }
      if let animator {
        animator.addCompletion { reportCancel() }
      } else {
        reportCancel()
      }
    }
    window.addSubview(button)
    pending = result
    menuButton = button

    let attempts: [(String, () -> Void)] = [
      ("performPrimaryAction()", { button.performPrimaryAction() }),
      ("sendActions(for: .menuActionTriggered)", { button.sendActions(for: .menuActionTriggered) }),
      ("sendActions(for: .primaryActionTriggered)", { button.sendActions(for: .primaryActionTriggered) }),
    ]
    var tried: [String] = []
    func attempt(_ index: Int) {
      guard menuButton === button, !menuShown else { return }
      guard index < attempts.count else {
        finish(["error": "menu-did-not-open",
                "detail": "no public call opened the menu; tried: \(tried.joined(separator: ", "))"])
        return
      }
      let (name, run) = attempts[index]
      tried.append(name)
      currentAttempt = name
      run()
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
        guard let self, self.menuButton === button else { return }
        if self.menuShown {
          NSLog("[GlassPresenter] menu opened via %@", self.menuOpenedVia ?? name)
        } else {
          attempt(index + 1)
        }
      }
    }
    attempt(0)
  }

  // MARK: Dismiss

  private func dismissCurrent(result: @escaping FlutterResult) {
    if let alert, alert.presentingViewController != nil {
      alert.dismiss(animated: true) { [weak self] in
        self?.finish(["cancelled": true, "detail": "dismissed by dismissCurrent"])
        result(["dismissed": true, "what": "alert"])
      }
      return
    }
    if let button = menuButton {
      let wasShown = menuShown
      button.contextMenuInteraction?.dismissMenu()
      finish(["cancelled": true, "detail": "dismissed by dismissCurrent"])
      result(["dismissed": wasShown, "what": "menu"])
      return
    }
    if pending != nil {
      finish(["cancelled": true, "detail": "pending result cleared by dismissCurrent"])
    }
    result(["dismissed": false, "what": "none"])
  }
}

// MARK: Approach A: platform-view menu button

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
    MenuButtonView(frame: frame, id: viewId, messenger: messenger,
                   configuration: args as? [String: Any] ?? [:])
  }
}

/// Reports when it joins a window, so Flutter can log that it rendered.
private final class MenuButtonContainer: UIView {
  var onAttached: ((CGSize) -> Void)?

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window != nil { onAttached?(bounds.size) }
  }
}

private final class MenuButtonView: NSObject, FlutterPlatformView {
  private let container: MenuButtonContainer
  private let button: MenuProbeButton
  private let channel: FlutterMethodChannel

  init(frame: CGRect, id: Int64, messenger: FlutterBinaryMessenger,
       configuration: [String: Any]) {
    container = MenuButtonContainer(frame: frame)
    button = MenuProbeButton(type: .system)
    channel = FlutterMethodChannel(name: "acquiro/menu-button/\(id)",
                                   binaryMessenger: messenger)
    super.init()
    container.backgroundColor = .clear
    var config = UIButton.Configuration.glass()
    config.cornerStyle = .capsule
    config.image = UIImage(systemName: "chevron.up.chevron.down")
    config.imagePlacement = .trailing
    config.imagePadding = 6
    config.preferredSymbolConfigurationForImage =
      UIImage.SymbolConfiguration(textStyle: .footnote, scale: .medium)
    config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
      var outgoing = incoming
      outgoing.font = UIFont.preferredFont(forTextStyle: .body)
      return outgoing
    }
    config.titleLineBreakMode = .byTruncatingTail
    button.configuration = config
    button.showsMenuAsPrimaryAction = true
    button.frame = container.bounds
    button.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    button.onMenuShown = { [weak self] in
      self?.channel.invokeMethod("event", arguments: ["type": "menuShown"])
    }
    button.onMenuEnded = { [weak self] _ in
      self?.channel.invokeMethod("event", arguments: ["type": "menuEnded"])
    }
    container.onAttached = { [weak self] size in
      self?.channel.invokeMethod("event", arguments: [
        "type": "attached", "width": Double(size.width), "height": Double(size.height),
      ])
    }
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
    button.configuration?.title = configuration["selectedTitle"] as? String
    button.accessibilityLabel = configuration["label"] as? String
    button.accessibilityValue = configuration["selectedTitle"] as? String
    container.overrideUserInterfaceStyle = presenterStyle(configuration["dark"])
    if let tint = presenterColor(configuration["tint"]) {
      button.tintColor = tint
      button.configuration?.baseForegroundColor = tint
    }
    button.menu = presenterMenu(configuration["items"]) { [weak self] id in
      self?.channel.invokeMethod("select", arguments: ["id": id])
    }
  }
}
