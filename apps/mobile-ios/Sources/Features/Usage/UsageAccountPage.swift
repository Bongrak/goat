import Foundation
import Observation
import SwiftUI

/// RN UsageLimitsPooled.tsx:148-167. Absent environmentIds represents all environments.
func usageAccountRequest(account: UsageLimitAccount, environmentIDs: [String]?, canOpen: Bool) -> SettingsRouteRequest? {
    guard canOpen else { return nil }
    var params = ["accountKey": account.id]
    if let ids = environmentIDs { params["environmentIds"] = ids.joined(separator: ",") }
    if let window = account.windows.first, let kind = window.kind {
        params["windowId"] = window.id
        params["windowKind"] = kind
    }
    return SettingsRouteRequest(.settingsUsageAccount, params: params)
}

/// A row is interactive only when the account route is available.
@MainActor
func usageAccountAction(account: UsageLimitAccount, environmentIDs: [String]?, canOpen: Bool,
                        onOpen: @escaping (SettingsRouteRequest) -> Void) -> (() -> Void)? {
    guard let request = usageAccountRequest(account: account, environmentIDs: environmentIDs, canOpen: canOpen) else { return nil }
    return { onOpen(request) }
}

/// Pools same-key accounts for the Remaining board and its account route.
func pooledUsageAccounts(_ environments: [UsageEnvironmentRecord]) -> [UsageLimitAccount] {
    var accounts: [UsageLimitAccount] = []
    for account in environments.flatMap(\.limits) {
        guard let index = accounts.firstIndex(where: { $0.id == account.id }) else {
            accounts.append(account)
            continue
        }
        for window in account.windows where !accounts[index].windows.contains(where: { $0.id == window.id && $0.kind == window.kind }) {
            accounts[index].windows.append(window)
        }
        for label in account.signedInLabels where !accounts[index].signedInLabels.contains(label) {
            accounts[index].signedInLabels.append(label)
        }
    }
    return accounts
}

/// Resolves the account against the current snapshot, rather than retaining a stale row.
/// RN UsageLimitsPooled.tsx:384-405,416-419.
@Observable @MainActor
final class UsageAccountViewModel {
    let request: SettingsRouteRequest
    private let service: (any UsageServiceProtocol)?
    private(set) var snapshot: UsageSnapshot
    private(set) var loading = false
    private(set) var error: String?
    private(set) var creditStatus: String?
    private(set) var redeeming = false

    init(request: SettingsRouteRequest, service: (any UsageServiceProtocol)? = nil, initialSnapshot: UsageSnapshot = .noEnvironments) {
        self.request = request
        self.service = service
        self.snapshot = initialSnapshot
    }

    var account: UsageLimitAccount? {
        let ids = request.params["environmentIds"].map { Set($0.split(separator: ",").map(String.init)) }
        let environments = snapshot.environments.filter { environment in ids.map { $0.contains(environment.id) } ?? true }
        // RN rebuilds the selected board and resolves its group (UsageLimitsPooled.tsx:392-405).
        return pooledUsageAccounts(environments).first { $0.id == request.params["accountKey"] }
    }

    var window: UsageLimitWindow? {
        guard let id = request.params["windowId"], let kind = request.params["windowKind"] else { return nil }
        return account?.windows.first { $0.id == id && $0.kind == kind }
    }

    func refresh() async {
        guard let service, !loading else { return }
        loading = true
        defer { loading = false }
        do {
            snapshot = try await service.loadUsage(window: usageRangeWindow(.sevenDays, now: Date(), timeZone: .current))
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    func redeemCredit() async {
        guard let service, let account, !redeeming else { return }
        redeeming = true
        defer { redeeming = false }
        do {
            let outcome = try await service.consumeResetCredit(accountID: account.id)
            creditStatus = UsageFormatting.resetCreditOutcome(outcome)
            await refresh()
        } catch {
            creditStatus = error.localizedDescription
        }
    }
}

struct UsageAccountPage: View {
    @State var model: UsageAccountViewModel
    var body: some View {
        Group {
            if let account = model.account {
                UsageAccountDetail(account: account, now: Date(), selectedWindow: model.window,
                                   creditStatus: model.creditStatus, redeeming: model.redeeming,
                                   onRedeem: { Task { await model.redeemCredit() } })
            } else if model.loading {
                ProgressView()
            } else if let error = model.error {
                ContentUnavailableView("Couldn't load account", systemImage: "exclamationmark.triangle", description: Text(error))
            } else {
                ContentUnavailableView("This account is no longer reporting limits on the selected environments.", systemImage: "person.crop.circle")
            }
        }
        .navigationTitle("Account")
        .task { await model.refresh() }
        .refreshable { await model.refresh() }
    }
}

public extension SettingsPageDestinations {
    @MainActor static func usageBuilders(service: any UsageServiceProtocol) -> [SettingsRouteName: Builder] {
        [.settingsUsageAccount: { request, _ in
            AnyView(UsageAccountPage(model: UsageAccountViewModel(request: request, service: service)))
        }]
    }
}
