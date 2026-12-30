import SwiftUI

/// The method, and what goes with it: the Switch's order, or the name of another method.
struct MethodFields: View {
    @Binding var draft: RecipeDraft

    var body: some View {
        Picker("Method", selection: $draft.method) {
            ForEach(BrewMethod.allCases) { Text($0.title).tag($0) }
        }
        if draft.method == .harioSwitch {
            Toggle("Water First, Then Grounds", isOn: $draft.waterFirst)
        }
        if draft.method == .other {
            CaptionedField(title: "Name of the Method", text: $draft.methodName)
        }
    }
}

/// The brewing steps and notes for the chosen method. Used when adding a recipe and on its page.
struct RecipeFields: View {
    @Binding var draft: RecipeDraft

    var body: some View {
        if draft.usesPours {
            Section("Bloom") {
                NumberRow(title: "Bloom Water", text: $draft.bloomWater, unit: "g", decimals: true)
                NumberRow(title: "Bloom Temperature", text: $draft.bloomTemperature, unit: "°C", decimals: true)
                NumberRow(title: "Bloom Duration", text: $draft.bloomDuration, unit: "s")
            }
            Section("Brew") {
                NumberRow(title: "Brew Temperature", text: $draft.brewTemperature, unit: "°C", decimals: true)
                NumberRow(title: "Number of Pours", text: $draft.pours)
                TimeRow(title: "Brew Time", time: $draft.brewTime)
            }
        }
        if draft.isWaterFirst {
            Section("Brew") {
                NumberRow(title: "Brew Temperature", text: $draft.brewTemperature, unit: "°C", decimals: true)
                TimeRow(title: "Switch Time", time: $draft.switchTime)
                TimeRow(title: "Total Brew Time", time: $draft.brewTime)
            }
        }
        if draft.method == .harioSwitch && !draft.waterFirst {
            Section("Switch Usage") {
                TextField("When you open and close the switch", text: $draft.switchUsage, axis: .vertical)
                    .lineLimit(2...)
                    .accessibilityLabel("Switch Usage")
            }
        }
        Section("Brew Notes") {
            TextField("Taste, what to change next time", text: $draft.notes, axis: .vertical)
                .lineLimit(3...)
                .accessibilityLabel("Brew Notes")
        }
    }
}
