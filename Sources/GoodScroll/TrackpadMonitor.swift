import Foundation

private typealias ContactCallback = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32
private typealias CreateListFn = @convention(c) () -> UnsafeRawPointer?
private typealias RegisterFn = @convention(c) (UnsafeRawPointer, ContactCallback) -> Void
private typealias StartFn = @convention(c) (UnsafeRawPointer, Int32) -> Int32
private typealias StopFn = @convention(c) (UnsafeRawPointer) -> Int32

// The framework's callback carries no context pointer, so its target is global.
private var touchHandler: (() -> Void)?
// Written on the framework's callback thread, and reset from the main thread
// only while the devices are stopped.
private var previousFingerCount: Int32 = 0

private let contactCallback: ContactCallback = { _, _, fingerCount, _, _ in
    let previous = previousFingerCount
    previousFingerCount = fingerCount
    if previous == 0 && fingerCount >= 1 {
        DispatchQueue.main.async { touchHandler?() }
    }
    return 0
}

/// Reports the moment a finger lands on a trackpad, using the private
/// MultitouchSupport framework. A touch is the earliest signal available that
/// the user is about to scroll there.
final class TrackpadMonitor {
    private static let library = dlopen(
        "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_LAZY)

    private let onTouchBegan: () -> Void
    private var devices: CFArray?

    init(onTouchBegan: @escaping () -> Void) {
        self.onTouchBegan = onTouchBegan
    }

    /// Whether the private framework and the calls we need exist on this macOS.
    static var isAvailable: Bool {
        guard let library else { return false }
        let required = ["MTDeviceCreateList", "MTRegisterContactFrameCallback", "MTDeviceStart"]
        return required.allSatisfy { (name: String) in dlsym(library, name) != nil }
    }

    /// Number of multitouch devices, without starting any callbacks.
    static func deviceCount() -> Int {
        createDeviceList().map { CFArrayGetCount($0) } ?? 0
    }

    /// Returns the number of devices now being watched; 0 if the framework is unavailable.
    func start() -> Int {
        guard let library = Self.library,
              let register = dlsym(library, "MTRegisterContactFrameCallback"),
              let start = dlsym(library, "MTDeviceStart"),
              let list = Self.createDeviceList() else { return 0 }
        touchHandler = onTouchBegan
        devices = list
        Self.forEachDevice(in: list) { device in
            unsafeBitCast(register, to: RegisterFn.self)(device, contactCallback)
            _ = unsafeBitCast(start, to: StartFn.self)(device, 0)
        }
        return CFArrayGetCount(list)
    }

    /// Re-attaches to the devices; callbacks can stop arriving after sleep.
    func restart() {
        stop()
        _ = start()
    }

    /// Re-attaches only if a trackpad was connected or disconnected since the
    /// devices were last listed, so an unchanged setup is left undisturbed.
    func refreshIfDeviceCountChanged() {
        let watched = devices.map { CFArrayGetCount($0) } ?? 0
        if Self.deviceCount() != watched { restart() }
    }

    private func stop() {
        guard let library = Self.library, let list = devices else { return }
        let unregister = dlsym(library, "MTUnregisterContactFrameCallback")
        let stop = dlsym(library, "MTDeviceStop")
        Self.forEachDevice(in: list) { device in
            if let unregister { unsafeBitCast(unregister, to: RegisterFn.self)(device, contactCallback) }
            if let stop { _ = unsafeBitCast(stop, to: StopFn.self)(device) }
        }
        devices = nil
        previousFingerCount = 0
        // A callback may still be in flight; keep the devices alive a little longer.
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { _ = list }
    }

    private static func createDeviceList() -> CFArray? {
        guard let library, let create = dlsym(library, "MTDeviceCreateList"),
              let raw = unsafeBitCast(create, to: CreateListFn.self)() else { return nil }
        return Unmanaged<CFArray>.fromOpaque(raw).takeRetainedValue()
    }

    private static func forEachDevice(in list: CFArray, _ body: (UnsafeRawPointer) -> Void) {
        for index in 0..<CFArrayGetCount(list) {
            if let device = CFArrayGetValueAtIndex(list, index) { body(device) }
        }
    }
}
