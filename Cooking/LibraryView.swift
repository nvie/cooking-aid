import CookingCore
import SwiftUI
import UIKit

/// Home: every imported recipe, the one being cooked at the top. Recipes come in by pasting the
/// skill's JSON.
struct LibraryView: View {
    @Environment(RecipeLibrary.self) private var library
    @Environment(Kitchen.self) private var kitchen
    @State private var path: [String] = []
    @State private var importError: String?
    /// A recipe that asks before it opens (`DevBuild.asksBeforeOpening`), while it asks.
    @State private var guarding: LibraryEntry?

    private var cooking: LibraryEntry? {
        library.entries.first { $0.recipe.flatMap(kitchen.unfinished) != nil }
    }

    var body: some View {
        let cooking = cooking
        let others = library.entries.filter { $0.id != cooking?.id }
        NavigationStack(path: $path) {
            List {
                if let cooking {
                    Section("Nu aan het koken") { rows([cooking]) }
                    if !others.isEmpty {
                        Section("Andere recepten") { rows(others) }
                    }
                } else {
                    rows(others)
                }
            }
            .animation(.default, value: cooking?.id)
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
            .toolbar {
                if let label = DevBuild.versionLabel {
                    ToolbarItem(placement: .topBarLeading) {
                        Text(verbatim: label).font(.caption.monospaced()).foregroundStyle(.secondary)
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
                ToolbarItem(placement: .primaryAction) {
                    PasteButton(payloadType: String.self, onPaste: paste)
                        .labelStyle(.titleAndIcon)
                }
            }
            .navigationDestination(for: String.self) { id in
                if let entry = library.entry(id) {
                    switch entry.content {
                    case .recipe(let recipe):
                        CookView(recipe: recipe, kitchen: kitchen).id(recipe)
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

    private func rows(_ entries: [LibraryEntry]) -> some View {
        ForEach(entries) { entry in
            row(entry)
                .contextMenu {
                    Button("Kopieer JSON", systemImage: "doc.on.doc") { UIPasteboard.general.string = entry.text }
                    Button("Verwijder", systemImage: "trash", role: .destructive) { library.delete(entry.id) }
                }
        }
        .onDelete { offsets in
            for id in offsets.map({ entries[$0].id }) { library.delete(id) }
        }
    }

    @ViewBuilder
    private func row(_ entry: LibraryEntry) -> some View {
        switch entry.content {
        case .recipe(let recipe):
            if DevBuild.asksBeforeOpening(entry) {
                Button { guarding = entry } label: { RecipeRow(recipe: recipe, entry: entry) }
                    .foregroundStyle(.primary)
            } else {
                NavigationLink(value: entry.id) { RecipeRow(recipe: recipe, entry: entry) }
            }
        case .unreadable:
            NavigationLink(value: entry.id) {
                UnreadableRow(entry: entry, systemImage: "xmark", reason: "Kan niet gelezen worden")
            }
        case .needsNewerApp(let version):
            // Can't be opened at all; only deleted.
            UnreadableRow(entry: entry, systemImage: "questionmark",
                          reason: "Vraagt om een nieuwere versie van de app (formaat \(version))")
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
    let entry: LibraryEntry
    @Environment(Kitchen.self) private var kitchen

    var body: some View {
        let cooking = kitchen.unfinished(recipe)
        let subtitle = cooking?.status(total: recipe.totalSeconds) ?? recipe.subtitle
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
                if !subtitle.isEmpty {
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
                HStack(spacing: 6) {
                    ForEach(recipe.lanes) { Image(systemName: $0.icon.systemImage) }
                    FormatVersion(entry: entry).padding(.leading, 4)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if let cooking {
                TimeLeft(recipe: recipe, playback: cooking)
            } else {
                CopyJSONButton(text: entry.text)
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

/// Counts down to when a recipe being cooked is ready.
private struct TimeLeft: View {
    @Environment(Kitchen.self) private var kitchen
    let recipe: Recipe
    let playback: Playback

    var body: some View {
        Text(clock(recipe.totalSeconds - kitchen.elapsed(playback, in: recipe)))
            .timer(size: 34)
            .foregroundStyle(recipe.colors.color(.heat))
            .fixedSize()
    }
}

/// A recipe that can't be read: a cross (a bug), or a question mark (from a newer format version).
private struct UnreadableRow: View {
    let entry: LibraryEntry
    let systemImage: String
    let reason: String

    var body: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 11)
                .fill(Color(.tertiarySystemFill))
                .frame(width: 56, height: 56)
                .overlay { Image(systemName: systemImage).font(.headline).foregroundStyle(.secondary) }
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title).font(.headline).foregroundStyle(.secondary)
                Text(reason).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                FormatVersion(entry: entry).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            CopyJSONButton(text: entry.text)
        }
        .padding(.vertical, 4)
    }
}


/// The format version a recipe is stored in ("v2"). In a dev build, one that doesn't read here says
/// why (`DevBuild.versions(of:)`: "v3 > v2").
private struct FormatVersion: View {
    let entry: LibraryEntry

    var body: some View {
        if let text = DevBuild.versions(of: entry) ?? entry.storedVersion.map({ "v\($0)" }) {
            Text(verbatim: text).monospaced()
        }
    }
}

/// Copies a recipe's JSON, exactly as stored, to edit it elsewhere and paste it back in.
private struct CopyJSONButton: View {
    let text: String
    @State private var copied = false

    var body: some View {
        Button("Kopieer JSON", systemImage: copied ? "checkmark" : "doc.on.doc") {
            UIPasteboard.general.string = text
            copied = true
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                copied = false
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .contentTransition(.symbolEffect(.replace))
        .frame(minWidth: 44, minHeight: 44)
    }
}
