import Testing
@testable import GoodScrollCore

final class FakeSetter: DirectionSetting {
    var stored: ScrollDirection
    var applied: [ScrollDirection] = []

    init(_ stored: ScrollDirection = .natural) { self.stored = stored }

    func read() -> ScrollDirection { stored }
    func apply(_ direction: ScrollDirection) {
        applied.append(direction)
        stored = direction
    }
}

@Test func initReadsCurrentWithoutApplying() {
    let setter = FakeSetter(.normal)
    let controller = SwitchController(setter: setter)
    #expect(controller.direction == .normal)
    #expect(controller.isPaused == false)
    #expect(setter.applied == [])
}

@Test func mouseActivitySwitchesToNormal() {
    let setter = FakeSetter()
    let controller = SwitchController(setter: setter)
    controller.handle(.mouseActivity)
    #expect(setter.applied == [.normal])
    #expect(controller.direction == .normal)
}

@Test func repeatedSignalAppliesOnce() {
    let setter = FakeSetter()
    let controller = SwitchController(setter: setter)
    for _ in 0..<3 { controller.handle(.mouseActivity) }
    #expect(setter.applied == [.normal])
}

@Test func trackpadTouchSwitchesBack() {
    let setter = FakeSetter()
    let controller = SwitchController(setter: setter)
    controller.handle(.mouseActivity)
    controller.handle(.trackpadTouch)
    #expect(setter.applied == [.normal, .natural])
    #expect(controller.direction == .natural)
}

@Test func noMiceConnectedRestoresNatural() {
    let setter = FakeSetter(.normal)
    let controller = SwitchController(setter: setter)
    controller.handle(.noMiceConnected)
    #expect(setter.applied == [.natural])
    #expect(controller.direction == .natural)
}

@Test func pauseAppliesNaturalAndIgnoresSignals() {
    let setter = FakeSetter()
    let controller = SwitchController(setter: setter)
    controller.handle(.mouseActivity)
    controller.setPaused(true)
    #expect(setter.applied == [.normal, .natural])
    controller.handle(.mouseActivity)
    #expect(setter.applied == [.normal, .natural])
    #expect(controller.isPaused == true)
}

@Test func resumeWaitsForSignal() {
    let setter = FakeSetter()
    let controller = SwitchController(setter: setter)
    controller.setPaused(true)
    controller.setPaused(false)
    #expect(setter.applied == [])
    #expect(controller.isPaused == false)
    controller.handle(.mouseActivity)
    #expect(setter.applied == [.normal])
}

@Test func resyncAdoptsExternalChange() {
    let setter = FakeSetter()
    let controller = SwitchController(setter: setter)
    setter.stored = .normal
    controller.resync()
    #expect(controller.direction == .normal)
    #expect(setter.applied == [])
    controller.handle(.trackpadTouch)
    #expect(setter.applied == [.natural])
}

@Test func shutdownRestoresNatural() {
    let setter = FakeSetter()
    let controller = SwitchController(setter: setter)
    controller.handle(.mouseActivity)
    controller.shutdown()
    #expect(setter.applied.last == .natural)
    let count = setter.applied.count
    controller.shutdown()
    #expect(setter.applied.count == count)
}

@Test func onChangeFiresOnDirectionAndPauseChange() {
    let setter = FakeSetter()
    let controller = SwitchController(setter: setter)
    var calls = 0
    controller.onChange = { calls += 1 }
    controller.handle(.mouseActivity)
    controller.setPaused(true)
    controller.setPaused(false)
    #expect(calls == 3)
}

// The cached direction can be stale if something changed the setting without
// telling us. Leaving "normal" behind on quit or pause is the one outcome the
// app must never produce, so those paths re-read the real setting.

@Test func shutdownReReadsSettingBeforeDeciding() {
    let setter = FakeSetter()
    let controller = SwitchController(setter: setter)
    setter.stored = .normal
    controller.shutdown()
    #expect(setter.applied == [.natural])
}

@Test func pauseReReadsSettingBeforeDeciding() {
    let setter = FakeSetter()
    let controller = SwitchController(setter: setter)
    setter.stored = .normal
    controller.setPaused(true)
    #expect(setter.applied == [.natural])
    #expect(controller.direction == .natural)
}
