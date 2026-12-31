import SwiftUI
import AppKit

@MainActor
final class AppIndex: ObservableObject {
    /// Readable so the UI can refresh arrow bounds when indexing finishes (empty summon).
    @Published private(set) var apps: [AppItem] = []
    /// Latest zoxide folder row for the active `z <keywords>` query (async; never from body).
    @Published private(set) var zoxideItem: AppItem? = nil
    /// Coalesce overlapping refreshes (init + panel-show) so flock probes never race.
    private var isIndexing = false
    private var needsReindex = false
    /// Cancels in-flight `zoxide query` when the user keeps typing (`z abc` → `z abcd`).
    private var zoxideTask: Task<Void, Never>?
    private var zoxideGeneration = 0
    /// Keywords key that `zoxideItem` (or a confirmed miss) corresponds to.
    private var zoxideKey: String?

    init() {
        // Index off the critical path so panel creation never blocks on disk I/O.
        Task { await indexApps() }
    }

    func indexApps() async {
        if isIndexing {
            // Coalesce with the in-flight scan, then wait so callers (e.g. empty-summon
            // sync) don't run against a still-empty index.
            needsReindex = true
            while isIndexing {
                try? await Task.sleep(nanoseconds: 5_000_000)
            }
            return
        }
        isIndexing = true
        defer { isIndexing = false }

        // Publish once after coalesced scans — intermediate assigns made the switch list jump.
        var latest: [AppItem] = []
        repeat {
            needsReindex = false
            latest = await Task.detached(priority: .userInitiated) {
                Self.scanApps()
            }.value
        } while needsReindex
        publishApps(latest)
    }

    /// Skip no-op publishes so SwiftUI does not reshuffle an unchanged switch list.
    private func publishApps(_ found: [AppItem]) {
        if apps.count == found.count,
           zip(apps, found).allSatisfy({
               $0.id == $1.id
                && $0.isRunning == $1.isRunning
                && $0.profile == $1.profile
                && $0.name == $1.name
           }) {
            return
        }
        apps = found
    }

    /// Directories enumerated for `.app` bundles.
    ///
    /// Includes Xcode's Developer Applications so Simulator is found (it lives
    /// inside `Xcode.app`, which `.skipsPackageDescendants` would otherwise skip).
    nonisolated static var applicationSearchRoots: [URL] {
        var roots = [
            URL(fileURLWithPath: "/Applications"),
            URL(fileURLWithPath: "/System/Applications"),
            URL(fileURLWithPath: "/System/Library/CoreServices/Applications"),
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications"),
            URL(fileURLWithPath: "/Applications/Xcode.app/Contents/Developer/Applications"),
        ]
        let xcodeBeta = URL(
            fileURLWithPath: "/Applications/Xcode-beta.app/Contents/Developer/Applications"
        )
        if FileManager.default.fileExists(atPath: xcodeBeta.path) {
            roots.append(xcodeBeta)
        }
        return roots
    }

    /// Bundles that live outside the search roots (e.g. Finder is a CoreServices sibling,
    /// not under `CoreServices/Applications`).
    nonisolated static var extraApplicationBundles: [URL] {
        [
            URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app"),
        ]
    }

    private nonisolated static func scanApps() -> [AppItem] {
        var found: [AppItem] = []
        var seenKeys = Set<String>()

        // Only `.regular` apps count as running for indicators / switch suggestions.
        // Background agents (e.g. Books with `.prohibited`) stay in the process list
        // without a switchable UI; accessory apps (Roocast) are not switch targets.
        let runningBundlePaths = Set(
            NSWorkspace.shared.runningApplications
                .filter { $0.activationPolicy == .regular }
                .compactMap { $0.bundleURL?.path }
                .map { Self.canonicalPath($0) }
        )

        // Detect Firefox profiles once; running state uses the same list (no double detect).
        let firefoxProfiles = ProfileManager.detectFirefoxProfiles()
        let runningFirefoxProfiles = ProfileManager.detectRunningProfiles(among: firefoxProfiles)
        var emittedFirefox = false

        func appendItem(url: URL, isRunning: Bool, profile: String? = nil) {
            let key = "\(Self.canonicalPath(url.path))#\(profile ?? "")"
            guard seenKeys.insert(key).inserted else { return }
            found.append(AppItem(url: url, isRunning: isRunning, profile: profile))
        }

        func consider(bundleURL fileURL: URL) {
            let isRunning = runningBundlePaths.contains(Self.canonicalPath(fileURL.path))

            // Check if this is Firefox with profiles
            if fileURL.lastPathComponent == "Firefox.app", !firefoxProfiles.isEmpty {
                // One Firefox.app on disk is enough — avoid duplicating profile rows
                // if the bundle appears under multiple search roots.
                guard !emittedFirefox else { return }
                emittedFirefox = true
                for profile in firefoxProfiles {
                    // Defense in depth: never list stub folders (no prefs, not running).
                    let profileIsRunning = runningFirefoxProfiles[profile.name] != nil
                    guard ProfileManager.hasPrefsJS(at: profile.path) || profileIsRunning else {
                        continue
                    }
                    appendItem(url: fileURL, isRunning: profileIsRunning, profile: profile.name)
                }
            } else {
                appendItem(url: fileURL, isRunning: isRunning)
            }
        }

        for baseURL in applicationSearchRoots {
            // NOTE: no `.skipsHiddenFiles` here — the root-owned /Applications/Safari.app
            // symlink into the Safari cryptex carries the UF_HIDDEN flag, so that option
            // silently dropped Safari from the index. Dot-files are filtered by name below.
            guard let enumerator = FileManager.default.enumerator(
                at: baseURL,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsPackageDescendants]
            ) else { continue }

            while let fileURL = enumerator.nextObject() as? URL {
                // Name-based hidden filter (replaces `.skipsHiddenFiles`, see note above).
                guard !fileURL.lastPathComponent.hasPrefix(".") else { continue }
                if fileURL.pathExtension == "app" {
                    consider(bundleURL: fileURL)
                }
            }
        }

        for bundleURL in extraApplicationBundles {
            guard FileManager.default.fileExists(atPath: bundleURL.path) else { continue }
            consider(bundleURL: bundleURL)
        }

        return found.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Resolve symlinks/firmlinks so indexed bundles match the path the running app
    /// reports: the running Safari announces the cryptex path
    /// (/System/Volumes/Preboot/Cryptexes/…) while the index holds the
    /// /Applications/Safari.app symlink — exact string comparison missed it.
    nonisolated static func canonicalPath(_ path: String) -> String {
        URL(fileURLWithPath: path).resolvingSymlinksInPath().path
    }

    func search(
        _ query: String,
        demoteLevels: [UUID: Int] = [:],
        usage: UsageRankingStore.Snapshot? = nil
    ) -> [AppItem] {
        // Zoxide mode: never spawn a process here — `filteredApps` runs during SwiftUI
        // body/layout. Sync `Process.waitUntilExit` nested the run loop and aborted
        // AttributeGraph (see Roocast-2026-10-22-110706.ips). Results come from
        // `scheduleZoxide(for:)` → `@Published zoxideItem`.
        if let keywords = Zoxide.keywords(from: query) {
            let key = Self.makeZoxideKey(keywords)
            if let item = zoxideItem, zoxideKey == key {
                return [item]
            }
            return []
        }

        // Nonactivating panel keeps the prior app frontmost — use it to drop
        // the app the user is already in from empty-query switch suggestions.
        // Canonicalize so cryptex / symlink paths still match indexed rows.
        let frontmostPath = NSWorkspace.shared.frontmostApplication?.bundleURL.map {
            Self.canonicalPath($0.path)
        }
        return AppSearch.results(
            query: query,
            apps: apps,
            frontmostPath: frontmostPath,
            selfPath: Self.canonicalPath(Bundle.main.bundlePath),
            demoteLevels: demoteLevels,
            usage: usage
        )
    }

    /// Kick off / cancel zoxide CLI work as the query changes. Safe to call from
    /// `onChange(of: query)` — never from a View body computed property.
    func scheduleZoxide(for query: String) {
        guard let keywords = Zoxide.keywords(from: query) else {
            clearZoxide()
            return
        }
        let key = Self.makeZoxideKey(keywords)
        // Already have a settled answer for this exact keyword set.
        if zoxideKey == key { return }

        // Drop the previous row so we never show a stale folder for a newer query.
        if zoxideItem != nil {
            zoxideItem = nil
        }
        zoxideKey = nil
        zoxideTask?.cancel()
        zoxideGeneration += 1
        let generation = zoxideGeneration
        FocusRestorer.log("zoxide: query gen=\(generation) \(keywords.joined(separator: " "))")

        zoxideTask = Task { [weak self] in
            let path = await Task.detached(priority: .userInitiated) {
                Zoxide.bestMatch(keywords: keywords)
            }.value
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self, generation == self.zoxideGeneration else { return }
                if let path {
                    self.zoxideItem = AppItem.zoxide(path: path)
                    self.zoxideKey = key
                    FocusRestorer.log("zoxide: match gen=\(generation) \(path)")
                } else {
                    self.zoxideItem = nil
                    self.zoxideKey = key
                    FocusRestorer.log("zoxide: no match gen=\(generation)")
                }
            }
        }
    }

    private func clearZoxide() {
        zoxideTask?.cancel()
        zoxideTask = nil
        zoxideGeneration += 1
        guard zoxideItem != nil || zoxideKey != nil else { return }
        zoxideItem = nil
        zoxideKey = nil
    }

    /// Test seam: publish a frecent match as if `scheduleZoxide` completed (no CLI).
    func publishZoxideMatchForTesting(path: String, keywords: [String]) {
        zoxideTask?.cancel()
        zoxideTask = nil
        zoxideGeneration += 1
        zoxideItem = AppItem.zoxide(path: path)
        zoxideKey = Self.makeZoxideKey(keywords)
    }

    private nonisolated static func makeZoxideKey(_ keywords: [String]) -> String {
        keywords.joined(separator: "\u{1f}")
    }

    /// Matches as the user types toward "quit" / "quit roocast".
    nonisolated static func matchesQuitCommand(_ query: String) -> Bool {
        AppSearch.matchesQuitCommand(query)
    }

    /// Matches as the user types toward "update" / "check for updates".
    nonisolated static func matchesCheckForUpdatesCommand(_ query: String) -> Bool {
        AppSearch.matchesCheckForUpdatesCommand(query)
    }

    /// Matches as the user types toward "uninstall" / "uninstall roocast".
    nonisolated static func matchesUninstallCommand(_ query: String) -> Bool {
        AppSearch.matchesUninstallCommand(query)
    }
}
