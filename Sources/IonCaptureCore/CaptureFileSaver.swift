import Foundation

/// Copies a finished capture into a destination folder without clobbering
/// anything already there. Extracted from the Quick Access panel so the file
/// plumbing behind manual save (the default mode) is testable.
public enum CaptureFileSaver {

    /// Copies `source` into `directory` (created if missing) under a
    /// collision-free name and returns the destination. The copy is made
    /// owner-only — screenshots are sensitive regardless of where they land.
    public static func saveCopy(of source: URL, to directory: URL) throws -> URL {
        let fileManager = FileManager.default
        try fileManager.createDirectory(
            at: directory, withIntermediateDirectories: true)
        let destination = FilenameTemplate.uniqueURL(
            directory: directory,
            baseName: source.deletingPathExtension().lastPathComponent,
            fileExtension: source.pathExtension,
            fileExists: { fileManager.fileExists(atPath: $0.path) })
        try fileManager.copyItem(at: source, to: destination)
        try? fileManager.setAttributes(
            [.posixPermissions: 0o600], ofItemAtPath: destination.path)
        return destination
    }
}
