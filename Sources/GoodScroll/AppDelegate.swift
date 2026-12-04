import AppKit
import GoodScrollCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menu: StatusMenu?
    private var controller: SwitchController?
    private var mouse: MouseMonitor?
    private var trackpad: TrackpadMonitor?
    private var setupError: String?
    private var signalSources: [DispatchSourceSignal] = []
    private var accessRetryTimer: Timer?
    private var trackpadRefresh: DispatchWorkItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Two copies would fight over the setting. Not checkable under `swift run`,
        // where there is no bundle identifier.
        if let bundleID = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).count > 1 {
            NSApp.terminate(nil)
            return
        }

        let menu = StatusMenu(
            onTogglePause: { [weak self] in
                guard let controller = self?.controller else { return }
                controller.setPaused(!controller.isPaused)
            },
            onQuit: { NSApp.terminate(nil) })
        menu.onWillOpen = { [weak self] in self?.refreshMenu() }
        self.menu = menu
        installSignalHandlers()

        let setter: SystemDirectionSetter
        do {
            setter = try SystemDirectionSetter()
        } catch {
            setupError = tr("This version of macOS does not support switching the scroll direction")
            refreshMenu()
            return
        }

        // Without touch detection nothing would ever switch back to natural.
        guard TrackpadMonitor.isAvailable else {
            setupError = tr("This version of macOS does not support trackpad touch detection")
            refreshMenu()
            return
        }

        let controller = SwitchController(setter: setter)
        controller.onChange = { [weak self] in self?.refreshMenu() }
        self.controller = controller

        let mouse = MouseMonitor(
            onActivity: { controller.handle(.mouseActivity) },
            onMouseCountChange: { count in
                if count == 0 { controller.handle(.noMiceConnected) }
            })
        self.mouse = mouse
        _ = mouse.start()
        if !MouseMonitor.accessGranted {
            MouseMonitor.requestAccess()
            waitForMouseAccess()
        }
        // Heals a previous run that died while the setting was "normal".
        if mouse.mouseCount == 0 { controller.handle(.noMiceConnected) }

        let trackpad = TrackpadMonitor(onTouchBegan: { controller.handle(.trackpadTouch) })
        _ = trackpad.start()
        self.trackpad = trackpad
        // A trackpad that connects later shows up as a HID device change.
        mouse.onDevicesChanged = { [weak self] in self?.scheduleTrackpadRefresh(after: 1) }

        // Deliver even while the app is inactive, which a menu bar app always is.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(directionChangedExternally),
            name: SystemDirectionSetter.changeNotification, object: nil,
            suspensionBehavior: .deliverImmediately)

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { _ in
            // Give the trackpad a moment to come back before re-attaching, then
            // look once more in case it was slower than that.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { trackpad.restart() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { trackpad.refreshIfDeviceCountChanged() }
        }

        refreshMenu()
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller?.shutdown()
    }

    private func refreshMenu() {
        menu?.update(
            direction: controller?.direction ?? .natural,
            isPaused: controller?.isPaused ?? false,
            hidAccess: (mouse?.isOpen ?? false) && MouseMonitor.accessGranted,
            error: setupError)
    }

    @objc private func directionChangedExternally() {
        controller?.resync()
    }

    private func scheduleTrackpadRefresh(after delay: TimeInterval) {
        trackpadRefresh?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.trackpad?.refreshIfDeviceCountChanged() }
        trackpadRefresh = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// Without Input Monitoring the mouse cannot be seen. Once the user grants
    /// it, rebuild the HID manager so the app starts working without a relaunch.
    private func waitForMouseAccess() {
        accessRetryTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
            guard let self, MouseMonitor.accessGranted else { return }
            timer.invalidate()
            self.accessRetryTimer = nil
            _ = self.mouse?.restart()
            self.refreshMenu()
        }
    }

    /// Routes termination signals through the normal quit path so the setting
    /// is put back to natural.
    private func installSignalHandlers() {
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler { NSApp.terminate(nil) }
            source.resume()
            signalSources.append(source)
        }
    }
}
