import SwiftUI
#if os(iOS)
import PhotosUI
import UIKit
#endif

struct SettingsBotProfileHost: View {
    @State private var model: SettingsBotProfileModel
    init(makeModel: () -> SettingsBotProfileModel) { _model = State(initialValue: makeModel()) }
    var body: some View {
        Group {
            if model.snapshot == nil || model.profileVisible {
                SettingsBotProfileSection(model: model)
                if model.profileVisible {
                    SettingsBotMemorySection(model: model)
                    SettingsBotMembersSection(model: model)
                }
            }
        }.task { await model.refresh() }
    }
}

// RN: SettingsGoatBotRouteScreen.tsx:369-410; MobileBotProfile.tsx.
struct SettingsBotProfileSection: View {
    @Environment(\.goatPalette) private var palette
    @Bindable var model: SettingsBotProfileModel
    @State private var editing = false
    @State private var name = ""
    @State private var editBaseline: SettingsBotProfile?
    @State private var avatarPath: String?
    @State private var color: String?
    @State private var originalColor: String?
    @State private var purpose = ""
    @State private var runtimeMode = "full-access"
    @State private var finalConfirm = false
    @State private var instructions = ""
    @State private var avatar = "goat"
    @State private var originalAvatar = "goat"
    @State private var crop = "circle"
    @State private var clearAvatarImage = false
    #if os(iOS)
    @State private var photo: PhotosPickerItem?
    #endif
    var body: some View {
        Section("Profile") {
            if let snapshot = model.snapshot {
                if let main = snapshot.bots.first(where: { $0.isMain }) {
                    Button {
                        model.beginEditing()
                        editBaseline = main
                        name = main.name; avatarPath = nil; color = main.color; originalColor = main.color
                        purpose = main.purpose ?? ""; runtimeMode = main.runtimeMode ?? "full-access"
                        finalConfirm = main.finalConfirm ?? false; instructions = main.instructions ?? ""
                        avatar = main.avatar ?? "goat"; originalAvatar = main.avatar ?? "goat"
                        crop = main.avatarCrop ?? "circle"; clearAvatarImage = false
                        #if os(iOS)
                        photo = nil
                        #endif
                        editing = true
                    } label: {
                        HStack {
                            if let path = main.avatarImageURL {
                                SettingsBotAvatarPreview(model: model, path: path, size: 24, crop: main.avatarCrop ?? "circle")
                                Text(main.name)
                            } else {
                                GoatBotGlyphView(size: 24, inkColor: palette.icon.color, eyeColor: palette.screen.color)
                                Text(main.name)
                            }
                            Spacer()
                            Text(!snapshot.connected ? "Offline" : !snapshot.writable ? "Permission required" : "Edit")
                        }
                    }.disabled(!snapshot.connected || !snapshot.writable || model.busy)
                    .sheet(isPresented: $editing) {
                        let original = editBaseline ?? main
                        NavigationStack {
                            Form {
                                TextField("Name", text: $name)
                                    .onChange(of: name) { _, value in if value.count > 64 { name = String(value.prefix(64)) } }
                                Text("Changes reach the bot when it starts its next conversation session.").font(.footnote)
                                Picker("Runtime mode", selection: $runtimeMode) {
                                    Text("Supervised").tag("approval-required")
                                    Text("Auto-accept edits").tag("auto-accept-edits")
                                    Text("Auto").tag("auto")
                                    Text("Full access").tag("full-access")
                                }
                                Toggle("Final confirmation before external actions", isOn: $finalConfirm)
                                Text("Off by default: follows through end-to-end. On: pauses once to ask before sending, posting, purchasing, deleting, or submitting.").font(.footnote)
                                TextField("Purpose", text: $purpose, axis: .vertical)
                                    .onChange(of: purpose) { _, value in if value.count > 4000 { purpose = String(value.prefix(4000)) } }
                                if snapshot.supportsTools {
                                    Section("Tools") {
                                        Text("MCP servers · \(original.tools?.mcpServers.summary ?? "All")")
                                        Text("Skills · \(original.tools?.skills.summary ?? "All")")
                                    }
                                }
                                if snapshot.supportsInstructions {
                                    TextField("Instructions", text: $instructions, axis: .vertical)
                                        .onChange(of: instructions) { _, value in if value.count > 16_384 { instructions = String(value.prefix(16_384)) } }
                                }
                                Picker("Face", selection: Binding(get: { avatar }, set: { value in
                                    avatar = value; clearAvatarImage = true; avatarPath = nil
                                })) {
                                    ForEach(SettingsBotAvatarOptions.faces, id: \.self) { face in Text(face.capitalized).tag(face) }
                                }
                                if let path = avatarPath ?? (clearAvatarImage ? nil : original.avatarImageURL) {
                                    SettingsBotAvatarPreview(model: model, path: path, size: 80, crop: crop)
                                } else if avatar == "goat" {
                                    GoatBotGlyphView(size: 80, inkColor: palette.icon.color, eyeColor: palette.screen.color)
                                }
                                if (original.avatarImageURL != nil && !clearAvatarImage) || avatarPath != nil {
                                    Picker("Image crop", selection: $crop) {
                                        Text("Circle").tag("circle"); Text("Rounded").tag("rounded"); Text("Square").tag("square")
                                    }
                                    Button("Use animated face") { clearAvatarImage = true; avatarPath = nil }
                                }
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
                                                clearAvatarImage = false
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
                                SettingsBotAvatarGeneration(model: model, name: name, avatarPath: Binding(
                                    get: { avatarPath }, set: { value in avatarPath = value; if value != nil { clearAvatarImage = false } }
                                ))
                                if snapshot.supportsColor {
                                    Picker("Color", selection: $color) {
                                        Text("Neutral").tag(Optional<String>.none)
                                        if let color, !SettingsBotColorOption.all.contains(where: { $0.value == color }) {
                                            Text("Custom").tag(Optional(color))
                                        }
                                        ForEach(SettingsBotColorOption.all, id: \.value) { option in
                                            Text(option.name).tag(Optional(option.value))
                                        }
                                    }.disabled(model.busy)
                                }
                                if let error = model.error { Text(error) }
                            }
                                .navigationTitle("Edit profile")
                                .toolbar {
                                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { editing = false } }
                                    ToolbarItem(placement: .confirmationAction) {
                                        Button("Save") {
                                            Task {
                                                let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                                                let cleanPurpose = purpose.trimmingCharacters(in: .whitespacesAndNewlines)
                                                let nameChanged = cleanName != original.name
                                                let purposeChanged = cleanPurpose != (original.purpose ?? "")
                                                let runtimeChanged = runtimeMode != (original.runtimeMode ?? "full-access")
                                                let confirmChanged = finalConfirm != (original.finalConfirm ?? false)
                                                let instructionsChanged = snapshot.supportsInstructions && instructions != (original.instructions ?? "")
                                                let avatarChanged = avatar != originalAvatar
                                                let cropChanged = crop != (original.avatarCrop ?? "circle")
                                                let colorChanged = color?.lowercased() != originalColor?.lowercased()
                                                let nextImage = avatarPath ?? (clearAvatarImage ? nil : original.avatarImageURL)
                                                let imageChanged = nextImage != original.avatarImageURL
                                                if nameChanged || colorChanged || purposeChanged || runtimeChanged || confirmChanged || instructionsChanged || avatarChanged || cropChanged || imageChanged {
                                                    await model.saveProfile(botID: original.id, update: .init(name: nameChanged ? cleanName : nil,
                                                        avatarImageURL: nextImage, colorChanged: colorChanged, color: color,
                                                        purpose: purposeChanged ? cleanPurpose : nil, runtimeMode: runtimeChanged ? runtimeMode : nil,
                                                        finalConfirm: confirmChanged ? finalConfirm : nil, instructions: instructionsChanged ? instructions : nil,
                                                        avatarImageChanged: imageChanged,
                                                        avatar: avatarChanged ? avatar : nil, avatarCrop: cropChanged ? crop : nil))
                                                }
                                                if model.error == nil { editing = false }
                                            }
                                        }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.busy)
                                    }
                                }
                        }
                    }
                } else { Text("Not started yet") }
                if let purpose = snapshot.bots.first(where: { $0.isMain })?.purpose, !purpose.isEmpty { Text(purpose).font(.footnote) }
            } else if let error = model.error {
                Text(error)
                Button("Try again") { Task { await model.refresh() } }
            } else { ProgressView() }
        }
    }
}
