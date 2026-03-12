import SwiftUI

@main
struct RecognitionApp: App {
    var body: some Scene {
        WindowGroup {
            MembraneContainerView()
                .ignoresSafeArea()
                .preferredColorScheme(.dark)
                .persistentSystemOverlays(.hidden)
        }
    }
}
