import SwiftUI
import UIKit

@main
struct CookingApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    /// The user's recipes and the one being cooked, shared by every window; or why the recipes
    /// couldn't be opened.
    @State private var kitchen = Result { Kitchen(library: try RecipeLibrary()) }

    var body: some Scene {
        WindowGroup {
            Root(kitchen: kitchen)
        }
        .onChange(of: scenePhase) { _, phase in
            guard let kitchen = try? kitchen.get() else { return }
            if phase == .active {
                kitchen.start()
                kitchen.library.syncNow()
            } else {
                kitchen.stop()
            }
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
    let kitchen: Result<Kitchen, any Error>

    var body: some View {
        switch kitchen {
        case .success(let kitchen):
            LibraryView()
                .environment(kitchen.library)
                .environment(kitchen)
        case .failure(let error):
            ContentUnavailableView {
                Label("Kan de recepten niet openen", systemImage: "exclamationmark.triangle")
            } description: {
                Text(String(describing: error)).font(.system(.footnote, design: .monospaced)).textSelection(.enabled)
            }
        }
    }
}
