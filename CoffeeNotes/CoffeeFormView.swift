import PhotosUI
import SwiftData
import SwiftUI

/// Adds a new coffee, or edits an existing one.
struct CoffeeFormView: View {
    private enum ScanState: Equatable {
        case idle, reading, found(Int, usedModel: Bool), nothingFound, photoFailed
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    private let coffee: Coffee?
    private let original: CoffeeDraft
    @State private var draft: CoffeeDraft
    @State private var lastScan = BagDetails()
    @State private var scanState = ScanState.idle
    @State private var scanTask: Task<Void, Never>?
    @State private var libraryItem: PhotosPickerItem?
    @State private var isChoosingPhoto = false
    @State private var isTakingPhoto = false
    @State private var isConfirmingDiscard = false
    @State private var saveFailed = false

    init(coffee: Coffee? = nil) {
        self.coffee = coffee
        original = coffee?.draft ?? CoffeeDraft()
        _draft = State(initialValue: original)
    }

    private var hasChanges: Bool { draft != original }
    private var canSave: Bool { !draft.details.name.trimmed.isEmpty && scanState != .reading }

    var body: some View {
        NavigationStack {
            Form {
                photoSection
                Section {
                    field("Name", text: $draft.details.name)
                    field("Roaster", text: $draft.details.roaster)
                    field("Farm/Producer", text: $draft.details.producer)
                    field("Origin", text: $draft.details.origin)
                    field("Processing", text: $draft.details.process)
                    field("Altitude", text: $draft.details.altitude)
                    TagField(text: $draft.details.tastingNotes, typed: $draft.typedNote)
                } footer: {
                    if draft.details.name.trimmed.isEmpty {
                        Text("Add a name to save this coffee.")
                    }
                }
                bagsSection
                Section("Notes") {
                    TextField("Anything you like", text: $draft.notes, axis: .vertical)
                        .lineLimit(4...)
                        .accessibilityIdentifier("Notes")
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(coffee == nil ? "New Coffee" : "Edit Coffee")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") {
                        if hasChanges { isConfirmingDiscard = true } else { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", systemImage: "checkmark", action: save)
                        .disabled(!canSave)
                }
            }
            .alert("Discard Changes?", isPresented: $isConfirmingDiscard) {
                Button("Discard", role: .destructive) { dismiss() }
                Button("Keep Editing", role: .cancel) {}
            }
            .alert("Couldn’t Save Coffee", isPresented: $saveFailed) {} message: {
                Text("Your entries are still here. Please try again.")
            }
        }
        .interactiveDismissDisabled(hasChanges)
        .photosPicker(isPresented: $isChoosingPhoto, selection: $libraryItem, matching: .images)
        .fullScreenCover(isPresented: $isTakingPhoto) {
            CameraView { image in startScan { image } }
                .ignoresSafeArea()
        }
        .onChange(of: libraryItem) { _, item in
            guard let item else { return }
            libraryItem = nil
            startScan {
                guard let data = try await item.loadTransferable(type: Data.self) else { return nil }
                return UIImage(data: data)
            }
        }
        .onDisappear {
            // Opening the camera also hides this view, so only stop when nothing covers it.
            if !isTakingPhoto { scanTask?.cancel() }
        }
    }

    // MARK: - Photo

    private var photoSection: some View {
        Section {
            if let data = draft.photo, let image = UIImage(data: data) {
                HStack(spacing: 16) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 84, height: 108)
                        .clipShape(.rect(cornerRadius: 10))
                        .accessibilityLabel("Photo of the bag")
                    VStack(alignment: .leading, spacing: 10) {
                        scanMessage
                        Menu("Change Photo") {
                            photoButtons
                            Button("Remove Photo", systemImage: "trash", role: .destructive, action: removePhoto)
                        }
                        .disabled(scanState == .reading)
                    }
                }
            } else {
                photoButtons
                if scanState != .idle { scanMessage }
            }
        } footer: {
            if draft.photo == nil && scanState == .idle {
                Text("Photograph the side with the most text. The details are filled in for you to check.")
            }
        }
    }

    @ViewBuilder private var photoButtons: some View {
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            Button("Take Photo", systemImage: "camera") { isTakingPhoto = true }
        }
        Button("Choose Photo", systemImage: "photo") { isChoosingPhoto = true }
    }

    @ViewBuilder private var scanMessage: some View {
        switch scanState {
        case .idle:
            EmptyView()
        case .reading:
            HStack(spacing: 10) {
                ProgressView()
                Text("Reading the bag…")
            }
        case .found(let count, let usedModel):
            VStack(alignment: .leading, spacing: 4) {
                Text("Found \(count) of \(BagDetails.fields.count) details")
                    .font(.headline)
                Text(usedModel
                     ? "Please check them before saving."
                     : "Turn on Apple Intelligence in Settings to detect names and roasters too.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        case .nothingFound:
            Text("No details found. Try a sharper photo, or type them in below.")
                .font(.subheadline)
        case .photoFailed:
            Text("That photo couldn’t be opened. Please try another one.")
                .font(.subheadline)
        }
    }

    private func startScan(_ load: @escaping () async throws -> UIImage?) {
        scanTask?.cancel()
        scanState = .reading
        scanTask = Task {
            guard let image = try? await load(), let photo = BagPhoto.prepared(image) else {
                if !Task.isCancelled { scanState = .photoFailed }
                return
            }
            guard !Task.isCancelled else { return }
            draft.photo = photo
            do {
                let result = try await BagReader.read(photo)
                guard !Task.isCancelled else { return }
                draft.merge(scan: result.details, previousScan: lastScan)
                lastScan = result.details
                let count = result.details.foundCount
                scanState = count == 0 ? .nothingFound : .found(count, usedModel: result.usedModel)
            } catch {
                if !Task.isCancelled { scanState = .nothingFound }
            }
        }
    }

    private func removePhoto() {
        draft.photo = nil
        scanState = .idle
    }

    // MARK: - Bags

    private var bagsSection: some View {
        Section {
            ForEach($draft.bags) { $bag in
                HStack(spacing: 10) {
                    if draft.bags.count > 1 {
                        Button("Remove Bag", systemImage: "minus.circle.fill") {
                            draft.bags.removeAll { $0.id == bag.id }
                        }
                        .labelStyle(.iconOnly)
                        .foregroundStyle(.red)
                        .buttonStyle(.borderless)
                    }
                    DatePicker("Date Added", selection: $bag.addedAt, in: ...Date.now, displayedComponents: .date)
                        .labelsHidden()
                    Spacer(minLength: 0)
                    DigitField(label: "Bag Size, g", text: $bag.size, prompt: "Size")
                        .frame(width: 60)
                    Text("g")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
            }
            Button("Add Bag", systemImage: "plus") {
                draft.bags.append(BagDraft(size: draft.bags.last?.size ?? ""))
            }
        } header: {
            Text("Bags")
        } footer: {
            Text("The day you added each bag, and its size.")
        }
    }

    // MARK: - Fields

    private func field(_ title: LocalizedStringKey, text: Binding<String>) -> some View {
        CaptionedField(title: title, text: text)
    }

    private func save() {
        // A tag that is still being typed counts too, spelled like the ones used before.
        let known = TastingNotes.known(in: (try? context.fetch(FetchDescriptor<Coffee>())) ?? [])
        draft.details.tastingNotes = TastingNotes.adding(draft.typedNote, to: draft.details.tastingNotes, known: known)
        draft.typedNote = ""
        if let coffee {
            coffee.apply(draft)
        } else {
            context.insert(Coffee(draft: draft))
        }
        do {
            try context.save()
            dismiss()
        } catch {
            context.rollback()
            saveFailed = true
        }
    }
}
