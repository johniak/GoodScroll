import AppKit
import GoodScrollCore

/// Prints what the app can see on this Mac without changing anything.
func runDiagnose() {
    print("direction: \(SystemDirectionSetter.readPreference() == .natural ? "natural" : "normal")")
    print("switching: \((try? SystemDirectionSetter()) != nil ? "available" : "unavailable")")
    print("touch-detection: \(TrackpadMonitor.isAvailable ? "available" : "unavailable")")
    let mouse = MouseMonitor(onActivity: {}, onMouseCountChange: { _ in })
    print("hid-open: \(mouse.start() ? "ok" : "failed")")
    print("hid-access: \(MouseMonitor.accessGranted ? "granted" : "not-granted")")
    print("mice: \(mouse.mouseCount)")
    print("trackpads: \(TrackpadMonitor.deviceCount())")
}

if CommandLine.arguments.contains("--diagnose") {
    runDiagnose()
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
