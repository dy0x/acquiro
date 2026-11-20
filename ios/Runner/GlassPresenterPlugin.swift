import Flutter
import SwiftUI
import UIKit

// Presents UIKit alerts, action sheets, menu buttons and SwiftUI list and
// form sheets (FormSheetPresenter.swift) for Flutter and returns what was
// chosen. Flutter decides what is shown and what happens next.

func interfaceStyle(_ dark: Any?) -> UIUserInterfaceStyle {
  dark as? Bool == true ? .dark : .light
}

func argbColor(_ argb: Any?) -> UIColor? {
  guard let value = (argb as? NSNumber)?.uint32Value else { return nil }
  return UIColor(red: CGFloat((value >> 16) & 255) / 255,
                 green: CGFloat((value >> 8) & 255) / 255,
                 blue: CGFloat(value & 255) / 255,
                 alpha: CGFloat((value >> 24) & 255) / 255)
}

func topViewController() -> UIViewController? {
  var top = UIApplication.shared.connectedScenes
    .compactMap { $0 as? UIWindowScene }
    .flatMap(\.windows)
    .first(where: \.isKeyWindow)?
    .rootViewController
  while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
  return top
}

/// The solid colours of a list or form sheet (`GlassSheetColors` in Dart),
/// so it matches a Flutter sheet in the app theme. Glass over a dark app is
/// too grey for muted text to stay readable.
struct SheetPalette {
  let background: UIColor
  let card: Color
  let text: Color
  let muted: Color

  init(_ args: [String: Any]) {
    background = argbColor(args["background"]) ?? .systemBackground
    card = Color(uiColor: argbColor(args["card"]) ?? .secondarySystemBackground)
    text = Color(uiColor: argbColor(args["text"]) ?? .label)
    muted = Color(uiColor: argbColor(args["muted"]) ?? .secondaryLabel)
  }
}

extension View {
  /// Shows the sheet's solid background through a List or Form instead of
  /// the system grouped background.
  func sheetBackground(_ palette: SheetPalette) -> some View {
    scrollContentBackground(.hidden)
      .presentationBackground(Color(uiColor: palette.background))
  }
}

/// Hosts a SwiftUI sheet in the app theme rather than the phone's appearance,
/// painted in the solid sheet background.
///
/// The grabber and the dimming behind the sheet belong to its presentation,
/// whose views sit in the window beside this controller's view, so they take
/// their style from the window, not from this controller's override. While the
/// sheet is shown the window is held in the app theme too, or a light phone
/// draws a dark grabber on a Dark sheet. Flutter and the other Glass surfaces
/// set their own style, so they do not change.
final class ThemedSheetHost<Content: View>: UIHostingController<Content> {
  private var releaseWindow: (() -> Void)?

  init(rootView: Content, dark: Any?, palette: SheetPalette) {
    super.init(rootView: rootView)
    overrideUserInterfaceStyle = interfaceStyle(dark)
    modalPresentationStyle = .pageSheet
    // `presentationBackground` only reaches sheets SwiftUI presents itself.
    view.backgroundColor = palette.background
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) is not used")
  }

  func present(from top: UIViewController) {
    if releaseWindow == nil, let window = top.view.window {
      releaseWindow = WindowStyleHold.hold(window, style: overrideUserInterfaceStyle)
    }
    top.present(self, animated: true)
  }

  /// Gives the window back its own style. Safe to call more than once.
  func restoreWindowStyle() {
    releaseWindow?()
    releaseWindow = nil
  }

  override func viewDidDisappear(_ animated: Bool) {
    super.viewDidDisappear(animated)
    // Covers every way a sheet closes, including ones Flutter never hears about.
    if isBeingDismissed || presentingViewController == nil { restoreWindowStyle() }
  }

  deinit {
    if let releaseWindow { DispatchQueue.main.async(execute: releaseWindow) }
  }
}

/// Counts open themed sheets so the window gets its original style back only
/// when the last one closes, whatever order they close in.
private enum WindowStyleHold {
  private static var count = 0
  private static var original = UIUserInterfaceStyle.unspecified
  private static weak var window: UIWindow?

  static func hold(_ target: UIWindow, style: UIUserInterfaceStyle) -> () -> Void {
    if count == 0 || window !== target {
      window?.overrideUserInterfaceStyle = original
      original = target.overrideUserInterfaceStyle
      window = target
      count = 0
    }
    count += 1
    target.overrideUserInterfaceStyle = style
    var released = false
    return { [weak target] in
      guard !released else { return }
      released = true
      guard let target, target === window else { return }
      count -= 1
      if count == 0 {
        target.overrideUserInterfaceStyle = original
        window = nil
      }
    }
  }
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
    let sheetChannel = FlutterMethodChannel(name: "acquiro/native-sheet",
                                            binaryMessenger: registrar.messenger())
    sheetChannel.setMethodCallHandler(ListSheetPresenter(channel: sheetChannel).handle)
    let formChannel = FlutterMethodChannel(name: "acquiro/native-form-sheet",
                                           binaryMessenger: registrar.messenger())
    formChannel.setMethodCallHandler(FormSheetPresenter(channel: formChannel).handle)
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
    guard let top = topViewController(), let window = top.view.window else {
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
    if let tint = argbColor(args["tint"]) { controller.view.tintColor = tint }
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
    if let tint = argbColor(configuration["tint"]) {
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

private struct ListRow: Identifiable {
  let id: String
  let title: String
  let subtitle: String?
  let checked: Bool
  let deletable: Bool
  let tappable: Bool

  static func rows(_ value: Any?) -> [ListRow] {
    (value as? [[String: Any]] ?? []).compactMap { row in
      guard let id = row["id"] as? String, let title = row["title"] as? String else { return nil }
      return ListRow(id: id, title: title, subtitle: row["subtitle"] as? String,
                     checked: row["checked"] as? Bool == true,
                     deletable: row["deletable"] as? Bool == true,
                     tappable: row["tappable"] as? Bool == true)
    }
  }
}

private final class ListSheetModel: ObservableObject {
  @Published var rows: [ListRow]
  /// The last swiped-away row, while its Undo button shows.
  @Published var undoID: String?
  let title: String
  let palette: SheetPalette
  let emptyText: String?
  let subtitleLines: Int?
  var send: (_ event: String, _ id: String) -> Void = { _, _ in }
  var choose: (String) -> Void = { _ in }
  var done: () -> Void = {}

  init(_ args: [String: Any]) {
    rows = ListRow.rows(args["rows"])
    title = args["title"] as? String ?? ""
    palette = SheetPalette(args)
    emptyText = args["emptyText"] as? String
    subtitleLines = args["subtitleLines"] as? Int
  }

  func delete(_ offsets: IndexSet) {
    for row in offsets.map({ rows[$0] }) {
      send("delete", row.id)
      undoID = row.id
    }
    rows.remove(atOffsets: offsets)
  }

  func undo(_ id: String) {
    undoID = nil
    send("undo", id)
  }
}

private struct ListSheetView: View {
  @ObservedObject var model: ListSheetModel

  var body: some View {
    NavigationStack {
      Group {
        if model.rows.isEmpty, let empty = model.emptyText {
          ContentUnavailableView {} description: {
            Text(empty).foregroundStyle(model.palette.muted)
          }
        } else {
          List {
            ForEach(model.rows) { row in
              Group {
                if row.tappable {
                  Button { model.choose(row.id) } label: { label(row) }
                } else {
                  label(row)
                }
              }
              .deleteDisabled(!row.deletable)
              .listRowBackground(model.palette.card)
            }
            .onDelete(perform: model.delete)
          }
          .listStyle(.insetGrouped)
        }
      }
      .sheetBackground(model.palette)
      .navigationTitle(model.title)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .principal) { SheetTitle(model.title, palette: model.palette) }
        ToolbarItem(placement: .confirmationAction) { Button("Done", action: model.done) }
      }
      .overlay(alignment: .bottom) {
        if let id = model.undoID {
          Button { model.undo(id) } label: {
            Label("Removed · Undo", systemImage: "arrow.uturn.backward")
              .frame(minHeight: 44)
          }
          .buttonStyle(.glass)
          .padding()
          .transition(.move(edge: .bottom).combined(with: .opacity))
        }
      }
      .animation(.default, value: model.undoID)
      .task(id: model.undoID) {
        guard model.undoID != nil, (try? await Task.sleep(for: .seconds(5))) != nil else { return }
        model.undoID = nil
      }
    }
  }

  private func label(_ row: ListRow) -> some View {
    HStack {
      VStack(alignment: .leading, spacing: 4) {
        Text(row.title)
          .font(row.subtitle == nil ? .body : .headline)
          .foregroundStyle(model.palette.text)
        if let subtitle = row.subtitle {
          Text(subtitle)
            .font(.subheadline)
            .foregroundStyle(model.palette.muted)
            .lineLimit(model.subtitleLines)
        }
      }
      Spacer(minLength: 0)
      if row.checked {
        Image(systemName: "checkmark").foregroundStyle(.tint)
      }
    }
    .frame(minHeight: 44)
    .contentShape(Rectangle())
    .accessibilityAddTraits(row.checked ? .isSelected : [])
  }
}

/// An inline sheet title in the palette's text colour; the navigation bar
/// would otherwise draw it in the system label colour.
struct SheetTitle: View {
  let title: String
  let palette: SheetPalette

  init(_ title: String, palette: SheetPalette) {
    self.title = title
    self.palette = palette
  }

  var body: some View {
    Text(title)
      .font(.headline)
      .foregroundStyle(palette.text)
      .accessibilityAddTraits(.isHeader)
  }
}

/// Presents one SwiftUI list sheet at a time. Swiped-away rows and Undo are
/// sent to Flutter as `delete` and `undo` events; Flutter pushes `update`.
private final class ListSheetPresenter: NSObject, UIAdaptivePresentationControllerDelegate {
  private let channel: FlutterMethodChannel
  private var pending: FlutterResult?
  private var model: ListSheetModel?
  private weak var host: UIViewController?
  private var restoreWindow: (() -> Void)?

  init(channel: FlutterMethodChannel) {
    self.channel = channel
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "show": show(args, result: result)
    case "update":
      model?.rows = ListRow.rows(args["rows"])
      result(nil)
    default: result(FlutterMethodNotImplemented)
    }
  }

  private func show(_ args: [String: Any], result: @escaping FlutterResult) {
    guard pending == nil else { return result(["error": "busy"]) }
    guard let top = topViewController() else { return result(["error": "present-failed"]) }
    let model = ListSheetModel(args)
    model.send = { [weak self] event, id in self?.channel.invokeMethod(event, arguments: ["id": id]) }
    model.choose = { [weak self] id in self?.close(["action": "select", "id": id]) }
    model.done = { [weak self] in self?.close(["action": "dismissed"]) }
    let host = ThemedSheetHost(rootView: ListSheetView(model: model)
      .tint(argbColor(args["tint"]).map(Color.init(uiColor:))), dark: args["dark"],
      palette: model.palette)
    host.sheetPresentationController?.detents =
      args["large"] as? Bool == false ? [.medium()] : [.medium(), .large()]
    host.sheetPresentationController?.prefersGrabberVisible = true
    host.presentationController?.delegate = self
    pending = result
    self.model = model
    self.host = host
    restoreWindow = { [weak host] in host?.restoreWindowStyle() }
    host.present(from: top)
    // UIKit silently drops a presentation while another one is mid-transition.
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self, weak host] in
      guard let self, let host, self.host === host, host.presentingViewController == nil else {
        return
      }
      self.finish(["error": "present-failed"])
    }
  }

  private func close(_ value: [String: Any]) {
    guard let host else { return finish(value) }
    host.dismiss(animated: true) { [weak self] in self?.finish(value) }
  }

  /// Completes the pending call exactly once.
  private func finish(_ value: [String: Any]) {
    let result = pending
    pending = nil
    model = nil
    host = nil
    restoreWindow?()
    restoreWindow = nil
    result?(value)
  }

  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    finish(["action": "dismissed"])
  }
}
