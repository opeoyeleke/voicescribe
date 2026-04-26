import AppKit
import ApplicationServices

/// Injects text into the currently focused text field in any macOS app.
/// Uses AXUIElement (Accessibility API) as primary method, clipboard as fallback.
class TextInjectionService {

    // MARK: - Main Entry Point

    /// Injects text at the current cursor position in the focused app.
    /// - Parameter text: The formatted text to inject
    /// - Returns: Whether injection succeeded via Accessibility API (vs clipboard fallback)
    @discardableResult
    func inject(text: String) -> Bool {
        // Try Accessibility API first
        if injectViaAccessibility(text: text) {
            return true
        }

        // Fallback: paste via clipboard
        injectViaClipboard(text: text)
        return false
    }

    // MARK: - Accessibility Injection

    private func injectViaAccessibility(text: String) -> Bool {
        guard AXIsProcessTrusted() else {
            print("[TextInjection] Accessibility not trusted — requesting permission")
            return false
        }

        // Get the system-wide focused element
        let systemElement = AXUIElementCreateSystemWide()
        var focusedElement: AnyObject?
        let result = AXUIElementCopyAttributeValue(systemElement, kAXFocusedUIElementAttribute as CFString, &focusedElement)

        guard result == .success, let element = focusedElement else {
            return false
        }

        let axElement = element as! AXUIElement

        // Try to get current selected text range
        var selectedRange: AnyObject?
        AXUIElementCopyAttributeValue(axElement, kAXSelectedTextRangeAttribute as CFString, &selectedRange)

        // Try setting value directly (works for simple text fields)
        if setValueDirectly(element: axElement, text: text) {
            return true
        }

        // Try inserting at cursor position
        if insertAtCursor(element: axElement, text: text) {
            return true
        }

        return false
    }

    private func setValueDirectly(element: AXUIElement, text: String) -> Bool {
        // Get current value
        var currentValue: AnyObject?
        guard AXUIElementCopyAttributeValue(element, kAXValueAttribute as CFString, &currentValue) == .success,
              let current = currentValue as? String else {
            return false
        }

        // Get selected range to insert at cursor
        var rangeValue: AnyObject?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &rangeValue) == .success,
              let cfRange = rangeValue,
              CFGetTypeID(cfRange) == AXValueGetTypeID() else {
            return false
        }

        var range = CFRange()
        guard AXValueGetValue(cfRange as! AXValue, .cfRange, &range) else {
            return false
        }

        // Replace selected text or insert at cursor
        let nsString = current as NSString
        let safeLocation = min(range.location, nsString.length)
        let safeLength = min(range.length, nsString.length - safeLocation)
        let newString = nsString.replacingCharacters(in: NSRange(location: safeLocation, length: safeLength), with: text)

        let setResult = AXUIElementSetAttributeValue(element, kAXValueAttribute as CFString, newString as CFTypeRef)
        return setResult == .success
    }

    private func insertAtCursor(element: AXUIElement, text: String) -> Bool {
        // Some apps support kAXSelectedTextAttribute for insertion
        let result = AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString, text as CFTypeRef)
        return result == .success
    }

    // MARK: - Clipboard Fallback

    private func injectViaClipboard(text: String) {
        let pasteboard = NSPasteboard.general
        let previousContents = pasteboard.string(forType: .string)

        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        // Mark the entry transient so clipboard managers (Raycast, Paste, Maccy,
        // Pastebot, etc.) skip recording it. Convention from nspasteboard.org.
        pasteboard.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))

        // Simulate Cmd+V
        simulatePaste()

        // Restore previous clipboard after a short delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            if let previous = previousContents {
                pasteboard.clearContents()
                pasteboard.setString(previous, forType: .string)
            }
        }
    }

    private func simulatePaste() {
        let source = CGEventSource(stateID: .hidSystemState)

        let cmdDown = CGEvent(keyboardEventSource: source, virtualKey: 0x37, keyDown: true) // Command
        cmdDown?.flags = .maskCommand
        cmdDown?.post(tap: .cgSessionEventTap)

        let vDown = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true) // V
        vDown?.flags = .maskCommand
        vDown?.post(tap: .cgSessionEventTap)

        let vUp = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false)
        vUp?.flags = .maskCommand
        vUp?.post(tap: .cgSessionEventTap)

        let cmdUp = CGEvent(keyboardEventSource: source, virtualKey: 0x37, keyDown: false)
        cmdUp?.post(tap: .cgSessionEventTap)
    }

    // MARK: - Copy to Clipboard Only

    func copyToClipboard(text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
