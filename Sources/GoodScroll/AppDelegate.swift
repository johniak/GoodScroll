import AppKit
import GoodScrollCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menu: StatusMenu?
    private var controller: SwitchController?
    private var mouse: MouseMonitor?
    private var trackpad: TrackpadMonitor?
    private var setupError: String?
    private var signalSources: [DispatchSourceSignal] = []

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
            setupError = "Ten macOS nie obsługuje przełączania kierunku"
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
        _ = mouse.start()
        self.mouse = mouse
        // Heals a previous run that died while the setting was "normal".
        if mouse.mouseCount == 0 { controller.handle(.noMiceConnected) }
        if !MouseMonitor.accessGranted { MouseMonitor.requestAccess() }

        let trackpad = TrackpadMonitor(onTouchBegan: { controller.handle(.trackpadTouch) })
        _ = trackpad.start()
        self.trackpad = trackpad

        DistributedNotificationCenter.default().addObserver(
            forName: SystemDirectionSetter.changeNotification, object: nil, queue: .main
        ) { _ in controller.resync() }

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { _ in
            // Give the trackpad a moment to come back before re-attaching.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { trackpad.restart() }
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
            hidAccess: MouseMonitor.accessGranted,
            error: setupError)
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
