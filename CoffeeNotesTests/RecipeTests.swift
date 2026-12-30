import SwiftData
import XCTest
@testable import CoffeeNotes

/// The coffee exactly as the first test version stored it.
private enum FirstTest {
    @Model final class Coffee {
        var name: String
        var roaster: String
        var producer: String
        var origin: String
        var process: String
        var altitude: String
        var notes: String
        @Attribute(.externalStorage) var photo: Data?
        var thumbnail: Data?
        var createdAt: Date

        init(name: String, photo: Data) {
            self.name = name
            roaster = "Roaster"
            producer = ""
            origin = "Kenya"
            process = ""
            altitude = ""
            notes = "Juicy"
            self.photo = photo
            createdAt = .now
        }
    }
}

/// The coffee and recipe as a later test version stored them.
private enum LaterTest {
    @Model final class Coffee {
        var name: String = ""
        var roaster: String = ""
        var producer: String = ""
        var origin: String = ""
        var process: String = ""
        var altitude: String = ""
        var tastingNotes: String = ""
        var bagSize: Int?
        var quantity: Int = 1
        var notes: String = ""
        @Attribute(.externalStorage) var photo: Data?
        var thumbnail: Data?
        var createdAt: Date = Date.now
        @Relationship(deleteRule: .cascade, inverse: \Recipe.coffee) var recipes: [Recipe] = []
        init(name: String) { self.name = name }
    }

    @Model final class Recipe {
        var methodID: String = "v60"
        var waterFirst: Bool = false
        var bloomWater: Double?
        var bloomTemperature: Double?
        var bloomDuration: Int?
        var brewTemperature: Double?
        var pours: Int?
        var switchTime: Int?
        var brewTime: Int?
        var switchUsage: String = ""
        var profileName: String = ""
        var methodName: String = ""
        var notes: String = ""
        var createdAt: Date = Date.now
        var coffee: Coffee?
        init(pours: Int) { self.pours = pours }
    }
}

@MainActor final class RecipeTests: XCTestCase {
    func testRecipesFromEarlyTestsSurviveTheUpdate() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = ModelConfiguration(url: folder.appending(path: "test.store"))
        try autoreleasepool {
            let old = try ModelContainer(for: LaterTest.Coffee.self, configurations: store)
            let coffee = LaterTest.Coffee(name: "Kii")
            coffee.tastingNotes = "blueberry, DARK CHOCOLATE"
            coffee.bagSize = 250
            coffee.quantity = 3
            coffee.createdAt = Date(timeIntervalSince1970: 1_780_000_000)
            let recipe = LaterTest.Recipe(pours: 3)
            old.mainContext.insert(coffee)
            old.mainContext.insert(recipe)
            recipe.coffee = coffee
            try old.mainContext.save()
        }
        let new = try ModelContainer(for: Coffee.self, configurations: store)
        let coffee = try XCTUnwrap(new.mainContext.fetch(FetchDescriptor<Coffee>()).first)
        let recipe = try XCTUnwrap(coffee.recipes.first)
        XCTAssertEqual(recipe.pours, 3)
        XCTAssertNil(recipe.coffeeDose)
        XCTAssertNil(recipe.ratio)
        XCTAssertEqual(recipe.grindSize, "")
        recipe.coffeeDose = 18
        try new.mainContext.save()

        // The size and number of bags become separate bags, and only once.
        try Coffee.convertOldBags(in: new.mainContext)
        try Coffee.convertOldBags(in: new.mainContext)
        XCTAssertEqual(coffee.bags.map(\.size), [250, 250, 250])
        XCTAssertTrue(coffee.bags.allSatisfy { $0.addedAt == Date(timeIntervalSince1970: 1_780_000_000) })
        XCTAssertEqual(TastingNotes.tags(in: coffee.tastingNotes), ["Blueberry", "Dark Chocolate"])
    }

    func testBrewRatio() {
        let separator = Locale.current.decimalSeparator ?? "."
        XCTAssertEqual(Entry.ratio(coffee: 18, water: 300), "1:16\(separator)7")
        XCTAssertEqual(RecipeDraft(coffeeDose: "15,5", totalWater: "248").ratio, "1:16")
        XCTAssertNil(RecipeDraft(coffeeDose: "0", totalWater: "248").ratio)
        XCTAssertNil(RecipeDraft(coffeeDose: "18").ratio)
        for method in BrewMethod.allCases {
            let recipe = Recipe(draft: RecipeDraft(method: method, coffeeDose: "18", totalWater: "300", grindSize: "24 clicks"))
            XCTAssertEqual(recipe.coffeeDose, 18)
            XCTAssertEqual(recipe.draft.totalWater, "300")
            XCTAssertEqual(recipe.draft.grindSize, "24 clicks")
        }
    }

    func testCoffeesFromEarlyTestsSurviveTheUpdate() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = ModelConfiguration(url: folder.appending(path: "test.store"))
        let photo = Data((0..<500_000).map { UInt8($0 % 251) })

        try autoreleasepool {
            let old = try ModelContainer(for: FirstTest.Coffee.self, configurations: store)
            old.mainContext.insert(FirstTest.Coffee(name: "Kii", photo: photo))
            try old.mainContext.save()
        }

        let new = try ModelContainer(for: Coffee.self, configurations: store)
        let coffee = try XCTUnwrap(new.mainContext.fetch(FetchDescriptor<Coffee>()).first)
        XCTAssertEqual(coffee.name, "Kii")
        XCTAssertEqual(coffee.origin, "Kenya")
        XCTAssertEqual(coffee.notes, "Juicy")
        XCTAssertEqual(coffee.photo, photo)
        try Coffee.convertOldBags(in: new.mainContext)
        XCTAssertEqual(coffee.bags.map(\.addedAt), [coffee.createdAt])
        XCTAssertNil(coffee.bags[0].size)
        XCTAssertTrue(coffee.recipes.isEmpty)

        let recipe = Recipe(draft: RecipeDraft(method: .fellowAiden, profileName: "Light"))
        new.mainContext.insert(recipe)
        recipe.coffee = coffee
        try new.mainContext.save()
        XCTAssertEqual(coffee.recipes.count, 1)
    }

    func testDeletingCoffeeDeletesItsRecipes() throws {
        let container = try ModelContainer(for: Coffee.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let coffee = Coffee(draft: CoffeeDraft(details: BagDetails(name: "Kii"), bags: [BagDraft(size: "250"), BagDraft(size: "0"), BagDraft()]))
        context.insert(coffee)
        for method in BrewMethod.allCases + BrewMethod.allCases {
            let recipe = Recipe(draft: RecipeDraft(method: method, notes: "x"))
            context.insert(recipe)
            recipe.coffee = coffee
        }
        try context.save()
        XCTAssertEqual(coffee.recipes.count, 8, "Several recipes per method are allowed")
        XCTAssertEqual(coffee.bags.count, 3)
        XCTAssertEqual(coffee.bags.compactMap(\.size), [250])
        context.delete(coffee)
        try context.save()
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Recipe>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Bag>()), 0)
    }

    func testEditingBags() throws {
        let container = try ModelContainer(for: Coffee.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let march = Date(timeIntervalSince1970: 1_772_500_000), october = Date(timeIntervalSince1970: 1_791_000_000)
        let coffee = Coffee(draft: CoffeeDraft(details: BagDetails(name: "Kii"), bags: [BagDraft(addedAt: october, size: "1000")]))
        context.insert(coffee)
        try context.save()

        var draft = coffee.draft
        draft.bags.append(BagDraft(addedAt: march, size: "250"))
        coffee.apply(draft)
        try context.save()
        XCTAssertEqual(coffee.sortedBags.map(\.addedAt), [march, october])
        XCTAssertEqual(coffee.sortedBags.map(\.size), [250, 1000])

        // Removing the first one keeps the right date and size.
        draft = coffee.draft
        draft.bags.removeFirst()
        coffee.apply(draft)
        try context.save()
        XCTAssertEqual(coffee.bags.map(\.addedAt), [october])
        XCTAssertEqual(coffee.bags.map(\.size), [1000])
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Bag>()), 1)
    }

    func testScannedBagSizeDoesNotReplaceTypedOnes() {
        var draft = CoffeeDraft(bags: [BagDraft(size: "1000"), BagDraft()])
        draft.merge(scan: BagDetails(bagSize: "250"), previousScan: BagDetails())
        XCTAssertEqual(draft.bags.map(\.size), ["1000", "250"])
        draft.merge(scan: BagDetails(bagSize: "200"), previousScan: BagDetails(bagSize: "250"))
        XCTAssertEqual(draft.bags.map(\.size), ["1000", "200"])
    }

    func testTastingNoteTags() {
        XCTAssertEqual(TastingNotes.tags(in: "blueberry, JASMINE • Milk & Honey / Blueberry,, schwarze Johannisbeere."),
                       ["Blueberry", "Jasmine", "Milk & Honey", "schwarze Johannisbeere"])
        XCTAssertEqual(TastingNotes.tags(in: " "), [])
        XCTAssertEqual(TastingNotes.adding("creme brulee", to: "Peach", known: ["Crème Brûlée"]), "Peach, Crème Brûlée")
        XCTAssertEqual(TastingNotes.adding("peach", to: "Peach", known: []), "Peach")

        let coffees = ["Peach, Cocoa", "cocoa", "Cocoa, Apple"].map {
            Coffee(draft: CoffeeDraft(details: BagDetails(tastingNotes: $0)))
        }
        XCTAssertEqual(TastingNotes.known(in: coffees), ["Cocoa", "Apple", "Peach"])
        XCTAssertEqual(Coffee(draft: CoffeeDraft(typedNote: "plum")).tastingNotes, "Plum", "An unfinished tag is saved too")
    }

    func testOnlyFieldsOfTheChosenMethodAreSaved() {
        var draft = RecipeDraft(method: .harioSwitch, bloomWater: "45", bloomTemperature: "92,5", bloomDuration: "40",
                                brewTemperature: "94", pours: "3", switchUsage: "Open after bloom", notes: "Good")
        draft.switchTime.minutes = "2"
        draft.brewTime.minutes = "3"
        draft.brewTime.secondsPart = "5"

        let poured = Recipe(draft: draft)
        XCTAssertEqual(poured.bloomTemperature, 92.5)
        XCTAssertEqual(poured.pours, 3)
        XCTAssertEqual(poured.brewTime, 185)
        XCTAssertEqual(poured.switchUsage, "Open after bloom")
        XCTAssertNil(poured.switchTime)

        draft.waterFirst = true
        let waterFirst = Recipe(draft: draft)
        XCTAssertEqual(waterFirst.brewTemperature, 94)
        XCTAssertEqual(waterFirst.switchTime, 120)
        XCTAssertEqual(waterFirst.brewTime, 185)
        XCTAssertNil(waterFirst.bloomWater)
        XCTAssertNil(waterFirst.pours)
        XCTAssertEqual(waterFirst.switchUsage, "")

        // Opening a saved recipe and saving it unchanged must not alter it.
        XCTAssertEqual(Recipe(draft: waterFirst.draft).draft, waterFirst.draft)
        XCTAssertEqual(Recipe(draft: poured.draft).bloomTemperature, 92.5)
    }

    func testEmptyRecipeCannotBeSaved() {
        XCTAssertFalse(RecipeDraft().canSave)
        XCTAssertFalse(RecipeDraft(method: .harioSwitch, waterFirst: true).canSave)
        XCTAssertFalse(RecipeDraft(method: .other, notes: "x").canSave)
        XCTAssertTrue(RecipeDraft(method: .other, methodName: "AeroPress").canSave)
        XCTAssertTrue(RecipeDraft(method: .v60, pours: "3").canSave)
    }

    func testTypedNumbers() {
        XCTAssertEqual(Entry.filtered("9a2,5.1", decimals: true), "92,51")
        XCTAssertEqual(Entry.filtered("2.5", decimals: false), "25")
        XCTAssertEqual(TimeEntry(seconds: 165).minutes, "2")
        XCTAssertEqual(TimeEntry(seconds: 165).secondsPart, "45")
        XCTAssertNil(TimeEntry().seconds)
    }
}
