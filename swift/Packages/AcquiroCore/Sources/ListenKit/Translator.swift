import Foundation
import SettingsKit

// The seam between Listen's translation logic and Apple's Translation framework. The app target
// implements `Translator` over `LanguageAvailability` and `TranslationSession` (AppleTranslator);
// nothing here imports Translation, so the queue is tested on the Mac with a fake.

/// The written Chinese a passage is translated from. Flutter: a locale containing `TW` or `HANT`
/// is Traditional (`zh-Hant`), anything else Simplified (`zh-Hans`). The target is always English.
public enum TranslationSource: String, Hashable, Sendable {
    case simplified = "zh-Hans"
    case traditional = "zh-Hant"

    public init(_ locale: TranscriptLocale) {
        let id = locale.identifier.uppercased()
        self = id.contains("TW") || id.contains("HANT") ? .traditional : .simplified
    }
}

/// Whether Chinese–English is on the phone, as `LanguageAvailability` reports it.
public enum TranslationResourceStatus: Sendable, Equatable {
    /// Installed: translation works offline.
    case installed
    /// Supported but not downloaded: setup must download it first.
    case supported
    /// Not supported on this device.
    case unsupported
}

/// A translation that could not be made. `message` is what the English line shows.
public enum TranslatorError: Error, Equatable, Sendable {
    /// The languages are not installed. Translation never downloads on its own.
    case downloadRequired
    case failed(String)

    public var message: String {
        switch self {
        case .downloadRequired: "Download Chinese–English in Transcript settings to enable offline translation."
        case .failed(let message): message
        }
    }
}

/// Everything translation needs from the system.
///
/// - **`resourceStatus(for:)`** is a read and may be called at any time.
/// - **`translate`** uses installed languages only and throws `TranslatorError.downloadRequired`
///   when they are missing; it never shows a download prompt. `mode` is a preference: Fluent asks
///   for Apple Intelligence's high-fidelity model and the framework uses the fast one when that is
///   unavailable, so a Fluent request still returns a translation. It may honour task cancellation.
/// - Calls are never overlapped by `TranscriptTranslationQueue`: it sends one at a time.
///
/// Downloading (setup) is not part of this protocol: it needs a `TranslationSession` that only
/// SwiftUI's `.translationTask` hands out, so the app's settings sheet drives it and then tells
/// the queue with `TranscriptTranslationQueue.setupSucceeded()`.
public protocol Translator: Sendable {
    func resourceStatus(for source: TranslationSource) async throws -> TranslationResourceStatus
    func translate(_ text: String, from source: TranslationSource, mode: TranscriptTranslationMode) async throws -> String
}
