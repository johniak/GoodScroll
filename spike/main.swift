// GoodScroll — PROTOTYP DO WYRZUCENIA (spike).
// Sprawdza dwie rzeczy na tym Macu:
//   1. czy prywatne API przełącza kierunek przewijania na żywo,
//   2. czy da się odróżnić "ruszam myszą" od "dotykam gładzika" bez przechwytywania zdarzeń.
// Nie modyfikuje żadnych zdarzeń przewijania. Przy wyjściu przywraca pierwotne ustawienie.
//
// Użycie:
//   goodscroll-spike check                 tylko diagnostyka, niczego nie zmienia
//   goodscroll-spike [--mode full|cgs] [--fingers N] [--seconds S]

import Foundation
import IOKit
import IOKit.hid
import CoreGraphics

setvbuf(stdout, nil, _IOLBF, 0)

// ---------- argumenty
var mode = "full"          // full: WindowServer + preferencje + powiadomienie; cgs: tylko WindowServer
var fingers: Int32 = 2     // ile palców na gładziku przełącza na naturalne
var checkOnly = false
var duration: Double = 0   // 0 = do Ctrl+C

var argIt = CommandLine.arguments.dropFirst().makeIterator()
while let a = argIt.next() {
    switch a {
    case "check": checkOnly = true
    case "--mode": mode = argIt.next() ?? mode
    case "--fingers": fingers = Int32(argIt.next() ?? "") ?? fingers
    case "--seconds": duration = Double(argIt.next() ?? "") ?? 0
    default:
        print("nieznany argument: \(a)")
        exit(2)
    }
}
guard mode == "full" || mode == "cgs" else {
    print("--mode musi być full albo cgs")
    exit(2)
}

let timeFmt: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "HH:mm:ss.SSS"
    return f
}()
func log(_ s: String) { print("\(timeFmt.string(from: Date()))  \(s)") }
func nowMs() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1e6 }

// ---------- przełączanie kierunku (prywatne API)
let prefKey = "com.apple.swipescrolldirection" as CFString
typealias CGSSetFn = @convention(c) (Int32, Bool) -> Void
typealias CGSConnFn = @convention(c) () -> Int32

let skyLight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
guard let pSet = dlsym(skyLight, "CGSSetSwipeScrollDirection"),
      let pConn = dlsym(skyLight, "_CGSDefaultConnection") else {
    print("BŁĄD: brak CGSSetSwipeScrollDirection / _CGSDefaultConnection na tym systemie")
    exit(1)
}
let cgsSet = unsafeBitCast(pSet, to: CGSSetFn.self)
let cgsConn = unsafeBitCast(pConn, to: CGSConnFn.self)

func readPref() -> Bool {
    (CFPreferencesCopyAppValue(prefKey, kCFPreferencesAnyApplication) as? Bool) ?? true
}

var cgsDoneMs = 0.0
func apply(natural: Bool) {
    cgsSet(cgsConn(), natural)
    cgsDoneMs = nowMs()
    if mode == "full" {
        CFPreferencesSetAppValue(prefKey, natural ? kCFBooleanTrue : kCFBooleanFalse, kCFPreferencesAnyApplication)
        CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name("SwipeScrollDirectionDidChangeNotification"),
            object: nil, userInfo: nil, deliverImmediately: true)
    }
}

// ---------- stan
let original = readPref()
var current = original
var switches = 0
var lastSwitchMs = 0.0
var trigMs = 0.0          // kiedy przyszedł sygnał (ramka dotyku / raport myszy), który wywołał przełączenie
var trigCgsDoneMs = 0.0   // kiedy WindowServer dostał nowy kierunek

func f1(_ v: Double) -> String { String(format: "%.1f", v) }

func switchTo(natural: Bool, why: String, eventMs: Double? = nil) {
    guard natural != current else { return }
    let t0 = nowMs()
    apply(natural: natural)
    lastSwitchMs = nowMs()
    trigMs = eventMs ?? t0
    trigCgsDoneMs = cgsDoneMs
    current = natural
    switches += 1
    log("→ \(natural ? "NATURALNE" : "NORMALNE ")  \(why)  [sygnał→CGS \(f1(cgsDoneMs - trigMs)) ms, całość \(f1(lastSwitchMs - trigMs)) ms]")
}

// ---------- mysz: surowe raporty HID (bez przechwytywania zdarzeń)
var deviceCache: [UnsafeMutableRawPointer: (isMouse: Bool, name: String)] = [:]

func describe(_ dev: IOHIDDevice) -> (isMouse: Bool, name: String, detail: String) {
    let name = IOHIDDeviceGetProperty(dev, kIOHIDProductKey as CFString) as? String ?? "?"
    let builtIn = (IOHIDDeviceGetProperty(dev, kIOHIDBuiltInKey as CFString) as? Bool) ?? false
    let transport = IOHIDDeviceGetProperty(dev, kIOHIDTransportKey as CFString) as? String ?? "?"
    let isMouse = !builtIn && !name.lowercased().contains("trackpad")
    return (isMouse, name, "wbudowane=\(builtIn) transport=\(transport)")
}

func classify(_ dev: IOHIDDevice) -> (isMouse: Bool, name: String) {
    let key = Unmanaged.passUnretained(dev).toOpaque()
    if let c = deviceCache[key] { return c }
    let d = describe(dev)
    deviceCache[key] = (d.isMouse, d.name)
    return (d.isMouse, d.name)
}

let hid = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
let matching: [[String: Any]] = [
    [kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop, kIOHIDDeviceUsageKey: kHIDUsage_GD_Mouse],
    [kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop, kIOHIDDeviceUsageKey: kHIDUsage_GD_Pointer],
]
IOHIDManagerSetDeviceMatchingMultiple(hid, matching as CFArray)

IOHIDManagerRegisterDeviceMatchingCallback(hid, { _, _, _, dev in
    let d = describe(dev)
    log("urządzenie: „\(d.name)” \(d.detail) → \(d.isMouse ? "MYSZ" : "pomijam (gładzik)")")
}, nil)

IOHIDManagerRegisterDeviceRemovalCallback(hid, { _, _, _, dev in
    deviceCache[Unmanaged.passUnretained(dev).toOpaque()] = nil
    log("odłączono: „\(IOHIDDeviceGetProperty(dev, kIOHIDProductKey as CFString) as? String ?? "?")”")
}, nil)

IOHIDManagerRegisterInputValueCallback(hid, { _, _, _, value in
    guard IOHIDValueGetIntegerValue(value) != 0 else { return }
    let el = IOHIDValueGetElement(value)
    let what: String
    switch (IOHIDElementGetUsagePage(el), IOHIDElementGetUsage(el)) {
    case (0x01, 0x30), (0x01, 0x31): what = "ruch"
    case (0x01, 0x38): what = "kółko"
    case (0x0C, 0x238): what = "kółko poziome"
    case (0x09, _): what = "przycisk"
    default: return
    }
    let c = classify(IOHIDElementGetDevice(el))
    guard c.isMouse else { return }

    let isWheel = what.hasPrefix("kółko")
    if isWheel && current {
        log("!! kółko BEZ wcześniejszego ruchu myszy — ten ruch kółka mógł pójść w złą stronę")
    } else if isWheel && nowMs() - lastSwitchMs < 300 {
        log("   kółko \(String(format: "%.0f", nowMs() - lastSwitchMs)) ms po przełączeniu")
    }
    switchTo(natural: false, why: "mysz „\(c.name)”: \(what)")
}, nil)

IOHIDManagerScheduleWithRunLoop(hid, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
let openResult = IOHIDManagerOpen(hid, IOOptionBits(kIOHIDOptionsTypeNone))

// ---------- gładzik: dotyk z MultitouchSupport (prywatne, bez przechwytywania zdarzeń)
typealias MTCallback = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32
typealias MTCreateListFn = @convention(c) () -> UnsafeRawPointer?
typealias MTRegisterFn = @convention(c) (UnsafeRawPointer, MTCallback) -> Void
typealias MTStartFn = @convention(c) (UnsafeRawPointer, Int32) -> Int32

var mtPrevFingers: Int32 = 0
var mtLastY: Float = 0    // znormalizowana pozycja Y pierwszego palca (pomiar kierunku ruchu palców)
var mtLastX: Float = 0
let mtCallback: MTCallback = { _, data, n, _, _ in
    let was = mtPrevFingers
    mtPrevFingers = n
    if n >= 1, let data = data {
        mtLastX = data.loadUnaligned(fromByteOffset: 32, as: Float32.self)
        mtLastY = data.loadUnaligned(fromByteOffset: 36, as: Float32.self)
    }
    if n >= fingers && was < fingers {
        let t = nowMs()
        DispatchQueue.main.async { switchTo(natural: true, why: "gładzik: palców \(n)", eventMs: t) }
    }
    return 0
}

let mtLib = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_LAZY)
var mtDevices: CFArray?
var mtCount = 0
if let pList = dlsym(mtLib, "MTDeviceCreateList"),
   let pReg = dlsym(mtLib, "MTRegisterContactFrameCallback"),
   let pStart = dlsym(mtLib, "MTDeviceStart"),
   let raw = unsafeBitCast(pList, to: MTCreateListFn.self)() {
    let arr = Unmanaged<CFArray>.fromOpaque(raw).takeRetainedValue()
    mtDevices = arr
    mtCount = CFArrayGetCount(arr)
    if !checkOnly {
        for i in 0..<mtCount {
            guard let dev = CFArrayGetValueAtIndex(arr, i) else { continue }
            unsafeBitCast(pReg, to: MTRegisterFn.self)(dev, mtCallback)
            _ = unsafeBitCast(pStart, to: MTStartFn.self)(dev, 0)
        }
    }
}

// ---------- POMIAR: podsłuch zdarzeń przewijania (tylko odczyt, niczego nie zmienia)
struct Gesture {
    var mayBeginMs: Double?
    var beganMs: Double?
    var startY: Float
    var prevY: Float
    var rels: [(rel: Int, ms: Double)] = []   // +1/-1: znak(delta) * znak(ruch palca)
}
var gesture: Gesture?
var scrollTap: CFMachPort?

func summarize(_ g: Gesture) {
    let fresh = current && (g.beganMs ?? g.mayBeginMs ?? 0) - trigMs < 2000
    var parts: [String] = []
    if fresh {
        if let m = g.mayBeginMs { parts.append("mayBegin \(f1(m - trigMs))") }
        if let b = g.beganMs { parts.append("began \(f1(b - trigMs))") }
        parts.append("CGS \(f1(trigCgsDoneMs - trigMs))")
        parts.append("całość \(f1(lastSwitchMs - trigMs))")
    }
    // skompresuj relacje w serie
    var runs: [(rel: Int, n: Int, ms: Double)] = []
    for r in g.rels {
        if let last = runs.last, last.rel == r.rel { runs[runs.count - 1].n += 1 }
        else { runs.append((r.rel, 1, r.ms)) }
    }
    let base = g.beganMs ?? g.rels.first?.ms ?? 0
    let relText = runs.isEmpty ? "brak danych"
        : runs.map { "\($0.rel > 0 ? "+" : "−")×\($0.n)@\(f1($0.ms - base))ms" }.joined(separator: " ")
    log("   GEST \(fresh ? "ŚWIEŻO po przełączeniu [ms od dotyku: " + parts.joined(separator: ", ") + "]" : "(ustalony stan: \(current ? "naturalne" : "normalne"))")  relacja: \(relText)  y: \(String(format: "%.3f→%.3f", g.startY, mtLastY))")
}

let tapCallback: CGEventTapCallBack = { _, type, event, _ in
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let t = scrollTap { CGEvent.tapEnable(tap: t, enable: true) }
        return Unmanaged.passUnretained(event)
    }
    guard type == .scrollWheel,
          event.getIntegerValueField(.scrollWheelEventIsContinuous) == 1,
          event.getIntegerValueField(.scrollWheelEventMomentumPhase) == 0 else {
        return Unmanaged.passUnretained(event)
    }
    var t = Double(event.timestamp) / 1e6
    if abs(nowMs() - t) > 500 { t = nowMs() }
    let phase = event.getIntegerValueField(.scrollWheelEventScrollPhase)
    let y = mtLastY
    switch phase {
    case 128:
        gesture = Gesture(mayBeginMs: t, beganMs: nil, startY: y, prevY: y)
    case 1, 2:
        if gesture == nil { gesture = Gesture(mayBeginMs: nil, beganMs: nil, startY: y, prevY: y) }
        if phase == 1 { gesture!.beganMs = t }
        let d = event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)
        let dy = y - gesture!.prevY
        if d != 0 && abs(dy) > 0.0005 {
            gesture!.rels.append(((d > 0 ? 1 : -1) * (dy > 0 ? 1 : -1), t))
            gesture!.prevY = y
        }
    case 4, 8:
        if let g = gesture, g.beganMs != nil { summarize(g) }
        gesture = nil
    default: break
    }
    return Unmanaged.passUnretained(event)
}

if !checkOnly {
    scrollTap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
                                  eventsOfInterest: CGEventMask(1 << CGEventType.scrollWheel.rawValue),
                                  callback: tapCallback, userInfo: nil)
    if let t = scrollTap {
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, t, 0), .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
    }
}

// ---------- diagnostyka
let access = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)
let accessText = access == kIOHIDAccessTypeGranted ? "przyznane"
    : access == kIOHIDAccessTypeDenied ? "ODMÓWIONE" : "nieustalone"

print("GoodScroll spike — tryb=\(mode), palce=\(fingers)")
print("  ustawienie systemu teraz: \(original ? "naturalne" : "normalne")")
print("  otwarcie HID: \(openResult == kIOReturnSuccess ? "OK" : String(format: "BŁĄD 0x%08x", openResult)), Monitorowanie wejścia: \(accessText)")
print("  gładziki wielodotykowe: \(mtCount)")
if !checkOnly { print("  pomiar przewijania (tylko odczyt): \(scrollTap != nil ? "OK" : "BRAK — nie udało się założyć podsłuchu")") }

if checkOnly {
    if let set = IOHIDManagerCopyDevices(hid) as? Set<IOHIDDevice> {
        for dev in set {
            let d = describe(dev)
            print("  HID: „\(d.name)” \(d.detail) → \(d.isMouse ? "MYSZ" : "pomijam (gładzik)")")
        }
    }
    exit(0)
}

// ---------- sprzątanie
func finish() -> Never {
    apply(natural: original)
    log("koniec — przywrócono \(original ? "naturalne" : "normalne"), przełączeń: \(switches)")
    exit(0)
}
let handledSignals = [SIGINT, SIGTERM, SIGHUP, SIGQUIT]
handledSignals.forEach { signal($0, SIG_IGN) }
let signalSources: [DispatchSourceSignal] = handledSignals.map { sig in
    let src = DispatchSource.makeSignalSource(signal: sig, queue: .main)
    src.setEventHandler { finish() }
    src.resume()
    return src
}
if duration > 0 {
    DispatchQueue.main.asyncAfter(deadline: .now() + duration) { finish() }
}

print("Działa. Rusz myszą → normalne; palców na gładziku: \(fingers) → naturalne. Ctrl+C kończy i przywraca ustawienie.")
CFRunLoopRun()
