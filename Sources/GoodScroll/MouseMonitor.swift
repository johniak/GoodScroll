import Foundation
import IOKit
import IOKit.hid
import GoodScrollCore

/// Watches raw HID reports from external mice. It only observes devices; it
/// never sees or alters the scroll events applications receive.
final class MouseMonitor {
    private var manager: IOHIDManager?
    private var registry = MouseRegistry()
    private let onActivity: () -> Void
    private let onMouseCountChange: (Int) -> Void

    /// Called when any pointing device, mouse or trackpad, appears or disappears.
    var onDevicesChanged: (() -> Void)?

    var mouseCount: Int { registry.mouseCount }

    /// False until the HID manager has opened, which needs Input Monitoring.
    /// An open manager says nothing about access granted or revoked later.
    var isOpen: Bool { manager != nil }

    static var accessGranted: Bool {
        IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
    }

    static func requestAccess() {
        _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
    }

    init(onActivity: @escaping () -> Void, onMouseCountChange: @escaping (Int) -> Void) {
        self.onActivity = onActivity
        self.onMouseCountChange = onMouseCountChange
    }

    /// Returns whether the HID manager is open. `mouseCount` is valid on return.
    /// Safe to call again after a failure, e.g. once access has been granted.
    func start() -> Bool {
        if isOpen { return true }
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching: [[String: Any]] = [
            [kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop, kIOHIDDeviceUsageKey: kHIDUsage_GD_Mouse],
            [kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop, kIOHIDDeviceUsageKey: kHIDUsage_GD_Pointer],
        ]
        IOHIDManagerSetDeviceMatchingMultiple(manager, matching as CFArray)

        // The monitor lives for the whole process, so an unretained context is safe.
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, _, _, device in
            MouseMonitor.from(context).deviceAdded(device)
        }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, device in
            MouseMonitor.from(context).deviceRemoved(device)
        }, context)
        IOHIDManagerRegisterInputValueCallback(manager, { context, _, _, value in
            MouseMonitor.from(context).valueReceived(value)
        }, context)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)

        let result = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        guard HIDOpenOutcome(ioReturn: result) == .usable else {
            IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
            return false
        }
        self.manager = manager
        // Matching callbacks arrive later on the run loop; seed the registry now.
        if let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> {
            for device in devices { registry.add(id: Self.id(of: device), info: Self.info(of: device)) }
        }
        return true
    }

    /// Rebuilds the HID manager. Devices that failed to open for lack of
    /// access are not retried by the old one once access is granted.
    func restart() -> Bool {
        if let manager {
            IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
            IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        manager = nil
        registry = MouseRegistry()
        return start()
    }

    private static func from(_ context: UnsafeMutableRawPointer?) -> MouseMonitor {
        Unmanaged<MouseMonitor>.fromOpaque(context!).takeUnretainedValue()
    }

    private static func id(of device: IOHIDDevice) -> UInt {
        UInt(bitPattern: Unmanaged.passUnretained(device).toOpaque())
    }

    private static func info(of device: IOHIDDevice) -> PointingDeviceInfo {
        PointingDeviceInfo(
            name: IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String ?? "",
            isBuiltIn: IOHIDDeviceGetProperty(device, kIOHIDBuiltInKey as CFString) as? Bool ?? false)
    }

    private func deviceAdded(_ device: IOHIDDevice) {
        updateRegistry { $0.add(id: Self.id(of: device), info: Self.info(of: device)) }
        onDevicesChanged?()
    }

    private func deviceRemoved(_ device: IOHIDDevice) {
        updateRegistry { $0.remove(id: Self.id(of: device)) }
        onDevicesChanged?()
    }

    private func updateRegistry(_ change: (inout MouseRegistry) -> Void) {
        let before = registry.mouseCount
        change(&registry)
        if registry.mouseCount != before { onMouseCountChange(registry.mouseCount) }
    }

    private func valueReceived(_ value: IOHIDValue) {
        let element = IOHIDValueGetElement(value)
        guard isActivityReport(usagePage: IOHIDElementGetUsagePage(element),
                               usage: IOHIDElementGetUsage(element),
                               value: IOHIDValueGetIntegerValue(value)),
              registry.isMouse(id: Self.id(of: IOHIDElementGetDevice(element))) else { return }
        onActivity()
    }
}
