import SwiftUI

/// The list beside the chosen coffee when iPhone Duo is unfolded, and one page at a time when it's folded.
/// What is open is kept here, so it stays open while the phone is folded or unfolded.
struct LibraryView: View {
    @State private var coffee: Coffee?
    @State private var openRecipes: [Recipe] = []
    @State private var columns = NavigationSplitViewVisibility.all

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            CoffeeListView(selection: $coffee)
        } detail: {
            NavigationStack(path: $openRecipes) {
                Group {
                    if let coffee {
                        CoffeeDetailView(coffee: coffee)
                            .id(coffee.persistentModelID)
                    } else {
                        ContentUnavailableView("Choose a Coffee", systemImage: "cup.and.saucer")
                    }
                }
                .navigationDestination(for: Recipe.self) { recipe in
                    RecipeDetailView(recipe: recipe)
                        .id(recipe.persistentModelID)
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .onChange(of: coffee) { openRecipes = [] }
        // Upright, the system hides the list. Turning back doesn't always bring it back by itself.
        .onGeometryChange(for: Bool.self) { $0.size.width > $0.size.height } action: { isWide in
            guard isWide else { return }
            Task {
                // Only once the turn is over, as the system may still hide it until then.
                try? await Task.sleep(for: .seconds(0.6))
                if openRecipes.isEmpty, columns != .all { withAnimation { columns = .all } }
            }
        }
        // A recipe gets the whole unfolded screen.
        .onChange(of: openRecipes.isEmpty) { _, isEmpty in
            withAnimation { columns = isEmpty ? .all : .detailOnly }
        }
    }
}
