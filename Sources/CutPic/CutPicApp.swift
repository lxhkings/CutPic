import SwiftUI

@main
struct CutPicApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1000, height: 700)
    }
}
