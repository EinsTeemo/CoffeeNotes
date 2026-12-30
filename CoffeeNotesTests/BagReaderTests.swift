import SwiftData
import UIKit
import XCTest
@testable import CoffeeNotes

final class BagReaderTests: XCTestCase {
    // MARK: Whole pipeline, on made-up labels

    func testEnglishBag() async throws {
        let (d, usedModel) = try await read("bag-en")
        XCTAssertTrue(d.producer.contains("Wanjiru"), d.producer)
        XCTAssertTrue(d.origin.contains("Kenya"), d.origin)
        XCTAssertEqual(d.process, "Washed")
        XCTAssertTrue(d.altitude.contains("1,750"), d.altitude)
        try XCTSkipUnless(usedModel, "On-device model unavailable, name and roaster not checked")
        XCTAssertTrue(d.name.localizedCaseInsensitiveContains("Kiamutu"), d.name)
        XCTAssertTrue(d.roaster.localizedCaseInsensitiveContains("Harbour Lane"), d.roaster)
    }

    func testGermanBag() async throws {
        let (d, usedModel) = try await read("bag-de")
        XCTAssertTrue(d.origin.contains("Guji"), d.origin)
        XCTAssertTrue(d.process.contains("Natural"), d.process)
        XCTAssertTrue(d.altitude.contains("2.050"), d.altitude)
        XCTAssertEqual(d.producer, "", "No farm is printed on this bag")
        try XCTSkipUnless(usedModel, "On-device model unavailable, name and roaster not checked")
        XCTAssertTrue(d.name.contains("mmerung"), d.name)
        XCTAssertTrue(d.roaster.localizedCaseInsensitiveContains("Nordlicht"), d.roaster)
    }

    func testMissingDetailsStayEmpty() async throws {
        let (d, _) = try await read("bag-sparse")
        XCTAssertEqual(d.producer, "")
        XCTAssertEqual(d.origin, "")
        XCTAssertEqual(d.process, "")
        XCTAssertEqual(d.altitude, "")
    }

    func testHEICPhoto() async throws {
        let (d, _) = try await read("bag-en-heic", type: "heic")
        XCTAssertTrue(d.origin.contains("Kenya"), d.origin)
    }

    /// Prints what is read from your own photos. Set TEST_RUNNER_BAG_PHOTOS to a folder when running xcodebuild.
    func testOwnPhotos() async throws {
        guard let folder = ProcessInfo.processInfo.environment["BAG_PHOTOS"] else {
            throw XCTSkip("No photo folder given")
        }
        let files = try FileManager.default.contentsOfDirectory(atPath: folder).sorted()
        for file in files {
            guard let image = UIImage(contentsOfFile: folder + "/" + file) else { continue }
            do {
                let result = try await BagReader.read(try XCTUnwrap(BagPhoto.prepared(image)))
                print("OWN \(file) model=\(result.usedModel) \(result.details)")
            } catch {
                print("OWN \(file) failed: \(error)")
            }
        }
    }

    private func read(_ name: String, type: String = "png") async throws -> (BagDetails, Bool) {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: type))
        let image = try XCTUnwrap(UIImage(contentsOfFile: url.path))
        let start = Date()
        let result = try await BagReader.read(try XCTUnwrap(BagPhoto.prepared(image)))
        print("SCAN \(name) model=\(result.usedModel) \(Date().timeIntervalSince(start))s \(result.details)")
        return (result.details, result.usedModel)
    }

    // MARK: Pieces

    @MainActor func testSavedCoffeeSurvivesRestart() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = ModelConfiguration(url: folder.appending(path: "test.store"))
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "bag-en", withExtension: "png"))
        let photo = try Data(contentsOf: url)

        let first = try ModelContainer(for: Coffee.self, configurations: store)
        let draft = CoffeeDraft(details: BagDetails(name: " Kiamutu "), notes: "Juicy", photo: photo)
        first.mainContext.insert(Coffee(draft: draft))
        try first.mainContext.save()

        let second = try ModelContainer(for: Coffee.self, configurations: store)
        let saved = try XCTUnwrap(second.mainContext.fetch(FetchDescriptor<Coffee>()).first)
        XCTAssertEqual(saved.name, "Kiamutu")
        XCTAssertEqual(saved.notes, "Juicy")
        XCTAssertEqual(saved.photo, photo)
        XCTAssertNotNil(saved.thumbnail)
    }

    func testAltitudeFormats() {
        XCTAssertEqual(LabelParser.altitude(in: "Grown at 1900-2100 masl"), "1900-2100 masl")
        XCTAssertEqual(LabelParser.altitude(in: "1.800 – 2.000 m"), "1.800 – 2.000 m")
        XCTAssertEqual(LabelParser.altitude(in: "1850 m.a.s.l."), "1850 m.a.s.l.")
        XCTAssertNil(LabelParser.altitude(in: "Net weight 1000 g"))
        XCTAssertNil(LabelParser.altitude(in: "Harvest 2026 March"))
    }

    func testCaptionNeedsSeparator() {
        XCTAssertEqual(LabelParser.parse(["Farm Fresh Coffee"]).producer, "")
        XCTAssertEqual(LabelParser.parse(["Farm: La Loma"]).producer, "La Loma")
        XCTAssertEqual(LabelParser.parse(["Farm", "La Loma"]).producer, "La Loma")
        XCTAssertEqual(LabelParser.parse(["Farm", "Process: Honey"]).producer, "")
    }

    func testInventedValuesAreRejected() {
        XCTAssertTrue(BagReader.isPrinted("1900 masl", in: "1.900m"))
        XCTAssertFalse(BagReader.isPrinted("1800 masl", in: "1.900 masl"))
        XCTAssertFalse(BagReader.isPrinted("Ethiopia", in: "Roasted in Leeds"))
        XCTAssertTrue(BagReader.isPrinted("Äthiopien", in: "HERKUNFT ÄTHIOPIEN"))
    }

    func testDetailsFoundOnRealBags() {
        XCTAssertFalse(BagReader.isAltitude("16.53 $/kg"))
        XCTAssertTrue(BagReader.isAltitude("1600 - 1700"))
        XCTAssertTrue(BagReader.isAltitude("1.920m"))
        XCTAssertEqual(BagReader.brand(fromWebsite: "www.harbourcoffee.test"), "Harbour Coffee")
        XCTAssertEqual(BagReader.brand(fromWebsite: "Harbour Collective"), "Harbour Collective")
        XCTAssertEqual(BagReader.clean("Farm Las Lajas"), "Las Lajas")
        XCTAssertEqual(BagReader.clean("Finca el Porvenir"), "Finca el Porvenir")
        XCTAssertEqual(BagReader.joined(["Huila", "Colombia"]), "Huila, Colombia")
        XCTAssertEqual(BagReader.joined(["Kirinyaga, Kenya", "Kenya"]), "Kirinyaga, Kenya")
    }

    func testFlavours() {
        XCTAssertEqual(BagReader.flavours("tastes like blackcurrant, grapefruit"), "blackcurrant, grapefruit")
        XCTAssertEqual(BagReader.flavours("subtilă, medie, intensd, innovative & clear"), "innovative & clear")
        XCTAssertEqual(BagReader.flavours("Mango, Aprikose, süß & samtig"), "Mango, Aprikose, süß & samtig")
        XCTAssertEqual(BagReader.flavours("Intense cherry, medium body"), "Intense cherry, medium body")
    }

    func testBagSize() {
        XCTAssertEqual(LabelParser.bagSize(in: "200g cafea prăjită light"), 200)
        XCTAssertEqual(LabelParser.bagSize(in: "250 g whole bean"), 250)
        XCTAssertEqual(LabelParser.bagSize(in: "1 kg"), 1000)
        XCTAssertEqual(LabelParser.bagSize(in: "0,5 kg"), 500)
        XCTAssertNil(LabelParser.bagSize(in: "Return to origin: 16.53 $/kg"))
        XCTAssertNil(LabelParser.bagSize(in: "18 g coffee"))
        XCTAssertNil(LabelParser.bagSize(in: "300 g water"))
    }

    func testSecondScanKeepsTypedText() {
        var details = BagDetails(name: "Typed", roaster: "Scan 1")
        let first = BagDetails(name: "Wrong", roaster: "Scan 1")
        details.merge(scan: BagDetails(name: "Scan 2", roaster: "Scan 2", origin: "Kenya"), previousScan: first)
        XCTAssertEqual(details, BagDetails(name: "Typed", roaster: "Scan 2", origin: "Kenya"))
    }
}
