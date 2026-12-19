import SwiftUI
#if os(iOS)
import PhotosUI
import UIKit
#endif

struct SettingsBotProfileHost: View {
    @State private var model: SettingsBotProfileModel
    init(makeModel: () -> SettingsBotProfileModel) { _model = State(initialValue: makeModel()) }
    var body: some View {
        SettingsBotProfileSection(model: model)
        SettingsBotMemorySection(model: model)
        SettingsBotMembersSection(model: model)
    }
}

// RN: SettingsGoatBotRouteScreen.tsx:369-410; MobileBotProfile.tsx.
struct SettingsBotProfileSection: View {
    @Bindable var model: SettingsBotProfileModel
    @State private var editing = false
    @State private var name = ""
    @State private var avatarPath: String?
    #if os(iOS)
    @State private var photo: PhotosPickerItem?
    #endif
    var body: some View {
        Section("Profile") {
            if let snapshot = model.snapshot {
                if let main = snapshot.bots.first(where: { $0.isMain }) {
                    Button {
                        name = main.name; avatarPath = nil
                        #if os(iOS)
                        photo = nil
                        #endif
                        editing = true
                    } label: {
                        HStack {
                            Label(main.name, systemImage: "person.crop.circle")
                            Spacer()
                            Text(!snapshot.connected ? "Offline" : !snapshot.writable ? "Permission required" : "Edit")
                        }
                    }.disabled(!snapshot.connected || !snapshot.writable || model.busy)
                    .sheet(isPresented: $editing) {
                        NavigationStack {
                            Form {
                                TextField("Name", text: $name)
                                #if os(iOS)
                                if snapshot.supportsAvatarUpload {
                                    PhotosPicker(selection: $photo, matching: .images) {
                                        Label(avatarPath == nil ? "Choose photo" : "Photo selected", systemImage: "photo")
                                    }.disabled(model.busy)
                                    .onChange(of: photo) { _, picked in
                                        guard let picked else { return }
                                        Task {
                                            do {
                                                guard let data = try await picked.loadTransferable(type: Data.self), !data.isEmpty else {
                                                    model.photoReadFailed(); return
                                                }
                                                let supplied = picked.supportedContentTypes.first?.preferredMIMEType ?? ""
                                                let accepted = ["image/png", "image/jpeg", "image/webp", "image/gif"]
                                                let normalized = supplied == "image/jpg" ? "image/jpeg" : supplied
                                                if accepted.contains(normalized) {
                                                    avatarPath = await model.uploadAvatar(data: data, mimeType: normalized)
                                                } else if let jpeg = UIImage(data: data)?.jpegData(compressionQuality: 0.85) {
                                                    avatarPath = await model.uploadAvatar(data: jpeg, mimeType: "image/jpeg")
                                                } else { model.photoReadFailed() }
                                            } catch { model.photoReadFailed() }
                                        }
                                    }
                                }
                                #endif
                                SettingsBotAvatarGeneration(model: model, name: name, avatarPath: $avatarPath)
                                if let error = model.error { Text(error) }
                            }
                                .navigationTitle("Edit profile")
                                .toolbar {
                                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { editing = false } }
                                    ToolbarItem(placement: .confirmationAction) {
                                        Button("Save") {
                                            Task { await model.saveName(botID: main.id, name: name, avatarImageURL: avatarPath); if model.error == nil { editing = false } }
                                        }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.busy)
                                    }
                                }
                        }
                    }
                } else { Text("Not started yet") }
            } else if let error = model.error {
                Text(error)
                Button("Try again") { Task { await model.refresh() } }
            } else { ProgressView() }
        }
        .task { await model.refresh() }
    }
}
