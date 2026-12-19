import SwiftUI

// RN: MobileSlackParts.tsx:61-84.
struct SettingsSlackScopeNotice: View {
    let report: SettingsSlackScopeReport?
    @State private var showHelp = false
    var body: some View {
        if let report, report.granted != nil {
            if report.missingRequired.isEmpty && report.missingFeature.isEmpty {
                Text("All permissions present.")
            } else {
                if !report.missingRequired.isEmpty {
                    Text("Required permissions missing: \(report.missingRequired.joined(separator: ", ")). The bot cannot answer.")
                }
                if !report.missingFeature.isEmpty {
                    Text("Missing permissions for agent tools:")
                    ForEach(report.missingFeature, id: \.self) { Text($0) }
                }
                Button("How to fix") { showHelp.toggle() }
                if showHelp {
                    Text("Add the scopes under OAuth & Permissions > Bot Token Scopes, or update the app from the manifest shown here. Then reinstall the app to the workspace; Slack asks for approval again.")
                }
            }
        } else {
            Text("Permissions not checked yet; they show after the connection runs.")
        }
    }
}
