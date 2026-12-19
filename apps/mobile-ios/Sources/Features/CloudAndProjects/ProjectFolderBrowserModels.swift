import Foundation

public struct ProjectFolderListing: Sendable, Equatable {
    public var parentPath: String
    public var names: [String]
    public init(parentPath: String, names: [String]) { self.parentPath = parentPath; self.names = names }
}
public protocol ProjectFolderBrowsingClient: Sendable {
    func browse(path: String) async throws -> ProjectFolderListing
    func create(parent: String, name: String) async throws -> String
}
public actor ProjectFolderBrowserPreviewClient: ProjectFolderBrowsingClient {
    public init() {}
    public func browse(path: String) async throws -> ProjectFolderListing { ProjectFolderListing(parentPath: path, names: []) }
    public func create(parent: String, name: String) async throws -> String { name }
}
