import SwiftData
import SwiftUI

/// Adds a recipe to a coffee. Existing recipes are changed on their own page.
struct RecipeFormView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    let coffee: Coffee
    @State private var draft = RecipeDraft()
    @State private var isConfirmingDiscard = false
    @State private var saveFailed = false

    private var hasChanges: Bool { draft != RecipeDraft() }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    MethodFields(draft: $draft)
                    if draft.method == .fellowAiden {
                        CaptionedField(title: "Profile Name", text: $draft.profileName)
                    }
                } footer: {
                    if draft.method == .other && draft.methodName.trimmed.isEmpty {
                        Text("Add the method’s name to save this recipe.")
                    }
                }
                Section {
                    NumberRow(title: "Coffee", text: $draft.coffeeDose, unit: "g", decimals: true)
                    NumberRow(title: "Total Brew Water", text: $draft.totalWater, unit: "g", decimals: true)
                    LabeledContent("Brew Ratio", value: draft.ratio ?? "–")
                        .monospacedDigit()
                    HStack {
                        Text("Grind Size")
                            .accessibilityHidden(true)
                        TextField("Grind Size", text: $draft.grindSize, prompt: Text("Clicks or setting"))
                            .accessibilityLabel("Grind Size")
                            .multilineTextAlignment(.trailing)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                    }
                } footer: {
                    if draft.usesPours { Text("Total brew water includes the bloom.") }
                }
                RecipeFields(draft: $draft)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("New Recipe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") {
                        if hasChanges { isConfirmingDiscard = true } else { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", systemImage: "checkmark", action: save)
                        .disabled(!draft.canSave)
                }
            }
            .alert("Discard Changes?", isPresented: $isConfirmingDiscard) {
                Button("Discard", role: .destructive) { dismiss() }
                Button("Keep Editing", role: .cancel) {}
            }
            .alert("Couldn’t Save Recipe", isPresented: $saveFailed) {} message: {
                Text("Your entries are still here. Please try again.")
            }
        }
        .interactiveDismissDisabled(hasChanges)
    }

    private func save() {
        let recipe = Recipe(draft: draft)
        context.insert(recipe)
        recipe.coffee = coffee
        do {
            try context.save()
            dismiss()
        } catch {
            context.rollback()
            saveFailed = true
        }
    }
}
