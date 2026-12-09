import SwiftUI
import UIKit

@main
struct CookingApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            Root()
        }
    }
}

private final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // iCloud sync subscribes to changes itself; it only needs the pushes that announce them.
        application.registerForRemoteNotifications()
        return true
    }
}

/// The recipe list, once the user's recipes are open.
private struct Root: View {
    @Environment(\.scenePhase) private var scenePhase
    /// The user's recipes, or why they couldn't be opened.
    @State private var library = Result { try RecipeLibrary() }

    var body: some View {
        switch library {
        case .success(let library):
            LibraryView()
                .environment(library)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { library.syncNow() }
                }
        case .failure(let error):
            ContentUnavailableView {
                Label("Kan de recepten niet openen", systemImage: "exclamationmark.triangle")
            } description: {
                Text(String(describing: error)).font(.system(.footnote, design: .monospaced)).textSelection(.enabled)
            }
        }
    }
}
