import Foundation

/// Finds captioned values such as "Process: Washed" without the on-device model.
/// Works for English and German labels, plus Spanish captions that are common on bags.
enum LabelParser {
    private static let captions: [(field: WritableKeyPath<BagDetails, String>, words: [String])] = [
        (\.roaster, ["roasted by", "roaster", "geröstet von", "rösterei"]),
        (\.producer, ["farm / producer", "farm/producer", "producer", "producers", "farm", "farmer", "washing station",
                      "produzent", "produzentin", "farmerin", "finca", "productor"]),
        (\.origin, ["origin", "country", "herkunft", "ursprung", "land", "origen"]),
        (\.process, ["processing", "process", "aufbereitung", "verarbeitung", "proceso"]),
        (\.tastingNotes, ["tasting notes", "flavour notes", "flavor notes", "cupping notes", "notes", "tastes like",
                          "geschmack", "geschmacksnoten", "aromen"]),
        (\.altitude, ["altitude", "elevation", "anbauhöhe", "höhe", "altura", "altitud"]),
    ]

    private static let ignoredCaptions = [
        "variety", "varietal", "varietät", "region", "harvest", "ernte",
        "roast date", "röstdatum", "net weight", "weight", "cup profile",
    ]

    static func parse(_ lines: [String]) -> BagDetails {
        var details = BagDetails()
        for (index, line) in lines.enumerated() {
            guard let (field, rest) = caption(in: line), details[keyPath: field].isEmpty else { continue }
            if !rest.isEmpty {
                details[keyPath: field] = rest
            } else if index + 1 < lines.count, !isCaption(lines[index + 1]) {
                details[keyPath: field] = lines[index + 1]
            }
        }
        let region = region(in: lines)
        if !region.isEmpty { details.origin = BagReader.joined([region, details.origin].filter { !$0.isEmpty }) }
        // An altitude is recognisable by its unit, even without a caption.
        if !details.altitude.contains(where: \.isNumber) {
            details.altitude = lines.lazy.compactMap(altitude).first ?? ""
        }
        details.bagSize = lines.lazy.compactMap(bagSize).first.map(String.init) ?? ""
        return details
    }

    /// Weight in grams, from "250 g", "200g" or "1 kg". Amounts of water in a brew guide don't count.
    static func bagSize(in line: String) -> Int? {
        guard !line.contains(/water|wasser|dose|dosis/.ignoresCase()) else { return nil }
        if let match = line.firstMatch(of: /(?:^|[^\d.,])(\d{2,4})\s?(?:g|gr|grams?|gramm)(?!\p{L})/.ignoresCase()),
           let grams = Int(match.1), (50...5000).contains(grams) {
            return grams
        }
        if let match = line.firstMatch(of: /(?:^|[^\d.,])(\d(?:[.,]\d{1,3})?)\s?kg(?!\p{L})/.ignoresCase()),
           let kilos = Double(match.1.replacing(",", with: ".")), kilos > 0 {
            return Int((kilos * 1000).rounded())
        }
        return nil
    }

    static func region(in lines: [String]) -> String {
        lines.lazy.compactMap { remainder(of: $0, after: "region") }.first { !$0.isEmpty } ?? ""
    }

    private static func caption(in line: String) -> (WritableKeyPath<BagDetails, String>, String)? {
        for (field, words) in captions {
            for word in words {
                if let rest = remainder(of: line, after: word) { return (field, rest) }
            }
        }
        return nil
    }

    /// Needs a separator or the end of the line after the caption, so that
    /// a name like "Farm Fresh" isn't mistaken for the farm.
    private static func remainder(of line: String, after caption: String) -> String? {
        guard let range = line.range(of: caption, options: [.caseInsensitive, .diacriticInsensitive, .anchored])
        else { return nil }
        let rest = line[range.upperBound...].trimmed
        if rest.isEmpty { return "" }
        guard let first = rest.first, ":|–—-".contains(first) else { return nil }
        return rest.dropFirst().trimmed
    }

    private static func isCaption(_ line: String) -> Bool {
        caption(in: line) != nil || ignoredCaptions.contains { remainder(of: line, after: $0) != nil }
    }

    static func altitude(in line: String) -> String? {
        let pattern = /\d[.,]?\d{3}(?:\s*(?:-|–|—|to|bis)\s*\d[.,]?\d{3})?\s*(?:m\.?\s?a\.?\s?s\.?\s?l\.?|m\.?\s?s\.?\s?n\.?\s?m\.?|m\s?ü\.?\s?\.?\s?[NM]\.?\s?[NM]?\.?|meters|metres|meter|m)(?!\p{L})/
            .ignoresCase()
        return line.firstMatch(of: pattern).map { String($0.0).trimmed }
    }
}

private extension Substring {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
