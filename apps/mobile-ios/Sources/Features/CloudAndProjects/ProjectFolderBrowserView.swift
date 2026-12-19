import SwiftUI

public enum ProjectFolderBrowserMode: Sendable {
    case localFolder
    case cloneDestination(repositoryName: String)
    var repositoryName: String { if case .cloneDestination(let name) = self { return name }; return "" }
}

// RN: apps/mobile/src/features/projects/AddProjectScreen.tsx:546-680
public struct ProjectFolderBrowserView: View {
    @Bindable var viewModel: ProjectFolderBrowserViewModel
    @Binding var path: String
    let mode: ProjectFolderBrowserMode
    public init(viewModel: ProjectFolderBrowserViewModel, path: Binding<String>, mode: ProjectFolderBrowserMode) {
        self.viewModel = viewModel; self._path = path; self.mode = mode
    }
    public var body: some View {
        Section("Browse folders") {
            if let error = viewModel.error { Text(error) }
            if let listing = viewModel.listing {
                let parent = (listing.parentPath as NSString).deletingLastPathComponent
                if !parent.isEmpty && parent != listing.parentPath {
                    Button("..") { Task { await viewModel.navigate(parent: parent, repositoryName: mode.repositoryName); path = viewModel.path } }
                }
                if viewModel.canWrite {
                    Button("New folder") { viewModel.openSheet(typed: viewModel.filterQuery == mode.repositoryName ? "" : viewModel.filterQuery, isWindows: viewModel.isWindows) }
                }
                ForEach(listing.names.filter { name in
                    let query = viewModel.filterQuery == mode.repositoryName ? "" : viewModel.filterQuery
                    return (query.hasPrefix(".") || !name.hasPrefix(".")) && (query.isEmpty || name.localizedCaseInsensitiveContains(query))
                }, id: \.self) { name in
                    Button(name) { Task { await viewModel.navigate(parent: listing.parentPath, name: name, repositoryName: mode.repositoryName); path = viewModel.path } }
                }
            }
        }
        .onChange(of: path) { _, value in viewModel.invalidate(value) }
        .task(id: path) { await viewModel.load(path) }
        .sheet(isPresented: Binding(get: { viewModel.sheetName != nil }, set: { if !$0 { viewModel.closeSheet() } })) {
            NavigationStack {
                Form {
                    Text("New folder in \(viewModel.listing?.parentPath ?? "")")
                    TextField("Folder name", text: Binding(get: { viewModel.sheetName ?? "" }, set: { viewModel.sheetName = $0 }))
                    Text("Use / for nested folders, like a/b.")
                    if let error = viewModel.sheetError { Text(error) }
                    Button("Create") { Task { await viewModel.create(name: viewModel.sheetName ?? "", repositoryName: mode.repositoryName); path = viewModel.path } }
                }.navigationTitle("New folder")
            }
        }
    }
}
