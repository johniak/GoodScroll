import Foundation
import GoodScrollCore

enum SetterError: Error {
    case symbolsMissing
}

/// Changes the real macOS scroll-direction setting so it takes effect at once.
///
/// There is no public API for this. The live switch is a private WindowServer
/// call; the preference write and notification keep System Settings and the
/// next login in agreement with it.
final class SystemDirectionSetter: DirectionSetting {
    static let changeNotification = Notification.Name("SwipeScrollDirectionDidChangeNotification")

    private typealias SetFn = @convention(c) (Int32, Bool) -> Void
    private typealias ConnectionFn = @convention(c) () -> Int32

    private static let preferenceKey = "com.apple.swipescrolldirection" as CFString

    private let setSwipeScrollDirection: SetFn
    private let defaultConnection: ConnectionFn

    init() throws {
        guard let skyLight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
              let set = dlsym(skyLight, "CGSSetSwipeScrollDirection"),
              let connection = dlsym(skyLight, "_CGSDefaultConnection") else {
            throw SetterError.symbolsMissing
        }
        setSwipeScrollDirection = unsafeBitCast(set, to: SetFn.self)
        defaultConnection = unsafeBitCast(connection, to: ConnectionFn.self)
    }

    /// The persisted setting. A missing key means the system default, natural.
    static func readPreference() -> ScrollDirection {
        // Pick up changes made by other processes, e.g. System Settings.
        CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
        let value = CFPreferencesCopyAppValue(preferenceKey, kCFPreferencesAnyApplication) as? Bool
        return (value ?? true) ? .natural : .normal
    }

    func read() -> ScrollDirection {
        Self.readPreference()
    }

    func apply(_ direction: ScrollDirection) {
        let natural = direction == .natural
        setSwipeScrollDirection(defaultConnection(), natural)
        CFPreferencesSetAppValue(Self.preferenceKey, natural ? kCFBooleanTrue : kCFBooleanFalse, kCFPreferencesAnyApplication)
        CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
        DistributedNotificationCenter.default().postNotificationName(
            Self.changeNotification, object: nil, userInfo: nil, deliverImmediately: true)
    }
}
