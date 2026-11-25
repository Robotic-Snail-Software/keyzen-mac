import AppKit
import SwiftUI

@main
struct KeyzenApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = KeyzenModel()
    @State private var library = ProfileLibrary()
    @State private var updates = UpdateChecker()

    var body: some Scene {
        Window("Configurator for the Azeron Keyzen", id: "main") {
            RootView(model: model, library: library)
                .frame(minWidth: 760, minHeight: 480)
                .modifier(UpdateAlert(updates: updates))
                .task {
                    delegate.model = model
                    await updates.checkAutomatically()
                }
        }
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { Task { await updates.checkNow() } }.disabled(updates.isChecking)
            }
        }
        Settings { SettingsView() }
    }
}

/// Returns the keypad to its onboard profiles when the app quits or the Mac sleeps.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var model: KeyzenModel?
    private var terminate: (any DispatchSourceSignal)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Quit normally when asked by a signal, so the keypad is returned to its onboard profiles.
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { NSApplication.shared.terminate(nil) }
        source.resume()
        terminate = source
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) { model?.shutDown() }

    @objc private func willSleep() {
        guard let model else { return }
        Task { await model.useOnboardProfiles() }
    }
}

struct SettingsView: View {
    @AppStorage(UpdateChecker.automaticKey) private var isAutomatic = true

    var body: some View {
        Form {
            Toggle("Check for updates once a day", isOn: $isAutomatic)
            Text("Asks GitHub for the latest version. Nothing about you or your keypad is sent.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .frame(width: 380)
    }
}

struct UpdateAlert: ViewModifier {
    let updates: UpdateChecker
    @Environment(\.openURL) private var openURL

    private var text: String {
        switch updates.outcome {
        case .available(let update): String(localized: "Version \(update.version) is available.")
        case .upToDate: String(localized: "You have the latest version.")
        case .noReleases: String(localized: "No releases have been published yet.")
        case .failed, nil: String(localized: "Couldn't check for updates. Try again later.")
        }
    }

    func body(content: Content) -> some View {
        content.alert("Updates", isPresented: Binding(get: { updates.outcome != nil }, set: { if !$0 { updates.dismiss() } })) {
            if case .available(let update) = updates.outcome {
                Button("Open Download Page") { openURL(update.page) }
                Button("Later", role: .cancel) {}
            } else {
                Button("OK") {}
            }
        } message: {
            Text(text)
        }
    }
}
