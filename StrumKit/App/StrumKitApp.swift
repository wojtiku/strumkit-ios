import SwiftUI

@main
struct StrumKitApp: App {
    var body: some Scene {
        WindowGroup {
            TunerView()
                .tint(TunerTheme.label)
                // Dark always, whatever the system appearance: a product decision.
                .preferredColorScheme(.dark)
        }
    }
}
