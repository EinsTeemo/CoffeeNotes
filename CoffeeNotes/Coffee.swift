import Foundation
import SwiftData

@Model
final class Coffee {
    var name: String
    var roaster: String
    var producer: String
    var origin: String
    var process: String
    var altitude: String
    var notes: String
    // The defaults let coffees saved by the first test versions open without losing anything.
    /// Separated by commas, see `TastingNotes`.
    var tastingNotes: String = ""
    // Only read when updating from an early test version. `bags` replaced them.
    var bagSize: Int?
    var quantity: Int = 1
    @Relationship(deleteRule: .cascade, inverse: \Bag.coffee) var bags: [Bag] = []
    @Relationship(deleteRule: .cascade, inverse: \Recipe.coffee) var recipes: [Recipe] = []
    @Attribute(.externalStorage) var photo: Data?
    var thumbnail: Data?
    var createdAt: Date

    init(draft: CoffeeDraft) {
        name = ""
        roaster = ""
        producer = ""
        origin = ""
        process = ""
        altitude = ""
        notes = ""
        createdAt = .now
        apply(draft)
    }

    func apply(_ draft: CoffeeDraft) {
        name = draft.details.name.trimmed
        roaster = draft.details.roaster.trimmed
        producer = draft.details.producer.trimmed
        origin = draft.details.origin.trimmed
        process = draft.details.process.trimmed
        altitude = draft.details.altitude.trimmed
        tastingNotes = TastingNotes.adding(draft.typedNote, to: draft.details.tastingNotes, known: [])
        apply(draft.bags)
        notes = draft.notes.trimmed
        if photo != draft.photo {
            photo = draft.photo
            thumbnail = draft.photo.flatMap(BagPhoto.thumbnail)
        }
    }

    private func apply(_ drafts: [BagDraft]) {
        let saved = sortedBags
        for (bag, draft) in zip(saved, drafts) {
            bag.addedAt = draft.addedAt
            bag.size = draft.grams
        }
        for bag in saved.dropFirst(drafts.count) {
            bags.removeAll { $0 === bag }
            modelContext?.delete(bag)
        }
        for draft in drafts.dropFirst(saved.count) {
            bags.append(Bag(addedAt: draft.addedAt, size: draft.grams))
        }
    }

    var draft: CoffeeDraft {
        CoffeeDraft(
            details: BagDetails(
                name: name, roaster: roaster, producer: producer,
                origin: origin, process: process, altitude: altitude,
                tastingNotes: tastingNotes
            ),
            bags: sortedBags.map { BagDraft(addedAt: $0.addedAt, size: $0.size.map(String.init) ?? "") },
            notes: notes,
            photo: photo
        )
    }
}

/// The information that can be read from a coffee bag.
struct BagDetails: Equatable, Sendable {
    var name = ""
    var roaster = ""
    var producer = ""
    var origin = ""
    var process = ""
    var altitude = ""
    var tastingNotes = ""
    /// Grams, as read from the photo. The form keeps the size with each bag.
    var bagSize = ""

    static let fields: [WritableKeyPath<BagDetails, String>] = [
        \.name, \.roaster, \.producer, \.origin, \.process, \.altitude,
        \.tastingNotes, \.bagSize,
    ]

    var foundCount: Int {
        Self.fields.count { !self[keyPath: $0].trimmed.isEmpty }
    }

    /// Takes over newly scanned values, but never replaces something the user typed.
    mutating func merge(scan: BagDetails, previousScan: BagDetails) {
        for field in Self.fields where !scan[keyPath: field].isEmpty {
            let current = self[keyPath: field]
            if current.trimmed.isEmpty || current == previousScan[keyPath: field] {
                self[keyPath: field] = scan[keyPath: field]
            }
        }
    }
}

/// Values being edited in the form. Nothing reaches the library until Save.
struct CoffeeDraft: Equatable {
    var details = BagDetails()
    /// A tasting note that is being typed and isn't a tag yet
    var typedNote = ""
    var bags = [BagDraft()]
    var notes = ""
    var photo: Data?

    /// Takes over a new scan. Its bag size is only for bags without a size of their own.
    mutating func merge(scan: BagDetails, previousScan: BagDetails) {
        details.merge(scan: scan, previousScan: previousScan)
        guard !scan.bagSize.isEmpty else { return }
        for index in bags.indices where bags[index].size.isEmpty || bags[index].size == previousScan.bagSize {
            bags[index].size = scan.bagSize
        }
    }
}

extension String {
    nonisolated var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
