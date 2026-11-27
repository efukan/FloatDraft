import AppKit

/// The only place FloatDraft touches the pasteboard. Write-only by design (E18): reading would
/// trigger the system's paste-privacy prompt and is never needed.
enum Clipboard {
    @discardableResult
    static func write(_ text: String, to pasteboard: NSPasteboard) -> Bool {
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string)
    }
}
