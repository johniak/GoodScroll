import Testing
@testable import GoodScrollCore

private let mouse = PointingDeviceInfo(name: "MX Master 3", isBuiltIn: false)
private let builtIn = PointingDeviceInfo(name: "Apple Internal Keyboard / Trackpad", isBuiltIn: true)

@Test func externalMouseIsMouse() {
    #expect(mouse.isExternalMouse)
}

@Test func builtInIsNotMouse() {
    #expect(!builtIn.isExternalMouse)
}

@Test func externalTrackpadIsNotMouse() {
    #expect(!PointingDeviceInfo(name: "Magic TRACKPAD", isBuiltIn: false).isExternalMouse)
}

@Test func activityReports() {
    #expect(isActivityReport(usagePage: 0x01, usage: 0x30, value: 5))    // X
    #expect(isActivityReport(usagePage: 0x01, usage: 0x31, value: -3))   // Y
    #expect(isActivityReport(usagePage: 0x01, usage: 0x38, value: 1))    // wheel
    #expect(isActivityReport(usagePage: 0x0C, usage: 0x238, value: 1))   // horizontal wheel (AC Pan)
    #expect(isActivityReport(usagePage: 0x09, usage: 1, value: 1))       // button
}

@Test func nonActivityReports() {
    #expect(!isActivityReport(usagePage: 0x01, usage: 0x30, value: 0))
    #expect(!isActivityReport(usagePage: 0x09, usage: 1, value: 0))
    #expect(!isActivityReport(usagePage: 0xFF43, usage: 0x0202, value: 1))
    #expect(!isActivityReport(usagePage: 0x01, usage: 0x39, value: 1))
}

@Test func registryCountsInterfacesSeparately() {
    var registry = MouseRegistry()
    registry.add(id: 1, info: mouse)
    registry.add(id: 2, info: mouse)
    #expect(registry.mouseCount == 2)
    #expect(registry.isMouse(id: 1))
    registry.remove(id: 1)
    #expect(registry.mouseCount == 1)
    registry.remove(id: 2)
    #expect(registry.mouseCount == 0)
}

@Test func registryIgnoresTrackpads() {
    var registry = MouseRegistry()
    registry.add(id: 3, info: builtIn)
    #expect(registry.mouseCount == 0)
    #expect(!registry.isMouse(id: 3))
}

@Test func registryRemoveUnknownIsNoOp() {
    var registry = MouseRegistry()
    registry.add(id: 1, info: mouse)
    registry.remove(id: 99)
    #expect(registry.mouseCount == 1)
}

@Test func hidOpenNotPermittedNeedsAccess() {
    #expect(HIDOpenOutcome(ioReturn: Int32(bitPattern: 0xE00002E2)) == .needsAccess)
}

@Test func hidOpenSuccessIsUsable() {
    #expect(HIDOpenOutcome(ioReturn: 0) == .usable)
}

@Test func hidOpenOtherFailureIsStillUsable() {
    // e.g. kIOReturnExclusiveAccess: one device is seized by another process,
    // the manager still works for the rest.
    #expect(HIDOpenOutcome(ioReturn: Int32(bitPattern: 0xE00002C5)) == .usable)
}
