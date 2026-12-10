import CookingCore
import SwiftUI
import UIKit

/// Home: every imported recipe. Recipes come in by pasting the skill's JSON.
struct LibraryView: View {
    @Environment(RecipeLibrary.self) private var library
    @State private var path: [String] = []
    @State private var importError: String?
    /// A recipe that asks before it opens (`DevBuild.asksBeforeOpening`), while it asks.
    @State private var guarding: LibraryEntry?

    var body: some View {
        NavigationStack(path: $path) {
            List {
                ForEach(library.entries) { entry in
                    row(entry)
                        .contextMenu {
                            Button("Kopieer JSON", systemImage: "doc.on.doc") { UIPasteboard.general.string = entry.text }
                            Button("Verwijder", systemImage: "trash", role: .destructive) { library.delete(entry.id) }
                        }
                }
                .onDelete { offsets in
                    for id in offsets.map({ library.entries[$0].id }) { library.delete(id) }
                }
            }
            .overlay {
                if library.entries.isEmpty {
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
            .navigationSubtitle(DevBuild.versionLabel.map { Text(verbatim: $0) } ?? Text(verbatim: ""))
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    PasteButton(payloadType: String.self, onPaste: paste)
                        .labelStyle(.titleAndIcon)
                }
            }
            .navigationDestination(for: String.self) { id in
                if let entry = library.entry(id) {
                    switch entry.content {
                    case .recipe(let recipe):
                        CookView(recipe: recipe).id(recipe)
                    case .unreadable(let error):
                        UnreadableRecipeScreen(entry: entry, error: error)
                    case .needsNewerApp:
                        // Its row has no link, but a recipe already open can be replaced by sync.
                        ContentUnavailableView("Vraagt om een nieuwere versie van de app", systemImage: "questionmark")
                    }
                } else {
                    ContentUnavailableView("Recept niet gevonden", systemImage: "questionmark")
                }
            }
            .confirmationDialog(Text(verbatim: "Open a copy?"), isPresented: Binding(get: { guarding != nil }, set: { if !$0 { guarding = nil } }),
                                titleVisibility: .visible, presenting: guarding) { entry in
                Button {
                    if let recipe = entry.recipe, let copy = library.duplicateInThisVersion(recipe, titled: DevBuild.copyTitle(of: recipe.title)) {
                        path.append(copy)
                    }
                } label: { Text(verbatim: "Open a Copy") }
                Button { path.append(entry.id) } label: { Text(verbatim: "Open Anyway") }
                Button(role: .cancel) {} label: { Text(verbatim: "Cancel") }
            } message: { entry in
                Text(verbatim: "TestFlight reads this recipe (format version \(entry.storedVersion ?? 0)). Changed in this dev build, it's saved as version \(Recipe.formatVersion), which TestFlight can't read. A copy keeps it safe.")
            }
            .alert("Kan dit recept niet importeren", isPresented: .constant(importError != nil)) {
                Button("OK") { importError = nil }
            } message: {
                Text(importError ?? "")
            }
            .alert("Er ging iets mis", isPresented: .constant(library.failure != nil)) {
                Button("OK") { library.dismissFailure() }
            } message: {
                Text(library.failure ?? "")
            }
        }
    }

    @ViewBuilder
    private func row(_ entry: LibraryEntry) -> some View {
        switch entry.content {
        case .recipe(let recipe):
            if DevBuild.asksBeforeOpening(entry) {
                Button { guarding = entry } label: { RecipeRow(recipe: recipe) }
                    .foregroundStyle(.primary)
            } else {
                NavigationLink(value: entry.id) { RecipeRow(recipe: recipe) }
            }
        case .unreadable:
            NavigationLink(value: entry.id) {
                UnreadableRow(title: entry.title, systemImage: "xmark", reason: "Kan niet gelezen worden", versions: DevBuild.versions(of: entry))
            }
        case .needsNewerApp(let version):
            // Can't be opened at all; only deleted.
            UnreadableRow(title: entry.title, systemImage: "questionmark",
                          reason: "Vraagt om een nieuwere versie van de app (formaat \(version))", versions: DevBuild.versions(of: entry))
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
            RoundedRectangle(cornerRadius: 11)
                .fill(Color(recipe.colors.band))
                .frame(width: 56, height: 56)
                .overlay {
                    let (big, small) = Self.length(Int(recipe.totalMinutes.rounded()))
                    VStack(spacing: -2) {
                        Text(big).font(.headline.monospacedDigit())
                        if !small.isEmpty {
                            Text(small).font(.caption2.weight(.semibold).monospacedDigit()).opacity(0.75)
                        }
                    }
                    .foregroundStyle(.white)
                }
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

    /// How long the recipe takes, on two lines: `45` over `min`, or from an hour on `2u` over `34m`.
    private static func length(_ minutes: Int) -> (String, String) {
        guard minutes >= 60 else { return ("\(minutes)", "min") }
        let rest = minutes % 60
        return ("\(minutes / 60)u", rest == 0 ? "" : "\(rest)m")
    }
}

/// A recipe that can't be read: a cross (a bug), or a question mark (from a newer format version).
private struct UnreadableRow: View {
    let title: String
    let systemImage: String
    let reason: String
    /// The format versions involved, in a dev build (`DevBuild.versions(of:)`).
    let versions: String?

    var body: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 11)
                .fill(Color(.tertiarySystemFill))
                .frame(width: 56, height: 56)
                .overlay { Image(systemName: systemImage).font(.headline).foregroundStyle(.secondary) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).foregroundStyle(.secondary)
                Text(reason).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                if let versions {
                    Text(verbatim: versions).font(.caption.monospaced()).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

