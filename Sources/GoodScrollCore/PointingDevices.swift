/// What we know about a HID pointing device when deciding whether it is a mouse.
public struct PointingDeviceInfo: Equatable, Sendable {
    public var name: String
    public var isBuiltIn: Bool

    public init(name: String, isBuiltIn: Bool) {
        self.name = name
        self.isBuiltIn = isBuiltIn
    }

    /// Trackpads also present themselves as HID mice, so they are excluded by
    /// being built in or by name; the HID descriptor does not tell them apart.
    public var isExternalMouse: Bool {
        !isBuiltIn && !name.lowercased().contains("trackpad")
    }
}

/// True for a HID input value that means the user is physically using the
/// device: movement, wheel, horizontal wheel, or a button press.
public func isActivityReport(usagePage: UInt32, usage: UInt32, value: Int) -> Bool {
    guard value != 0 else { return false }
    switch (usagePage, usage) {
    case (0x01, 0x30), (0x01, 0x31), (0x01, 0x38):  // Generic Desktop: X, Y, Wheel
        return true
    case (0x0C, 0x238):                             // Consumer: AC Pan
        return true
    case (0x09, _):                                 // Button
        return true
    default:
        return false
    }
}

/// Tracks which connected HID interfaces belong to external mice. One physical
/// mouse can expose several interfaces; each is counted on its own.
public struct MouseRegistry {
    private var mice: Set<UInt> = []

    public init() {}

    public mutating func add(id: UInt, info: PointingDeviceInfo) {
        if info.isExternalMouse { mice.insert(id) }
    }

    public mutating func remove(id: UInt) {
        mice.remove(id)
    }

    public func isMouse(id: UInt) -> Bool {
        mice.contains(id)
    }

    public var mouseCount: Int { mice.count }
}

/// What the result of opening the HID manager means for us.
public enum HIDOpenOutcome: Equatable, Sendable {
    case usable
    case needsAccess

    /// Only "not permitted" (missing Input Monitoring) makes the manager
    /// useless. Any other failure concerns a single device, e.g. one seized by
    /// another process, and the manager keeps working for the rest.
    public init(ioReturn: Int32) {
        let notPermitted = Int32(bitPattern: 0xE00002E2)  // kIOReturnNotPermitted
        self = ioReturn == notPermitted ? .needsAccess : .usable
    }
}
