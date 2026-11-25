import KeyzenKit
import SwiftUI

struct RootView: View {
    let model: KeyzenModel
    @State private var selection: UInt8?

    var body: some View {
        NavigationSplitView {
            ProfileSidebar(model: model, selection: $selection)
                .navigationSplitViewColumnWidth(min: 190, ideal: 220)
        } detail: {
            DetailPane(model: model, selection: selection)
        }
        .toolbar {
            Button("Reload", systemImage: "arrow.clockwise") { Task { await model.reload() } }
                .disabled(model.phase == .reading || model.saveState == .saving)
        }
        .task {
            await model.reload()
            if selection == nil { selection = model.profiles.first?.index }
        }
    }
}

struct ProfileSidebar: View {
    let model: KeyzenModel
    @Binding var selection: UInt8?

    var body: some View {
        List(selection: $selection) {
            Section("Onboard") {
                ForEach(model.profiles, id: \.index) { profile in
                    Label(profile.name, systemImage: "keyboard").tag(profile.index)
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let firmware = model.firmware {
                Text("Firmware \(Int(firmware))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(8)
            }
        }
    }
}

struct DetailPane: View {
    let model: KeyzenModel
    let selection: UInt8?

    var body: some View {
        switch model.phase {
        case .idle, .reading:
            ProgressView("Reading Keyzen…")
        case .failed(let message):
            ContentUnavailableView("Can't Read Keyzen", systemImage: "cable.connector.slash", description: Text(message))
        case .ready:
            if let profile = model.profile(selection) {
                ProfileDetail(model: model, profile: profile).navigationTitle(profile.name)
            } else {
                ContentUnavailableView("Select a Profile", systemImage: "keyboard")
            }
        }
    }
}

struct ProfileDetail: View {
    let model: KeyzenModel
    let profile: Profile

    var body: some View {
        TabView {
            DevicePane(model: model, profile: profile)
                .tabItem { Text("Device") }
            InputTable(rows: profile.inputs.map(InputRowValue.init))
                .tabItem { Text("List") }
            StickPane(settings: profile.inputs.lazy.compactMap { if case .stick(let s) = $0.body { s } else { nil } }.first)
                .tabItem { Text("Stick") }
            LightingPane(settings: profile.settings)
                .tabItem { Text("Lighting & Sensor") }
        }
        .padding()
    }
}

struct InputTable: View {
    let rows: [InputRowValue]

    var body: some View {
        Table(rows) {
            TableColumn("Button") { Text("\(Int($0.id))").monospacedDigit() }.width(60)
            TableColumn("Press", value: \.press)
            TableColumn("Long Press", value: \.long)
            TableColumn("Double Press", value: \.double)
        }
    }
}

struct StickPane: View {
    let settings: StickSettings?
    private static let directions = ["Up", "Right", "Down", "Left"]

    var body: some View {
        if let s = settings {
            Form {
                Section("Keys") {
                    ForEach(0..<4, id: \.self) { i in
                        LabeledContent(Self.directions[i], value: s.leftKeys[i].keyNames)
                    }
                }
                Section("Response") {
                    LabeledContent("Angle", value: s.angle, format: .number)
                    LabeledContent("Trigger magnitude", value: Int(s.triggerMagnitude), format: .number)
                    LabeledContent("Vertical cone", value: Int(s.verticalCone), format: .number)
                    LabeledContent("Horizontal cone", value: Int(s.horizontalCone), format: .number)
                }
            }
            .formStyle(.grouped)
        } else {
            ContentUnavailableView("No Stick Settings", systemImage: "dot.arrowtriangles.up.right.down.left.circle")
        }
    }
}

struct LightingPane: View {
    let settings: ProfileSettings?

    var body: some View {
        if let s = settings {
            Form {
                Section("Lighting") {
                    LabeledContent("Brightness", value: Int(s.ledBrightness), format: .number)
                    LabeledContent("Effect", value: Int(s.ledEffect), format: .number)
                    ForEach(s.ledColors.indices, id: \.self) { i in
                        LabeledContent("LED \(i + 1)") { LEDSwatch(color: s.ledColors[i], isOn: s.ledsOn[i]) }
                    }
                }
                Section("Mouse Sensor") {
                    LabeledContent("Enabled", value: s.sensorOn ? "Yes" : "No")
                    LabeledContent("Angle", value: s.sensorAngle, format: .number)
                    LabeledContent("Sensitivity steps", value: s.sensitivities.map { $0.formatted() }.joined(separator: ", "))
                }
            }
            .formStyle(.grouped)
        } else {
            ContentUnavailableView("No Settings", systemImage: "lightbulb.slash")
        }
    }
}

struct LEDSwatch: View {
    let color: RGB
    let isOn: Bool

    var body: some View {
        HStack {
            Text(isOn ? "On" : "Off").foregroundStyle(.secondary)
            RoundedRectangle(cornerRadius: 4)
                .fill(Color(red: Double(color.r) / 255, green: Double(color.g) / 255, blue: Double(color.b) / 255))
                .opacity(isOn ? 1 : 0.25)
                .frame(width: 36, height: 16)
                .accessibilityLabel("Red \(Int(color.r)), green \(Int(color.g)), blue \(Int(color.b))")
        }
    }
}
