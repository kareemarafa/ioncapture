/// What quitting would discard: captures that only exist in the temp folder,
/// and editors with unsaved annotations.
public struct UnsavedWork: Equatable, Sendable {
    public let captures: Int
    public let editors: Int

    public init(captures: Int, editors: Int) {
        self.captures = captures
        self.editors = editors
    }

    /// Nil when nothing would be lost.
    public var warning: String? {
        let losses = [
            captures > 0
                ? "\(captures) unsaved capture\(captures == 1 ? "" : "s")" : nil,
            editors > 0
                ? "the changes in \(editors) open editor\(editors == 1 ? "" : "s")" : nil,
        ].compactMap { $0 }
        return losses.isEmpty
            ? nil : "You will lose \(losses.joined(separator: " and "))."
    }
}
