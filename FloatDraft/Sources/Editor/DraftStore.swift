import Foundation

/// The unfinished draft: text plus caret/selection, restored on the next open and next launch.
struct DraftSnapshot: Equatable {
    var text: String
    /// UTF-16 range, as used by NSTextView.
    var selection: NSRange

    static let empty = DraftSnapshot(text: "", selection: NSRange(location: 0, length: 0))
}

/// Persists the current draft as JSON in the sandbox container's Application Support directory.
/// Storing drafts as a file avoids `UserDefaults` size limits (~4 MB in sandboxed apps) and prevents
/// large drafts from stalling `cfprefsd` on every autosave. Migrates any legacy `UserDefaults` draft once.
final class DraftStore {
    private enum LegacyKey {
        static let text = "draft.text"
        static let selectionLocation = "draft.selectionLocation"
        static let selectionLength = "draft.selectionLength"
    }

    private struct StoredDraft: Codable {
        var text: String
        var selectionLocation: Int
        var selectionLength: Int
    }

    private let fileURL: URL
    private let legacyDefaults: UserDefaults?

    init(fileURL: URL = DraftStore.defaultFileURL, legacyDefaults: UserDefaults? = .standard) {
        self.fileURL = fileURL
        self.legacyDefaults = legacyDefaults
    }

    static var defaultFileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appending(path: Bundle.main.bundleIdentifier ?? "FloatDraft").appending(path: "draft.json")
    }

    func load() -> DraftSnapshot {
        if FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)) {
            if let data = try? Data(contentsOf: fileURL),
               let stored = try? JSONDecoder().decode(StoredDraft.self, from: data) {
                return clampedSnapshot(text: stored.text,
                                       rawLocation: stored.selectionLocation,
                                       rawLength: stored.selectionLength)
            }
            return .empty
        }
        return migrateLegacyDraftIfPresent() ?? .empty
    }

    func save(_ snapshot: DraftSnapshot) {
        let stored = StoredDraft(
            text: snapshot.text,
            selectionLocation: snapshot.selection.location,
            selectionLength: snapshot.selection.length
        )
        do {
            try writeStoredDraft(stored)
            clearLegacyKeys()
        } catch {
            // Autosave runs while typing: a disk error must never crash or block editing.
        }
    }

    private func migrateLegacyDraftIfPresent() -> DraftSnapshot? {
        guard let legacyDefaults, let text = legacyDefaults.string(forKey: LegacyKey.text) else { return nil }
        let snapshot = clampedSnapshot(
            text: text,
            rawLocation: legacyDefaults.integer(forKey: LegacyKey.selectionLocation),
            rawLength: legacyDefaults.integer(forKey: LegacyKey.selectionLength)
        )
        let stored = StoredDraft(
            text: snapshot.text,
            selectionLocation: snapshot.selection.location,
            selectionLength: snapshot.selection.length
        )
        // Clear legacy UserDefaults only after the file is written, so a failed migration never loses data.
        if (try? writeStoredDraft(stored)) != nil {
            clearLegacyKeys()
        }
        return snapshot
    }

    private func writeStoredDraft(_ stored: StoredDraft) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory,
                                                withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try? FileManager.default.setAttributes([.posixPermissions: 0o700],
                                               ofItemAtPath: directory.path(percentEncoded: false))
        try JSONEncoder().encode(stored).write(to: fileURL, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600],
                                               ofItemAtPath: fileURL.path(percentEncoded: false))
    }

    private func clearLegacyKeys() {
        guard let legacyDefaults else { return }
        legacyDefaults.removeObject(forKey: LegacyKey.text)
        legacyDefaults.removeObject(forKey: LegacyKey.selectionLocation)
        legacyDefaults.removeObject(forKey: LegacyKey.selectionLength)
    }

    private func clampedSnapshot(text: String, rawLocation: Int, rawLength: Int) -> DraftSnapshot {
        let length = (text as NSString).length
        // Clamp: a stale or hand-edited selection must never point past the text.
        let location = min(max(rawLocation, 0), length)
        let selectionLength = min(max(rawLength, 0), length - location)
        return DraftSnapshot(text: text, selection: NSRange(location: location, length: selectionLength))
    }
}
