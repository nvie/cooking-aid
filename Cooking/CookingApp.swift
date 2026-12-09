import SwiftUI

@main
struct CookingApp: App {
    @State private var library = RecipeLibrary()

    var body: some Scene {
        WindowGroup {
            LibraryView()
                .environment(library)
        }
    }
}
