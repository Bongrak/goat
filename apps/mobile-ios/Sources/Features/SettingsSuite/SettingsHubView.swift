import SwiftUI

// MARK: - Recessed Precision Settings Primitives (`PHIL-01..07`, Borderless 24pt Grouped Sections)

/// Shared typographic & geometry constants for the Wave 10G Settings Suite.
public enum SettingsSuiteMetrics {
    public static let sectionCornerRadius: CGFloat = 24
    public static let horizontalInset: CGFloat = 16
    public static let sectionSpacing: CGFloat = 22
    public static let headerToCardSpacing: CGFloat = 8
    public static let rowHorizontalPadding: CGFloat = 16
    public static let rowVerticalPadding: CGFloat = 12
    public static let iconGutterWidth: CGFloat = 24
    public static let iconTextSpacing: CGFloat = 12

    public static let sectionHeaderFont = Font.system(size: 13, weight: .medium)
    public static let sectionFooterFont = Font.system(size: 13, weight: .regular)
    public static let rowLabelFont = Font.system(size: 16, weight: .regular)
    public static let rowLabelMediumFont = Font.system(size: 16, weight: .medium)
    public static let rowValueFont = Font.system(size: 14, weight: .regular)
    public static let rowCaptionFont = Font.system(size: 13, weight: .regular)
    public static let metricValueFont = Font.system(size: 20, weight: .semibold)
}

/// Borderless `24pt` continuous-radius inset-grouped section on the `#F1F2F4` / `#0B0B0D` floor.
/// Strictly zero outer border and zero nested card boxes (`PHIL-01`).
public struct SettingsSuiteSection<Content: View>: View {
    @Environment(\.goatPalette) private var palette
    public let title: String?
    public let footer: String?
    @ViewBuilder public let content: () -> Content

    public init(
        title: String? = nil,
        footer: String? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.footer = footer
        self.content = content
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: SettingsSuiteMetrics.headerToCardSpacing) {
            if let title, !title.isEmpty {
                Text(title)
                    .font(SettingsSuiteMetrics.sectionHeaderFont)
                    .foregroundStyle(palette.foregroundMuted.color)
                    .padding(.horizontal, 12)
            }

            VStack(spacing: 0) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.card.color)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: SettingsSuiteMetrics.sectionCornerRadius,
                    style: .continuous
                )
            )

            if let footer, !footer.isEmpty {
                Text(footer)
                    .font(SettingsSuiteMetrics.sectionFooterFont)
                    .foregroundStyle(palette.foregroundMuted.color)
                    .padding(.horizontal, 12)
            }
        }
    }
}

/// Thin `0.5pt` inset hairline separating rows inside a `SettingsSuiteSection`.
public struct SettingsSuiteDivider: View {
    @Environment(\.goatPalette) private var palette
    public let leadingInset: CGFloat

    public init(leadingInset: CGFloat = 52) {
        self.leadingInset = leadingInset
    }

    public var body: some View {
        Rectangle()
            .fill(palette.hairlineColor)
            .frame(height: GoatTokens.Layout.hairlineWidth)
            .padding(.leading, leadingInset)
            .padding(.trailing, SettingsSuiteMetrics.rowHorizontalPadding)
    }
}

/// Navigation row with leading monochrome icon, `16pt` label, optional `14pt` muted value,
/// and trailing chevron (`44pt+` hit target).
public struct SettingsSuiteNavigationRow: View {
    @Environment(\.goatPalette) private var palette
    public let symbolName: String
    public let title: String
    public let subtitle: String?
    public let trailingValue: String?
    public let isAttentionValue: Bool
    public let isDestructive: Bool
    public let action: () -> Void

    public init(
        symbolName: String,
        title: String,
        subtitle: String? = nil,
        trailingValue: String? = nil,
        isAttentionValue: Bool = false,
        isDestructive: Bool = false,
        action: @escaping () -> Void
    ) {
        self.symbolName = symbolName
        self.title = title
        self.subtitle = subtitle
        self.trailingValue = trailingValue
        self.isAttentionValue = isAttentionValue
        self.isDestructive = isDestructive
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: SettingsSuiteMetrics.iconTextSpacing) {
                Image(systemName: symbolName)
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(isDestructive ? palette.danger.color : palette.icon.color)
                    .frame(width: SettingsSuiteMetrics.iconGutterWidth, alignment: .center)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(SettingsSuiteMetrics.rowLabelFont)
                        .foregroundStyle(isDestructive ? palette.danger.color : palette.foreground.color)
                        .lineLimit(1)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(SettingsSuiteMetrics.rowValueFont)
                            .foregroundStyle(palette.foregroundMuted.color)
                            .lineLimit(2)
                    }
                }
                .layoutPriority(1)

                Spacer(minLength: 8)

                if let trailingValue, !trailingValue.isEmpty {
                    Text(trailingValue)
                        .font(SettingsSuiteMetrics.rowValueFont)
                        .foregroundStyle(
                            isAttentionValue ? palette.warning.color : palette.foregroundMuted.color
                        )
                        .lineLimit(1)
                        .goatTabularDigits()
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.iconMuted.color)
            }
            .padding(.horizontal, SettingsSuiteMetrics.rowHorizontalPadding)
            .padding(.vertical, SettingsSuiteMetrics.rowVerticalPadding)
            .frame(minHeight: GoatTokens.Layout.minTouchTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Pure native menu selection row (`PHIL-05`: uniform dropdown grammar without segmented/switch soup).
public struct SettingsSuiteMenuRow<Option: Identifiable & Hashable>: View {
    @Environment(\.goatPalette) private var palette
    public let symbolName: String?
    public let title: String
    public let subtitle: String?
    public let selectedLabel: String
    public let options: [Option]
    public let optionLabel: (Option) -> String
    public let isSelected: (Option) -> Bool
    public let isDisabled: Bool
    public let onSelect: (Option) -> Void

    public init(
        symbolName: String? = nil,
        title: String,
        subtitle: String? = nil,
        selectedLabel: String,
        options: [Option],
        optionLabel: @escaping (Option) -> String,
        isSelected: @escaping (Option) -> Bool,
        isDisabled: Bool = false,
        onSelect: @escaping (Option) -> Void
    ) {
        self.symbolName = symbolName
        self.title = title
        self.subtitle = subtitle
        self.selectedLabel = selectedLabel
        self.options = options
        self.optionLabel = optionLabel
        self.isSelected = isSelected
        self.isDisabled = isDisabled
        self.onSelect = onSelect
    }

    public var body: some View {
        HStack(spacing: SettingsSuiteMetrics.iconTextSpacing) {
            if let symbolName {
                Image(systemName: symbolName)
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(palette.icon.color)
                    .frame(width: SettingsSuiteMetrics.iconGutterWidth, alignment: .center)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(SettingsSuiteMetrics.rowLabelFont)
                    .foregroundStyle(palette.foreground.color)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(SettingsSuiteMetrics.rowValueFont)
                        .foregroundStyle(palette.foregroundMuted.color)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 10)

            Menu {
                ForEach(options) { option in
                    Button {
                        onSelect(option)
                    } label: {
                        if isSelected(option) {
                            Label(optionLabel(option), systemImage: "checkmark")
                        } else {
                            Text(optionLabel(option))
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(selectedLabel)
                        .font(SettingsSuiteMetrics.rowValueFont)
                        .foregroundStyle(palette.foregroundMuted.color)
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.iconMuted.color)
                }
                .frame(minHeight: GoatTokens.Layout.minTouchTarget)
                .contentShape(Rectangle())
            }
            .disabled(isDisabled)
        }
        .padding(.horizontal, SettingsSuiteMetrics.rowHorizontalPadding)
        .padding(.vertical, 8)
        .frame(minHeight: GoatTokens.Layout.minTouchTarget)
        .opacity(isDisabled ? 0.5 : 1.0)
    }
}

/// Single-checkmark choice row (`PHIL-01`: chosen row marked ONCE with trailing `checkmark`).
public struct SettingsSuiteChoiceRow: View {
    @Environment(\.goatPalette) private var palette
    public let title: String
    public let subtitle: String?
    public let isSelected: Bool
    public let isDisabled: Bool
    public let action: () -> Void

    public init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.isSelected = isSelected
        self.isDisabled = isDisabled
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(SettingsSuiteMetrics.rowLabelFont)
                        .foregroundStyle(palette.foreground.color)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(SettingsSuiteMetrics.rowValueFont)
                            .foregroundStyle(palette.foregroundMuted.color)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 10)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(palette.foreground.color)
                }
            }
            .padding(.horizontal, SettingsSuiteMetrics.rowHorizontalPadding)
            .padding(.vertical, SettingsSuiteMetrics.rowVerticalPadding)
            .frame(minHeight: GoatTokens.Layout.minTouchTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Neutral monochrome toggle row (`PHIL-03`, `44pt+` touch height).
public struct SettingsSuiteToggleRow: View {
    @Environment(\.goatPalette) private var palette
    public let symbolName: String?
    public let title: String
    public let subtitle: String?
    public let isOn: Bool
    public let isDisabled: Bool
    public let onToggle: (Bool) -> Void

    public init(
        symbolName: String? = nil,
        title: String,
        subtitle: String? = nil,
        isOn: Bool,
        isDisabled: Bool = false,
        onToggle: @escaping (Bool) -> Void
    ) {
        self.symbolName = symbolName
        self.title = title
        self.subtitle = subtitle
        self.isOn = isOn
        self.isDisabled = isDisabled
        self.onToggle = onToggle
    }

    public var body: some View {
        HStack(spacing: SettingsSuiteMetrics.iconTextSpacing) {
            if let symbolName {
                Image(systemName: symbolName)
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(palette.icon.color)
                    .frame(width: SettingsSuiteMetrics.iconGutterWidth, alignment: .center)
            }
            Toggle(
                isOn: Binding(
                    get: { isOn },
                    set: { onToggle($0) }
                )
            ) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(SettingsSuiteMetrics.rowLabelFont)
                        .foregroundStyle(palette.foreground.color)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(SettingsSuiteMetrics.rowValueFont)
                            .foregroundStyle(palette.foregroundMuted.color)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .tint(palette.primary.color)
            .disabled(isDisabled)
        }
        .padding(.horizontal, SettingsSuiteMetrics.rowHorizontalPadding)
        .padding(.vertical, 10)
        .frame(minHeight: GoatTokens.Layout.minTouchTarget)
    }
}

/// Flat row action (neutral ink or semantic danger) inside a `SettingsSuiteSection`.
public struct SettingsSuiteActionRow: View {
    @Environment(\.goatPalette) private var palette
    public let symbolName: String?
    public let title: String
    public let subtitle: String?
    public let trailingLabel: String?
    public let isDestructive: Bool
    public let isDisabled: Bool
    public let action: () -> Void

    public init(
        symbolName: String? = nil,
        title: String,
        subtitle: String? = nil,
        trailingLabel: String? = nil,
        isDestructive: Bool = false,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.symbolName = symbolName
        self.title = title
        self.subtitle = subtitle
        self.trailingLabel = trailingLabel
        self.isDestructive = isDestructive
        self.isDisabled = isDisabled
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: SettingsSuiteMetrics.iconTextSpacing) {
                if let symbolName {
                    Image(systemName: symbolName)
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(isDestructive ? palette.danger.color : palette.icon.color)
                        .frame(width: SettingsSuiteMetrics.iconGutterWidth, alignment: .center)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(SettingsSuiteMetrics.rowLabelFont)
                        .foregroundStyle(isDestructive ? palette.danger.color : palette.foreground.color)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(SettingsSuiteMetrics.rowValueFont)
                            .foregroundStyle(palette.foregroundMuted.color)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                if let trailingLabel, !trailingLabel.isEmpty {
                    Text(trailingLabel)
                        .font(SettingsSuiteMetrics.rowValueFont)
                        .foregroundStyle(palette.foregroundMuted.color)
                        .goatTabularDigits()
                }
            }
            .padding(.horizontal, SettingsSuiteMetrics.rowHorizontalPadding)
            .padding(.vertical, SettingsSuiteMetrics.rowVerticalPadding)
            .frame(minHeight: GoatTokens.Layout.minTouchTarget, alignment: .leading)
            .contentShape(Rectangle())
            .opacity(isDisabled ? 0.45 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
    }
}

/// Fail-closed status & error banner preserving current settings state (`UX-STATE-01`).
public struct SettingsSuiteFeedbackBanner: View {
    @Environment(\.goatPalette) private var palette
    public let errorMessage: String?
    public let statusMessage: String?
    public let onDismiss: () -> Void

    public init(
        errorMessage: String?,
        statusMessage: String?,
        onDismiss: @escaping () -> Void
    ) {
        self.errorMessage = errorMessage
        self.statusMessage = statusMessage
        self.onDismiss = onDismiss
    }

    public var body: some View {
        if let errorMessage, !errorMessage.isEmpty {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.danger.color)
                    .padding(.top, 1)
                Text(errorMessage)
                    .font(SettingsSuiteMetrics.rowValueFont)
                    .foregroundStyle(palette.foreground.color)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 6)
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.iconMuted.color)
                        .goatMinTouchTarget()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss error")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(palette.card.color)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        } else if let statusMessage, !statusMessage.isEmpty {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.circle")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(palette.iconMuted.color)
                Text(statusMessage)
                    .font(SettingsSuiteMetrics.rowValueFont)
                    .foregroundStyle(palette.foregroundMuted.color)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 6)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(palette.card.color)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}

/// Compact data-before-lists metric strip (`PHIL-07`) placed cleanly inside a borderless `24pt` section.
public struct SettingsSuiteMetricStrip: View {
    @Environment(\.goatPalette) private var palette
    public let items: [(label: String, value: String)]

    public init(items: [(label: String, value: String)]) {
        self.items = items
    }

    public var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                if index > 0 {
                    Rectangle()
                        .fill(palette.hairlineColor)
                        .frame(width: GoatTokens.Layout.hairlineWidth, height: 34)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.value)
                        .font(SettingsSuiteMetrics.metricValueFont)
                        .foregroundStyle(palette.foreground.color)
                        .goatTabularDigits()
                        .lineLimit(1)
                    Text(item.label)
                        .font(SettingsSuiteMetrics.rowCaptionFont)
                        .foregroundStyle(palette.foregroundMuted.color)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 14)
            }
        }
    }
}

/// Shared scrollable container for every Settings Suite sub-screen, handling destructive confirmation dialogs.
public struct SettingsSuiteSubScreenContainer<Content: View>: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var viewModel: SettingsSuiteViewModel
    public let title: String
    @ViewBuilder public let content: (SettingsSuiteSnapshot) -> Content

    public init(
        viewModel: SettingsSuiteViewModel,
        title: String,
        @ViewBuilder content: @escaping (SettingsSuiteSnapshot) -> Content
    ) {
        self.viewModel = viewModel
        self.title = title
        self.content = content
    }

    public var body: some View {
        Group {
            switch viewModel.loadState {
            case .idle, .loading:
                GoatLoadingSkeletonView(label: "Loading \(title.lowercased())", rowCount: 3)
            case .failed(let message):
                GoatErrorStateView(
                    title: "Could not load \(title.lowercased())",
                    message: message,
                    onRetry: { Task { await viewModel.load() } }
                )
            case .loaded(let snapshot):
                ScrollView {
                    VStack(alignment: .leading, spacing: SettingsSuiteMetrics.sectionSpacing) {
                        SettingsSuiteFeedbackBanner(
                            errorMessage: viewModel.actionErrorMessage,
                            statusMessage: viewModel.statusBannerMessage,
                            onDismiss: { viewModel.dismissBanners() }
                        )
                        content(snapshot)
                    }
                    .padding(.horizontal, SettingsSuiteMetrics.horizontalInset)
                    .padding(.top, 12)
                    .padding(.bottom, 32)
                }
            }
        }
        .background(palette.screen.color.ignoresSafeArea())
        .navigationTitle(title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task(id: viewModel.loadState == .idle) {
            if case .idle = viewModel.loadState {
                await viewModel.load()
            }
        }
        .confirmationDialog(
            viewModel.pendingConfirmation?.title ?? "",
            isPresented: Binding(
                get: { viewModel.pendingConfirmation != nil },
                set: { if !$0 { viewModel.cancelConfirmation() } }
            ),
            titleVisibility: .visible
        ) {
            if let pending = viewModel.pendingConfirmation {
                Button(pending.confirmButtonTitle, role: .destructive) {
                    if let authorized = viewModel.authorizeConfirmation(pending) {
                        Task { await viewModel.runAuthorizedConfirmation(authorized) }
                    }
                }
                Button("Cancel", role: .cancel) {
                    viewModel.cancelConfirmation()
                }
            }
        } message: {
            Text(viewModel.pendingConfirmation?.message ?? "")
        }
    }
}

// MARK: - Root Settings Hub View

/// Complete RN-Parity Settings Hub (`SettingsRouteScreen.tsx` + `settings-search.ts` parity).
public struct SettingsHubView: View {
    @Environment(\.goatPalette) private var palette
    @Bindable public var viewModel: SettingsSuiteViewModel
    public let onNavigateBack: (() -> Void)?

    public init(
        viewModel: SettingsSuiteViewModel,
        onNavigateBack: (() -> Void)? = nil
    ) {
        self.viewModel = viewModel
        self.onNavigateBack = onNavigateBack
    }

    public var body: some View {
        NavigationStack(path: $viewModel.navigationPath) {
            hubRootContent
                .navigationTitle("Settings")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.large)
                #endif
                .toolbar {
                    if let onNavigateBack {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done", action: onNavigateBack)
                                .foregroundStyle(palette.foreground.color)
                        }
                    }
                }
                .navigationDestination(for: SettingsSuiteRoute.self) { route in
                    destinationView(for: route)
                }
        }
        .tint(palette.foreground.color)
        .task(id: viewModel.loadState == .idle) {
            if case .idle = viewModel.loadState {
                await viewModel.load()
            }
        }
    }

    private var hubRootContent: some View {
        Group {
            switch viewModel.loadState {
            case .idle, .loading:
                GoatLoadingSkeletonView(label: "Loading settings", rowCount: 4)
            case .failed(let message):
                GoatErrorStateView(
                    title: "Could not load settings",
                    message: message,
                    onRetry: { Task { await viewModel.load() } }
                )
            case .loaded(let snapshot):
                ScrollView {
                    VStack(alignment: .leading, spacing: SettingsSuiteMetrics.sectionSpacing) {
                        searchBar

                        SettingsSuiteFeedbackBanner(
                            errorMessage: viewModel.actionErrorMessage,
                            statusMessage: viewModel.statusBannerMessage,
                            onDismiss: { viewModel.dismissBanners() }
                        )

                        let sections = viewModel.filteredSections
                        if sections.isEmpty {
                            SettingsSuiteSection {
                                VStack(spacing: 8) {
                                    Image(systemName: "magnifyingglass")
                                        .font(.system(size: 22, weight: .regular))
                                        .foregroundStyle(palette.iconMuted.color)
                                    Text("No results")
                                        .font(SettingsSuiteMetrics.rowLabelMediumFont)
                                        .foregroundStyle(palette.foreground.color)
                                    Text("No settings match “\(viewModel.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines))”.")
                                        .font(SettingsSuiteMetrics.rowValueFont)
                                        .foregroundStyle(palette.foregroundMuted.color)
                                        .multilineTextAlignment(.center)
                                }
                                .padding(.vertical, 28)
                                .padding(.horizontal, 20)
                                .frame(maxWidth: .infinity)
                            }
                        } else {
                            ForEach(sections) { filtered in
                                SettingsSuiteSection(title: filtered.section.title) {
                                    ForEach(Array(filtered.routes.enumerated()), id: \.element.id) { index, route in
                                        if index > 0 {
                                            SettingsSuiteDivider()
                                        }
                                        SettingsSuiteNavigationRow(
                                            symbolName: route.sfSymbol,
                                            title: route.title,
                                            trailingValue: snapshot.hubValueSummary(for: route),
                                            isAttentionValue: isAttentionRoute(route, snapshot: snapshot),
                                            isDestructive: route == .accountDelete
                                        ) {
                                            viewModel.navigationPath.append(route)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, SettingsSuiteMetrics.horizontalInset)
                    .padding(.top, 12)
                    .padding(.bottom, 32)
                }
            }
        }
        .background(palette.screen.color.ignoresSafeArea())
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(palette.iconMuted.color)
            TextField("Search settings", text: $viewModel.searchQuery)
                .font(SettingsSuiteMetrics.rowLabelFont)
                .foregroundStyle(palette.foreground.color)
                .textFieldStyle(.plain)
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .autocorrectionDisabled()
            if !viewModel.searchQuery.isEmpty {
                Button {
                    viewModel.searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(palette.iconMuted.color)
                        .goatMinTouchTarget()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, viewModel.searchQuery.isEmpty ? 14 : 4)
        .frame(minHeight: GoatTokens.Layout.minTouchTarget)
        .background(palette.card.color)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func isAttentionRoute(_ route: SettingsSuiteRoute, snapshot: SettingsSuiteSnapshot) -> Bool {
        switch route {
        case .account:
            return snapshot.account.deletionPending || !snapshot.account.isSignedIn
        case .providerAccounts:
            return snapshot.providersNeedingAttentionCount > 0
        case .connectors:
            return !snapshot.pendingToolApprovals.isEmpty
        default:
            return false
        }
    }

    @ViewBuilder
    private func destinationView(for route: SettingsSuiteRoute) -> some View {
        switch route {
        case .account:
            SettingsSuiteAccountView(
                viewModel: viewModel,
                onOpenDeleteAccount: { viewModel.navigationPath.append(.accountDelete) }
            )
        case .accountDelete:
            SettingsSuiteAccountDeleteView(viewModel: viewModel)
        case .appearance:
            SettingsSuiteAppearanceView(viewModel: viewModel)
        case .language:
            SettingsSuiteLanguageView(viewModel: viewModel)
        case .navigationAndGrouping:
            SettingsSuiteNavigationGroupingView(viewModel: viewModel)
        case .keyboardAndVoice:
            SettingsSuiteKeyboardVoiceView(viewModel: viewModel)
        case .decisionInboxAndFollowUps:
            SettingsSuiteDecisionFollowUpView(viewModel: viewModel)
        case .providerAccounts:
            SettingsSuiteProviderAccountsView(viewModel: viewModel)
        case .goatBot:
            SettingsSuiteGoatBotView(viewModel: viewModel)
        case .channels:
            SettingsSuiteChannelsView(viewModel: viewModel)
        case .connectors:
            SettingsSuiteConnectorsView(viewModel: viewModel)
        case .scheduledTasks:
            SettingsSuiteScheduledTasksView(viewModel: viewModel)
        case .memoryV2:
            SettingsSuiteMemoryV2View(viewModel: viewModel)
        case .environments:
            SettingsSuiteEnvironmentsView(viewModel: viewModel)
        case .serverControls:
            SettingsSuiteServerControlsView(viewModel: viewModel)
        case .clientStorage:
            SettingsSuiteClientStorageView(viewModel: viewModel)
        case .aboutAndLegal:
            SettingsSuiteAboutLegalView(viewModel: viewModel)
        }
    }
}
