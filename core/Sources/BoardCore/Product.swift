/// The only place the working product name appears in the core, so renaming stays cheap.
public enum Product {
    public static let name = "Game Canvas"
    /// Extension of the board package (a folder macOS can show as one file).
    public static let packageExtension = "gamecanvas"
    /// Format version written into every record. Readers refuse a newer major version.
    public static let formatVersion = 1
}
