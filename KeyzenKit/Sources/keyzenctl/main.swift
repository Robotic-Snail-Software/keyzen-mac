import Foundation
import KeyzenKit

// Read-only diagnostics: `keyzenctl` prints the firmware version, `keyzenctl profiles` dumps onboard profiles.
func keys(_ codes: [UInt16]) -> String { codes.compactMap(KeyCode.name).joined(separator: "+") }

/// Exercises every press type on Profile #3, button 1, checking each change, then restores it.
func writeTest(_ device: KeyzenDevice) throws {
    let slot: UInt8 = 2, button: UInt8 = 1
    let baseline = try device.readProfiles()
    guard let profile = baseline.first(where: { $0.index == slot }), profile.name == "Profile #3",
          let input = profile.inputs.first(where: { $0.id == button }), input.types == [6, 6, 6],
          case .button(let original, let feature, let double) = input.body
    else { print("precondition failed, nothing written"); return }

    func make(_ press: ButtonBind.Press, _ action: ButtonAction) -> ButtonBind {
        var b = ButtonBind(profile: slot, button: button, press: press, pinOne: input.pinOne, pinTwo: input.pinTwo, action: action)
        b.featureDelay = feature
        b.doubleDelay = double
        return b
    }
    func key(_ code: UInt16, _ edit: (inout ButtonAction) -> Void = { _ in }) -> ButtonAction {
        var a = ButtonAction(type: 1, keys: [code]); edit(&a); return a
    }
    var slow = make(.long, key(0xF069)); slow.featureDelay = 650
    var quick = make(.double, key(0xF06A)); quick.doubleDelay = 275
    let steps: [(String, ButtonBind)] = [
        ("long press", make(.long, key(0xF069))),
        ("long press, delay 650", slow),
        ("double press", make(.double, key(0xF06A))),
        ("double press, delay 275", quick),
        ("single with hold 291 ms", make(.single, key(0xF068) { $0.isHold = true; $0.holdTime = 291 })),
        ("single with turbo 77", make(.single, key(0xF068) { $0.isTurbo = true; $0.turboInterval = 77 })),
        ("long with hold 300", make(.long, key(0xF069) { $0.isHold = true; $0.holdTime = 300 })),
        ("double with turbo 50", make(.double, key(0xF06A) { $0.isTurbo = true; $0.turboInterval = 50 })),
        ("long cleared (none)", make(.long, ButtonAction(type: 11))),
    ]
    var current = baseline
    do {
        for (name, bind) in steps {
            try device.send(.buttonBind, payload: bind.payload)
            let acked = device.collect(for: 0.6).contains { $0.messageType == .buttonBind }
            let after = try device.readProfiles()
            let ok = bind.explains(before: current, after: after)
            print(ok ? "PASS" : "FAIL", name, acked ? "" : "(no reply)")
            if !ok, let x = after.first(where: { $0.index == slot })?.inputs.first(where: { $0.id == button }) {
                print("   now", x.bytes.map { String($0, radix: 16) }.joined(separator: " "))
            }
            current = after
            if !ok { break }
        }
    } catch { print("stopped: \(error)") }
    for (i, press) in [ButtonBind.Press.single, .long, .double].enumerated() {
        try device.send(.buttonBind, payload: make(press, original[i]).payload)
        _ = device.collect(for: 0.6)
    }
    print(try device.readProfiles() == baseline ? "RESTORED EXACTLY" : "NOT RESTORED")
}

/// Exercises rename, lighting and stick edits on Profile #3, checking each change, then restores them.
func editTest(_ device: KeyzenDevice) throws {
    let slot: UInt8 = 2
    let baseline = try device.readProfiles()
    guard let profile = baseline.first(where: { $0.index == slot }), profile.name == "Profile #3", let settings = profile.settings,
          let input = profile.inputs.first(where: { $0.id == 24 }), case .stick(let stick) = input.body,
          let rename = RenameEdit(profile: slot, name: "Edit Test"), let restoreName = RenameEdit(profile: slot, name: profile.name)
    else { print("precondition failed, nothing written"); return }

    var light = LightingEdit(profile: slot, settings: settings)
    light.colors = [RGB(r: 10, g: 20, b: 30), RGB(r: 200, g: 0, b: 1), RGB(r: 255, g: 254, b: 253)]
    light.isOn = [true, false, true]
    light.effect = 12
    light.brightness = 33
    var keys = StickKeysEdit(profile: slot, type: input.types[0], settings: stick)
    keys.settings.angle = -20
    keys.settings.leftKeys = [[0xF068, 0, 0], [0xE002, 0xF069, 0], [0xF06A, 0, 0], [0xF06B, 0, 0]]
    keys.settings.rightKeys[0] = [0xF052, 0, 0]
    keys.settings.leftDiagonals[3] = [0xF06C, 0, 0]
    keys.settings.rightDiagonals[0] = [0xF06D, 0, 0]
    var options = StickOptionsEdit(profile: slot, settings: stick)
    options.settings.verticalCone = 40
    options.settings.horizontalCone = 35
    options.settings.isEightDirectional = true
    options.settings.mouseSensitivity = 6
    options.settings.isSmoothing = true
    options.settings.triggerMagnitude = 5
    options.settings.isCombined = true
    options.settings.combinedMagnitude = 7
    options.settings.isHoldTrigger = true
    options.settings.holdMagnitude = 8
    options.settings.holdKeys = [0xF06E, 0, 0]
    options.settings.isAngleLock = true
    options.settings.lockZoneAngle = 60
    options.settings.lockZoneSize = 25
    options.settings.invertX = true
    options.settings.invertY = true

    let steps: [(String, any OnboardEdit, any OnboardEdit)] = [
        ("rename", rename, restoreName),
        ("lighting", light, LightingEdit(profile: slot, settings: settings)),
        ("stick keys", keys, StickKeysEdit(profile: slot, type: input.types[0], settings: stick)),
        ("stick options", options, StickOptionsEdit(profile: slot, settings: stick)),
    ]
    func send(_ edit: any OnboardEdit) throws -> [Profile] {
        try device.send(edit.message.type, payload: edit.message.payload)
        _ = device.collect(for: 0.8)
        return try device.readProfiles()
    }
    for (name, edit, restore) in steps {
        do {
            let after = try send(edit)
            let ok = edit.explains(before: baseline, after: after)
            print(ok ? "PASS" : "FAIL", name)
            if !ok, let p = after.first(where: { $0.index == slot }) {
                var expected = profile
                _ = edit.apply(to: &expected)
                print("   name", p.name, "| settings equal", p.settings == expected.settings)
                if case .stick(let s)? = p.inputs.first(where: { $0.id == 24 })?.body { print("   stick", s) }
                if let x = after.first(where: { $0.index != slot }), x != baseline.first(where: { $0.index == x.index }) { print("   OTHER PROFILE CHANGED", x.index) }
            }
        } catch { print("ERROR", name, error) }
        let restored = try send(restore) == baseline
        print("  ", restored ? "restored" : "NOT RESTORED")
        if !restored { return }
    }
}

/// Copies a profile file onto Profile #3, checks it, tries other binding types, then puts Profile #3 back.
func copyTest(_ device: KeyzenDevice, _ path: String) throws {
    let baseline = try device.readProfiles()
    guard let target = baseline.first(where: { $0.index == 2 }), target.name == "Profile #3",
          let document = try AzeronFile.read(Data(contentsOf: URL(fileURLWithPath: path))).first,
          let stickInput = target.inputs.first(where: { $0.id == 24 }), case .stick(let stick) = stickInput.body
    else { print("precondition failed, nothing written"); return }

    func show(_ outcome: EditSession.Outcome) -> [Profile] {
        switch outcome {
        case .verified(let p): print("  VERIFIED"); return p
        case .restored(let p): print("  mismatch, put back"); return p
        case .failed(let p): print("  MISMATCH, NOT PUT BACK"); return p
        }
    }
    var current = baseline
    do {
        let plan = CopyPlan(from: AzeronFile.profile(from: document), onto: target)
        print("copy \(document.name): \(plan.edits.count) edits, cleared \(plan.cleared)")
        let start = Date()
        current = show(try EditSession.run(plan.edits, expecting: current, on: device))
        print("  took \(Int(Date().timeIntervalSince(start))) s")
        for (type, value) in [(InputType.mouseButton, UInt16(1)), (.xinputButton, 3), (.directInput, 5), (.directInputDpad, 1)] {
            guard let i = target.inputs.first(where: { $0.id == 1 }) else { break }
            let bind = ButtonBind(profile: 2, button: 1, press: .single, pinOne: i.pinOne, pinTwo: i.pinTwo, action: ButtonAction(type: type.rawValue, keys: [value]))
            print("type \(type)")
            current = show(try EditSession.run([bind], expecting: current, on: device))
        }
        for type in [InputType.analogJoystick, .xinputJoystick, .xinputJoystickAndKeys] {
            print("stick \(type)")
            current = show(try EditSession.run([StickKeysEdit(profile: 2, type: type.rawValue, settings: stick)], expecting: current, on: device))
        }
    } catch { print("stopped:", error) }
    let now = try device.readProfiles()
    guard let p = now.first(where: { $0.index == 2 }) else { print("NOT RESTORED"); return }
    let back = CopyPlan(from: target, onto: p, exact: true)
    print("restore: \(back.edits.count) edits")
    _ = show(try EditSession.run(back.edits, expecting: now, on: device))
    print(try device.readProfiles() == baseline ? "RESTORED EXACTLY" : "NOT RESTORED")
}

do {
    let device = try KeyzenDevice()
    if CommandLine.arguments.dropFirst().first == "copy-test", CommandLine.arguments.count == 3 {
        try copyTest(device, CommandLine.arguments[2])
    } else if CommandLine.arguments.dropFirst().first == "edit-test" {
        try editTest(device)
    } else if CommandLine.arguments.dropFirst().first == "write-test" {
        try writeTest(device)
    } else if CommandLine.arguments.dropFirst().first == "profiles" {
        for profile in try device.readProfiles() {
            print("[\(profile.index)] \(profile.name) (\(profile.inputs.count) inputs)")
            for input in profile.inputs {
                switch input.body {
                case .button(let actions, _, _):
                    let text = actions.filter { $0.inputType != InputType.none }
                        .map { "\($0.inputType.map { "\($0)" } ?? "type \($0.type)") \(keys($0.keys + $0.metas))" }
                    print("  \(input.id):", text.joined(separator: " | "))
                case .stick(let s):
                    print("  \(input.id): stick", s.leftKeys.map(keys).joined(separator: " / "))
                case .wheel, .raw:
                    print("  \(input.id): types \(input.types)")
                }
            }
        }
    } else {
        try device.send(.firmwareVersion)
        if let info = device.collect(for: 1.5).lazy.compactMap(FirmwareInfo.init).first {
            print("firmware \(info.version), device type \(info.deviceType)")
        } else {
            print("no firmware reply")
        }
    }
} catch {
    print("error: \(error)")
}
