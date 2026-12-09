import CookingCore
import SwiftUI
import UIKit

/// Home: every imported recipe. Recipes come in by pasting the skill's JSON.
struct LibraryView: View {
    @Environment(RecipeLibrary.self) private var library
    @State private var path: [String] = []
    @State private var importError: String?

    var body: some View {
        NavigationStack(path: $path) {
            List {
                ForEach(library.recipes) { recipe in
                    NavigationLink(value: recipe.id) { RecipeRow(recipe: recipe) }
                        .contextMenu {
                            Button("Kopieer JSON", systemImage: "doc.on.doc") { UIPasteboard.general.string = recipe.json() }
                            Button("Verwijder", systemImage: "trash", role: .destructive) { library.delete(recipe) }
                        }
                }
                .onDelete { offsets in
                    for i in offsets { library.delete(library.recipes[i]) }
                }
                if !library.unreadable.isEmpty {
                    Section("Niet te lezen") {
                        ForEach(library.unreadable.sorted(by: { $0.key < $1.key }), id: \.key) { file, reason in
                            VStack(alignment: .leading) {
                                Text(file).font(.headline)
                                Text(reason).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .overlay {
                if library.recipes.isEmpty && library.unreadable.isEmpty {
                    ContentUnavailableView {
                        Label("Nog geen recepten", systemImage: "fork.knife")
                    } description: {
                        Text("Kopieer het recept dat de kooktimer-skill in Claude maakt, en plak het hier.")
                    } actions: {
                        PasteButton(payloadType: String.self, onPaste: paste)
                    }
                }
            }
            .navigationTitle("Recepten")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    PasteButton(payloadType: String.self, onPaste: paste)
                        .labelStyle(.titleAndIcon)
                }
            }
            .navigationDestination(for: String.self) { id in
                if let recipe = library.recipes.first(where: { $0.id == id }) {
                    CookView(recipe: recipe).id(recipe)
                } else {
                    ContentUnavailableView("Recept niet gevonden", systemImage: "questionmark")
                }
            }
            .alert("Kan dit recept niet importeren", isPresented: .constant(importError != nil)) {
                Button("OK") { importError = nil }
            } message: {
                Text(importError ?? "")
            }
        }
    }

    private func paste(_ strings: [String]) {
        guard let text = strings.first else { return }
        // PasteButton calls back off the main actor.
        Task { @MainActor in
            do throws(RecipeError) {
                let recipe = try library.importRecipe(text)
                path = [recipe.id]
            } catch {
                importError = error.description
            }
        }
    }
}

private struct RecipeRow: View {
    let recipe: Recipe

    var body: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(recipe.colors.band))
                .frame(width: 44, height: 44)
                .overlay { Text("\(Int(recipe.totalMinutes.rounded()))").font(.headline.monospacedDigit()).foregroundStyle(.white) }
            VStack(alignment: .leading, spacing: 2) {
                Text(recipe.title).font(.headline)
                if !recipe.subtitle.isEmpty {
                    Text(recipe.subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
                HStack(spacing: 6) {
                    ForEach(recipe.lanes) { Image(systemName: $0.icon.systemImage) }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
