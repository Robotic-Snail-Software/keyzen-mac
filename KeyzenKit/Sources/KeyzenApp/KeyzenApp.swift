import SwiftUI

@main
struct KeyzenApp: App {
    @State private var model = KeyzenModel()
    @State private var library = ProfileLibrary()

    var body: some Scene {
        Window("Keyzen", id: "main") {
            RootView(model: model, library: library).frame(minWidth: 760, minHeight: 480)
        }
    }
}
