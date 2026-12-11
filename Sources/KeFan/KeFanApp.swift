import SwiftUI
struct KeFanApp: App {
    @StateObject private var state = KeFanState()
    @StateObject private var settings = KeFanPresetWindow()

    var body: some Scene {
        MenuBarExtra {
            KeFanMenuView(state: state) { settings.present(state: state) }
        } label: {
            Image(systemName: "fanblades")
                .accessibilityLabel("KeFan")
        }
        .menuBarExtraStyle(.window)
        .windowResizability(.contentSize)
    }

}
