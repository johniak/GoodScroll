import AppKit
import GoodScrollCore

/// The menu bar icon and its menu.
final class StatusMenu: NSObject, NSMenuDelegate {
    /// Called just before the menu opens, so state that changes outside the
    /// app (permissions, login item) can be refreshed.
    var onWillOpen: (() -> Void)?

    private let onTogglePause: () -> Void
    private let onQuit: () -> Void

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let stateItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let accessItem = NSMenuItem(
        title: tr("No access to the mouse — open Settings…"), action: #selector(openPrivacySettings), keyEquivalent: "")
    private let pauseItem = NSMenuItem(title: tr("Pause"), action: #selector(togglePause), keyEquivalent: "")
    private let loginItem = NSMenuItem(
        title: tr("Launch at Login"), action: #selector(toggleLoginItem), keyEquivalent: "")
    private let quitItem = NSMenuItem(title: tr("Quit GoodScroll"), action: #selector(quit), keyEquivalent: "q")

    init(onTogglePause: @escaping () -> Void, onQuit: @escaping () -> Void) {
        self.onTogglePause = onTogglePause
        self.onQuit = onQuit
        super.init()

        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        stateItem.isEnabled = false
        for item in [accessItem, pauseItem, loginItem, quitItem] { item.target = self }
        for item in [stateItem, accessItem, .separator(), pauseItem, loginItem, .separator(), quitItem] {
            menu.addItem(item)
        }
        statusItem.menu = menu
    }

    func update(direction: ScrollDirection, isPaused: Bool, hidAccess: Bool, error: String?) {
        let symbol: String
        if let error {
            symbol = "exclamationmark.triangle"
            stateItem.title = error
        } else if isPaused {
            symbol = "pause.circle"
            stateItem.title = tr("Paused")
        } else if direction == .normal {
            symbol = "computermouse.fill"
            stateItem.title = tr("Scrolling: normal (mouse)")
        } else {
            symbol = "hand.point.up.left.fill"
            stateItem.title = tr("Scrolling: natural (trackpad)")
        }
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: stateItem.title)
        image?.isTemplate = true
        statusItem.button?.image = image

        accessItem.isHidden = hidAccess || error != nil
        pauseItem.isHidden = error != nil
        pauseItem.title = isPaused ? tr("Resume") : tr("Pause")
    }

    func menuWillOpen(_ menu: NSMenu) {
        // Queried here, not in update(), which runs on every direction switch.
        loginItem.state = LoginItem.isEnabled ? .on : .off
        onWillOpen?()
    }

    @objc private func togglePause() {
        onTogglePause()
    }

    @objc private func quit() {
        onQuit()
    }

    @objc private func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func toggleLoginItem() {
        do {
            try LoginItem.setEnabled(!LoginItem.isEnabled)
        } catch {
            let alert = NSAlert()
            alert.messageText = tr("Could not change the Launch at Login setting")
            alert.informativeText = error.localizedDescription
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
        loginItem.state = LoginItem.isEnabled ? .on : .off
    }
}
