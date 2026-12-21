import ApplicationServices

/// Selects the end of the typed text, so that a paste replaces it in one step.
struct TailSelection {
    private let element: AXUIElement
    private let range: CFRange
    private let text: String

    /// Selects `text` right before the cursor. Nil if the field does not show exactly this text there.
    /// Some apps apply the selection late, so `isActive` has to confirm it before anything is replaced.
    init?(selecting text: String, in element: AXUIElement) {
        guard !text.isEmpty,
              let cursor = Self.selectedRange(of: element), cursor.length == 0,
              let value = Self.string(kAXValueAttribute, of: element) as NSString?,
              case let length = text.utf16.count,
              cursor.location >= length, cursor.location <= value.length,
              // Literal, because a field that stores umlauts as two characters has a different length.
              value.substring(to: cursor.location).utf16.suffix(length).elementsEqual(text.utf16) else { return nil }
        self.element = element
        self.text = text
        range = CFRange(location: cursor.location - length, length: length)
        guard Self.select(range, in: element) else { return nil }
    }

    var isActive: Bool {
        isRangeSelected && Self.string(kAXSelectedTextAttribute, of: element) == text
    }

    private var isRangeSelected: Bool {
        guard let current = Self.selectedRange(of: element) else { return false }
        return current.location == range.location && current.length == range.length
    }

    /// Puts the cursor back behind the text. A leftover selection would be lost with the next keystroke.
    func release() {
        // Some fields do not tell their selected text, so the range has to be enough here.
        guard isRangeSelected else { return }
        _ = Self.select(CFRange(location: range.location + range.length, length: 0), in: element)
    }

    private static func select(_ range: CFRange, in element: AXUIElement) -> Bool {
        var range = range
        guard let value = AXValueCreate(.cfRange, &range) else { return false }
        return AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, value) == .success
    }

    private static func selectedRange(of element: AXUIElement) -> CFRange? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &ref) == .success,
              let ref, CFGetTypeID(ref) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        return AXValueGetValue(ref as! AXValue, .cfRange, &range) ? range : nil
    }

    private static func string(_ attribute: String, of element: AXUIElement) -> String? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &ref) == .success else { return nil }
        return ref as? String
    }
}
