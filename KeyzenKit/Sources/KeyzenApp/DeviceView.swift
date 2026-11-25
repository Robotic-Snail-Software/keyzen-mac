import KeyzenKit
import SwiftUI

struct DevicePane: View {
    let model: KeyzenModel
    let profile: Profile
    let target: EditTarget
    @State private var selection: UInt8?
    @AppStorage("stickOnLeft") private var stickOnLeft = false

    var body: some View {
        HStack(spacing: 0) {
            VStack {
                DeviceMap(
                    layout: stickOnLeft ? .stickOnLeft : .stickOnRight,
                    labels: Dictionary(profile.inputs.map { ($0.id, $0.keyLabel) }, uniquingKeysWith: { first, _ in first }),
                    live: model.live,
                    selection: $selection)
                Toggle("Stick on the left", isOn: $stickOnLeft).padding(.top, 8)
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            Inspector(target: target, profileIndex: profile.index, input: profile.inputs.first { $0.id == selection })
                .frame(width: 260)
        }
    }
}

struct DeviceMap: View {
    let layout: DeviceLayout
    let labels: [UInt8: String]
    let live: LiveState
    @Binding var selection: UInt8?

    var body: some View {
        GeometryReader { geometry in
            let cell = min(geometry.size.width / Double(DeviceLayout.columns), geometry.size.height / Double(DeviceLayout.rows))
            ZStack(alignment: .topLeading) {
                ForEach(layout.placements) { place in
                    KeyCap(
                        id: place.id, label: labels[place.id] ?? "", isSelected: selection == place.id,
                        isPressed: live.pressed.contains(place.id)) { selection = place.id }

                        .frame(width: cell * place.span - 6, height: cell * place.span - 6)
                        .offset(x: cell * place.column + 3, y: cell * place.row + 3)
                }
                // Last, so the dot is drawn above the stick and its click button.
                if let stick = layout.placements.first(where: { $0.id == DeviceLayout.stickID }) {
                    StickDot(live: live)
                        .frame(width: cell * stick.span - 6, height: cell * stick.span - 6)
                        .offset(x: cell * stick.column + 3, y: cell * stick.row + 3)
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
    let isPressed: Bool
    let select: () -> Void

    private var shape: AnyShape {
        id == DeviceLayout.stickID || id == DeviceLayout.stickClickID ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: 8))
    }

    var body: some View {
        Button(action: select) {
            ZStack(alignment: .topLeading) {
                shape.fill(isPressed ? AnyShapeStyle(Color.accentColor) : isSelected ? AnyShapeStyle(Color.accentColor.opacity(0.25)) : AnyShapeStyle(.quaternary))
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
                    let isClick = id == DeviceLayout.stickClickID
                    Text("\(Int(id))").font(.caption2).foregroundStyle(.secondary).padding(isClick ? 8 : 4)
                        .frame(maxWidth: isClick ? .infinity : nil)
                }
            }
            .foregroundStyle(isPressed ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(id == DeviceLayout.stickID ? "Analog stick" : id == DeviceLayout.stickClickID ? "Stick click" : "Button \(Int(id))")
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

struct StickDot: View {
    let live: LiveState

    var body: some View {
        if let stick = live.stick {
            GeometryReader { geometry in
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 14, height: 14)
                    .position(x: geometry.size.width * Double(stick.x) / 1024, y: geometry.size.height * Double(stick.y) / 1024)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

struct Inspector: View {
    let target: EditTarget
    let profileIndex: UInt8
    let input: Input?

    var body: some View {
        if let input, case .button(let actions, let featureDelay, let doubleDelay) = input.body, actions.count == 3, input.id != 21 {
            BindingEditor(
                target: target, profileIndex: profileIndex, button: input.id, pinOne: input.pinOne, pinTwo: input.pinTwo,
                actions: actions, featureDelay: featureDelay, doubleDelay: doubleDelay)
                .id("\(target.id)-\(input.id)")
        } else if input != nil {
            ContentUnavailableView("Not Editable Yet", systemImage: "lock", description: Text("Only keyboard bindings on buttons can be changed so far."))
        } else {
            ContentUnavailableView("Select a Key", systemImage: "hand.tap")
        }
    }
}

struct BindingEditor: View {
    let target: EditTarget
    let profileIndex, button, pinOne, pinTwo: UInt8
    let actions: [ButtonAction]
    let featureDelay, doubleDelay: Int
    @State private var press = ButtonBind.Press.single

    private func delay(_ press: ButtonBind.Press) -> Int { press == .double ? doubleDelay : featureDelay }

    private func save(_ draft: BindingDraft) {
        var bind = ButtonBind(profile: profileIndex, button: button, press: press, pinOne: pinOne, pinTwo: pinTwo, action: draft.action)
        bind.featureDelay = press == .long ? draft.delay : featureDelay
        bind.doubleDelay = press == .double ? draft.delay : doubleDelay
        Task { await target.save([bind]) }
    }

    var body: some View {
        Form {
            Section(button == DeviceLayout.stickClickID ? "Stick Click" : "Button \(Int(button))") {
                Picker("Press", selection: $press) {
                    Text("Single").tag(ButtonBind.Press.single)
                    Text("Long").tag(ButtonBind.Press.long)
                    Text("Double").tag(ButtonBind.Press.double)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            if let draft = BindingDraft(actions[Int(press.rawValue)], press: press, delay: delay(press)) {
                DraftEditor(original: draft, press: press, saveTitle: target.saveTitle, isSaving: target.state == .saving, save: save)
                    .id(press)
                SaveStatus(state: target.state, savedText: target.savedText)
            } else {
                Text("This binding uses features that can't be edited yet.")
            }
        }
        .formStyle(.grouped)
        .onChange(of: press) { target.clear() }
        .onAppear { target.clear() }
    }
}

struct DraftEditor: View {
    let original: BindingDraft
    let press: ButtonBind.Press
    let saveTitle: LocalizedStringResource
    let isSaving: Bool
    let save: (BindingDraft) -> Void
    @State private var draft: BindingDraft

    init(original: BindingDraft, press: ButtonBind.Press, saveTitle: LocalizedStringResource, isSaving: Bool, save: @escaping (BindingDraft) -> Void) {
        self.original = original
        self.press = press
        self.saveTitle = saveTitle
        self.isSaving = isSaving
        self.save = save
        _draft = State(initialValue: original)
    }

    var body: some View {
        Section("Binding") {
            Picker("Key", selection: $draft.key) {
                Text("None").tag(UInt16(0))
                ForEach(KeyCode.keys, id: \.self) { Text(KeyCode.name($0) ?? "").tag($0) }
            }
            ForEach(KeyCode.leftModifiers, id: \.self) { code in
                Toggle(KeyCode.name(code) ?? "", isOn: Binding(
                    get: { draft.modifiers.contains(code) },
                    set: { if $0 { draft.modifiers.insert(code) } else { draft.modifiers.remove(code) } }))
            }
            .disabled(!draft.isAssigned)
        }
        Section("Behavior") {
            Picker("Mode", selection: $draft.mode) {
                Text("Normal").tag(BindingDraft.Mode.normal)
                Text("Hold").tag(BindingDraft.Mode.hold)
                Text("Turbo").tag(BindingDraft.Mode.turbo)
            }
            if draft.mode == .hold { TextField("Hold time (ms)", value: $draft.holdTime, format: .number) }
            if draft.mode == .turbo { TextField("Turbo interval (ms)", value: $draft.turboInterval, format: .number) }
            if press != .single { TextField("Press delay (ms)", value: $draft.delay, format: .number) }
        }
        .disabled(!draft.isAssigned)
        Section {
            Button { save(draft) } label: { Text(saveTitle) }
                .disabled(isSaving || !draft.isValid || draft == original)
            if !draft.isValid {
                Text("Use up to three modifiers. Times must be 1 to 65535 ms, and turbo 1 to 255 ms.")
                    .foregroundStyle(.secondary)
            }
        }
        .onChange(of: original) { draft = original }
    }
}

struct SaveStatus: View {
    let state: KeyzenModel.SaveState
    let savedText: LocalizedStringResource

    var body: some View {
        switch state {
        case .idle: EmptyView()
        case .saving: ProgressView("Saving and checking…")
        case .saved: Label { Text(savedText) } icon: { Image(systemName: "checkmark.circle") }
        case .failed(let message): Label(message, systemImage: "exclamationmark.triangle")
        }
    }
}
