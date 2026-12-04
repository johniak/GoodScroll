/// The system-wide scroll direction ("natural scrolling" on or off).
public enum ScrollDirection: Equatable, Sendable {
    case natural
    case normal
}

/// Something that tells us which input device the user just reached for.
public enum InputSignal: Equatable, Sendable {
    case mouseActivity
    case trackpadTouch
    case noMiceConnected
}

/// Reads and writes the real system setting.
public protocol DirectionSetting: AnyObject {
    func read() -> ScrollDirection
    func apply(_ direction: ScrollDirection)
}
