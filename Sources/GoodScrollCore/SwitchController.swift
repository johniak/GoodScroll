/// Decides when the system scroll direction should change.
///
/// Mouse activity selects `.normal`; a trackpad touch or having no mouse
/// connected selects `.natural`, which is also the resting state whenever the
/// controller is paused or shut down. Those two paths re-read the real setting
/// first, so a stale cached value can never leave "normal" behind.
public final class SwitchController {
    public private(set) var direction: ScrollDirection
    public private(set) var isPaused = false
    public var onChange: (() -> Void)?

    private let setter: DirectionSetting

    public init(setter: DirectionSetting) {
        self.setter = setter
        self.direction = setter.read()
    }

    public func handle(_ signal: InputSignal) {
        guard !isPaused else { return }
        let target: ScrollDirection = signal == .mouseActivity ? .normal : .natural
        if set(target) { onChange?() }
    }

    public func setPaused(_ paused: Bool) {
        guard paused != isPaused else { return }
        isPaused = paused
        if paused {
            direction = setter.read()
            set(.natural)
        }
        onChange?()
    }

    /// Adopts a change made outside the app (e.g. in System Settings).
    public func resync() {
        let actual = setter.read()
        guard actual != direction else { return }
        direction = actual
        onChange?()
    }

    public func shutdown() {
        direction = setter.read()
        if set(.natural) { onChange?() }
    }

    @discardableResult
    private func set(_ target: ScrollDirection) -> Bool {
        guard target != direction else { return false }
        setter.apply(target)
        direction = target
        return true
    }
}
