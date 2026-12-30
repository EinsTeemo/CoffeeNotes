import SwiftData
import SwiftUI

struct CoffeeDetailView: View {
    let coffee: Coffee
    @Environment(\.modelContext) private var context
    @State private var isEditing = false
    @State private var isAddingRecipe = false
    @State private var recipeToDelete: Recipe?
    @State private var deleteFailed = false

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 14) {
                    if let data = coffee.photo, let image = UIImage(data: data) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .clipShape(.rect(cornerRadius: 14))
                            .frame(maxWidth: .infinity, maxHeight: 280)
                            .accessibilityLabel("Photo of the bag")
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(coffee.name)
                            .font(.title.bold())
                            .accessibilityAddTraits(.isHeader)
                        if !coffee.roaster.isEmpty {
                            Text(coffee.roaster)
                                .font(.title3)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .textSelection(.enabled)
                }
                .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
                .listRowBackground(Color.clear)
            }
            Section {
                ValueRow("Farm/Producer", coffee.producer)
                ValueRow("Origin", coffee.origin)
                ValueRow("Processing", coffee.process)
                ValueRow("Altitude", coffee.altitude)
                tastingNotes
            }
            bagsSection
            recipesSection
            if !coffee.notes.isEmpty {
                Section("Notes") {
                    Text(coffee.notes)
                        .textSelection(.enabled)
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarPinnedTrailing) {
                Button("Edit", systemImage: "pencil") { isEditing = true }
            }
        }
        .sheet(isPresented: $isEditing) { CoffeeFormView(coffee: coffee) }
        .sheet(isPresented: $isAddingRecipe) { RecipeFormView(coffee: coffee) }
        .alert(
            "Delete “\(recipeToDelete?.title ?? "")” Recipe?",
            isPresented: Binding(get: { recipeToDelete != nil }, set: { if !$0 { recipeToDelete = nil } }),
            presenting: recipeToDelete
        ) { recipe in
            Button("Delete", role: .destructive) { delete(recipe) }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Couldn’t Delete Recipe", isPresented: $deleteFailed) {} message: {
            Text("Please try again.")
        }
    }

    @ViewBuilder private var tastingNotes: some View {
        let tags = TastingNotes.tags(in: coffee.tastingNotes)
        if tags.isEmpty {
            ValueRow("Tasting Notes", nil)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text("Tasting Notes")
                TagList(tags: tags)
            }
            .padding(.vertical, 2)
        }
    }

    private var bagsSection: some View {
        Section("Bags") {
            let bags = coffee.sortedBags
            ForEach(bags) { bag in
                ValueRow("Added \(bag.addedAt.formatted(date: .abbreviated, time: .omitted))", bag.size.map { "\($0) g" },
                         placeholder: "No size")
            }
            if bags.count > 1 {
                let grams = bags.compactMap(\.size).reduce(0, +)
                ValueRow("Total", grams > 0 ? "\(bags.count) bags · \(grams) g" : "\(bags.count) bags")
            }
        }
    }

    private var recipesSection: some View {
        Section("Recipes") {
            ForEach(recipes) { recipe in
                NavigationLink(value: recipe) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(recipe.title)
                            .font(.headline)
                        if !recipe.summary.isEmpty {
                            Text(recipe.summary)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                }
                .swipeActions {
                    Button("Delete", systemImage: "trash") { recipeToDelete = recipe }
                        .tint(.red)
                }
            }
            Button("Add Recipe", systemImage: "plus") { isAddingRecipe = true }
        }
    }

    private var recipes: [Recipe] {
        coffee.recipes.sorted { $0.createdAt < $1.createdAt }
    }

    private func delete(_ recipe: Recipe) {
        context.delete(recipe)
        do {
            try context.save()
        } catch {
            context.rollback()
            deleteFailed = true
        }
    }
}
