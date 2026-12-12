import Foundation

/// One line of the activity log. It keeps the old value, so any change can be undone and nothing is lost.
public struct ActivityEntry: Codable, Sendable, Equatable {
    public var entry: String
    public var at: String
    public var role: String
    public var actor: String
    public var action: String
    public var path: String
    public var fromRev: Int
    public var toRev: Int
    public var ownerSaid: String?
    public var before: Fields?
    public var after: Fields
}
