import CoreGraphics
import Foundation

/// Newest-first list of recent capture files, bounded by `capacity`.
/// Value type: every operation returns a new history.
public struct CaptureHistory: Equatable, Codable, Sendable {
    public private(set) var entries: [URL]
    public let capacity: Int

    public init(capacity: Int = 10) {
        self.entries = []
        self.capacity = max(1, capacity)
    }

    private init(entries: [URL], capacity: Int) {
        self.entries = entries
        self.capacity = capacity
    }

    /// New history with `url` at the front; duplicates move instead of repeat,
    /// and the oldest entry falls off past `capacity`.
    public func adding(_ url: URL) -> CaptureHistory {
        var updated = entries.filter { $0 != url }
        updated.insert(url, at: 0)
        return CaptureHistory(entries: Array(updated.prefix(capacity)), capacity: capacity)
    }

    /// New history keeping only entries whose file still exists.
    public func pruned(fileExists: (URL) -> Bool) -> CaptureHistory {
        CaptureHistory(entries: entries.filter(fileExists), capacity: capacity)
    }
}

/// The most recent area selection, so "Capture Previous Area" can repeat it.
/// `rect` is in Cocoa screen coordinates; `displayID` is the CGDirectDisplayID.
public struct LastAreaSelection: Equatable, Codable, Sendable {
    public let rect: CGRect
    public let displayID: UInt32

    public init(rect: CGRect, displayID: UInt32) {
        self.rect = rect
        self.displayID = displayID
    }
}
