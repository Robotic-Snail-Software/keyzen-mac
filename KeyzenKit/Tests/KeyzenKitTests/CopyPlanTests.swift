import Testing
@testable import KeyzenKit

@Suite struct CopyPlanTests {
    static func profiles() throws -> [Profile] { try ProfileTests.profiles(ProfileTests.packets()) }

    @Test func copyingToItselfDoesNothing() throws {
        for p in try Self.profiles() {
            #expect(CopyPlan(from: p, onto: p).edits.isEmpty)
            #expect(CopyPlan(from: p, onto: p, exact: true).edits.isEmpty)
        }
    }

    @Test func copyAndPutBack() throws {
        let all = try Self.profiles()
        let plan = CopyPlan(from: all[0], onto: all[2])
        #expect(plan.cleared.isEmpty && plan.edits.allSatisfy { $0.profile == 2 })
        let copied = try #require(CopyPlan.expected(all, after: plan.edits))
        #expect(copied[0] == all[0] && copied[1] == all[1])
        #expect(CopyPlan(from: all[0], onto: copied[2]).edits.isEmpty)
        let back = CopyPlan(from: all[2], onto: copied[2], exact: true)
        #expect(CopyPlan.matches(try #require(CopyPlan.expected(copied, after: back.edits)), all))
    }

    @Test func clearsAndReportsUnsupportedBindings() throws {
        let all = try Self.profiles()
        var source = all[0]
        source.inputs[0].body = .button([ButtonAction(type: 16, keys: [1, 0, 0, 0], metas: [0, 0, 0]), ButtonAction(type: 11), ButtonAction(type: 24)], featureDelay: 500, doubleDelay: 150)
        let plan = CopyPlan(from: source, onto: all[0])
        #expect(plan.cleared == [1])
        #expect(plan.edits.count == 1)
        #expect((plan.edits[0] as? ButtonBind)?.action.type == InputType.disabled.rawValue)
    }

    @Test func longNamesAreShortened() throws {
        let all = try Self.profiles()
        var source = all[0]
        source.name = "Ünïcode and a very long profile name"
        let rename = try #require(CopyPlan(from: source, onto: all[2]).edits.first as? RenameEdit)
        #expect(rename.name.utf8.count <= RenameEdit.maximumLength)
    }
}
