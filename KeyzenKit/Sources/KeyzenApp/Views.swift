import KeyzenKit
import SwiftUI

struct RootView: View {
    let model: KeyzenModel
    let library: ProfileLibrary
    @State private var selection: ProfileSelection?
    @State private var isImporting = false
    @State private var exportFile: ProfileFile?
    @State private var exportName = ""
    @State private var message: String?
    @State private var pendingCopy: PendingCopy?
    @State private var renaming: Renaming?

    private func prepareCopy(_ id: String, _ index: UInt8) {
        guard let entry = library.entries.first(where: { $0.id == id }), let target = model.profile(index) else { return }
        let plan = CopyPlan(from: entry.profile, onto: target)
        if plan.edits.isEmpty {
            message = String(localized: "“\(target.name)” already matches this profile.")
        } else {
            pendingCopy = PendingCopy(name: entry.document.name, targetName: target.name, targetIndex: index, plan: plan)
        }
    }

    private func apply(_ edits: [any OnboardEdit], done: String) async {
        await model.save(edits)
        switch model.saveState {
        case .saved: message = done
        case .failed(let text): message = text
        case .idle, .saving: break
        }
        model.clearSaveState()
    }

    private func finishRename(_ item: Renaming, _ name: String) {
        switch item.kind {
        case .onboard(let index):
            guard let edit = RenameEdit(profile: index, name: name) else { return }
            Task { await apply([edit], done: String(localized: "Renamed and verified.")) }
        case .software(let id):
            guard let name = ProfileDocument.validName(name), let entry = library.entries.first(where: { $0.id == id }) else { return }
            attempt { try library.update(entry.document.renamed(name)) }
        }
    }

    private func attempt(_ work: () throws -> Void) {
        do { try work() } catch { message = TransferText.describe(error) }
    }

    private func create() {
        attempt {
            let id = try library.create()
            selection = .software(id)
            if let entry = library.entries.first(where: { $0.id == id }) { renaming = Renaming(kind: .software(id), name: entry.document.name) }
        }
    }

    private func saveAsSoftware(_ profile: Profile) {
        attempt {
            let document = try AzeronFile.document(from: profile)
            let named = document.renamed(library.unusedName(document.name))
            try library.add([named])
            selection = .software(named.id)
        }
    }

    private func duplicate(_ id: String) {
        attempt { if let copy = try library.duplicate(id) { selection = .software(copy) } }
    }

    private func export() {
        do {
            let document: ProfileDocument
            switch selection {
            case .onboard(let index):
                guard let profile = model.profile(index) else { return }
                document = try AzeronFile.document(from: profile)
            case .software(let id):
                guard let entry = library.entries.first(where: { $0.id == id }) else { return }
                document = entry.document
            case nil:
                return
            }
            exportName = TransferText.fileName(document.name)
            exportFile = ProfileFile(data: try AzeronFile.write([document]))
        } catch {
            message = TransferText.describe(error)
        }
    }

    private func importFiles(_ result: Result<[URL], any Error>) {
        do {
            var added = 0, found = 0
            for url in try result.get() {
                let isScoped = url.startAccessingSecurityScopedResource()
                defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
                let documents = try AzeronFile.read(Data(contentsOf: url))
                found += documents.count
                added += try library.add(documents)
            }
            message = added == found
                ? String(localized: "Imported \(added) software profiles.")
                : String(localized: "Imported \(added) of \(found) software profiles. The rest were already here.")
        } catch {
            message = TransferText.describe(error)
        }
    }

    var body: some View {
        NavigationSplitView {
            ProfileSidebar(model: model, library: library, selection: $selection, message: $message,
                           copy: prepareCopy, rename: { renaming = $0 }, duplicate: duplicate, saveAsSoftware: saveAsSoftware)
                .navigationSplitViewColumnWidth(min: 190, ideal: 220)
        } detail: {
            DetailPane(model: model, library: library, selection: selection)
        }
        .toolbar {
            Button("New Profile", systemImage: "plus", action: create)
                .help("Create a software profile")
            Button("Import", systemImage: "square.and.arrow.down") { isImporting = true }
                .help("Import profiles from the Windows or Linux app")
            Button("Export", systemImage: "square.and.arrow.up", action: export)
                .disabled(selection == nil)
                .help("Export the selected profile for the Windows or Linux app")
            Button("Reload", systemImage: "arrow.clockwise") { Task { await model.reload() } }
                .disabled(model.phase == .reading || model.saveState == .saving)
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json, .zip], allowsMultipleSelection: true, onCompletion: importFiles)
        .fileExporter(
            isPresented: Binding(get: { exportFile != nil }, set: { if !$0 { exportFile = nil } }),
            document: exportFile, contentType: .json, defaultFilename: exportName) { result in
                if case .failure(let error) = result { message = TransferText.describe(error) }
            }
        .alert("Profiles", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK") {}
        } message: {
            Text(message ?? "")
        }
        .confirmationDialog(
            "Copy “\(pendingCopy?.name ?? "")” to the Keyzen?",
            isPresented: Binding(get: { pendingCopy != nil }, set: { if !$0 { pendingCopy = nil } }),
            presenting: pendingCopy) { copy in
                Button("Replace “\(copy.targetName)”", role: .destructive) {
                    Task { await apply(copy.plan.edits, done: String(localized: "Copied to the Keyzen and verified.")) }
                }
            } message: { copy in
                Text(copy.warning)
            }
        .sheet(item: $renaming) { item in
            RenameSheet(renaming: item) { name in finishRename(item, name) }
        }
        .overlay {
            if model.saveState == .saving {
                ProgressView("Saving and checking…").padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .task {
            library.load()
            await model.reload()
            if selection == nil { selection = model.profiles.first.map { .onboard($0.index) } }
        }
    }
}

struct ProfileSidebar: View {
    let model: KeyzenModel
    let library: ProfileLibrary
    @Binding var selection: ProfileSelection?
    @Binding var message: String?
    let copy: (String, UInt8) -> Void
    let rename: (Renaming) -> Void
    let duplicate: (String) -> Void
    let saveAsSoftware: (Profile) -> Void

    private var isBusy: Bool { model.phase != .ready || model.saveState == .saving }

    private func use(_ entry: ProfileLibrary.Entry) {
        Task {
            if let problem = await model.use(entry.profile, id: entry.id) {
                message = problem
                return
            }
            let skipped = SoftwareEngine(profile: entry.profile).unsupported
            var text = String(localized: "“\(entry.document.name)” is in use. The keypad returns to its onboard profiles when you stop it or quit.")
            if !skipped.isEmpty {
                let list = skipped.sorted().map { String($0) }.formatted(.list(type: .and))
                text += " " + String(localized: "These inputs use features that don't run yet: \(list).")
            }
            message = text
        }
    }

    private func remove(_ id: String) {
        do {
            if model.activeSoftwareID == id { Task { await model.useOnboardProfiles() } }
            try library.remove(id)
            if selection == .software(id) { selection = nil }
        } catch {
            message = error.localizedDescription
        }
    }

    var body: some View {
        List(selection: $selection) {
            Section("Onboard") {
                ForEach(model.profiles, id: \.index) { profile in
                    Label(profile.name, systemImage: "keyboard").tag(ProfileSelection.onboard(profile.index))
                        .contextMenu {
                            Button("Rename…", systemImage: "pencil") { rename(Renaming(kind: .onboard(profile.index), name: profile.name)) }
                                .disabled(isBusy)
                            Button("Save as Software Profile", systemImage: "plus.square.on.square") { saveAsSoftware(profile) }
                        }
                }
            }
            Section("Software") {
                ForEach(library.entries) { entry in
                    Label(entry.document.name, systemImage: model.activeSoftwareID == entry.id ? "play.circle.fill" : "desktopcomputer")
                        .tag(ProfileSelection.software(entry.id))
                        .contextMenu {
                            if model.activeSoftwareID == entry.id {
                                Button("Stop Using", systemImage: "stop.circle") { Task { await model.useOnboardProfiles() } }
                            } else {
                                Button("Use This Profile", systemImage: "play.circle") { use(entry) }.disabled(isBusy)
                            }
                            Menu("Copy to Keyzen") {
                                ForEach(model.profiles, id: \.index) { target in
                                    Button(target.name) { copy(entry.id, target.index) }
                                }
                            }
                            .disabled(isBusy || model.profiles.isEmpty)
                            Button("Rename…", systemImage: "pencil") {
                                rename(Renaming(kind: .software(entry.id), name: entry.document.name))
                            }
                            Button("Duplicate", systemImage: "plus.square.on.square") { duplicate(entry.id) }
                            Button("Move to Trash", systemImage: "trash", role: .destructive) { remove(entry.id) }
                        }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if model.activeSoftwareID != nil {
                Button("Back to Onboard Profiles") { Task { await model.useOnboardProfiles() } }.padding(8)
            } else if let firmware = model.firmware {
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
    let library: ProfileLibrary
    let selection: ProfileSelection?

    var body: some View {
        if case .software(let id) = selection {
            if let entry = library.entries.first(where: { $0.id == id }) {
                ProfileDetail(model: model, profile: entry.profile, target: .software(library, id, model)).navigationTitle(entry.document.name)
            } else {
                ContentUnavailableView("Select a Profile", systemImage: "keyboard")
            }
        } else {
            OnboardPane(model: model, selection: selection)
        }
    }
}

struct OnboardPane: View {
    let model: KeyzenModel
    let selection: ProfileSelection?

    private var index: UInt8? { if case .onboard(let index) = selection { index } else { nil } }

    var body: some View {
        switch model.phase {
        case .idle, .reading:
            ProgressView("Reading Keyzen…")
        case .failed(let message):
            ContentUnavailableView("Can't Read Keyzen", systemImage: "cable.connector.slash", description: Text(message))
        case .ready:
            if let profile = model.profile(index) {
                ProfileDetail(model: model, profile: profile, target: .onboard(model, profile.index)).navigationTitle(profile.name)
            } else {
                ContentUnavailableView("Select a Profile", systemImage: "keyboard")
            }
        }
    }
}

struct ProfileDetail: View {
    let model: KeyzenModel
    let profile: Profile
    let target: EditTarget

    var body: some View {
        TabView {
            DevicePane(model: model, profile: profile, target: target)
                .tabItem { Text("Device") }
            InputTable(rows: profile.inputs.map(InputRowValue.init))
                .tabItem { Text("List") }
            StickTab(profile: profile, target: target)
                .tabItem { Text("Stick") }
            LightingTab(profile: profile, target: target)
                .tabItem { Text("Lighting & Sensor") }
        }
        .padding()
    }
}

struct StickTab: View {
    let profile: Profile
    let target: EditTarget

    var body: some View {
        if let input = profile.inputs.first(where: { $0.id == DeviceLayout.stickID }), case .stick(let settings) = input.body {
            StickEditor(target: target, profileIndex: profile.index, type: input.types[0], original: settings).id(target.id)
        } else {
            StickPane(settings: nil)
        }
    }
}

struct LightingTab: View {
    let profile: Profile
    let target: EditTarget

    var body: some View {
        if let settings = profile.settings {
            LightingEditor(target: target, original: LightingEdit(profile: profile.index, settings: settings)).id(target.id)
        } else {
            LightingPane(settings: profile.settings)
        }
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
                        LabeledContent("LED \(i + 1)") { LEDSwatch(color: LEDGamma.display(s.ledColors[i]), isOn: s.ledsOn[i]) }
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
