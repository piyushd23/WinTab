import ApplicationServices
import Foundation

/// A thin, hashable wrapper over `AXUIElement`. Equality follows the element itself, so two
/// references to the same window compare equal.
///
/// Every call here is synchronous interprocess communication. Never call these on the main thread.
struct AXElement: Hashable, @unchecked Sendable {
    let raw: AXUIElement

    /// The default timeout is six seconds; a hung app must not hold a worker that long.
    /// Setting it on the system-wide element applies it to every element in this process.
    private static let setTimeout: Void = {
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.5)
    }()

    static func application(_ pid: pid_t) -> AXElement {
        _ = setTimeout
        return AXElement(raw: AXUIElementCreateApplication(pid))
    }

    static func == (lhs: AXElement, rhs: AXElement) -> Bool { CFEqual(lhs.raw, rhs.raw) }
    func hash(into hasher: inout Hasher) { hasher.combine(CFHash(raw)) }

    func value(_ attribute: String) -> (value: CFTypeRef?, error: AXError) {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(raw, attribute as CFString, &value)
        return (value, error)
    }

    func string(_ attribute: String) -> String? { value(attribute).value as? String }
    func bool(_ attribute: String) -> Bool? { value(attribute).value as? Bool }
    func element(_ attribute: String) -> AXElement? { Self.element(value(attribute).value) }

    func elements(_ attribute: String) -> (elements: [AXElement], error: AXError) {
        let (value, error) = value(attribute)
        return ((value as? [AXUIElement] ?? []).map(AXElement.init), error)
    }

    /// Reads several attributes in one round trip. Unsupported ones come back as nil.
    func values(_ attributes: [String]) -> (values: [CFTypeRef?], error: AXError) {
        var result: CFArray?
        let error = AXUIElementCopyMultipleAttributeValues(raw, attributes as CFArray, [], &result)
        guard error == .success, let array = result as [CFTypeRef]?, array.count == attributes.count else {
            return (Array(repeating: nil, count: attributes.count), error == .success ? .failure : error)
        }
        let values = array.map { value -> CFTypeRef? in
            // Failures are reported inline as AXValues of type `axError`.
            if CFGetTypeID(value) == AXValueGetTypeID(),
               AXValueGetType(unsafeBitCast(value, to: AXValue.self)) == .axError { return nil }
            return value
        }
        return (values, error)
    }

    @discardableResult
    func set(_ attribute: String, _ value: Bool) -> AXError {
        AXUIElementSetAttributeValue(raw, attribute as CFString, value as CFBoolean)
    }

    @discardableResult
    func perform(_ action: String) -> AXError {
        AXUIElementPerformAction(raw, action as CFString)
    }

    static func element(_ value: CFTypeRef?) -> AXElement? {
        guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return AXElement(raw: unsafeBitCast(value, to: AXUIElement.self))
    }

    static func rect(position: CFTypeRef?, size: CFTypeRef?) -> CGRect? {
        var rect = CGRect.zero
        guard let position, let size,
              CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID(),
              AXValueGetValue(unsafeBitCast(position, to: AXValue.self), .cgPoint, &rect.origin),
              AXValueGetValue(unsafeBitCast(size, to: AXValue.self), .cgSize, &rect.size) else { return nil }
        return rect
    }
}

extension WindowRef {
    var axElement: AXElement? { base.base as? AXElement }
}
