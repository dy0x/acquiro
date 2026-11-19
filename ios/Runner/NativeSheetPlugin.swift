import Flutter
import SwiftUI
import UIKit

// Native sheet preview (disposable). Presents the Saved verses list as a real
// SwiftUI sheet so it can be compared with the Flutter one on an iPhone.
// Delete with lib/debug/native_sheet_preview.dart and its proof screen group.

struct NativeSheetVerse: Identifiable {
  let id: String
  let reference: String
  let text: String
}

final class NativeSheetModel: ObservableObject {
  @Published var verses: [NativeSheetVerse]
  var onOpen: (String) -> Void = { _ in }
  var onDelete: (String) -> Void = { _ in }
  var onDone: () -> Void = {}

  init(verses: [NativeSheetVerse]) {
    self.verses = verses
  }

  func delete(at offsets: IndexSet) {
    let ids = offsets.map { verses[$0].id }
    verses.remove(atOffsets: offsets)
    ids.forEach(onDelete)
  }
}

struct SavedVersesSheetView: View {
  @ObservedObject var model: NativeSheetModel
  let title: String
  let tint: Color?

  var body: some View {
    NavigationStack {
      Group {
        if model.verses.isEmpty {
          ContentUnavailableView("No saved verses", systemImage: "bookmark")
        } else {
          List {
            ForEach(model.verses) { verse in
              Button {
                model.onOpen(verse.id)
              } label: {
                VStack(alignment: .leading, spacing: 4) {
                  Text(verse.reference)
                    .font(.headline)
                    .foregroundStyle(.primary)
                  Text(verse.text)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
              }
              .buttonStyle(.plain)
            }
            .onDelete(perform: model.delete)
          }
          .listStyle(.insetGrouped)
          // Lets the system sheet material show through at the medium detent.
          .scrollContentBackground(.hidden)
        }
      }
      .navigationTitle(title)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done", action: model.onDone)
        }
      }
    }
    .tint(tint)
  }
}

final class NativeSheetPlugin: NSObject, FlutterPlugin, UIAdaptivePresentationControllerDelegate {
  private let channel: FlutterMethodChannel
  private var pending: FlutterResult?
  private weak var sheet: UIViewController?

  init(channel: FlutterMethodChannel) {
    self.channel = channel
    super.init()
  }

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "acquiro/native-sheet",
                                       binaryMessenger: registrar.messenger())
    let instance = NativeSheetPlugin(channel: channel)
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "showSavedVerses" else {
      result(FlutterMethodNotImplemented)
      return
    }
    showSavedVerses(call.arguments as? [String: Any] ?? [:], result: result)
  }

  private func showSavedVerses(_ args: [String: Any], result: @escaping FlutterResult) {
    guard pending == nil else {
      result(["error": "busy"])
      return
    }
    guard let presenter = topViewController() else {
      result(["error": "no-window"])
      return
    }
    let verses = (args["verses"] as? [[String: Any]] ?? []).map {
      NativeSheetVerse(id: $0["id"] as? String ?? "",
                       reference: $0["reference"] as? String ?? "",
                       text: $0["text"] as? String ?? "")
    }
    let model = NativeSheetModel(verses: verses)
    model.onOpen = { [weak self] id in self?.close(["action": "open", "id": id]) }
    model.onDone = { [weak self] in self?.close(["action": "dismissed"]) }
    model.onDelete = { [weak self] id in
      self?.channel.invokeMethod("delete", arguments: ["id": id])
    }
    let view = SavedVersesSheetView(model: model,
                                    title: args["title"] as? String ?? "Saved verses",
                                    tint: tintColor(args["tint"]).map(Color.init(uiColor:)))
    let host = UIHostingController(rootView: view)
    host.modalPresentationStyle = .pageSheet
    host.overrideUserInterfaceStyle = args["dark"] as? Bool == true ? .dark : .light
    if let sheetController = host.sheetPresentationController {
      sheetController.detents = [.medium(), .large()]
      sheetController.prefersGrabberVisible = true
    }
    host.presentationController?.delegate = self
    pending = result
    sheet = host
    presenter.present(host, animated: true)
  }

  private func close(_ value: [String: Any]) {
    guard let sheet else { return }
    sheet.dismiss(animated: true) { [weak self] in self?.finish(value) }
  }

  private func finish(_ value: [String: Any]) {
    let callback = pending
    pending = nil
    sheet = nil
    callback?(value)
  }

  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    finish(["action": "dismissed"])
  }

  private func topViewController() -> UIViewController? {
    var top = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows)
      .first { $0.isKeyWindow }?
      .rootViewController
    while let next = top?.presentedViewController, !next.isBeingDismissed {
      top = next
    }
    return top
  }

  private func tintColor(_ value: Any?) -> UIColor? {
    guard let number = value as? NSNumber else { return nil }
    let argb = number.uint32Value
    return UIColor(red: CGFloat((argb >> 16) & 255) / 255,
                   green: CGFloat((argb >> 8) & 255) / 255,
                   blue: CGFloat(argb & 255) / 255,
                   alpha: CGFloat((argb >> 24) & 255) / 255)
  }
}
