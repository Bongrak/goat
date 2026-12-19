import SwiftUI

// RN entry: apps/mobile/src/Stack.tsx:842 AddProject.
// AddProjectScreen.tsx source :272, new :686, local :960, repository :437, destination :1025.

enum AddProjectRoute: Hashable {
    case newProject
    case localFolder
    case repository(providerID: String?)
    case destination(remoteURL: String, repositoryTitle: String)
}

public struct AddProjectSourceView: View {
    @Bindable public var viewModel: ProjectsManagerViewModel
    public var onConnectHub: () -> Void
    @State private var path: [AddProjectRoute] = []

    public init(viewModel: ProjectsManagerViewModel, onConnectHub: @escaping () -> Void = {}) {
        self.viewModel = viewModel
        self.onConnectHub = onConnectHub
    }

    public var body: some View {
        NavigationStack(path: $path) {
            AddProjectSourcePage(viewModel: viewModel, onConnectHub: onConnectHub)
                .navigationDestination(for: AddProjectRoute.self) { route in
                    addProjectDestination(route, viewModel: viewModel, path: $path, onConnectHub: onConnectHub)
                }
        }
    }
}

public struct AddProjectNewView: View {
    @Bindable public var viewModel: ProjectsManagerViewModel
    public var onConnectHub: () -> Void

    public init(viewModel: ProjectsManagerViewModel, onConnectHub: @escaping () -> Void = {}) {
        self.viewModel = viewModel
        self.onConnectHub = onConnectHub
    }

    public var body: some View {
        NavigationStack { AddProjectNewPage(viewModel: viewModel, onConnectHub: onConnectHub) }
    }
}

public struct AddProjectLocalView: View {
    @Bindable public var viewModel: ProjectsManagerViewModel
    public var onConnectHub: () -> Void

    public init(viewModel: ProjectsManagerViewModel, onConnectHub: @escaping () -> Void = {}) {
        self.viewModel = viewModel
        self.onConnectHub = onConnectHub
    }

    public var body: some View {
        NavigationStack { AddProjectLocalPage(viewModel: viewModel, onConnectHub: onConnectHub) }
    }
}

public struct AddProjectRepositoryView: View {
    @Bindable public var viewModel: ProjectsManagerViewModel
    public var providerID: String?
    public var onConnectHub: () -> Void
    @State private var path: [AddProjectRoute] = []

    public init(
        viewModel: ProjectsManagerViewModel,
        providerID: String? = nil,
        onConnectHub: @escaping () -> Void = {}
    ) {
        self.viewModel = viewModel
        self.providerID = providerID
        self.onConnectHub = onConnectHub
    }

    public var body: some View {
        NavigationStack(path: $path) {
            AddProjectRepositoryPage(
                viewModel: viewModel,
                providerID: providerID,
                path: $path,
                onConnectHub: onConnectHub
            )
            .navigationDestination(for: AddProjectRoute.self) { route in
                addProjectDestination(route, viewModel: viewModel, path: $path, onConnectHub: onConnectHub)
            }
        }
    }
}

// RN: AddProjectScreen.tsx:686-958.
struct AddProjectNewPage: View {
    @Environment(\.goatPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @Bindable var viewModel: ProjectsManagerViewModel
    var onConnectHub: () -> Void = {}
    @State private var name = ""
    @State private var busy = false
    @State private var awaitedLoad = false

    private var options: [AddProjectEnvironment] {
        viewModel.environments.filter { $0.newProjectsRoot != nil }
    }

    private var environment: AddProjectEnvironment? {
        options.first { $0.id == viewModel.selectedEnvironmentID }
    }

    private var showMachines: Bool {
        options.count > 1 || (environment == nil && !options.isEmpty)
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        Form {
            if environment == nil, options.isEmpty {
                if awaitedLoad || !viewModel.environments.isEmpty {
                    Section { AddProjectUnavailableEnvironment(onConnectHub: onConnectHub) }
                }
            } else {
                if let environment { nameSection(environment) }
                if showMachines { machineSection }
                if environment != nil {
                    createSection
                    existingSection
                }
            }
        }
        .addProjectScreen("New project", palette: palette)
        .projectFailureAlert(viewModel)
        .task {
            if viewModel.environments.isEmpty { await viewModel.refresh() }
            awaitedLoad = true
        }
    }

    private func nameSection(_ environment: AddProjectEnvironment) -> some View {
        Section {
            TextField("Project name", text: $name)
                .font(.body)
                .foregroundStyle(palette.foreground.color)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit { create(environment) }
            if let preview = newProjectPathPreview(
                environment: environment,
                name: trimmedName,
                showMachines: showMachines
            ) {
                Text(preview)
                    .font(.subheadline)
                    .foregroundStyle(palette.foregroundMuted.color)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var machineSection: some View {
        Section {
            ForEach(options) { option in
                let selected = option.id == environment?.id
                Button {
                    viewModel.selectedEnvironmentID = option.id
                } label: {
                    HStack {
                        Text(option.label)
                            .font(.body)
                            .foregroundStyle(palette.foreground.color)
                        Spacer()
                        if selected {
                            Image(systemName: "checkmark")
                                .foregroundStyle(palette.icon.color)
                                .accessibilityHidden(true)
                        }
                    }
                    .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                }
                .buttonStyle(.plain)
                .disabled(busy)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var createSection: some View {
        Section {
            GoatPrimaryButton("Create project", isFullWidth: true, isDisabled: busy || trimmedName.isEmpty) {
                if let environment { create(environment) }
            }
            .projectActionRow()
        }
    }

    // RN: AddProjectScreen.tsx:930-943.
    private var existingSection: some View {
        Section {
            Button(action: dismiss.callAsFunction) {
                HStack(spacing: 12) {
                    Image(systemName: "folder.badge.plus")
                        .font(.body)
                        .foregroundStyle(palette.icon.color)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Add existing project")
                            .font(.body)
                            .foregroundStyle(palette.foreground.color)
                        Text("Open a folder or clone a repository")
                            .font(.subheadline)
                            .foregroundStyle(palette.foregroundMuted.color)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(palette.iconMuted.color)
                }
                .frame(minHeight: GoatTokens.Layout.minTouchTarget)
            }
            .buttonStyle(.plain)
        }
    }

    private func create(_ environment: AddProjectEnvironment) {
        guard !busy, !trimmedName.isEmpty else { return }
        busy = true
        let projectName = trimmedName
        let environmentID = environment.id
        Task {
            await viewModel.createNewProject(environmentID: environmentID, name: projectName)
            busy = false
        }
    }
}

// RN: AddProjectScreen.tsx:193-211 and useConnectHubEntryLabel.ts:16.
struct AddProjectUnavailableEnvironment: View {
    @Environment(\.goatPalette) private var palette
    var onConnectHub: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Text("Environment unavailable")
                .font(.headline)
                .foregroundStyle(palette.foreground.color)
                .multilineTextAlignment(.center)
            Text("Start or reconnect an environment before adding a project.")
                .font(.subheadline)
                .foregroundStyle(palette.foregroundMuted.color)
                .multilineTextAlignment(.center)
            GoatPrimaryButton("Connect hub", action: onConnectHub)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}

struct ProjectInlineMessage: View {
    @Environment(\.goatPalette) private var palette
    var text: String
    var tone: Tone
    enum Tone { case danger, muted }

    var body: some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(tone == .danger ? palette.danger.color : palette.foregroundMuted.color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension View {
    func addProjectScreen(_ title: String, palette: GoatColorPalette) -> some View {
        modifier(AddProjectScreenChrome(title: title, palette: palette))
    }

    func projectFailureAlert(_ viewModel: ProjectsManagerViewModel) -> some View {
        modifier(ProjectFailureAlert(viewModel: viewModel))
    }

    func projectActionRow() -> some View {
        listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
    }

    func projectPathKeyboard() -> some View {
        modifier(ProjectPathKeyboard())
    }
}

private struct AddProjectScreenChrome: ViewModifier {
    var title: String
    var palette: GoatColorPalette

    func body(content: Content) -> some View {
        insetGroupedList(content)
            .navigationTitle(title)
            .projectInlineNavigationTitle()
            .projectNavigationTitleInk(title, palette: palette)
            .scrollContentBackground(.hidden)
            .background(palette.screen.color)
            .tint(palette.primary.color)
            .listRowSeparatorTint(palette.border.color)
    }

    @ViewBuilder
    private func insetGroupedList(_ content: Content) -> some View {
        #if os(iOS)
        content.listStyle(.insetGrouped)
        #else
        content
        #endif
    }
}

// RN: use-create-project.ts:169-170, :207-208, :239-242. Dialog.alert defaults to OK.
private struct ProjectFailureAlert: ViewModifier {
    @Bindable var viewModel: ProjectsManagerViewModel

    func body(content: Content) -> some View {
        content.alert(
            viewModel.alert?.title ?? "",
            isPresented: Binding(
                get: { viewModel.alert != nil },
                set: { showing in if !showing { viewModel.dismissAlert() } }
            )
        ) {
            Button("OK", role: .cancel) { viewModel.dismissAlert() }
        } message: {
            Text(viewModel.alert?.message ?? "")
        }
    }
}

private struct ProjectNavigationTitleInk: ViewModifier {
    let title: String
    let palette: GoatColorPalette

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        content.toolbar {
            ToolbarItem(placement: .principal) {
                Text(title).font(.headline).foregroundStyle(palette.foreground.color)
            }
        }
        #else
        content
        #endif
    }
}

extension View {
    fileprivate func projectNavigationTitleInk(_ title: String, palette: GoatColorPalette) -> some View {
        modifier(ProjectNavigationTitleInk(title: title, palette: palette))
    }
}

private struct ProjectPathKeyboard: ViewModifier {
    @Environment(\.goatPalette) private var palette

    func body(content: Content) -> some View {
        content
            .font(.body)
            .foregroundStyle(palette.foreground.color)
            .autocorrectionDisabled()
            .submitLabel(.done)
            .projectASCIIKeyboard()
    }
}

extension View {
    @ViewBuilder
    func projectInlineNavigationTitle() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    @ViewBuilder
    func projectASCIIKeyboard() -> some View {
        #if os(iOS)
        self.textInputAutocapitalization(.never).keyboardType(.asciiCapable)
        #else
        self
        #endif
    }
}

@MainActor
func selectedAddEnvironment(_ viewModel: ProjectsManagerViewModel) -> AddProjectEnvironment? {
    viewModel.environments.first { $0.id == viewModel.selectedEnvironmentID }
}

func addProjectRoute(for kind: AddProjectSourceKind) -> AddProjectRoute {
    switch kind {
    case .newProject: .newProject
    case .localFolder: .localFolder
    case .gitURL: .repository(providerID: nil)
    case .provider(let id): .repository(providerID: id)
    }
}

func addProjectSymbol(for kind: AddProjectSourceKind) -> String? {
    switch kind {
    case .newProject: "plus"
    case .localFolder: "folder.badge.plus"
    case .gitURL: "link"
    case .provider: nil
    }
}

public struct AddProjectDestinationView: View {
    @Bindable public var viewModel: ProjectsManagerViewModel
    public var remoteURL: String
    public var repositoryTitle: String
    public var onConnectHub: () -> Void

    public init(
        viewModel: ProjectsManagerViewModel,
        remoteURL: String,
        repositoryTitle: String,
        onConnectHub: @escaping () -> Void = {}
    ) {
        self.viewModel = viewModel
        self.remoteURL = remoteURL
        self.repositoryTitle = repositoryTitle
        self.onConnectHub = onConnectHub
    }

    public var body: some View {
        NavigationStack {
            AddProjectDestinationPage(
                viewModel: viewModel,
                remoteURL: remoteURL,
                repositoryTitle: repositoryTitle,
                onConnectHub: onConnectHub
            )
        }
    }
}

// RN: apps/mobile/src/features/projects/AddProjectScreen.tsx:193-208.
@MainActor
@ViewBuilder
func addProjectDestination(
    _ route: AddProjectRoute,
    viewModel: ProjectsManagerViewModel,
    path: Binding<[AddProjectRoute]>,
    onConnectHub: @escaping () -> Void
) -> some View {
    switch route {
    case .newProject:
        AddProjectNewPage(viewModel: viewModel, onConnectHub: onConnectHub)
    case .localFolder:
        AddProjectLocalPage(viewModel: viewModel, onConnectHub: onConnectHub)
    case .repository(let providerID):
        AddProjectRepositoryPage(viewModel: viewModel, providerID: providerID, path: path, onConnectHub: onConnectHub)
    case .destination(let remoteURL, let repositoryTitle):
        AddProjectDestinationPage(
            viewModel: viewModel,
            remoteURL: remoteURL,
            repositoryTitle: repositoryTitle,
            onConnectHub: onConnectHub
        )
    }
}

// RN: AddProjectScreen.tsx:272-427.
struct AddProjectSourcePage: View {
    @Environment(\.goatPalette) private var palette
    @Bindable var viewModel: ProjectsManagerViewModel
    var onConnectHub: () -> Void = {}
    @State private var awaitedLoad = false

    private var environment: AddProjectEnvironment? { selectedAddEnvironment(viewModel) }

    var body: some View {
        Form {
            if shouldShowAddProjectEnvironments(viewModel.environments, selectedID: viewModel.selectedEnvironmentID) {
                environmentSection
            }
            if let environment {
                sourceSection(environment)
            } else if awaitedLoad || !viewModel.environments.isEmpty {
                Section { AddProjectUnavailableEnvironment(onConnectHub: onConnectHub) }
            }
        }
        .addProjectScreen("Add project", palette: palette)
        .projectFailureAlert(viewModel)
        .task {
            if viewModel.environments.isEmpty { await viewModel.refresh() }
            awaitedLoad = true
        }
    }

    // RN: AddProjectScreen.tsx:301-340.
    private var environmentSection: some View {
        Section("Environments") {
            ForEach(viewModel.environments) { env in
                Button {
                    viewModel.selectedEnvironmentID = env.id
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(env.label)
                                .font(.body)
                                .foregroundStyle(palette.foreground.color)
                            if !env.isConnected {
                                Text("Offline")
                                    .font(.subheadline)
                                    .foregroundStyle(palette.foregroundMuted.color)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if env.id == viewModel.selectedEnvironmentID {
                            Image(systemName: "checkmark")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(palette.icon.color)
                                .accessibilityHidden(true)
                        }
                    }
                    .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                }
                .buttonStyle(.plain)
                .disabled(!env.isConnected)
                .accessibilityAddTraits(env.id == viewModel.selectedEnvironmentID ? .isSelected : [])
            }
        }
    }

    // RN: AddProjectScreen.tsx:346-418. Rows from addProjectSourceRows.
    private func sourceSection(_ environment: AddProjectEnvironment) -> some View {
        Section {
            ForEach(addProjectSourceRows(for: environment), id: \.kind) { row in
                NavigationLink(value: addProjectRoute(for: row.kind)) {
                    HStack(spacing: 12) {
                        if let symbol = addProjectSymbol(for: row.kind) {
                            Image(systemName: symbol)
                                .font(.body)
                                .foregroundStyle(palette.icon.color)
                                .frame(width: 24)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.title)
                                .font(.body)
                                .foregroundStyle(palette.foreground.color)
                            if !row.subtitle.isEmpty {
                                Text(row.subtitle)
                                    .font(.subheadline)
                                    .foregroundStyle(palette.foregroundMuted.color)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                }
                .disabled(!row.isEnabled)
            }
        }
    }
}
