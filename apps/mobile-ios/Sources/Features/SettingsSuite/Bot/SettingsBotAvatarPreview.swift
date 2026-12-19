import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// RN: useMobileBotAvatarActions.ts:180-244; MobileBotProfileSheet.tsx:323-343,489-500.
struct SettingsBotAvatarPreview: View {
    let model: SettingsBotProfileModel
    let path: String
    let size: CGFloat
    @State private var data: Data?
    @State private var failed = false
    var body: some View {
        Group {
            if let data {
                #if canImport(UIKit)
                if let image = UIImage(data: data) { Image(uiImage: image).resizable().scaledToFit() }
                else { Text("Image unavailable") }
                #elseif canImport(AppKit)
                if let image = NSImage(data: data) { Image(nsImage: image).resizable().scaledToFit() }
                else { Text("Image unavailable") }
                #endif
            } else if failed { Text("Image unavailable") }
            else { ProgressView() }
        }
        .frame(width: size, height: size)
        .task(id: path) {
            data = nil; failed = false
            do { data = try await model.loadAvatar(path: path) }
            catch { failed = true }
        }
    }
}
