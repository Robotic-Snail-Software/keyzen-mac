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

do {
    let device = try KeyzenDevice()
    if CommandLine.arguments.dropFirst().first == "write-test" {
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
