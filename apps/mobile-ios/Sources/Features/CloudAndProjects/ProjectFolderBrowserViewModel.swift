import Foundation
import Observation

// RN: apps/mobile/src/features/projects/use-browse-path-input.ts:70-132
// RN: apps/mobile/src/features/projects/use-browse-new-folder.tsx:31-83
@Observable @MainActor public final class ProjectFolderBrowserViewModel {
    public var listing: ProjectFolderListing?
    public var sheetName: String?
    public var error: String?
    public var sheetError: String?
    public var canRead: Bool
    public var canWrite: Bool
    public var connected: Bool
    public var path: String = ""
    public var isWindows = false
    public var filterQuery = ""
    public var browseDirectory = ""
    private let client: any ProjectFolderBrowsingClient
    private var browseGeneration = 0
    private var sheetGeneration = 0
    private var sheetParent = ""
    public init(client: any ProjectFolderBrowsingClient, canRead: Bool, canWrite: Bool, connected: Bool) {
        self.client = client; self.canRead = canRead; self.canWrite = canWrite; self.connected = connected
    }
    public func invalidate(_ path: String) { browseGeneration += 1; self.path = path }
    public func load(_ path: String) async {
        browseGeneration += 1
        let generation = browseGeneration
        self.path = path
        listing = nil; error = nil
        // RN: packages/client-runtime/src/state/filesystem.ts:53-70
        let separatorIndex = path.lastIndex(where: { $0 == "/" || $0 == "\\" })
        if let separatorIndex {
            browseDirectory = String(path[...separatorIndex])
            filterQuery = String(path[path.index(after: separatorIndex)...])
        } else {
            browseDirectory = path == "~" ? "~" : ""
            filterQuery = ""
        }
        guard !browseDirectory.isEmpty else { return }
        guard canRead && connected else { error = "This connection cannot browse host folders."; return }
        do {
            let result = try await client.browse(path: browseDirectory)
            guard generation == browseGeneration else { return }
            listing = result
        } catch {
            guard generation == browseGeneration else { return }
            self.error = error.localizedDescription
        }
    }
    public func navigate(parent: String, name: String? = nil, repositoryName: String = "") async {
        let separator = isWindows ? "\\" : "/"
        let selected = name.map { parent + (parent.hasSuffix(separator) ? "" : separator) + $0 } ?? parent
        browseGeneration += 1
        let generation = browseGeneration
        if canRead && connected { _ = try? await client.browse(path: selected) }
        guard generation == browseGeneration else { return }
        path = selected + (selected.hasSuffix(separator) ? "" : separator) + repositoryName
    }
    public func resolveHome(_ value: String) async -> String {
        guard (value == "~" || value.hasPrefix("~/") || value.hasPrefix("~\\")), canRead, connected,
              let home = try? await client.browse(path: "~") else { return value }
        return home.parentPath.trimmingCharacters(in: CharacterSet(charactersIn: "/\\")) == "" ? value :
            home.parentPath.replacingOccurrences(of: "[/\\\\]+$", with: "", options: .regularExpression) + value.dropFirst()
    }
    public func openSheet(typed: String, isWindows: Bool = false) {
        guard canRead, canWrite, connected, let listing, !listing.parentPath.isEmpty else { return }
        let trimmed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        let taken = listing.names.contains { isWindows ? $0.lowercased() == trimmed.lowercased() : $0 == trimmed }
        sheetGeneration += 1; sheetParent = listing.parentPath; sheetError = nil
        sheetName = taken ? "" : trimmed
    }
    public func closeSheet() { sheetName = nil }
    public func create(name: String, repositoryName: String = "") async {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if trimmed == "." || trimmed == ".." || trimmed.contains("/") || trimmed.contains("\\") {
            sheetError = "Use a plain folder name: no “..”, control characters or reserved names."; return
        }
        let generation = sheetGeneration, parent = sheetParent
        do {
            let name = try await client.create(parent: parent, name: trimmed)
            if sheetGeneration == generation { sheetName = nil }
            await navigate(parent: parent, name: name, repositoryName: repositoryName)
        } catch {
            if sheetGeneration == generation { sheetError = (error as? ProjectFolderHostRefusal)?.folderMessage ?? "The folder could not be created." }
        }
    }
}
