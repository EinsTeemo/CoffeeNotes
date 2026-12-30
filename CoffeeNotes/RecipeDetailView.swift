import Combine
import SwiftData
import SwiftUI

/// A recipe whose values can be changed by tapping them. Every change is saved right away.
struct RecipeDetailView: View {
    @Environment(\.modelContext) private var context

    @Environment(\.horizontalSizeClass) private var width

    let recipe: Recipe
    @State private var draft: RecipeDraft
    @State private var isTyping = false
    @State private var editedField: UIView?
    @State private var keyboardTop: CGFloat?
    @State private var hiddenHeight: CGFloat = 0
    @State private var isSideBySide = true
    @State private var saveFailed = false

    init(recipe: Recipe) {
        self.recipe = recipe
        _draft = State(initialValue: recipe.draft)
    }

    private var isUnfolded: Bool { width == .regular }

    var body: some View {
        Group {
            if isUnfolded {
                brewView
            } else {
                List {
                    header
                    Section { figureGrid }
                    steps
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // The number pad has no key to close it.
            if isTyping {
                ToolbarItem(placement: .topBarPinnedTrailing) {
                    Button("Done", systemImage: "checkmark", action: endTyping)
                }
            }
        }
        // Hands are busy while brewing, so the unfolded screen doesn't switch itself off.
        .onChange(of: isUnfolded, initial: true) { UIApplication.shared.isIdleTimerDisabled = isUnfolded }
        // The keyboard doesn't move along to the other screen.
        .onChange(of: isUnfolded) {
            endTyping()
            isTyping = false
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .onChange(of: draft) { save() }
        .onReceive(Self.editing(UITextField.textDidBeginEditingNotification, UITextView.textDidBeginEditingNotification)) { note in
            isTyping = true
            editedField = note.object as? UIView
            revealField()
        }
        .onReceive(Self.editing(UITextField.textDidEndEditingNotification, UITextView.textDidEndEditingNotification)) { _ in
            isTyping = false
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { note in
            guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
                  let window = editedField?.window else { return }
            let top = window.convert(frame, from: window.screen.coordinateSpace).minY
            keyboardTop = top
            hiddenHeight = max(0, window.bounds.maxY - top - window.safeAreaInsets.bottom)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
            revealField()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardTop = nil
            hiddenHeight = 0
        }
        .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { note in
            guard let field = note.object as? UITextField else { return }
            // Selects the old value, so typing replaces it.
            Task { field.selectedTextRange = field.textRange(from: field.beginningOfDocument, to: field.endOfDocument) }
        }
        .alert("Couldn’t Save Recipe", isPresented: $saveFailed) {} message: {
            Text("Your last change isn’t saved yet. Please try again.")
        }
    }

    /// Fills the unfolded screen, to be read from beside the scale. The arrangement puts both halves
    /// next to each other, or above each other when the phone is upright, and keeps clear of the fold.
    private var brewView: some View {
        VStack(spacing: 0) {
            // Above both halves, beside the button for the list, so the cards below start at the same height.
            if isSideBySide {
                titles
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(EdgeInsets(top: 22, leading: 84, bottom: 0, trailing: 84))
            }
            halves
        }
        .ignoresSafeArea(.container, edges: isSideBySide ? .top : [])
        .onGeometryChange(for: Bool.self) { $0.size.width > $0.size.height } action: { isSideBySide = $0 }
        // Otherwise the halves switch places when the keyboard opens. `revealField` handles it instead.
        .ignoresSafeArea(.keyboard)
        .background(Color(.systemGroupedBackground))
    }

    private var halves: some View {
        ArrangementView {
            List {
                if !isSideBySide { header }
                Section {
                    if isSideBySide {
                        coffee
                        water
                        ratio
                        grind
                    } else {
                        figureGrid
                    }
                } header: {
                    // As tall as the caption of the first steps, which would push only their card down.
                    if isSideBySide { Text("Brew").hidden() }
                }
            }
            .font(isSideBySide ? .title2 : nil)
            .contentMargins(.bottom, hiddenHeight, for: .scrollContent)
            .padding(.trailing, isSideBySide ? 20 : 0)
        } secondary: {
            List { steps }
                .font(.title2)
                .contentMargins(.bottom, hiddenHeight, for: .scrollContent)
        }
        .arrangementViewStyle(.split)
    }

    private var figureGrid: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 16) {
            GridRow {
                coffee
                water
            }
            GridRow {
                grind
                ratio
            }
        }
        .padding(.vertical, 6)
    }

    private var figureStyle: KeyFigureStyle {
        guard isUnfolded else { return .small }
        return isSideBySide ? .largeRow : .large
    }

    private var header: some View {
        Section {
            titles
                .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
                .listRowBackground(Color.clear)
        }
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(recipe.coffee?.name ?? "")
                .font(.title.bold())
                .accessibilityAddTraits(.isHeader)
            Text(draft.isWaterFirst ? "\(recipe.title) · Water first" : recipe.title)
                .font(.title3)
                .foregroundStyle(.secondary)
        }
    }

    private var coffee: some View {
        KeyFigure("Coffee", style: figureStyle) { grams("Coffee, g", $draft.coffeeDose) }
    }

    private var water: some View {
        KeyFigure("Total Brew Water", style: figureStyle) { grams("Total Brew Water, g", $draft.totalWater) }
    }

    private var grind: some View {
        KeyFigure("Grind Size", style: figureStyle, isText: true) { grindSize }
    }

    private var ratio: some View {
        KeyFigure("Brew Ratio", style: figureStyle) {
            Text(draft.ratio ?? "–")
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .foregroundStyle(draft.ratio == nil ? .tertiary : .primary)
                .accessibilityLabel("Brew Ratio")
                .accessibilityValue(draft.ratio ?? "Not added")
        }
    }

    @ViewBuilder private var steps: some View {
        if draft.method == .fellowAiden {
            Section {
                CaptionedField(title: "Profile Name", text: $draft.profileName)
            } header: {
                // The first card needs a caption to be level with the one on the left.
                if isUnfolded, isSideBySide { Text("Profile") }
            }
        }
        RecipeFields(draft: $draft)
        // Rarely changed, so it's out of the way at the end. What was typed for the previous
        // method comes back if it is chosen again before leaving the page.
        Section("Brew Method") {
            MethodFields(draft: $draft)
        }
    }

    private func grams(_ label: String, _ text: Binding<String>) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            DigitField(label: label, text: text, decimals: true, alignment: .leading)
                .fixedSize()
            Text("g").accessibilityHidden(true)
        }
    }

    private var grindSize: some View {
        TextField("Grind Size", text: $draft.grindSize, prompt: Text("–"), axis: .vertical)
            .accessibilityLabel("Grind Size")
            .lineLimit(1...3)
            .autocorrectionDisabled()
            .submitLabel(.done)
            .onChange(of: draft.grindSize) { _, new in
                guard new.contains(where: \.isNewline) else { return }
                draft.grindSize = new.filter { !$0.isNewline }
                endTyping()
            }
    }

    private static func editing(_ field: Notification.Name, _ textView: Notification.Name) -> some Publisher<Notification, Never> {
        NotificationCenter.default.publisher(for: field).merge(with: NotificationCenter.default.publisher(for: textView))
    }

    /// The arrangement doesn't make room for the keyboard, so the field being changed is moved above it.
    private func revealField() {
        guard isUnfolded, let keyboardTop, let editedField, editedField.window != nil else { return }
        let hidden = editedField.convert(editedField.bounds, to: nil).maxY + 16 - keyboardTop
        guard hidden > 0 else { return }
        var parent = editedField.superview
        while let view = parent, !(view is UIScrollView) { parent = view.superview }
        guard let list = parent as? UIScrollView else { return }
        list.setContentOffset(CGPoint(x: list.contentOffset.x, y: list.contentOffset.y + hidden), animated: true)
    }

    private func endTyping() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func save() {
        recipe.apply(draft)
        do { try context.save() } catch { saveFailed = true }
    }
}

private enum KeyFigureStyle {
    case small, large, largeRow
}

/// One of the large values at the top of a recipe. Tapping the caption works too.
private struct KeyFigure<Value: View>: View {
    let title: String
    let style: KeyFigureStyle
    /// Text gets all the room beside the caption, so it wraps as late as possible.
    let isText: Bool
    @ViewBuilder let value: Value
    @FocusState private var isFocused: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var largeSize = 46

    init(_ title: String, style: KeyFigureStyle, isText: Bool = false, @ViewBuilder value: () -> Value) {
        self.title = title
        self.style = style
        self.isText = isText
        self.value = value()
    }

    var body: some View {
        let layout = style == .largeRow
            ? AnyLayout(HStackLayout(spacing: 12))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
        layout {
            Text(title)
                .font(style == .small ? .subheadline : .title3)
                .foregroundStyle(.secondary)
                .frame(maxWidth: isText && style == .largeRow ? nil : .infinity, alignment: .leading)
                .contentShape(.rect)
                .onTapGesture { isFocused = true }
                .accessibilityHidden(true)
            value
                .font(style == .small ? .title2.weight(.semibold) : .system(size: largeSize, weight: .semibold))
                .multilineTextAlignment(style == .largeRow ? .trailing : .leading)
                .monospacedDigit()
                .focused($isFocused)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

/// A caption and its value, or "Not added" when there is none.
struct ValueRow: View {
    let title: String
    let value: String?
    let placeholder: String

    init(_ title: String, _ value: String?, placeholder: String = "Not added") {
        self.title = title
        self.value = value
        self.placeholder = placeholder
    }

    var body: some View {
        LabeledContent(title) {
            if let value, !value.isEmpty {
                Text(value)
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
            } else {
                Text(placeholder).foregroundStyle(.tertiary)
            }
        }
    }
}
