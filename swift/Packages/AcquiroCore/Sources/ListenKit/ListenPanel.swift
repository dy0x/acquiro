public struct ListenPanel: Equatable, Sendable {
    public enum Controls: Equatable, Sendable {
        case start(title: String, enabled: Bool)
        case preparing(progress: Double?, canCancel: Bool)
        case recording(paused: Bool, enabled: Bool)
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
        public let isLive: Bool
    }

    public let locales: [SpeechCapabilities.Option]
    public let selectedLocale: TranscriptLocale?
    public let unavailableReason: String?
    public let statusLabel: String
    public let controls: Controls
    public let notice: Notice?
    public let transcript: Transcript?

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
        guard status == .failed, !hasSession else { return nil }
        switch error.kind {
        case .engine(.deviceUnsupported), .engine(.localeUnsupported): return nil
        default: return .tryAgain
        }
    }
}
