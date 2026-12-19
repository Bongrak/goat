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

public struct ProjectFolderHostRefusal: Error, Sendable {
    public let reason: String
    public let message: String
    public init(reason: String, message: String = "") { self.reason = reason; self.message = message }
    // RN: apps/mobile/src/lib/newFolder.ts:6-42
    public var folderMessage: String {
        switch reason {
        case "already_exists": "A file or folder with this name already exists."
        case "invalid_name": "Use a plain folder name: no “..”, control characters or reserved names."
        case "workspace_path_outside_root", "resolved_path_outside_root": "The folder has to stay inside this workspace."
        case "permission_denied": "Permission denied creating the folder."
        case "parent_missing": "The parent folder no longer exists."
        case "protected_location": "Folders cannot be created in this location."
        case "not_connected": "The environment is not connected."
        case "unsupported", "bad_frame", "unknown_frame", "not_authorized": "This connection cannot make folders."
        case "create_directory_failed": "The folder could not be created."
        default: message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "The folder could not be created." : message.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
}
