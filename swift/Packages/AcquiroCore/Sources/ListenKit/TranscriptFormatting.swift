import Foundation

/// The two strings the Listen screens build from numbers and dates, written as Flutter
/// writes them.
public enum TranscriptFormatting {
    /// A passage's `m:ss`: whole seconds, minutes unpadded and not wrapped at the hour
    /// (`75 min` reads `75:00`). Milliseconds below zero read as zero.
    public static func timestamp(milliseconds: Int) -> String {
        let seconds = max(0, milliseconds) / 1000
        let remainder = seconds % 60
        return "\(seconds / 60):\(remainder < 10 ? "0" : "")\(remainder)"
    }

    /// A saved session's length in whole minutes: `Under 1 min`, `10 min`, `1 hr 15 min`, `2 hr`.
    /// Not in Flutter. A negative length (a clock change) reads as under a minute.
    public static func duration(_ seconds: TimeInterval) -> String {
        let minutes = Int(max(0, seconds)) / 60
        if minutes < 1 { return "Under 1 min" }
        if minutes < 60 { return "\(minutes) min" }
        let rest = minutes % 60
        return rest == 0 ? "\(minutes / 60) hr" : "\(minutes / 60) hr \(rest) min"
    }

    /// The saved-transcripts date: `d/M/yyyy HH:mm`, day and month unpadded, in the given time
    /// zone (the device's by default) and always the Gregorian calendar, as Dart's `DateTime`.
    public static func sessionDate(_ date: Date, in timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        func two(_ value: Int?) -> String { let v = value ?? 0; return v < 10 ? "0\(v)" : "\(v)" }
        return "\(parts.day ?? 0)/\(parts.month ?? 0)/\(parts.year ?? 0) \(two(parts.hour)):\(two(parts.minute))"
    }
}
