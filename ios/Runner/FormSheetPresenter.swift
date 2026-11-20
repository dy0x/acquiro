import Flutter
import SwiftUI
import UIKit

// A SwiftUI settings form for Flutter (`NativeFormSheet` in Dart). Flutter
// owns every value: an edit shows at once, is sent as a `changed` or `action`
// event, and Flutter pushes the resulting rows back with `update`.

private struct FormOption: Hashable {
  let id: String
  let title: String
}

private struct FormRow: Identifiable {
  enum Kind {
    case menu(options: [FormOption], selected: String)
    case stepper(value: Int, range: ClosedRange<Int>, step: Int)
    case toggle(Bool)
    case status(busy: Bool, error: Bool, actionTitle: String?)
  }

  let id: String
  let title: String
  let subtitle: String?
  let symbol: String?
  var kind: Kind

  init?(_ row: [String: Any]) {
    guard let id = row["id"] as? String, let title = row["title"] as? String else { return nil }
    switch row["type"] as? String {
    case "menu":
      let options = (row["options"] as? [[String: Any]] ?? []).compactMap { option in
        (option["id"] as? String).flatMap { id in
          (option["title"] as? String).map { FormOption(id: id, title: $0) }
        }
      }
      kind = .menu(options: options, selected: row["selected"] as? String ?? "")
    case "stepper":
      guard let value = row["value"] as? Int, let min = row["min"] as? Int,
            let max = row["max"] as? Int, min <= max else { return nil }
      kind = .stepper(value: value, range: min...max, step: Swift.max(1, row["step"] as? Int ?? 1))
    case "toggle":
      kind = .toggle(row["value"] as? Bool == true)
    case "status":
      kind = .status(busy: row["busy"] as? Bool == true, error: row["error"] as? Bool == true,
                     actionTitle: row["actionTitle"] as? String)
    default:
      return nil
    }
    self.id = id
    self.title = title
    subtitle = row["subtitle"] as? String
    symbol = row["symbol"] as? String
  }
}

private struct FormSection: Identifiable {
  let id: Int
  let header: String?
  let footer: String?
  var rows: [FormRow]

  static func sections(_ value: Any?) -> [FormSection] {
    (value as? [[String: Any]] ?? []).enumerated().map { index, section in
      FormSection(id: index, header: section["header"] as? String,
                  footer: section["footer"] as? String,
                  rows: (section["rows"] as? [[String: Any]] ?? []).compactMap(FormRow.init))
    }
  }
}

private final class FormSheetModel: ObservableObject {
  @Published var sections: [FormSection]
  let title: String
  let palette: SheetPalette
  var send: (_ event: String, _ arguments: [String: Any]) -> Void = { _, _ in }
  var done: () -> Void = {}

  init(_ args: [String: Any]) {
    sections = FormSection.sections(args["sections"])
    title = args["title"] as? String ?? ""
    palette = SheetPalette(args)
  }

  /// Shows the new value straight away, then tells Flutter.
  func change(_ id: String, to value: Any) {
    for s in sections.indices {
      for r in sections[s].rows.indices where sections[s].rows[r].id == id {
        switch (sections[s].rows[r].kind, value) {
        case let (.menu(options, _), value as String):
          sections[s].rows[r].kind = .menu(options: options, selected: value)
        case let (.stepper(_, range, step), value as Int):
          sections[s].rows[r].kind = .stepper(value: value, range: range, step: step)
        case let (.toggle, value as Bool):
          sections[s].rows[r].kind = .toggle(value)
        default:
          return
        }
      }
    }
    send("changed", ["id": id, "value": value])
  }

  func action(_ id: String) {
    send("action", ["id": id])
  }
}

private struct FormRowView: View {
  let row: FormRow
  @ObservedObject var model: FormSheetModel

  var body: some View {
    switch row.kind {
    case let .menu(options, selected):
      Picker(selection: Binding(get: { selected }, set: { model.change(row.id, to: $0) })) {
        ForEach(options, id: \.id) { Text($0.title).tag($0.id) }
      } label: {
        label
      }
      .pickerStyle(.menu)
    case let .stepper(value, range, step):
      Stepper(value: Binding(get: { value }, set: { model.change(row.id, to: $0) }),
              in: range, step: step) {
        HStack {
          label
          Spacer(minLength: 8)
          Text("\(value)")
            .monospacedDigit()
            .foregroundStyle(model.palette.muted)
            .accessibilityHidden(true)
        }
      }
      .accessibilityValue("\(value)")
    case let .toggle(value):
      Toggle(isOn: Binding(get: { value }, set: { model.change(row.id, to: $0) })) { label }
    case let .status(busy, error, actionTitle):
      HStack(spacing: 10) {
        if busy { ProgressView() }
        Text(row.title)
          .foregroundStyle(error ? AnyShapeStyle(.red) : AnyShapeStyle(model.palette.muted))
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      .frame(minHeight: 44)
      .accessibilityElement(children: .combine)
      .accessibilityAddTraits(.updatesFrequently)
      if let actionTitle {
        Button(actionTitle) { model.action(row.id) }
          .disabled(busy)
          .frame(minHeight: 44)
      }
    }
  }

  private var label: some View {
    Label {
      VStack(alignment: .leading, spacing: 2) {
        Text(row.title)
          .foregroundStyle(model.palette.text)
        if let subtitle = row.subtitle {
          Text(subtitle)
            .font(.footnote)
            .foregroundStyle(model.palette.muted)
        }
      }
    } icon: {
      if let symbol = row.symbol { Image(systemName: symbol) }
    }
    .labelStyle(FormLabelStyle(showsIcon: row.symbol != nil))
  }
}

/// Leaves out the icon's space when a row has no symbol.
private struct FormLabelStyle: LabelStyle {
  let showsIcon: Bool

  func makeBody(configuration: Configuration) -> some View {
    if showsIcon {
      Label(configuration)
    } else {
      configuration.title
    }
  }
}

private struct FormSheetView: View {
  @ObservedObject var model: FormSheetModel

  var body: some View {
    NavigationStack {
      Form {
        ForEach(model.sections) { section in
          Section {
            ForEach(section.rows) { row in
              FormRowView(row: row, model: model).listRowBackground(model.palette.card)
            }
          } header: {
            if let header = section.header { Text(header).foregroundStyle(model.palette.muted) }
          } footer: {
            if let footer = section.footer { Text(footer).foregroundStyle(model.palette.muted) }
          }
        }
      }
      .sheetBackground(model.palette)
      .navigationTitle(model.title)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .principal) { SheetTitle(model.title, palette: model.palette) }
        ToolbarItem(placement: .confirmationAction) { Button("Done", action: model.done) }
      }
    }
  }
}

/// Presents one SwiftUI form sheet at a time and completes `show` with
/// `dismissed` or an error once it closes.
final class FormSheetPresenter: NSObject, UIAdaptivePresentationControllerDelegate {
  private let channel: FlutterMethodChannel
  private var pending: FlutterResult?
  private var model: FormSheetModel?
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
      model?.sections = FormSection.sections(args["sections"])
      result(nil)
    default: result(FlutterMethodNotImplemented)
    }
  }

  private func show(_ args: [String: Any], result: @escaping FlutterResult) {
    guard pending == nil else { return result(["error": "busy"]) }
    guard let top = topViewController() else { return result(["error": "present-failed"]) }
    let model = FormSheetModel(args)
    model.send = { [weak self] event, arguments in
      self?.channel.invokeMethod(event, arguments: arguments)
    }
    model.done = { [weak self] in self?.close() }
    let host = ThemedSheetHost(rootView: FormSheetView(model: model)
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

  private func close() {
    guard let host else { return finish(["action": "dismissed"]) }
    host.dismiss(animated: true) { [weak self] in self?.finish(["action": "dismissed"]) }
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
