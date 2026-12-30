import SwiftData
import SwiftUI

struct CoffeeListView: View {
    @Binding var selection: Coffee?
    @Environment(\.modelContext) private var context
    @Query(sort: \Coffee.createdAt, order: .reverse) private var coffees: [Coffee]
    @State private var isAdding = false
    @State private var coffeeToDelete: Coffee?
    @State private var deleteFailed = false

    var body: some View {
        List(coffees, selection: $selection) { coffee in
            NavigationLink(value: coffee) {
                CoffeeRow(coffee: coffee)
            }
            .swipeActions {
                // No destructive role: the row must stay in place until the user confirms.
                Button("Delete", systemImage: "trash") { coffeeToDelete = coffee }
                    .tint(.red)
            }
        }
        .listStyle(.plain)
        .overlay {
            if coffees.isEmpty {
                ContentUnavailableView {
                    Label("No Coffees Yet", systemImage: "cup.and.saucer")
                } description: {
                    Text("Take a photo of a bag or type in the details yourself.")
                } actions: {
                    Button("Add Coffee") { isAdding = true }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .navigationTitle("Coffees")
        .toolbar {
            ToolbarItem(placement: .topBarPinnedTrailing) {
                Button("New Coffee", systemImage: "plus") { isAdding = true }
            }
        }
        .sheet(isPresented: $isAdding) { CoffeeFormView() }
        .alert(
            "Delete “\(coffeeToDelete?.name ?? "")”?",
            isPresented: Binding(get: { coffeeToDelete != nil }, set: { if !$0 { coffeeToDelete = nil } }),
            presenting: coffeeToDelete
        ) { coffee in
            Button("Delete", role: .destructive) { delete(coffee) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("The photo, notes and recipes will be deleted too.")
        }
        .alert("Couldn’t Delete Coffee", isPresented: $deleteFailed) {} message: {
            Text("Please try again.")
        }
    }

    private func delete(_ coffee: Coffee) {
        if selection == coffee { selection = nil }
        context.delete(coffee)
        do {
            try context.save()
        } catch {
            context.rollback()
            deleteFailed = true
        }
    }
}

private struct CoffeeRow: View {
    let coffee: Coffee

    var body: some View {
        HStack(spacing: 14) {
            thumbnail
                .frame(width: 48, height: 60)
                .clipShape(.rect(cornerRadius: 8))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(coffee.name)
                    .font(.headline)
                if !coffee.roaster.isEmpty {
                    Text(coffee.roaster)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(2)
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder private var thumbnail: some View {
        if let data = coffee.thumbnail, let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            ZStack {
                Color(.secondarySystemFill)
                Image(systemName: "cup.and.saucer")
                    .foregroundStyle(.secondary)
            }
        }
    }
}
