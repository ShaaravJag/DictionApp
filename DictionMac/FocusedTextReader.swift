import AppKit
import ApplicationServices
import DictationCore

/// Reads the text just before and after the cursor in the focused app, using
/// the Accessibility API (the same permission the hotkey already needs).
@MainActor
enum FocusedTextReader {
    struct Snapshot {
        var context: InsertionContext
        var pid: pid_t?
        var element: AXUIElement?
    }

    private static let charactersBefore = 200
    private static let charactersAfter = 20
    private static let timeout: Float = 0.15
    private static var accessibilityEnabledPIDs = Set<pid_t>()

    /// Electron (Slack, VS Code, the Claude app, Discord) and Chromium only build their
    /// accessibility tree when asked. Call this early (on key press) so it's ready
    /// by the time we read the text.
    static func prepareFrontmostApp() {
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        let pid = app.processIdentifier
        guard !accessibilityEnabledPIDs.contains(pid) else { return }
        accessibilityEnabledPIDs.insert(pid)
        let element = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(element, timeout)
        AXUIElementSetAttributeValue(element, "AXManualAccessibility" as CFString, kCFBooleanTrue)
    }

    static func read() -> Snapshot {
        guard let app = NSWorkspace.shared.frontmostApplication else {
            return Snapshot(context: .unknown)
        }
        let pid = app.processIdentifier
        let appElement = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appElement, timeout)

        guard let element: AXUIElement = copyAttribute(appElement, kAXFocusedUIElementAttribute) else {
            return Snapshot(context: .unknown, pid: pid)
        }
        AXUIElementSetMessagingTimeout(element, timeout)

        let role: String? = copyAttribute(element, kAXRoleAttribute)
        let subrole: String? = copyAttribute(element, kAXSubroleAttribute)
        if role == "AXSecureTextField" || subrole == "AXSecureTextField" {
            return Snapshot(context: .unknown, pid: pid, element: element)
        }

        guard let rangeValue: AXValue = copyAttribute(element, kAXSelectedTextRangeAttribute) else {
            return Snapshot(context: .unknown, pid: pid, element: element)
        }
        var selection = CFRange()
        guard AXValueGetValue(rangeValue, .cfRange, &selection), selection.location >= 0 else {
            return Snapshot(context: .unknown, pid: pid, element: element)
        }

        let totalLength: Int? = copyAttribute(element, kAXNumberOfCharactersAttribute)
        let beforeStart = max(0, selection.location - charactersBefore)
        let afterStart = selection.location + selection.length
        let afterLength = totalLength.map { max(0, min(charactersAfter, $0 - afterStart)) } ?? charactersAfter

        var before = string(
            in: element, range: CFRange(location: beforeStart, length: selection.location - beforeStart))
        var after =
            afterLength > 0 ? string(in: element, range: CFRange(location: afterStart, length: afterLength)) : ""

        // Some apps don't support ranged reads: fall back to slicing the full value.
        if before == nil || after == nil, let value: String = copyAttribute(element, kAXValueAttribute) {
            let ns = value as NSString
            if before == nil, selection.location <= ns.length {
                before = ns.substring(with: NSRange(location: beforeStart, length: selection.location - beforeStart))
            }
            if after == nil, afterStart <= ns.length {
                after = ns.substring(
                    with: NSRange(location: afterStart, length: min(charactersAfter, ns.length - afterStart)))
            }
        }

        // Some apps report a cursor but no text at all; treat that as unknown.
        if before == nil && after == nil {
            return Snapshot(context: .unknown, pid: pid, element: element)
        }
        return Snapshot(context: InsertionContext(textBefore: before, textAfter: after), pid: pid, element: element)
    }

    private static func string(in element: AXUIElement, range: CFRange) -> String? {
        if range.length == 0 { return "" }
        var cfRange = range
        guard let rangeValue = AXValueCreate(.cfRange, &cfRange) else { return nil }
        var result: CFTypeRef?
        let error = AXUIElementCopyParameterizedAttributeValue(
            element, kAXStringForRangeParameterizedAttribute as CFString, rangeValue, &result
        )
        guard error == .success else { return nil }
        return result as? String
    }

    private static func copyAttribute<T>(_ element: AXUIElement, _ attribute: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success, let value else {
            return nil
        }
        if T.self == AXUIElement.self {
            guard CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
            return (value as! T)
        }
        if T.self == AXValue.self {
            guard CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
            return (value as! T)
        }
        return value as? T
    }
}

/// Decides which words are names (and keep their capital mid-sentence) and which are everyday words.
/// Shared by the whole app.
let wordLists = WordLists(isSpelledRight: {
    NSSpellChecker.shared.checkSpelling(of: $0, startingAt: 0).location == NSNotFound
})
