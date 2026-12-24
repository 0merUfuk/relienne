import Foundation

/// Product identity constants and board-location resolution for Relienne.
public enum Product {
    public static let name = "Relienne"
    /// Extension of the board package (kept as `.gamecanvas` so existing macOS boards stay compatible).
    public static let packageExtension = "gamecanvas"
    /// Bundle and UserDefaults suite identifier (kept stable so saved app preferences and notifications persist).
    public static let bundleIdentifier = "com.omerufuk.gamecanvas"
    /// Format version written into every record. Readers refuse a newer major version.
    public static let formatVersion = 1

    public static let boardsFolderName = "Relienne"
    public static let legacyBoardsFolderName = "Game Canvas"

    /// Default boards folder under `documentsURL`: prefers `Relienne` for new setups and existing migrated folders,
    /// while falling back to `Game Canvas` when that legacy folder already exists on disk.
    public static func defaultBoardsFolder(
        in documentsURL: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0],
        fileManager: FileManager = .default
    ) -> URL {
        let preferred = documentsURL.appendingPathComponent(boardsFolderName)
        if fileManager.fileExists(atPath: preferred.path) { return preferred }
        let legacy = documentsURL.appendingPathComponent(legacyBoardsFolderName)
        if fileManager.fileExists(atPath: legacy.path) { return legacy }
        return preferred
    }
}
