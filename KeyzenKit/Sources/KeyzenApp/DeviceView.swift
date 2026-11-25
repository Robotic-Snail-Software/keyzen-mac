import KeyzenKit
import SwiftUI

struct DevicePane: View {
    let model: KeyzenModel
    let profile: Profile
    @State private var selection: UInt8?
    @AppStorage("stickOnLeft") private var stickOnLeft = false

    var body: some View {
        HStack(spacing: 0) {
            VStack {
                DeviceMap(
                    layout: stickOnLeft ? .stickOnLeft : .stickOnRight,
                    labels: Dictionary(uniqueKeysWithValues: profile.inputs.map { ($0.id, $0.keyLabel) }),
                    selection: $selection)
                Toggle("Stick on the left", isOn: $stickOnLeft).padding(.top, 8)
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            Inspector(model: model, profileIndex: profile.index, input: profile.inputs.first { $0.id == selection })
                .frame(width: 260)
        }
    }
}

struct DeviceMap: View {
    let layout: DeviceLayout
    let labels: [UInt8: String]
    @Binding var selection: UInt8?

    var body: some View {
        GeometryReader { geometry in
            let cell = min(geometry.size.width / Double(DeviceLayout.columns), geometry.size.height / Double(DeviceLayout.rows))
            ZStack(alignment: .topLeading) {
                ForEach(layout.placements) { place in
                    KeyCap(id: place.id, label: labels[place.id] ?? "", isSelected: selection == place.id) { selection = place.id }
                        .frame(width: cell * Double(place.span) - 6, height: cell * Double(place.span) - 6)
                        .offset(x: cell * Double(place.column) + 3, y: cell * Double(place.row) + 3)
                }
            }
            .frame(width: cell * Double(DeviceLayout.columns), height: cell * Double(DeviceLayout.rows), alignment: .topLeading)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(Double(DeviceLayout.columns) / Double(DeviceLayout.rows), contentMode: .fit)
    }
}

struct KeyCap: View {
    let id: UInt8
    let label: String
    let isSelected: Bool
    let select: () -> Void

    private var shape: AnyShape {
        id == DeviceLayout.stickID ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: 8))
    }

    var body: some View {
        Button(action: select) {
            ZStack(alignment: .topLeading) {
                shape.fill(isSelected ? AnyShapeStyle(Color.accentColor.opacity(0.25)) : AnyShapeStyle(.quaternary))
                shape.stroke(isSelected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.tertiary), lineWidth: isSelected ? 2 : 1)
                if id == DeviceLayout.stickID {
                    StickLabels(labels: label.split(separator: " ", omittingEmptySubsequences: false).map(String.init))
                }
                Text(id == DeviceLayout.stickID ? "" : label)
                    .font(.callout.weight(.medium))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.5)
                    .padding(6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if id != DeviceLayout.stickID {
                    Text("\(Int(id))").font(.caption2).foregroundStyle(.secondary).padding(4)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(id == DeviceLayout.stickID ? "Analog stick" : "Button \(Int(id))")
        .accessibilityValue(label.isEmpty ? "Not assigned" : label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct StickLabels: View {
    /// Up, right, down, left.
    let labels: [String]
    private static let alignments: [Alignment] = [.top, .trailing, .bottom, .leading]

    var body: some View {
        ZStack {
            ForEach(0..<4, id: \.self) { i in
                Text(i < labels.count ? labels[i] : "")
                    .font(.title3.weight(.medium))
                    .minimumScaleFactor(0.5)
                    .padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: Self.alignments[i])
            }
        }
    }
}

struct Inspector: View {
    let model: KeyzenModel
    let profileIndex: UInt8
    let input: Input?

    var body: some View {
        if let input, case .button(let actions, _, _) = input.body, let action = actions.first, input.id != 21 {
            BindingEditor(model: model, profileIndex: profileIndex, button: input.id, original: action)
                .id("\(profileIndex)-\(input.id)")
        } else if input != nil {
            ContentUnavailableView("Not Editable Yet", systemImage: "lock", description: Text("Only single-press keyboard bindings can be changed so far."))
        } else {
            ContentUnavailableView("Select a Key", systemImage: "hand.tap")
        }
    }
}

struct BindingEditor: View {
    let model: KeyzenModel
    let profileIndex: UInt8
    let button: UInt8
    let original: ButtonAction
    @State private var modifiers: Set<UInt16>
    @State private var key: UInt16

    init(model: KeyzenModel, profileIndex: UInt8, button: UInt8, original: ButtonAction) {
        self.model = model
        self.profileIndex = profileIndex
        self.button = button
        self.original = original
        let codes = original.inputType == .keyboardKey ? (original.keys + original.metas).filter { $0 != 0 } : []
        _modifiers = State(initialValue: Set(codes.filter(KeyCode.isModifier)))
        _key = State(initialValue: codes.first { !KeyCode.isModifier($0) } ?? 0)
    }

    /// Bindings this editor can represent without losing anything.
    private var isSupported: Bool {
        switch original.inputType {
        case .some(.none), .some(.disabled): return true
        case .keyboardKey:
            let codes = (original.keys + original.metas).filter { $0 != 0 }
            let plain = codes.filter { !KeyCode.isModifier($0) }
            return plain.count <= 1 && plain.allSatisfy(KeyCode.keys.contains)
                && codes.filter(KeyCode.isModifier).allSatisfy(KeyCode.leftModifiers.contains)
        default: return false
        }
    }

    private var edited: ButtonAction {
        var action = original
        action.metas = []
        action.keys = key == 0 ? [] : KeyCode.leftModifiers.filter(modifiers.contains) + [key]
        action.type = key == 0 ? InputType.disabled.rawValue : InputType.keyboardKey.rawValue
        return action
    }

    var body: some View {
        Form {
            Section("Button \(Int(button))") {
                if isSupported {
                    Picker("Key", selection: $key) {
                        Text("None").tag(UInt16(0))
                        ForEach(KeyCode.keys, id: \.self) { Text(KeyCode.name($0) ?? "").tag($0) }
                    }
                    ForEach(KeyCode.leftModifiers, id: \.self) { code in
                        Toggle(KeyCode.name(code) ?? "", isOn: Binding(
                            get: { modifiers.contains(code) },
                            set: { if $0 { modifiers.insert(code) } else { modifiers.remove(code) } }))
                        .disabled(key == 0)
                    }
                } else {
                    Text("This binding uses features that can't be edited yet.")
                }
            }
            if isSupported {
                Section {
                    Button("Save to Keyzen") {
                        let action = edited
                        Task { await model.save(action, button: button, profile: profileIndex) }
                    }
                    .disabled(model.saveState == .saving || edited.keys.count > 4)
                    if edited.keys.count > 4 { Text("Use up to three modifiers.").foregroundStyle(.secondary) }
                    SaveStatus(state: model.saveState)
                }
            }
        }
        .formStyle(.grouped)
    }
}

struct SaveStatus: View {
    let state: KeyzenModel.SaveState

    var body: some View {
        switch state {
        case .idle: EmptyView()
        case .saving: ProgressView("Saving and checking…")
        case .saved: Label("Saved and verified", systemImage: "checkmark.circle")
        case .failed(let message): Label(message, systemImage: "exclamationmark.triangle")
        }
    }
}
