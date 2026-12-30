import Foundation
import SwiftData

/// One bag that was bought. Each has its own date, so buying a coffee again later counts for the right year.
@Model
final class Bag {
    var addedAt: Date = Date.now
    /// Grams
    var size: Int?
    var coffee: Coffee?

    init(addedAt: Date, size: Int?) {
        self.addedAt = addedAt
        self.size = size
    }
}

/// A bag being edited in the form.
struct BagDraft: Equatable, Identifiable {
    let id = UUID()
    var addedAt = Date.now
    /// Grams, as typed
    var size = ""

    var grams: Int? { Entry.whole(size).flatMap { $0 > 0 ? $0 : nil } }
}

extension Coffee {
    var sortedBags: [Bag] { bags.sorted { $0.addedAt < $1.addedAt } }

    /// In early test versions a coffee only had one size and a number of bags. Turns those into bags,
    /// dated to the day the coffee was added. Coffees that already have bags are left alone.
    static func convertOldBags(in context: ModelContext) throws {
        for coffee in try context.fetch(FetchDescriptor<Coffee>()) where coffee.bags.isEmpty {
            for _ in 0..<max(1, coffee.quantity) {
                coffee.bags.append(Bag(addedAt: coffee.createdAt, size: coffee.bagSize))
            }
        }
        if context.hasChanges { try context.save() }
    }
}
