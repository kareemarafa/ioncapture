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

    // Persisted blobs are untrusted: a negative/zero capacity would trap in
    // `Array.prefix` on the next capture, so clamp exactly like the public init.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let storedCapacity = (try? container.decode(Int.self, forKey: .capacity)) ?? 10
        self.capacity = max(1, storedCapacity)
        let storedEntries = (try? container.decode([URL].self, forKey: .entries)) ?? []
        self.entries = Array(storedEntries.prefix(self.capacity))
    }

    private enum CodingKeys: String, CodingKey {
        case entries
        case capacity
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

    /// Persisted rects are untrusted: non-finite or absurd values would trap
    /// in `Int(Double)` conversion inside the capture engine. Anything outside
    /// plausible display geometry is rejected before use.
    public var isPlausible: Bool {
        let maxCoordinate: CGFloat = 65536
        // rect.size (not rect.width/height, which take absolute values):
        // our writer only persists normalized rects, so a negative size is
        // corruption, not a backwards drag.
        let values = [rect.origin.x, rect.origin.y, rect.size.width, rect.size.height]
        guard values.allSatisfy({ $0.isFinite && abs($0) <= maxCoordinate }) else {
            return false
        }
        guard rect.size.width > 0, rect.size.height > 0 else { return false }
        return SelectionGeometry.meetsMinimumSize(rect)
    }
}
