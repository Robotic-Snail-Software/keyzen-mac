import SwiftUI

@main
struct KeyzenApp: App {
    @State private var model = KeyzenModel()

    var body: some Scene {
        Window("Keyzen", id: "main") {
            RootView(model: model).frame(minWidth: 760, minHeight: 480)
        }
    }
}
