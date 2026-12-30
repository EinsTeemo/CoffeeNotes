import FoundationModels
import UIKit
import Vision

/// Reads a coffee bag entirely on the phone: Vision reads the text, then Apple's
/// on-device model works out which text is the name, the roaster and so on.
enum BagReader {
    struct Result: Sendable {
        var details: BagDetails
        var usedModel: Bool
    }

    enum ReadError: Error { case unreadablePhoto, noText }

    static func read(_ photo: Data) async throws -> Result {
        guard let image = UIImage(data: photo)?.cgImage else { throw ReadError.unreadablePhoto }

        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["de-DE", "en-US", "es-ES", "fr-FR"].map(Locale.Language.init(identifier:))
        // Coffee names are often invented words, so autocorrection does more harm than good.
        request.usesLanguageCorrection = false
        let lines = try await request.perform(on: image)
            .map { $0.transcript.trimmed.replacing("Athiopien", with: "Äthiopien") }
            .filter { !$0.isEmpty }
        guard !lines.isEmpty else { throw ReadError.noText }

        let printed = LabelParser.parse(lines)
        try Task.checkCancellation()
        guard case .available = SystemLanguageModel.default.availability else {
            return Result(details: printed, usedModel: false)
        }
        do {
            let answer = try await askModel(image: image, lines: lines)
            return Result(details: combine(model: answer, printed: printed, lines: lines), usedModel: true)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return Result(details: printed, usedModel: false)
        }
    }

    // MARK: - On-device model

    // Variety isn't shown in the app. Asking for it gives the model a proper place
    // for that text, so it doesn't end up as the farm or the name.
    @Generable
    struct Answer {
        @Guide(description: "Name of this coffee, usually the most prominent product name. It may be decorative or handwritten, so look at the picture. Not the roaster. Empty if not printed.")
        var name: String
        @Guide(description: "Company that roasted and sells the coffee, often the logo, brand or website. Not a person and not a brewing method such as Filter. Empty if not printed.")
        var roaster: String
        @Guide(description: "Coffee plant variety, for example Caturra, Geisha, Sidra or SL28. Empty if not printed.")
        var variety: String
        @Guide(description: "Flavours the coffee tastes of, separated by commas, for example Cherry, Cocoa, Jasmine. Empty if not printed.")
        var tastingNotes: String
        @Guide(description: "Farm, estate, cooperative or washing station. Empty if not printed.")
        var farm: String
        @Guide(description: "Person or family who grew the coffee. Empty if not printed.")
        var producer: String
        @Guide(description: "Country where the coffee was grown, only the country. Not the roaster's address. Empty if not printed.")
        var country: String
        @Guide(description: "Region where the coffee was grown, only the region. Empty if not printed.")
        var region: String
        @Guide(description: "Complete processing or fermentation method with every word printed for it, for example Washed, Natural or Anaerobic Honey. Empty if not printed.")
        var process: String
        @Guide(description: "Growing altitude in metres or feet, for example 1900-2100 masl. Never a price, weight or date. Empty if not printed.")
        var altitude: String
    }

    private static func askModel(image: CGImage, lines: [String]) async throws -> Answer {
        let session = LanguageModelSession(instructions: """
            You read labels on specialty coffee bags. Copy values exactly as printed and keep \
            the label's language. Never guess and never add knowledge of your own. If something \
            is not printed on the bag, return an empty string for it. Leave out the field's own \
            caption: for "Process: Washed" return "Washed".
            """)
        let text = lines.prefix(80).joined(separator: "\n")
        return try await session.respond(
            generating: Answer.self,
            options: GenerationOptions(temperature: 0)
        ) {
            "Read the details from this coffee bag. This text was recognised on it:\n\(text)"
            Attachment(image)
        }.content
    }

    /// Farm, origin, processing and altitude must really appear in the printed text.
    /// Name and roaster are exempt because logos are often too stylised for text recognition.
    static func combine(model: Answer, printed: BagDetails, lines: [String]) -> BagDetails {
        let text = lines.joined(separator: " ")
        // "Roasted in Leeds" says nothing about where the coffee grew.
        let growingText = lines
            .map { $0.replacing(/(?:\b(?:roasted|geröstet|prăjit\p{L}*|torréfié\p{L}*|tostado)\b|profile by).*/.ignoresCase(), with: "") }
            .joined(separator: " ")

        let name = spelledAsPrinted(clean(model.name), lines: lines)
        var roaster = spelledAsPrinted(brand(fromWebsite: clean(model.roaster)), lines: lines)
        // A legal company name is less recognisable than the brand in the web address.
        if isLegalName(roaster),
           let website = lines.first(where: { $0.lowercased().hasPrefix("www.") && !$0.contains(" ") }) {
            roaster = brand(fromWebsite: website)
        }
        let profileAuthors = lines.filter { $0.localizedCaseInsensitiveContains("profile by") }
        if ["filter", "espresso", "omni", "omni roast"].contains(roaster.lowercased())
            || profileAuthors.contains(where: { isPrinted(roaster, in: $0) }) {
            roaster = ""
        }

        // Checked place by place, so one invented name can't hide between two real ones.
        func places(_ value: String) -> [String] {
            clean(value).split(separator: ",").map { String($0).trimmed }
                .filter { isPrinted($0, in: growingText) }
        }
        let region = places(model.region)
        let origin = joined((region.isEmpty ? places(LabelParser.region(in: lines)) : region) + places(model.country))

        // The model sometimes repeats another detail when no farm is printed.
        let taken = [model.variety, model.tastingNotes, roaster, origin]
        let growers = [model.farm, model.producer]
            .map(clean)
            .filter { grower in
                !grower.isEmpty && !isLegalName(grower) && isPrinted(grower, in: growingText)
                    && !taken.contains { isPrinted(grower, in: $0) }
            }

        let process = clean(model.process)
        let altitude = clean(model.altitude)
        let tastingNotes = flavours(clean(model.tastingNotes))
        return BagDetails(
            name: name,
            roaster: roaster,
            producer: growers.isEmpty ? printed.producer : joined(growers),
            origin: origin.isEmpty ? printed.origin : origin,
            process: !process.isEmpty && isPrinted(process, in: text) ? process : printed.process,
            altitude: isAltitude(altitude) && isPrinted(altitude, in: text) ? altitude : printed.altitude,
            tastingNotes: !tastingNotes.isEmpty && isPrinted(tastingNotes, in: text) ? tastingNotes : printed.tastingNotes,
            bagSize: printed.bagSize
        )
    }

    /// Company names such as "Harbour Coffee GmbH", which belong to the roaster.
    private static func isLegalName(_ value: String) -> Bool {
        value.contains(/\b(?:SRL|GmbH|Ltd|LLC|ApS|S\.L\.|B\.V\.)/)
    }

    /// Removes a caption the model copied along ("Farm Las Lajas"), and answers such as "N/A".
    static func clean(_ value: String) -> String {
        let value = value.trimmed
            .replacing(/^(?:farm|producer|region|country|origin|altitude|process|processing)\b\s*:?\s+(?=\S)/.ignoresCase(), with: "")
        let blanks: Set = ["n/a", "na", "none", "unknown", "empty", "not printed", "not specified", "null", "-", "\"\""]
        return blanks.contains(value.lowercased()) ? "" : value
    }

    /// Removes "tastes like", and the words of a printed scale such as "subtle – medium – intense".
    static func flavours(_ value: String) -> String {
        let value = value.replacing(/^(?:tastes like|(?:tasting |flavou?r |cupping )?notes(?: of)?)\b\s*:?\s*/.ignoresCase(), with: "")
        let parts = value.split(separator: ",").map { String($0).trimmed }
        func isScaleWord(_ part: String) -> Bool {
            let word = words(part)
            return word.count == 1 && (["low", "high", "mild", "strong"].contains(word[0])
                || ["subt", "medi", "mitt", "intens"].contains { word[0].hasPrefix($0) })
        }
        guard parts.count(where: isScaleWord) >= 2 else { return value }
        return parts.filter { !isScaleWord($0) }.joined(separator: ", ")
    }

    /// "Huila" and "Colombia" become "Huila, Colombia". Parts already contained in another are left out.
    static func joined(_ parts: [String]) -> String {
        var result: [String] = []
        for part in parts where !result.contains(where: { $0.localizedCaseInsensitiveContains(part) }) {
            result.removeAll { part.localizedCaseInsensitiveContains($0) }
            result.append(part)
        }
        return result.joined(separator: ", ")
    }

    /// Coffee grows between roughly 300 m and 3000 m, or up to 10,000 ft.
    static func isAltitude(_ value: String) -> Bool {
        guard !value.contains(where: { "$€£".contains($0) }) else { return false }
        return words(value).compactMap(Int.init).contains { (300...10_000).contains($0) }
    }

    /// Some bags only show the roaster's web address: "www.harbourcoffee.test" becomes "Harbour Coffee".
    static func brand(fromWebsite value: String) -> String {
        guard let match = value.lowercased()
            .wholeMatch(of: /(?:https?:\/\/)?(?:[\w.]+@)?(?:www\.)?([\w-]+)(?:\.[a-z]{2,6})+\/?/) else { return value }
        return String(match.1)
            .replacing("-", with: " ")
            .replacing(/(\w)(coffee|kaffee|roasters|roastery|rösterei)/) { "\($0.1) \($0.2)" }
            .capitalized
    }

    /// The model occasionally misspells a word it copies. If a printed line is nearly identical, use that.
    static func spelledAsPrinted(_ value: String, lines: [String]) -> String {
        func plain(_ text: String) -> String {
            text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        }
        // Text recognition often drops the dots of a capital Ä, Ö or Ü, so an accent-only
        // difference isn't a misspelling.
        // But if the printed line does have such letters, they were read properly: trust it.
        if let line = lines.first(where: { plain($0) == plain(value) }) {
            return line.contains(where: { !$0.isASCII }) ? line : value
        }
        let target = Array(value.lowercased())
        return lines.first { line in
            let candidate = Array(line.lowercased())
            guard abs(candidate.count - target.count) * 5 <= target.count else { return false }
            let changes = candidate.difference(from: target)
            return max(changes.insertions.count, changes.removals.count) * 5 <= target.count
        } ?? correctingWords(in: value, lines: lines)
    }

    /// The same check word by word, for names printed across several lines.
    private static func correctingWords(in value: String, lines: [String]) -> String {
        func plain(_ text: String) -> String {
            text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        }
        let printed = lines.flatMap { $0.split(separator: " ").map(String.init) }
        return value.split(separator: " ").map(String.init).map { word in
            guard word.count >= 5, !printed.contains(where: { plain($0) == plain(word) }) else { return word }
            return printed.first { candidate in
                let changes = Array(plain(candidate)).difference(from: Array(plain(word)))
                let isClose = max(changes.insertions.count, changes.removals.count) * 4 <= word.count
                let startsAlike = plain(candidate).commonPrefix(with: plain(word)).count >= 4
                return candidate.count >= 5 && (isClose || startsAlike)
            } ?? word
        }.joined(separator: " ")
    }

    static func isPrinted(_ value: String, in text: String) -> Bool {
        let printed = Set(words(text))
        // Every number has to match. For words, half is enough to allow for misread letters.
        let parts = words(value)
        let numbers = parts.filter { $0.allSatisfy(\.isNumber) }
        guard numbers.allSatisfy(printed.contains) else { return false }
        let names = parts.filter { $0.count > 2 && !$0.allSatisfy(\.isNumber) }
        guard !names.isEmpty else { return !numbers.isEmpty }
        let matches = names.count { printed.contains($0) }
        return !numbers.isEmpty || matches * 2 >= names.count
    }

    /// Lowercased words without accents. "1.900" and "1,900" count as 1900, and "1900m" as 1900 + m.
    private static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacing(/(\d)[.,](\d{3})(?!\d)/) { "\($0.1)\($0.2)" }
            .matches(of: /\d+|\p{L}+/)
            .map { String($0.0) }
    }
}
