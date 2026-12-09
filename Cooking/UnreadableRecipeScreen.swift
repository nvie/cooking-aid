import CookingCore
import SwiftUI
import UIKit

/// A recipe that can't be read, opened: why not, and its JSON, for debugging. A bug, never normal
/// use (a recipe from a newer format version isn't opened at all).
struct UnreadableRecipeScreen: View {
    let entry: LibraryEntry
    let error: RecipeError
    @State private var copied: Copied?

    private enum Copied { case error, json }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Label("Dit recept kan niet gelezen worden", systemImage: "xmark.octagon")
                    .font(.headline)
                    .foregroundStyle(.red)
                Text(error.description)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                HStack {
                    Button(copied == .error ? "Gekopieerd" : "Kopieer fout", systemImage: copied == .error ? "checkmark" : "doc.on.doc") {
                        UIPasteboard.general.string = error.description
                        copied = .error
                    }
                    Button(copied == .json ? "Gekopieerd" : "Kopieer JSON", systemImage: copied == .json ? "checkmark" : "curlybraces") {
                        UIPasteboard.general.string = entry.text
                        copied = .json
                    }
                }
                .buttonStyle(.bordered)
                Text(entry.text)
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
        }
        .navigationTitle(entry.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
