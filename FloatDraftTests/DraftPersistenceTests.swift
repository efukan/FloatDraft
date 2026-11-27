import Foundation
import Testing
@testable import FloatDraft

struct DraftPersistenceTests {
    private let environment = TestEnvironment()

    @Test func emptyStoreLoadsEmptyDraft() {
        #expect(environment.makeDraftStore().load() == .empty)
    }

    @Test func snapshotRoundTrips() {
        let store = environment.makeDraftStore()
        let snapshot = DraftSnapshot(text: "下書き 🍣\nline 2", selection: NSRange(location: 4, length: 2))
        store.save(snapshot)
        #expect(environment.makeDraftStore().load() == snapshot)
        #expect(FileManager.default.fileExists(atPath: environment.draftURL.path(percentEncoded: false)))
    }

    @Test func migratesLegacyUserDefaultsDraftOnceAndClearsLegacyKeys() {
        environment.defaults.set("legacy draft", forKey: "draft.text")
        environment.defaults.set(2, forKey: "draft.selectionLocation")
        environment.defaults.set(4, forKey: "draft.selectionLength")

        let loaded = environment.makeDraftStore().load()
        #expect(loaded == DraftSnapshot(text: "legacy draft", selection: NSRange(location: 2, length: 4)))
        #expect(FileManager.default.fileExists(atPath: environment.draftURL.path(percentEncoded: false)))
        #expect(environment.defaults.object(forKey: "draft.text") == nil)
        #expect(environment.defaults.object(forKey: "draft.selectionLocation") == nil)
        #expect(environment.defaults.object(forKey: "draft.selectionLength") == nil)
        // Reloading reads from the migrated file.
        #expect(environment.makeDraftStore().load() == loaded)
    }

    @Test func staleSelectionIsClampedToText() {
        environment.defaults.set("abc", forKey: "draft.text")
        environment.defaults.set(10, forKey: "draft.selectionLocation")
        environment.defaults.set(5, forKey: "draft.selectionLength")
        #expect(environment.makeDraftStore().load().selection == NSRange(location: 3, length: 0))
    }

    @Test func largeDraftRoundTripsWithoutUserDefaults() {
        // Larger than the ~4 MB sandboxed UserDefaults limit.
        let largeText = String(repeating: "a", count: 5_000_000)
        let snapshot = DraftSnapshot(text: largeText, selection: NSRange(location: 5_000_000, length: 0))
        environment.makeDraftStore().save(snapshot)
        #expect(environment.makeDraftStore().load() == snapshot)
        #expect(environment.defaults.object(forKey: "draft.text") == nil)
    }

    @Test func unreadableDraftFileFallsBackToEmpty() throws {
        try FileManager.default.createDirectory(at: environment.draftURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: environment.draftURL)
        #expect(environment.makeDraftStore().load() == .empty)
    }

    @Test func editorRestoresSavedDraftOnLaunch() {
        environment.makeDraftStore()
            .save(DraftSnapshot(text: "restored", selection: NSRange(location: 3, length: 2)))
        let editor = environment.makeEditor()
        #expect(editor.textView.string == "restored")
        #expect(editor.textView.selectedRange() == NSRange(location: 3, length: 2))
    }

    @Test func restoredDraftStartsWithEmptyUndoHistory() {
        environment.makeDraftStore().save(DraftSnapshot(text: "restored", selection: NSRange()))
        let editor = environment.makeEditor()
        #expect(editor.textView.undoManager?.canUndo != true)
    }

    @Test func replaceAllIsOneUndoStep() {
        let controller = environment.makePanelController()
        _ = controller.panel
        let editor = controller.editor
        editor.textView.string = "before"
        #expect(editor.replaceAll(with: "after", actionName: "Test"))
        #expect(editor.textView.string == "after")
        editor.textView.undoManager?.undo()
        #expect(editor.textView.string == "before")
    }
}
