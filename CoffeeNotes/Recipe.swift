import Foundation
import SwiftData

enum BrewMethod: String, CaseIterable, Identifiable {
    case v60, harioSwitch, fellowAiden, other

    var id: Self { self }

    var title: String {
        switch self {
        case .v60: "V60"
        case .harioSwitch: "Hario Switch"
        case .fellowAiden: "Fellow Aiden"
        case .other: "Other"
        }
    }
}

/// One way of brewing a coffee. Amounts are stored as numbers so they can be used for statistics later.
@Model
final class Recipe {
    /// Raw value of `BrewMethod`.
    var methodID: String = BrewMethod.v60.rawValue
    var waterFirst: Bool = false
    /// Grams
    var coffeeDose: Double?
    /// Grams, including the bloom
    var totalWater: Double?
    /// Text, because every grinder counts differently: "24 clicks", "6.2", "medium-fine".
    var grindSize: String = ""
    /// Grams
    var bloomWater: Double?
    /// Degrees Celsius
    var bloomTemperature: Double?
    /// Seconds
    var bloomDuration: Int?
    /// Degrees Celsius
    var brewTemperature: Double?
    var pours: Int?
    /// Seconds
    var switchTime: Int?
    /// Seconds
    var brewTime: Int?
    var switchUsage: String = ""
    var profileName: String = ""
    var methodName: String = ""
    var notes: String = ""
    var createdAt: Date = Date.now
    var coffee: Coffee?

    init(draft: RecipeDraft) {
        createdAt = .now
        apply(draft)
    }

    var method: BrewMethod { BrewMethod(rawValue: methodID) ?? .other }

    var title: String {
        method == .other && !methodName.isEmpty ? methodName : method.title
    }

    var ratio: String? { Entry.ratio(coffee: coffeeDose, water: totalWater) }

    /// Saves only what belongs to the chosen method, so nothing hidden is left behind.
    func apply(_ draft: RecipeDraft) {
        let draft = draft.withoutHiddenFields
        methodID = draft.method.rawValue
        waterFirst = draft.waterFirst
        coffeeDose = Entry.decimal(draft.coffeeDose)
        totalWater = Entry.decimal(draft.totalWater)
        grindSize = draft.grindSize.trimmed
        bloomWater = Entry.decimal(draft.bloomWater)
        bloomTemperature = Entry.decimal(draft.bloomTemperature)
        bloomDuration = Entry.whole(draft.bloomDuration)
        brewTemperature = Entry.decimal(draft.brewTemperature)
        pours = Entry.whole(draft.pours)
        switchTime = draft.switchTime.seconds
        brewTime = draft.brewTime.seconds
        switchUsage = draft.switchUsage.trimmed
        profileName = draft.profileName.trimmed
        methodName = draft.methodName.trimmed
        notes = draft.notes.trimmed
    }

    var draft: RecipeDraft {
        RecipeDraft(
            method: method,
            waterFirst: waterFirst,
            coffeeDose: Entry.text(coffeeDose),
            totalWater: Entry.text(totalWater),
            grindSize: grindSize,
            bloomWater: Entry.text(bloomWater),
            bloomTemperature: Entry.text(bloomTemperature),
            bloomDuration: bloomDuration.map(String.init) ?? "",
            brewTemperature: Entry.text(brewTemperature),
            pours: pours.map(String.init) ?? "",
            switchTime: TimeEntry(seconds: switchTime),
            brewTime: TimeEntry(seconds: brewTime),
            switchUsage: switchUsage,
            profileName: profileName,
            methodName: methodName,
            notes: notes
        )
    }

    /// A short line for the coffee's page, such as "18 g · 1:16.7 · 93 °C · 3 pours · 2:45".
    var summary: String {
        var parts: [String] = []
        if waterFirst { parts.append("Water first") }
        if !profileName.isEmpty { parts.append(profileName) }
        if let coffeeDose { parts.append("\(Entry.text(coffeeDose)) g") }
        if let ratio { parts.append(ratio) }
        if let brewTemperature { parts.append("\(Entry.text(brewTemperature)) °C") }
        if let pours { parts.append(pours == 1 ? "1 pour" : "\(pours) pours") }
        if let brewTime { parts.append(Entry.time(brewTime)) }
        return parts.isEmpty ? notes : parts.joined(separator: " · ")
    }
}

/// What is typed in the recipe form. Kept as text until it is saved.
struct RecipeDraft: Equatable {
    var method = BrewMethod.v60
    var waterFirst = false
    var coffeeDose = ""
    var totalWater = ""
    var grindSize = ""
    var bloomWater = ""
    var bloomTemperature = ""
    var bloomDuration = ""
    var brewTemperature = ""
    var pours = ""
    var switchTime = TimeEntry()
    var brewTime = TimeEntry()
    var switchUsage = ""
    var profileName = ""
    var methodName = ""
    var notes = ""

    var ratio: String? { Entry.ratio(coffee: Entry.decimal(coffeeDose), water: Entry.decimal(totalWater)) }

    var isWaterFirst: Bool { method == .harioSwitch && waterFirst }
    /// V60, and the Switch when it is used like a V60.
    var usesPours: Bool { method == .v60 || (method == .harioSwitch && !waterFirst) }

    var withoutHiddenFields: RecipeDraft {
        var result = RecipeDraft(method: method, waterFirst: isWaterFirst, coffeeDose: coffeeDose,
                                 totalWater: totalWater, grindSize: grindSize, notes: notes)
        if usesPours {
            result.bloomWater = bloomWater
            result.bloomTemperature = bloomTemperature
            result.bloomDuration = bloomDuration
            result.pours = pours
        }
        if usesPours || isWaterFirst {
            result.brewTemperature = brewTemperature
            result.brewTime = brewTime
        }
        if isWaterFirst { result.switchTime = switchTime }
        if method == .harioSwitch && !waterFirst { result.switchUsage = switchUsage }
        if method == .fellowAiden { result.profileName = profileName }
        if method == .other { result.methodName = methodName }
        return result
    }

    var canSave: Bool {
        if method == .other { return !methodName.trimmed.isEmpty }
        return withoutHiddenFields != RecipeDraft(method: method, waterFirst: isWaterFirst)
    }
}

/// Minutes and seconds as typed.
struct TimeEntry: Equatable {
    var minutes = ""
    var secondsPart = ""

    init() {}

    init(seconds: Int?) {
        guard let seconds else { return }
        minutes = String(seconds / 60)
        secondsPart = String(format: "%02d", seconds % 60)
    }

    var seconds: Int? {
        let minutes = Entry.whole(minutes), rest = Entry.whole(secondsPart)
        guard minutes != nil || rest != nil else { return nil }
        return (minutes ?? 0) * 60 + (rest ?? 0)
    }
}

/// Converts between typed text and numbers.
enum Entry {
    static func whole(_ text: String) -> Int? { Int(text.trimmed) }

    /// Accepts both 92.5 and 92,5, whatever the phone's region is.
    static func decimal(_ text: String) -> Double? {
        Double(text.trimmed.replacing(",", with: "."))
    }

    static func text(_ value: Double?) -> String {
        value?.formatted(.number.grouping(.never).precision(.fractionLength(0...2))) ?? ""
    }

    /// 18 g of coffee and 300 g of water is "1:16.7".
    static func ratio(coffee: Double?, water: Double?) -> String? {
        guard let coffee, let water, coffee > 0, water > 0 else { return nil }
        return "1:" + (water / coffee).formatted(.number.grouping(.never).precision(.fractionLength(0...1)))
    }

    static func time(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    /// Keeps at most four digits and, if allowed, one decimal separator.
    static func filtered(_ text: String, decimals: Bool) -> String {
        var result = "", hasSeparator = false
        for character in text {
            if character.isASCII, character.isNumber {
                result.append(character)
            } else if decimals, !hasSeparator, ".,".contains(character) {
                hasSeparator = true
                result.append(character)
            }
        }
        return String(result.prefix(decimals ? 6 : 4))
    }
}
