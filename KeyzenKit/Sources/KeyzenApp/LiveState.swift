import KeyzenKit
import Observation

/// What is being pressed right now.
@MainActor @Observable
final class LiveState {
    struct Stick: Equatable { var x, y: Int }

    private(set) var pressed: Set<UInt8> = []
    private(set) var stick: Stick?

    func apply(_ event: DeviceEvent) {
        switch event {
        case .button(let id, true): pressed.insert(id)
        case .button(let id, false): pressed.remove(id)
        case .stick(let x, let y): stick = Stick(x: x, y: y)
        case .releasedAll: pressed = []
        }
    }

    func clear() {
        pressed = []
        stick = nil
    }
}
