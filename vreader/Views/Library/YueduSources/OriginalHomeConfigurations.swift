// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from Yuedu-reader cba03375: Modules/Features/Explore/Home/HomeConfigurationsPage.swift,
// HomeConfigurationPrompts.swift and HomeEditorHeader.swift, and
// Modules/SharedUI/Components/ImageSourcePicker.swift (its iOS 18 menu; the app needs no other).
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

// MARK: - The editor's header

/// The editor opens on the configuration it edits. Its photo, with a camera badge, changes the
/// photo; its name pushes the configurations page, where it is switched, added and renamed.
struct HomeEditorHeader: View {
    let openConfigurations: () -> Void

    @ObservedObject private var pageStore = HomePageStore.shared
    @ObservedObject private var photos = HomePageStore.shared.photos

    private var configurationID: HomeConfigurationID { pageStore.selectedConfiguration }

    private var name: String {
        pageStore.configurations.first { $0.id == configurationID }?.name ?? ""
    }

    var body: some View {
        VStack(spacing: DSSpacing.md) {
            HomePhotoPicker(photos: photos, id: configurationID) {
                HomeConfigurationPhoto(name: name, image: photos.images[configurationID], size: DSLayout.homeEditorPhotoSize)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "camera.fill")
                            .font(DSFont.caption2)
                            .foregroundStyle(DSColor.textPrimary)
                            .frame(width: DSLayout.homeEditorPhotoBadgeSize, height: DSLayout.homeEditorPhotoBadgeSize)
                            .background(.regularMaterial, in: Circle())
                            .accessibilityHidden(true)
                    }
            }
            .accessibilityIdentifier("homeEditor.photo")

            Button(action: openConfigurations) {
                Text(name)
                    .font(DSFont.headline)
                    .foregroundStyle(DSColor.textPrimary)
                    .multilineTextAlignment(.center)
                    .frame(minHeight: DSLayout.minimumTapTarget)
            }
            .buttonStyle(.plain)
            .accessibilityHint(homeText("Home Configurations"))
            .accessibilityIdentifier("homeEditor.configuration")
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, DSSpacing.lg)
        .padding(.vertical, DSSpacing.xl)
    }
}

// MARK: - The configurations

/// Every configuration with the photo the reader gave it; a tap switches to it and stays here.
/// Edit reorders them all, the default among the reader's own, deletes any but the last one left,
/// and opens a configuration's photo and name, as its swipe does. New ones come from the two
/// templates under the list.
struct HomeConfigurationsPage: View {
    @ObservedObject private var store = HomePageStore.shared
    @ObservedObject private var photos = HomePageStore.shared.photos
    @State private var prompt: HomeConfigurationPrompt?
    @State private var editMode: EditMode = .inactive
    /// The configuration whose photo and name are open.
    @State private var opened: HomeConfigurationID?

    var body: some View {
        let listings = store.configurations
        List {
            Section {
                ForEach(listings) { row($0, deletable: listings.count > 1) }
                    .onMove { store.moveConfigurations(fromOffsets: $0, toOffset: $1) }
                    // Edit's delete asks first, as the swipe's does: the sections go with it.
                    .onDelete { offsets in
                        if let first = offsets.first, listings.count > 1 { prompt = .delete(listings[first]) }
                    }
            } header: {
                Text(homeText("Configurations"))
            } footer: {
                Text(homeText("Tap one to switch to it. Edit to change their order."))
                    .yueduSettingsFooter()
            }
            Section(homeText("New from a Template")) {
                template(.blank, title: homeText("Blank"), subtitle: homeText("No sections; add your own"),
                         systemImage: "rectangle.dashed")
                template(.defaults, title: homeText("Default Sections"), subtitle: homeText("Starts from the sections the app begins with"),
                         systemImage: "square.stack")
            }
        }
        .navigationTitle(homeText("Home Configurations"))
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { EditButton() }
        }
        .environment(\.editMode, $editMode)
        .navigationDestination(item: $opened) { id in
            HomeConfigurationForm(configurationID: id).hidesRootTabBar()
        }
        .modifier(HomeConfigurationPrompts(prompt: $prompt))
        .onAppear { photos.loadIfNeeded() }
    }

    /// - Parameter deletable: false for the last one left, which the home needs.
    private func row(_ configuration: HomeConfigurationListing, deletable: Bool) -> some View {
        let isSelected = configuration.id == store.selectedConfiguration
        return Button {
            if editMode.isEditing {
                opened = configuration.id
            } else {
                store.select(configuration.id)
            }
        } label: {
            HStack(spacing: DSSpacing.md) {
                HomeConfigurationPhoto(name: configuration.name, image: photos.images[configuration.id],
                                       size: DSLayout.homeConfigurationRowPhotoSize)
                VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    Text(configuration.name)
                        .font(DSFont.body)
                        .foregroundStyle(DSColor.textPrimary)
                    if configuration.id == .defaults {
                        Text(homeText("The home the app comes with"))
                            .font(DSFont.subheadline)
                            .foregroundStyle(DSColor.textSecondary)
                    }
                }
                Spacer(minLength: 0)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(DSFont.body.weight(.semibold))
                        .foregroundStyle(DSColor.accent)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint(editMode.isEditing || isSelected ? "" : homeText("Double-tap to switch to this home"))
        .accessibilityActions {
            if editMode.isEditing {
                Button(homeText("Edit")) { opened = configuration.id }
            }
        }
        .accessibilityIdentifier("homeConfigurations.row.\(configuration.id.rawValue)")
        .deleteDisabled(!deletable)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            // No destructive role: that takes the row away before the dialog has asked.
            if deletable {
                Button { prompt = .delete(configuration) } label: {
                    Label(yueduSourceLocalized("刪除"), systemImage: "trash")
                }
                .tint(DSColor.destructive)
            }
            Button { opened = configuration.id } label: {
                Label(homeText("Edit"), systemImage: "pencil")
            }
        }
        .confirmationDialog(
            String(format: yueduSourceLocalized("刪除「%@」？"), configuration.name),
            isPresented: Binding(
                get: { prompt?.id == HomeConfigurationPrompt.delete(configuration).id },
                set: { if !$0 { prompt = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(yueduSourceLocalized("刪除"), role: .destructive) { store.deleteConfiguration(configuration.id) }
            Button(yueduSourceLocalized("取消"), role: .cancel) {}
        } message: {
            Text(homeText("Its sections are deleted with it. No book is."))
        }
    }

    /// A new one from `start`, once it is named.
    private func template(_ start: HomeConfigurationTemplate, title: String, subtitle: String,
                          systemImage: String) -> some View {
        Button { prompt = .create(start) } label: {
            HStack(spacing: DSSpacing.md) {
                Image(systemName: systemImage)
                    .font(DSFont.title2)
                    .foregroundStyle(DSColor.textPrimary)
                    .frame(width: DSLayout.homeConfigurationRowPhotoSize)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    Text(title)
                        .font(DSFont.body)
                        .foregroundStyle(DSColor.textPrimary)
                    Text(subtitle)
                        .font(DSFont.subheadline)
                        .foregroundStyle(DSColor.textSecondary)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .disabled(editMode.isEditing)
        .accessibilityIdentifier("homeConfigurations.template.\(start.rawValue)")
    }
}

/// What is asked about a configuration: a new one's name, and whether to delete one.
private enum HomeConfigurationPrompt: Identifiable {
    /// From the template tapped.
    case create(HomeConfigurationTemplate)
    case delete(HomeConfigurationListing)

    var id: String {
        switch self {
        case .create(let template): "create|" + template.rawValue
        case .delete(let configuration): "delete|" + configuration.id.rawValue
        }
    }
}

private struct HomeConfigurationPrompts: ViewModifier {
    @Binding var prompt: HomeConfigurationPrompt?
    @State private var name = ""

    /// Where a new one starts, while its name is asked.
    private var creating: HomeConfigurationTemplate? {
        if case .create(let template) = prompt { return template }
        return nil
    }

    func body(content: Content) -> some View {
        content
            .alert(
                homeText("New Configuration"),
                isPresented: Binding(get: { creating != nil }, set: { if !$0 { prompt = nil } }),
                presenting: creating
            ) { template in
                TextField(homeText("Name"), text: $name)
                Button(homeText("Add")) { HomePageStore.shared.createConfiguration(named: name, from: template) }
                Button(yueduSourceLocalized("取消"), role: .cancel) {}
            }
            .onChange(of: prompt?.id) { _, _ in
                if creating != nil { name = "" }
            }
    }
}

/// A configuration's photo, round; without one, the first letter of its name. Decorative: the
/// name is beside it.
struct HomeConfigurationPhoto: View {
    let name: String
    let image: UIImage?
    let size: CGFloat

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Text(name.prefix(1))
                    .font(DSFont.fixed(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(DSColor.homeConfigurationMonogramForeground)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(DSColor.homeConfigurationMonogramFill)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

/// A configuration's photo and, for the reader's own, its name.
struct HomeConfigurationForm: View {
    let configurationID: HomeConfigurationID
    @ObservedObject private var store = HomePageStore.shared
    @ObservedObject private var photos = HomePageStore.shared.photos
    @State private var name = ""

    private var listing: HomeConfigurationListing? {
        store.configurations.first { $0.id == configurationID }
    }

    private var photo: UIImage? { photos.images[configurationID] }

    var body: some View {
        Form {
            Section {
                VStack(spacing: DSSpacing.md) {
                    HomeConfigurationPhoto(name: listing?.name ?? "", image: photo,
                                           size: DSLayout.homeConfigurationFormPhotoSize)
                    HomePhotoPicker(photos: photos, id: configurationID) {
                        Text(photo == nil ? homeText("Add Photo") : homeText("Change Photo"))
                            .font(DSFont.body)
                    }
                    .accessibilityIdentifier("homeConfigurationForm.photo")
                }
                .frame(maxWidth: .infinity)
            }
            if !configurationID.isBuiltIn {
                Section(homeText("Name")) {
                    TextField(homeText("Name"), text: $name)
                        .submitLabel(.done)
                        .onSubmit(saveName)
                        .accessibilityIdentifier("homeConfigurationForm.name")
                }
            }
        }
        .navigationTitle(listing?.name ?? "")
        .toolbarTitleDisplayMode(.inline)
        .onAppear {
            name = listing?.name ?? ""
            photos.loadIfNeeded()
        }
        // Back saves the name too: there is no Done on a pushed page.
        .onDisappear(perform: saveName)
    }

    /// A blank name, or the one it has, changes nothing (`HomeConfigurations.rename`).
    private func saveName() {
        guard !configurationID.isBuiltIn, name != listing?.name else { return }
        store.renameConfiguration(configurationID, to: name)
    }
}

// MARK: - Photos

/// Changes a photo of the home's, from Photos or Files, and removes it once it has one: a
/// configuration's, and a banner card's. `label` is what the reader taps.
struct HomePhotoPicker<ID: RawRepresentable & Hashable & Sendable, PickerLabel: View>: View where ID.RawValue == String {
    @ObservedObject var photos: HomePhotoFolder<ID>
    let id: ID
    @ViewBuilder let label: () -> PickerLabel
    @State private var failed = false
    @State private var showsPhotos = false
    @State private var photoItem: PhotosPickerItem?
    @State private var showsFiles = false

    var body: some View {
        let hasPhoto = photos.images[id] != nil
        Menu {
            Button { showsPhotos = true } label: {
                Label(homeText("Choose from Photos"), systemImage: "photo.on.rectangle")
            }
            Button { showsFiles = true } label: {
                Label(homeText("Choose from Files"), systemImage: "folder")
            }
            if hasPhoto {
                Button(role: .destructive) { photos.removePhoto(for: id) } label: {
                    Label(homeText("Remove Photo"), systemImage: "trash")
                }
            }
        } label: {
            label()
        }
        .accessibilityLabel(hasPhoto ? homeText("Change Photo") : homeText("Add Photo"))
        .photosPicker(isPresented: $showsPhotos, selection: $photoItem, matching: .images)
        .fileImporter(isPresented: $showsFiles, allowedContentTypes: [.jpeg, .png, .webP, .heic]) { result in
            switch result {
            case .success(let url):
                let isScoped = url.startAccessingSecurityScopedResource()
                defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
                save(try? Data(contentsOf: url))
            case .failure:
                failed = true
            }
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                save(try? await item.loadTransferable(type: Data.self))
                photoItem = nil
            }
        }
        .onAppear { photos.loadIfNeeded() }
        .alert(homeText("The photo could not be added"), isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(homeText("The picture could not be read."))
        }
    }

    private func save(_ data: Data?) {
        guard let data else {
            failed = true
            return
        }
        Task {
            do { try await photos.setPhoto(data, for: id) } catch { failed = true }
        }
    }
}
