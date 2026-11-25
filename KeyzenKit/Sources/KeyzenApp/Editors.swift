import KeyzenKit
import SwiftUI

enum LEDEffect {
    static let names: [(id: UInt8, name: LocalizedStringResource)] = [
        (1, "Default"), (5, "Blink"), (6, "Fast Blink"), (7, "Double Blink"), (8, "Chase"), (9, "Pulse"),
        (10, "Cycle"), (11, "Alternating"), (12, "Rainbow"), (13, "Full Rainbow"),
    ]
}

extension RGB {
    /// On-screen color for a stored LED color.
    var displayColor: Color {
        let d = LEDGamma.display(self)
        return Color(.sRGB, red: Double(d.r) / 255, green: Double(d.g) / 255, blue: Double(d.b) / 255)
    }

    /// Stored LED color for an on-screen color.
    init(displayColor color: Color, in environment: EnvironmentValues) {
        let c = color.resolve(in: environment)
        func byte(_ v: Float) -> UInt8 { UInt8((min(max(v, 0), 1) * 255).rounded()) }
        self = LEDGamma.stored(RGB(r: byte(c.red), g: byte(c.green), b: byte(c.blue)))
    }
}

/// Where an editor saves: the keypad or a software profile.
struct EditTarget {
    /// Distinguishes profiles, so unsaved changes never carry over.
    let id: String
    let saveTitle: LocalizedStringResource
    let savedText: LocalizedStringResource
    let state: KeyzenModel.SaveState
    let save: @MainActor ([any OnboardEdit]) async -> Void
    let clear: @MainActor () -> Void

    @MainActor
    static func onboard(_ model: KeyzenModel, _ index: UInt8) -> EditTarget {
        EditTarget(id: "onboard-\(index)", saveTitle: "Save to Keyzen", savedText: "Saved and verified", state: model.saveState,
                   save: { await model.save($0) }, clear: { model.clearSaveState() })
    }

    @MainActor
    static func software(_ library: ProfileLibrary, _ id: String, _ model: KeyzenModel) -> EditTarget {
        EditTarget(id: "software-" + id, saveTitle: "Save", savedText: "Saved", state: library.saveState, save: { edits in
            guard let entry = library.save(edits, to: id), model.activeSoftwareID == id else { return }
            // Use the new version right away when the profile is running.
            _ = await model.use(entry.profile, id: id)
        }, clear: { library.clearSaveState() })
    }
}

struct LightingEditor: View {
    let target: EditTarget
    let original: LightingEdit
    @State private var draft: LightingEdit
    @Environment(\.self) private var environment

    init(target: EditTarget, original: LightingEdit) {
        self.target = target
        self.original = original
        _draft = State(initialValue: original)
    }

    var body: some View {
        Form {
            Section("Lighting") {
                Picker("Effect", selection: $draft.effect) {
                    if !LEDEffect.names.contains(where: { $0.id == draft.effect }) {
                        Text("Effect \(Int(draft.effect))").tag(draft.effect)
                    }
                    ForEach(LEDEffect.names, id: \.id) { Text($0.name).tag($0.id) }
                }
                Slider(value: Binding(get: { Double(draft.brightness) }, set: { draft.brightness = UInt8($0) }), in: 0...100, step: 1) {
                    Text("Brightness")
                } minimumValueLabel: {
                    Text("0")
                } maximumValueLabel: {
                    Text("100")
                }
                ForEach(draft.colors.indices, id: \.self) { i in
                    LabeledContent("LED \(i + 1)") {
                        ColorPicker("Color of LED \(i + 1)", selection: Binding(
                            get: { draft.colors[i].displayColor },
                            set: { draft.colors[i] = RGB(displayColor: $0, in: environment) }), supportsOpacity: false)
                        .labelsHidden()
                        Toggle("LED \(i + 1) on", isOn: $draft.isOn[i]).labelsHidden()
                    }
                }
            }
            Section {
                Button { Task { await target.save([draft]) } } label: { Text(target.saveTitle) }
                    .disabled(draft == original || target.state == .saving)
                SaveStatus(state: target.state, savedText: target.savedText)
            }
        }
        .formStyle(.grouped)
        .onChange(of: original) { draft = original }
        .onAppear { target.clear() }
    }
}

struct StickEditor: View {
    let target: EditTarget
    let profileIndex, type: UInt8
    let original: StickSettings
    @State private var draft: StickSettings

    init(target: EditTarget, profileIndex: UInt8, type: UInt8, original: StickSettings) {
        self.target = target
        self.profileIndex = profileIndex
        self.type = type
        self.original = original
        _draft = State(initialValue: original)
    }

    private static let directions: [LocalizedStringResource] = ["Up", "Right", "Down", "Left"]

    private var edits: [any OnboardEdit] {
        var profile = [any OnboardEdit]()
        let keys = StickKeysEdit(profile: profileIndex, type: type, settings: draft)
        if keys.message.payload != StickKeysEdit(profile: profileIndex, type: type, settings: original).message.payload { profile.append(keys) }
        let options = StickOptionsEdit(profile: profileIndex, settings: draft)
        if options.message.payload != StickOptionsEdit(profile: profileIndex, settings: original).message.payload { profile.append(options) }
        return profile
    }

    private func number(_ path: WritableKeyPath<StickSettings, UInt8>) -> Binding<Double> {
        Binding(get: { Double(draft[keyPath: path]) }, set: { draft[keyPath: path] = UInt8($0) })
    }

    var body: some View {
        Form {
            Section("Keys") {
                ForEach(0..<4, id: \.self) { i in
                    StickKeyPicker(title: Self.directions[i], codes: $draft.leftKeys[i])
                }
            }
            Section("Response") {
                Stepper("Angle: \(draft.angle)°", value: $draft.angle, in: -180...180)
                Slider(value: number(\.triggerMagnitude), in: 1...9, step: 1) { Text("Trigger magnitude: \(Int(draft.triggerMagnitude))") }
                Stepper("Vertical cone: \(Int(draft.verticalCone))°", value: number(\.verticalCone), in: 0...90, step: 1)
                Stepper("Horizontal cone: \(Int(draft.horizontalCone))°", value: number(\.horizontalCone), in: 0...90, step: 1)
                Toggle("Invert horizontal", isOn: $draft.invertX)
                Toggle("Invert vertical", isOn: $draft.invertY)
            }
            Section {
                Button {
                    let pending = edits
                    Task { await target.save(pending) }
                } label: {
                    Text(target.saveTitle)
                }
                .disabled(edits.isEmpty || target.state == .saving)
                SaveStatus(state: target.state, savedText: target.savedText)
            }
        }
        .formStyle(.grouped)
        .onChange(of: original) { draft = original }
        .onAppear { target.clear() }
    }
}

/// Edits a direction that has at most one plain key. Anything else is shown but not editable.
struct StickKeyPicker: View {
    let title: LocalizedStringResource
    @Binding var codes: [UInt16]

    private var used: [UInt16] { codes.filter { $0 != 0 } }

    var body: some View {
        if used.count <= 1, used.allSatisfy(KeyCode.keys.contains) {
            Picker(title, selection: Binding(get: { used.first ?? 0 }, set: { codes = [$0, 0, 0] })) {
                Text("None").tag(UInt16(0))
                ForEach(KeyCode.keys, id: \.self) { Text(KeyCode.name($0) ?? "").tag($0) }
            }
        } else {
            LabeledContent { Text(codes.keyNames) } label: { Text(title) }
        }
    }
}

/// A profile being renamed.
struct Renaming: Identifiable {
    enum Kind { case onboard(UInt8), software(String) }
    let kind: Kind
    let name: String

    var id: String {
        switch kind {
        case .onboard(let index): "onboard-\(index)"
        case .software(let id): "software-" + id
        }
    }

    func isValid(_ text: String) -> Bool {
        switch kind {
        case .onboard: RenameEdit(profile: 0, name: text) != nil
        case .software: ProfileDocument.validName(text) != nil
        }
    }

    var hint: String {
        switch kind {
        case .onboard: String(localized: "Up to \(RenameEdit.maximumLength) letters, numbers and symbols, without accents.")
        case .software: String(localized: "Up to \(ProfileDocument.maximumNameLength) characters.")
        }
    }
}

struct RenameSheet: View {
    let renaming: Renaming
    let rename: (String) -> Void
    @State private var name: String
    @Environment(\.dismiss) private var dismiss

    init(renaming: Renaming, rename: @escaping (String) -> Void) {
        self.renaming = renaming
        self.rename = rename
        _name = State(initialValue: renaming.name)
    }

    var body: some View {
        Form {
            TextField("Name", text: $name)
            Text(renaming.hint)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .frame(width: 340)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Rename") {
                    rename(name)
                    dismiss()
                }
                .disabled(!renaming.isValid(name) || name == renaming.name)
            }
        }
    }
}

/// A software profile waiting to be copied over an onboard one.
struct PendingCopy: Identifiable {
    let id = UUID()
    let name, targetName: String
    let targetIndex: UInt8
    let plan: CopyPlan

    var warning: String {
        var text = String(localized: "The bindings, stick and lighting of “\(targetName)” on the keypad will be replaced. Its sensitivity settings stay.")
        if !plan.cleared.isEmpty {
            let list = plan.cleared.sorted().map { String($0) }.formatted(.list(type: .and))
            text += " " + String(localized: "Some bindings on buttons \(list) can't be stored by this app yet and will be cleared.")
        }
        return text
    }
}
