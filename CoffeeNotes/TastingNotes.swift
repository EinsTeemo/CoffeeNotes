import SwiftData
import SwiftUI

/// Tasting notes are stored as "Blueberry, Dark Chocolate" and shown as separate tags.
enum TastingNotes {
    static func tags(in text: String) -> [String] {
        text.replacing(" - ", with: ",")
            .split { ",;•·|/".contains($0) || $0.isNewline }
            .reduce(into: []) { result, part in
                let tag = tidied(String(part))
                if !tag.isEmpty, !result.contains(where: { isSame($0, tag) }) { result.append(tag) }
            }
    }

    static func text(_ tags: [String]) -> String { tags.joined(separator: ", ") }

    /// Adds what was typed, spelled like a tag that was used before.
    static func adding(_ typed: String, to text: String, known: [String]) -> String {
        let new = tags(in: typed).map { tag in known.first { isSame($0, tag) } ?? tag }
        return Self.text(tags(in: Self.text(tags(in: text) + new)))
    }

    /// All tags of these coffees, the most used first.
    static func known(in coffees: [Coffee]) -> [String] {
        var counts: [String: (tag: String, count: Int)] = [:]
        for tag in coffees.flatMap({ tags(in: $0.tastingNotes) }) {
            counts[key(tag), default: (tag, 0)].count += 1
        }
        return counts.values.sorted { ($1.count, $0.tag) < ($0.count, $1.tag) }.map(\.tag)
    }

    static func isSame(_ first: String, _ second: String) -> Bool { key(first) == key(second) }

    private static func key(_ tag: String) -> String {
        tag.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// Bags often print notes in capitals. "DARK CHOCOLATE" and "dark chocolate" become "Dark Chocolate".
    private static func tidied(_ tag: String) -> String {
        let tag = tag.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        return tag == tag.uppercased() || tag == tag.lowercased() ? tag.capitalized : tag
    }
}

/// The tags of a coffee, on as many lines as they need.
struct TagList: View {
    let tags: [String]

    var body: some View {
        FlowLayout {
            ForEach(tags, id: \.self) { Text($0).tagStyle() }
        }
    }
}

/// Adds and removes tags. Return or a comma finishes a tag, and earlier ones are suggested.
struct TagField: View {
    @Binding var text: String
    /// Kept outside, so a tag that isn't finished yet is still saved.
    @Binding var typed: String
    @Query private var coffees: [Coffee]
    @FocusState private var isFocused: Bool

    private var tags: [String] { TastingNotes.tags(in: text) }

    var body: some View {
        let known = TastingNotes.known(in: coffees)
        VStack(alignment: .leading, spacing: 8) {
            Text("Tasting Notes")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            if !tags.isEmpty {
                FlowLayout {
                    ForEach(tags, id: \.self) { tag in
                        Button { remove(tag) } label: {
                            HStack(spacing: 6) {
                                Text(tag)
                                Image(systemName: "xmark")
                                    .font(.caption.bold())
                                    .foregroundStyle(.secondary)
                            }
                            .tagStyle()
                        }
                        .accessibilityLabel("Remove \(tag)")
                    }
                }
            }
            TextField("Tasting Notes", text: $typed, prompt: Text(tags.isEmpty ? "Add" : "Add another"))
                .accessibilityLabel("Tasting Notes")
                .autocorrectionDisabled()
                .textInputAutocapitalization(.words)
                .submitLabel(.done)
                .focused($isFocused)
                .onSubmit {
                    guard !typed.trimmed.isEmpty else { return }
                    add(typed, known: known)
                    isFocused = true
                }
                .onChange(of: typed) { _, new in
                    if new.contains(where: { ",;".contains($0) || $0.isNewline }) { add(new, known: known) }
                }
            let suggestions = suggestions(from: known)
            if isFocused, !suggestions.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(suggestions, id: \.self) { tag in
                            Button { add(tag, known: known) } label: {
                                Label(tag, systemImage: "plus")
                                    .labelStyle(.titleAndIcon)
                                    .font(.subheadline)
                                    .padding(.vertical, 6)
                            }
                            .accessibilityLabel("Add \(tag)")
                        }
                        .padding(.trailing, 8)
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
        // Otherwise a tap anywhere in the row presses every button in it.
        .buttonStyle(.borderless)
    }

    private func suggestions(from known: [String]) -> [String] {
        let typed = typed.trimmed
        return Array(known.filter { tag in
            !tags.contains { TastingNotes.isSame($0, tag) }
                && (typed.isEmpty || tag.localizedStandardContains(typed))
        }.prefix(8))
    }

    private func add(_ new: String, known: [String]) {
        text = TastingNotes.adding(new, to: text, known: known)
        typed = ""
    }

    private func remove(_ tag: String) {
        text = TastingNotes.text(tags.filter { $0 != tag })
    }
}

private extension View {
    func tagStyle() -> some View {
        font(.subheadline)
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 16))
    }
}

/// Places views next to each other and starts a new line when one doesn't fit.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, width: proposal.width ?? .infinity).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, arrange(subviews, width: bounds.width).frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                          proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, frames: [CGRect]) {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0, widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: width.isFinite ? width : nil, height: nil))
            if x > 0, x + size.width > width {
                x = 0
                y += lineHeight + spacing
                lineHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            widest = max(widest, x + size.width)
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
        return (CGSize(width: widest, height: y + lineHeight), frames)
    }
}
