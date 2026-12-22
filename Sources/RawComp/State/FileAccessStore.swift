import Foundation
import os

/// Keeps files the user opened readable after a relaunch.
///
/// In the App Sandbox a file is only readable while the app runs that was given it. Workspaces,
/// sessions and the recent sessions remember paths, so each path needs a security-scoped bookmark
/// to be opened again. Outside the sandbox every path stays readable and nothing is stored.
final class FileAccessStore: Sendable {
    static let shared = FileAccessStore(
        storageURL: isSandboxed
            ? URL.applicationSupportDirectory.appending(path: "RawComp/FileAccess.plist", directoryHint: .notDirectory)
            : nil
    )

    private static var isSandboxed: Bool {
        ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil
    }

    private struct Entry: Codable {
        var path: String
        var bookmark: Data
    }

    private struct State {
        /// Most recently used first. Nil until the file was read.
        var entries: [Entry]?
        /// Access is kept until the app quits, so start it only once per file.
        var openedPaths: [String: URL] = [:]
    }

    private static let maxEntries = 500

    private let storageURL: URL?
    private let state = OSAllocatedUnfairLock(initialState: State())

    init(storageURL: URL?) {
        self.storageURL = storageURL
    }

    /// Call while the file is readable, for example after it was chosen and loaded.
    func remember(_ url: URL) {
        guard let storageURL, !Self.isInsideContainer(url) else {
            return
        }

        let path = url.standardizedFileURL.path
        do {
            let bookmark = try url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess])
            try state.withLock { state in
                var entries = state.entries ?? Self.read(from: storageURL)
                entries.removeAll { $0.path == path }
                entries.insert(Entry(path: path, bookmark: bookmark), at: 0)
                entries = Array(entries.prefix(Self.maxEntries))
                state.entries = entries
                try Self.write(entries, to: storageURL)
            }
        } catch {
            Logger.fileAccess.error("Could not remember a file: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Makes a remembered file readable again. Returns its current location, which differs from
    /// `url` if the file was moved, or `url` itself if there is nothing to restore.
    func restore(_ url: URL) -> URL {
        guard let storageURL, !FileManager.default.isReadableFile(atPath: url.path) else {
            return url
        }

        let path = url.standardizedFileURL.path
        return state.withLock { state in
            if let opened = state.openedPaths[path] {
                return opened
            }

            let entries = state.entries ?? Self.read(from: storageURL)
            state.entries = entries

            var isStale = false
            guard
                let entry = entries.first(where: { $0.path == path }),
                let resolved = try? URL(
                    resolvingBookmarkData: entry.bookmark,
                    options: [.withSecurityScope, .withoutUI, .withoutMounting],
                    bookmarkDataIsStale: &isStale
                ),
                resolved.startAccessingSecurityScopedResource()
            else {
                return url
            }

            state.openedPaths[path] = resolved
            return resolved
        }
    }

    private static func isInsideContainer(_ url: URL) -> Bool {
        url.standardizedFileURL.path.hasPrefix(NSHomeDirectory() + "/")
    }

    private static func read(from url: URL) -> [Entry] {
        guard let data = try? Data(contentsOf: url) else {
            return []
        }
        return (try? PropertyListDecoder().decode([Entry].self, from: data)) ?? []
    }

    private static func write(_ entries: [Entry], to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try encoder.encode(entries).write(to: url, options: .atomic)
    }
}

private extension Logger {
    static let fileAccess = Logger(subsystem: "com.rawcomp.app", category: "file-access")
}
