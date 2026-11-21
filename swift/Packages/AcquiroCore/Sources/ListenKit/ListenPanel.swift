/// What the Listen tab shows and offers, worked out from the session's snapshot, the device's
/// capabilities and the user's locale choice. The tab draws this and nothing else decides it, so
/// the choices for every recording state are tested here rather than read off a phone.
///
/// Follows Flutter's `ListenScreen`: the transcript replaces the welcome once there is a session;
/// Start says "New session" when a finished one is on screen; recording offers Pause or Resume and
/// "Stop and save". Swift adds Cancel while preparing (the session can cancel a preparation that
/// waits on a download; Flutter could not) and an action on errors: Settings when the microphone is
/// denied, Try Again when a start failed before anything was recorded.
public struct ListenPanel: Equatable, Sendable {
    public enum Controls: Equatable, Sendable {
        /// The locale menu and Start (or New session).
        case start(title: String, enabled: Bool)
        /// The status, the model download's progress (nil while unknown), and Cancel.
        case preparing(progress: Double?, canCancel: Bool)
        /// Pause or Resume, and Stop and save.
        case recording(paused: Bool, enabled: Bool)
        /// Saving, or an interruption being saved: nothing to press.
        case saving
    }

    public enum NoticeAction: Equatable, Sendable {
        case openSettings
        case tryAgain
    }

    public struct Notice: Equatable, Sendable {
        public let message: String
        public let action: NoticeAction?
        public init(message: String, action: NoticeAction?) {
            self.message = message
            self.action = action
        }
    }

    public struct Transcript: Equatable, Sendable {
        public let session: TranscriptSession
        /// The session is still being recorded or saved: the list follows new text.
        public let isLive: Bool
    }

    /// Chinese locales the device offers, in its order.
    public let locales: [SpeechCapabilities.Option]
    /// The locale Start uses: the user's choice while the device offers it, else the first
    /// mainland (`CN`) locale, else the first.
    public let selectedLocale: TranscriptLocale?
    /// Why Listen cannot run on this device, for the welcome state.
    public let unavailableReason: String?
    public let statusLabel: String
    public let controls: Controls
    public let notice: Notice?
    public let transcript: Transcript?

    /// - Parameter commandInFlight: A pause, resume or stop the tab has asked for and not had back.
    public init(snapshot: ListenSnapshot, capabilities: SpeechCapabilities?, chosenLocale: TranscriptLocale?,
                commandInFlight: Bool = false) {
        let locales = (capabilities?.locales ?? []).filter(\.locale.isMandarin)
        self.locales = locales
        if let chosenLocale, locales.contains(where: { $0.locale == chosenLocale }) {
            selectedLocale = chosenLocale
        } else {
            selectedLocale = (locales.first { $0.locale.identifier.uppercased().contains("CN") } ?? locales.first)?.locale
        }

        if let capabilities, !capabilities.supported {
            unavailableReason = capabilities.reason ?? SpeechEngineError.deviceUnsupported.errorDescription
        } else if capabilities != nil, locales.isEmpty {
            unavailableReason = "Mandarin transcription is not available on this device."
        } else {
            unavailableReason = nil
        }

        let status = snapshot.status
        statusLabel = status.label
        transcript = snapshot.session.map { Transcript(session: $0, isLive: status.isActive) }

        switch status {
        case .idle, .completed, .failed:
            let canStart = capabilities?.supported == true && selectedLocale != nil && !commandInFlight
            controls = .start(title: snapshot.session == nil ? "Start listening" : "New session", enabled: canStart)
        case .preparing:
            controls = .preparing(progress: snapshot.progress, canCancel: !commandInFlight)
        case .recording, .paused:
            controls = .recording(paused: status == .paused, enabled: !commandInFlight)
        case .stopping, .interrupted:
            controls = .saving
        }

        notice = snapshot.error.map { error in
            Notice(message: error.message, action: Self.action(for: error, status: status, hasSession: snapshot.session != nil))
        }
    }

    private static func action(for error: ListenError, status: TranscriptionStatus, hasSession: Bool) -> NoticeAction? {
        if case .engine(.permissionDenied) = error.kind { return .openSettings }
        // A session on screen holds text the user can still read; New session is the way on.
        guard status == .failed, !hasSession else { return nil }
        switch error.kind {
        case .engine(.deviceUnsupported), .engine(.localeUnsupported): return nil
        default: return .tryAgain
        }
    }
}
