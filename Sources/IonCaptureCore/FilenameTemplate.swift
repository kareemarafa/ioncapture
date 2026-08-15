import Foundation

/// Renders capture filenames from a user-editable template and guarantees
/// uniqueness within the destination directory.
///
/// Supported tokens: %y year, %m month, %d day, %H hour, %M minute, %S second
/// (all zero-padded). Unknown tokens are left verbatim.
public enum FilenameTemplate {

    public static let defaultTemplate = "IonCapture %y-%m-%d at %H.%M.%S"

    /// Characters that would break paths or Finder display if embedded in a name.
    private static let unsafeCharacters = CharacterSet(charactersIn: "/:\\")
        .union(.controlCharacters)
        .union(.newlines)

    public static func render(
        _ template: String,
        date: Date,
        timeZone: TimeZone = .current
    ) -> String {
        let effectiveTemplate = template.isEmpty ? defaultTemplate : template

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents(
            [.year, .month, .day, .hour, .minute, .second], from: date)

        func pad(_ value: Int?, width: Int) -> String {
            String(format: "%0\(width)d", value ?? 0)
        }

        let substitutions: [Character: String] = [
            "y": pad(parts.year, width: 4),
            "m": pad(parts.month, width: 2),
            "d": pad(parts.day, width: 2),
            "H": pad(parts.hour, width: 2),
            "M": pad(parts.minute, width: 2),
            "S": pad(parts.second, width: 2),
        ]

        var result = ""
        var pendingPercent = false
        for character in effectiveTemplate {
            if pendingPercent {
                if let substitution = substitutions[character] {
                    result.append(substitution)
                } else {
                    result.append("%")
                    result.append(character)
                }
                pendingPercent = false
            } else if character == "%" {
                pendingPercent = true
            } else {
                result.append(character)
            }
        }
        if pendingPercent { result.append("%") }

        return sanitized(result)
    }

    /// Replaces path-hostile characters so a template can never escape the
    /// destination directory or produce an unwritable name.
    private static func sanitized(_ name: String) -> String {
        String(name.unicodeScalars.map { unsafeCharacters.contains($0) ? "-" : Character($0) })
    }

    /// First non-colliding URL for `baseName.ext` in `directory`, appending
    /// " 2", " 3", … like Finder does. `fileExists` is injected for testability.
    public static func uniqueURL(
        directory: URL,
        baseName: String,
        fileExtension: String,
        fileExists: (URL) -> Bool
    ) -> URL {
        let firstCandidate = directory
            .appendingPathComponent(baseName)
            .appendingPathExtension(fileExtension)
        guard fileExists(firstCandidate) else { return firstCandidate }

        var counter = 2
        while true {
            let candidate = directory
                .appendingPathComponent("\(baseName) \(counter)")
                .appendingPathExtension(fileExtension)
            if !fileExists(candidate) { return candidate }
            counter += 1
        }
    }
}
