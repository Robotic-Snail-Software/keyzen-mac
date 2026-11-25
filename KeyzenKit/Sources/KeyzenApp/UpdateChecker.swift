import Foundation
import Observation

/// Asks GitHub for the latest release. Sends nothing about the user or the keypad.
@MainActor @Observable
final class UpdateChecker {
    struct Update: Equatable { let version: String; let page: URL }
    enum Outcome: Equatable { case upToDate, noReleases, available(Update), failed }

    static let automaticKey = "checkForUpdates"
    private static let lastCheckKey = "lastUpdateCheck"
    nonisolated static let releasesPage = "https://github.com/Robotic-Snail-Software/keyzen-mac/releases"
    private static let endpoint = URL(string: "https://api.github.com/repos/Robotic-Snail-Software/keyzen-mac/releases/latest")

    private(set) var outcome: Outcome?
    private(set) var isChecking = false

    func dismiss() { outcome = nil }

    /// At most once a day, and silent unless there is an update.
    func checkAutomatically(defaults: UserDefaults = .standard, now: Date = .now) async {
        guard defaults.object(forKey: Self.automaticKey) as? Bool ?? true else { return }
        if let last = defaults.object(forKey: Self.lastCheckKey) as? Date, now.timeIntervalSince(last) < 86_400, now >= last { return }
        defaults.set(now, forKey: Self.lastCheckKey)
        if case .available(let update) = await fetch() { outcome = .available(update) }
    }

    func checkNow() async {
        guard !isChecking else { return }
        isChecking = true
        outcome = await fetch()
        isChecking = false
    }

    private func fetch() async -> Outcome {
        guard let url = Self.endpoint else { return .failed }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Configurator", forHTTPHeaderField: "User-Agent")
        do {
            let session = URLSession(configuration: .ephemeral)
            defer { session.finishTasksAndInvalidate() }
            let (data, response) = try await session.data(for: request)
            let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
            return Self.interpret(data, status: (response as? HTTPURLResponse)?.statusCode ?? 0, current: current)
        } catch {
            return .failed
        }
    }

    nonisolated static func interpret(_ data: Data, status: Int, current: String) -> Outcome {
        struct Release: Decodable { let tag_name: String; let html_url: String; let draft: Bool?; let prerelease: Bool? }
        if status == 404 { return .noReleases }
        guard status == 200, data.count < 1_000_000, let release = try? JSONDecoder().decode(Release.self, from: data),
              let latest = numbers(release.tag_name), let own = numbers(current) else { return .failed }
        guard release.draft != true, release.prerelease != true else { return .upToDate }
        guard own.lexicographicallyPrecedes(latest) else { return .upToDate }
        // Only ever opens this project's own pages.
        let page = release.html_url.hasPrefix(releasesPage + "/") ? release.html_url : releasesPage
        guard let url = URL(string: page) else { return .failed }
        return .available(Update(version: latest.map { String($0) }.joined(separator: "."), page: url))
    }

    /// `v1.2` becomes [1, 2, 0].
    nonisolated static func numbers(_ text: String) -> [Int]? {
        let parts = (text.hasPrefix("v") ? text.dropFirst() : text[...]).split(separator: ".", omittingEmptySubsequences: false)
        let values = parts.compactMap { part in part.allSatisfy { $0.isASCII && $0.isNumber } ? Int(part) : nil }
        guard (1...3).contains(parts.count), values.count == parts.count else { return nil }
        return values + Array(repeating: 0, count: 3 - values.count)
    }
}
