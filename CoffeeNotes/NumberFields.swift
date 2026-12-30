import SwiftUI

/// A caption with a small number field and its unit.
struct NumberRow: View {
    let title: String
    @Binding var text: String
    var unit: String?
    var decimals = false
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack {
            // Tapping the caption works too, not just the small number.
            Text(title)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
                .onTapGesture { isFocused = true }
                .accessibilityHidden(true)
            DigitField(label: unit.map { "\(title), \($0)" } ?? title, text: $text, decimals: decimals)
                .focused($isFocused)
                .frame(width: 90)
            if let unit {
                Text(unit)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// A caption with separate fields for minutes and seconds, because the number pad has no colon.
struct TimeRow: View {
    let title: String
    @Binding var time: TimeEntry
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 6) {
            // Tapping the caption works too, not just the small number.
            Text(title)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
                .onTapGesture { isFocused = true }
                .accessibilityHidden(true)
            DigitField(label: "\(title), minutes", text: $time.minutes)
                .focused($isFocused)
                .frame(width: 44)
            Text("min").foregroundStyle(.secondary).accessibilityHidden(true)
            DigitField(label: "\(title), seconds", text: $time.secondsPart)
                .frame(width: 44)
            Text("s").foregroundStyle(.secondary).accessibilityHidden(true)
        }
    }
}

struct DigitField: View {
    let label: String
    @Binding var text: String
    var decimals = false
    var alignment = TextAlignment.trailing
    var prompt = "–"

    var body: some View {
        TextField(label, text: $text, prompt: Text(prompt))
            .labelsHidden()
            .accessibilityLabel(label)
            .keyboardType(decimals ? .decimalPad : .numberPad)
            .multilineTextAlignment(alignment)
            .monospacedDigit()
            .onChange(of: text) { _, new in
                let filtered = Entry.filtered(new, decimals: decimals)
                if filtered != new { text = filtered }
            }
    }
}

/// A text field with its caption above, so it's still clear what it is once filled in.
struct CaptionedField: View {
    let title: LocalizedStringKey
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField(title, text: $text, prompt: Text("Add"), axis: .vertical)
                .accessibilityLabel(title)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.words)
                .submitLabel(.done)
        }
    }
}
