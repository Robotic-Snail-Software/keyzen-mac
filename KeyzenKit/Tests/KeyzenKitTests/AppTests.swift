import Testing
@testable import KeyzenApp
@testable import KeyzenKit

@Suite struct AppTests {
    @Test(arguments: [DeviceLayout.stickOnRight, .stickOnLeft])
    func layoutCoversEveryInputOnce(layout: DeviceLayout) throws {
        let ids = try ProfileTests.profiles(ProfileTests.packets())[0].inputs.map(\.id)
        #expect(Set(layout.placements.map(\.id)) == Set(ids))
        #expect(layout.placements.count == ids.count)
        var cells = Set<[Int]>()
        for p in layout.placements where p.id != DeviceLayout.stickClickID {
            for r in 0..<Int(p.span) { for c in 0..<Int(p.span) {
                #expect(cells.insert([Int(p.row) + r, Int(p.column) + c]).inserted)
                #expect(Int(p.row) + r < DeviceLayout.rows && Int(p.column) + c < DeviceLayout.columns)
            } }
        }
    }

    static func written(_ change: (inout [Profile]) -> Void) throws -> (before: [Profile], after: [Profile], bind: ButtonBind) {
        let before = try ProfileTests.profiles(ProfileTests.packets())
        var after = before
        guard case .button(var actions, let f, let d) = after[2].inputs[0].body else { throw ProfileError.incomplete }
        actions[0].type = 1
        actions[0].keys = [0xF068, 0, 0, 0]
        after[2].inputs[0].types = [1, 6, 6]
        after[2].inputs[0].body = .button(actions, featureDelay: f, doubleDelay: d)
        change(&after)
        let bind = ButtonBind(profile: 2, button: 1, press: .single, pinOne: 2, pinTwo: 255, action: ButtonAction(type: 1, keys: [0xF068]))
        return (before, after, bind)
    }

    @Test func acceptsExactlyTheRequestedChange() throws {
        let w = try Self.written { _ in }
        #expect(w.bind.explains(before: w.before, after: w.after))
        #expect(!w.bind.explains(before: w.before, after: w.before))
    }

    @Test func rejectsAnyOtherChange() throws {
        let other = try Self.written { $0[0].inputs[3].body = .raw }
        #expect(!other.bind.explains(before: other.before, after: other.after))
        let name = try Self.written { $0[1].name = "x" }
        #expect(!name.bind.explains(before: name.before, after: name.after))
    }
}
