import SwiftUI

@main
struct LightmeterApp: App {
    var body: some Scene {
        WindowGroup {
            MeterView()
                .preferredColorScheme(.dark)
        }
    }
}
