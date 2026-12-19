import SwiftUI

struct FilesRouteScreen: View {
    @State private var viewModel: FilesBrowserViewModel
    init(context: GoatFilesContext, client: any GoatCoreClientProtocol) {
        _viewModel = State(initialValue: FilesBrowserViewModel(context: context, client: client))
    }
    var body: some View { FilesBrowserView(viewModel: viewModel) }
}

struct FileRouteScreen: View {
    @State private var viewModel: FileScreenViewModel
    /// `machineName` labels the disconnected notice (RN `WorkspaceFilePreviewError.tsx:30`).
    init(context: GoatFilesContext, path: String, line: Int?, client: any GoatCoreClientProtocol, machineName: String? = nil) {
        let scope = FilesScope(
            environmentId: context.environmentId, threadId: context.threadId, projectId: context.projectId, cwd: context.cwd
        )
        let model = FileScreenViewModel(scope: scope, client: client, path: path, line: line, context: context)
        if let machineName, !machineName.isEmpty { model.environmentLabel = machineName }
        _viewModel = State(initialValue: model)
    }
    var body: some View { FileScreen(viewModel: viewModel) }
}

/// A folder opened as a file route: the Files browser alone, without the file screen's title and menu.
struct DirectoryFileScreen: View {
    @State private var viewModel: FilesBrowserViewModel
    init(viewModel: FilesBrowserViewModel) {
        _viewModel = State(initialValue: viewModel)
    }
    var body: some View { FilesBrowserView(viewModel: viewModel) }
}
