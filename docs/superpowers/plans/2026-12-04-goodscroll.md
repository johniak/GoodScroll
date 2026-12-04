# GoodScroll Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Aplikacja w pasku menu macOS, która przełącza systemowy kierunek przewijania na „normalny" po aktywności myszy i na „naturalny" po dotknięciu gładzika.

**Architecture:** Czysta logika (`GoodScrollCore`) decyduje, kiedy przełączać, i jest testowana jednostkowo. Cienkie adaptery systemowe (`GoodScroll`) dostarczają sygnały z HID i MultitouchSupport oraz wykonują przełączenie prywatnym API. Zdarzenia przewijania nie są nigdzie przechwytywane.

**Tech Stack:** Swift 6.2 (tryb językowy 5), SwiftPM, AppKit (`NSStatusItem`), IOKit HID, prywatne `MultitouchSupport` i `SkyLight` przez `dlopen`/`dlsym`, `ServiceManagement`, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-04-goodscroll-design.md`. Sprawdzony prototyp, z którego należy przenosić wywołania systemowe: `spike/main.swift`.

## Global Constraints

- Żadnego `CGEventTap` ani innego przechwytywania/modyfikowania zdarzeń przewijania.
- Stan spoczynkowy to `natural`: przy wyjściu, wstrzymaniu, braku podłączonej myszy.
- Przełączenie zawsze w kolejności: `CGSSetSwipeScrollDirection` → `CFPreferencesSetAppValue("com.apple.swipescrolldirection", …, kCFPreferencesAnyApplication)` + `CFPreferencesAppSynchronize` → rozproszone powiadomienie `SwipeScrollDirectionDidChangeNotification`.
- Prywatne symbole tylko przez `dlopen`/`dlsym`; brak symbolu to komunikat w menu, nie crash.
- Mysz rozpoznawana po typie (GenericDesktop/Mouse, GenericDesktop/Pointer), niezależnie od transportu. Urządzenia wbudowane i z „trackpad" w nazwie (bez rozróżniania wielkości liter) nie są myszą.
- Próg dotyku gładzika: zbocze 0 → ≥1 palec.
- macOS 14+, bez sandboxa, `LSUIElement = true`, identyfikator `dev.goodscroll.app`, nazwa `GoodScroll`.
- Teksty interfejsu po polsku; kod, nazwy i komentarze po angielsku.
- Commity tylko lokalne, bez wypychania.

## Review Focus

1. Użytkownik zmienia kierunek ręcznie w Ustawieniach, gdy aplikacja działa → aplikacja przyjmuje nowy stan i następny sygnał przełącza poprawnie (test w Task 1: `resyncAdoptsExternalChange`).
2. Aplikacja została zabita w trybie „normalnym" i startuje bez myszy → od razu wraca na naturalne (test w Task 1: `noMiceConnectedRestoresNatural`, okablowanie w Task 4).
3. Mysz wystawia dwa interfejsy HID albo jeden z nich znika → licznik myszy nie spada do zera, dopóki ostatni interfejs nie zniknie (test w Task 2: `registryCountsInterfacesSeparately`).
4. Odmówione Monitorowanie wejścia → brak crasha, strona gładzika działa, menu pokazuje brak dostępu (kontrola ręczna w Task 5).
5. Wybudzenie z uśpienia → dotyk gładzika nadal jest wykrywany (kontrola ręczna w Task 5).

---

### Task 1: Pakiet i logika przełączania

**Files:**
- Create: `Package.swift`, `.gitignore`
- Create: `Sources/GoodScrollCore/ScrollDirection.swift`, `Sources/GoodScrollCore/SwitchController.swift`
- Create: `Sources/GoodScroll/main.swift` (na razie tylko `print("GoodScroll")`)
- Test: `Tests/GoodScrollCoreTests/SwitchControllerTests.swift`

**Interfaces:**
- Produces:

```swift
public enum ScrollDirection: Equatable, Sendable { case natural, normal }
public enum InputSignal: Equatable, Sendable { case mouseActivity, trackpadTouch, noMiceConnected }
public protocol DirectionSetting: AnyObject {
    func read() -> ScrollDirection
    func apply(_ direction: ScrollDirection)
}
public final class SwitchController {
    public private(set) var direction: ScrollDirection   // init: setter.read()
    public private(set) var isPaused: Bool               // init: false
    public var onChange: (() -> Void)?                   // po każdej zmianie direction lub isPaused
    public init(setter: DirectionSetting)
    public func handle(_ signal: InputSignal)
    public func setPaused(_ paused: Bool)
    public func resync()                                  // direction = setter.read(), bez apply
    public func shutdown()                                // apply(.natural), jeśli trzeba
}
```

- [ ] **Step 1: Szkielet pakietu.** `git init`. `Package.swift`: `swift-tools-version: 6.0`, `platforms: [.macOS(.v14)]`, target biblioteki `GoodScrollCore`, target wykonywalny `GoodScroll` (zależy od Core), target testowy `GoodScrollCoreTests`; każdy z `swiftSettings: [.swiftLanguageMode(.v5)]`. `.gitignore`: `.build/`, `build/`, `spike/goodscroll-spike`, `.DS_Store`.

- [ ] **Step 2: Testy (nie przechodzą).** `FakeSetter: DirectionSetting` z `var stored: ScrollDirection` i `var applied: [ScrollDirection]`; `apply` dopisuje do `applied` i ustawia `stored`.

```swift
@Test func initReadsCurrentWithoutApplying()        // stored .normal → direction == .normal, applied == []
@Test func mouseActivitySwitchesToNormal()          // applied == [.normal]
@Test func repeatedSignalAppliesOnce()              // 3× .mouseActivity → applied == [.normal]
@Test func trackpadTouchSwitchesBack()              // mouse, trackpad → applied == [.normal, .natural]
@Test func noMiceConnectedRestoresNatural()         // stored .normal na starcie, .noMiceConnected → applied == [.natural]
@Test func pauseAppliesNaturalAndIgnoresSignals()   // mouse, setPaused(true) → [.normal, .natural]; .mouseActivity → bez zmian; isPaused == true
@Test func resumeWaitsForSignal()                   // setPaused(false) → applied bez zmian; .mouseActivity → dopisane .normal
@Test func resyncAdoptsExternalChange()             // stored = .normal z zewnątrz, resync() → direction == .normal, applied == []; .trackpadTouch → applied == [.natural]
@Test func shutdownRestoresNatural()                // mouse, shutdown() → applied.last == .natural; shutdown() przy .natural → bez apply
@Test func onChangeFiresOnDirectionAndPauseChange() // mouse, setPaused(true), setPaused(false) → 3 wywołania (pauza: jedno, mimo zmiany kierunku i flagi)
```

- [ ] **Step 3:** `swift test` → FAIL (brak typów).
- [ ] **Step 4: Implementacja** `ScrollDirection.swift` i `SwitchController.swift`. Reguły: `.mouseActivity` → `.normal`; `.trackpadTouch` i `.noMiceConnected` → `.natural`; `apply` tylko przy zmianie; w pauzie sygnały są ignorowane.
- [ ] **Step 5:** `swift test` → wszystkie PASS.
- [ ] **Step 6: Commit** `feat: switching logic`.

### Task 2: Klasyfikacja urządzeń i raportów

**Files:**
- Create: `Sources/GoodScrollCore/PointingDevices.swift`
- Test: `Tests/GoodScrollCoreTests/PointingDevicesTests.swift`

**Interfaces:**
- Produces:

```swift
public struct PointingDeviceInfo: Equatable, Sendable {
    public var name: String; public var isBuiltIn: Bool
    public init(name: String, isBuiltIn: Bool)
    public var isExternalMouse: Bool
}
public func isActivityReport(usagePage: UInt32, usage: UInt32, value: Int) -> Bool
public struct MouseRegistry {
    public init()
    public mutating func add(id: UInt, info: PointingDeviceInfo)
    public mutating func remove(id: UInt)
    public func isMouse(id: UInt) -> Bool
    public var mouseCount: Int { get }
}
```

- [ ] **Step 1: Testy (nie przechodzą).**

```swift
@Test func externalMouseIsMouse()              // ("MX Master 3", false) → true
@Test func builtInIsNotMouse()                 // ("Apple Internal Keyboard / Trackpad", true) → false
@Test func externalTrackpadIsNotMouse()        // ("Magic TRACKPAD", false) → false
@Test func activityReports()                   // (0x01,0x30,5) (0x01,0x31,-3) (0x01,0x38,1) (0x0C,0x238,1) (0x09,1,1) → true
@Test func nonActivityReports()                // (0x01,0x30,0) (0x09,1,0) (0xFF43,0x0202,1) (0x01,0x39,1) → false
@Test func registryCountsInterfacesSeparately()// add(1,mysz) add(2,mysz) → 2; remove(1) → 1; remove(2) → 0
@Test func registryIgnoresTrackpads()          // add(3, wbudowany) → mouseCount 0, isMouse(3) == false
@Test func registryRemoveUnknownIsNoOp()       // remove(99) → bez zmian
```

- [ ] **Step 2:** `swift test` → FAIL.
- [ ] **Step 3: Implementacja** `PointingDevices.swift`.
- [ ] **Step 4:** `swift test` → PASS.
- [ ] **Step 5: Commit** `feat: pointing device classification`.

### Task 3: Adaptery systemowe i tryb diagnostyczny

**Files:**
- Create: `Sources/GoodScroll/SystemDirectionSetter.swift`, `Sources/GoodScroll/MouseMonitor.swift`, `Sources/GoodScroll/TrackpadMonitor.swift`
- Modify: `Sources/GoodScroll/main.swift`

**Interfaces:**
- Consumes: `DirectionSetting`, `ScrollDirection`, `PointingDeviceInfo`, `isActivityReport`, `MouseRegistry` (Task 1–2).
- Produces:

```swift
final class SystemDirectionSetter: DirectionSetting {
    init() throws                       // SetterError.symbolsMissing, gdy brak CGSSetSwipeScrollDirection lub _CGSDefaultConnection
    func read() -> ScrollDirection      // preferencja; brak klucza = .natural
    func apply(_ direction: ScrollDirection)
}
final class MouseMonitor {
    init(onActivity: @escaping () -> Void, onMouseCountChange: @escaping (Int) -> Void)
    func start() -> Bool                // true, gdy IOHIDManagerOpen == kIOReturnSuccess
    var mouseCount: Int { get }         // zaraz po start() policzone z IOHIDManagerCopyDevices
    static var accessGranted: Bool { get }   // IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == granted
    static func requestAccess()              // IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
}
final class TrackpadMonitor {
    init(onTouchBegan: @escaping () -> Void)   // wywoływane na wątku głównym
    func start() -> Int                        // liczba urządzeń wielodotykowych; 0, gdy brak symboli
    func restart()                             // zatrzymaj stare, załaduj listę od nowa
}
```

- [ ] **Step 1: `SystemDirectionSetter`** — przenieś `apply`/`readPref` ze `spike/main.swift` (kolejność z Global Constraints).
- [ ] **Step 2: `MouseMonitor`** — `IOHIDManager` jak w prototypie, wywołania na głównej pętli; identyfikator urządzenia to adres `IOHIDDevice` jako `UInt`; rejestr w `MouseRegistry`; `onMouseCountChange` tylko przy zmianie liczby.
- [ ] **Step 3: `TrackpadMonitor`** — `MTDeviceCreateList`, `MTRegisterContactFrameCallback`, `MTDeviceStart` jak w prototypie; wywołanie C nie ma kontekstu, więc cel trzymaj w prywatnej zmiennej globalnej pliku; zbocze 0 → ≥1 wykrywaj na wątku frameworka, `onTouchBegan` przez `DispatchQueue.main.async`. `restart()` używa `MTUnregisterContactFrameCallback` i `MTDeviceStop`, jeśli symbole istnieją.
- [ ] **Step 4: `main.swift`** — przy argumencie `--diagnose` wypisz i zakończ (bez przełączania, bez uruchamiania wywołań dotyku):

```
direction: natural|normal
hid-open: ok|failed
hid-access: granted|not-granted
mice: <n>
trackpads: <n>
```

- [ ] **Step 5: Weryfikacja.** `swift build && swift run GoodScroll --diagnose` → na tym Macu z wyłączoną myszą: `direction: natural`, `hid-open: ok`, `mice: 0`, `trackpads: 1`. `swift test` → PASS.
- [ ] **Step 6: Commit** `feat: system adapters and --diagnose`.

### Task 4: Aplikacja w pasku menu

**Files:**
- Create: `Sources/GoodScroll/AppDelegate.swift`, `Sources/GoodScroll/StatusMenu.swift`, `Sources/GoodScroll/LoginItem.swift`
- Modify: `Sources/GoodScroll/main.swift`

**Interfaces:**
- Consumes: wszystko z Task 1–3.
- Produces:

```swift
enum LoginItem {
    static var isEnabled: Bool { get }          // SMAppService.mainApp.status == .enabled
    static func setEnabled(_ on: Bool) throws   // register() / unregister()
}
final class StatusMenu {
    init(onTogglePause: @escaping () -> Void, onQuit: @escaping () -> Void)
    func update(direction: ScrollDirection, isPaused: Bool, hidAccess: Bool, error: String?)
}
```

- [ ] **Step 1: `StatusMenu`.** Ikony SF Symbols: `computermouse.fill` (normalne), `hand.point.up.left.fill` (naturalne), `pause.circle` (wstrzymane), `exclamationmark.triangle` (błąd). Pozycje menu w tej kolejności:
  - nieaktywny wiersz stanu: `Przewijanie: normalne (mysz)` / `Przewijanie: naturalne (gładzik)` / `Wstrzymane` / tekst błędu,
  - tylko gdy `hidAccess == false`: `Brak dostępu do myszy — otwórz Ustawienia…` → otwiera `x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent`,
  - `Wstrzymaj` / `Wznów`,
  - `Uruchamiaj przy logowaniu` (znacznik wyboru z `LoginItem.isEnabled`),
  - `Zakończ GoodScroll`.
- [ ] **Step 2: `AppDelegate` — okablowanie.**
  - Druga instancja (`NSRunningApplication.runningApplications(withBundleIdentifier:)` zwraca więcej niż jedną) → natychmiast zakończ. Gdy `Bundle.main.bundleIdentifier == nil` (uruchomienie przez `swift run`), pomiń to sprawdzenie.
  - `SystemDirectionSetter()` rzuca → menu z błędem `Ten macOS nie obsługuje przełączania kierunku`, monitory nie startują.
  - `MouseMonitor.onActivity` → `handle(.mouseActivity)`; `onMouseCountChange(0)` → `handle(.noMiceConnected)`; po `start()`, gdy `mouseCount == 0` → `handle(.noMiceConnected)`.
  - Gdy `!MouseMonitor.accessGranted` → `MouseMonitor.requestAccess()`.
  - `TrackpadMonitor.onTouchBegan` → `handle(.trackpadTouch)`.
  - `DistributedNotificationCenter`: `SwipeScrollDirectionDidChangeNotification` → `controller.resync()`.
  - `NSWorkspace.didWakeNotification` → `trackpad.restart()`.
  - `controller.onChange` → `menu.update(...)`.
  - `applicationWillTerminate` oraz sygnały SIGTERM, SIGINT, SIGHUP (przez `DispatchSource`) → `controller.shutdown()`.
- [ ] **Step 3: `main.swift`** — bez `--diagnose` uruchom `NSApplication` z polityką `.accessory` i `AppDelegate`.
- [ ] **Step 4: Weryfikacja.** `swift build` bez błędów; `swift test` → PASS; `swift run GoodScroll & sleep 3; kill -TERM %1; defaults read -g com.apple.swipescrolldirection` → `1`.
- [ ] **Step 5: Commit** `feat: menu bar app`.

### Task 5: Paczka `.app`, instalacja, sprzątanie

**Files:**
- Create: `Resources/Info.plist`, `scripts/build-app.sh`, `README.md`
- Delete: `spike/`

- [ ] **Step 1: `Info.plist`** — `CFBundleIdentifier = dev.goodscroll.app`, `CFBundleName = GoodScroll`, `CFBundleExecutable = GoodScroll`, `CFBundlePackageType = APPL`, `CFBundleShortVersionString = 0.1.0`, `LSUIElement = true`, `LSMinimumSystemVersion = 14.0`, `NSPrincipalClass = NSApplication`.
- [ ] **Step 2: `scripts/build-app.sh`** — `swift build -c release`; złóż `build/GoodScroll.app/Contents/{MacOS,Info.plist}`; podpisz pierwszą tożsamością z `security find-identity -v -p codesigning`, a gdy brak — ad hoc (`-`); z flagą `--install` zakończ działającą kopię, skopiuj do `/Applications/GoodScroll.app` i uruchom.
- [ ] **Step 3: Weryfikacja automatyczna.** `scripts/build-app.sh` → `codesign --verify build/GoodScroll.app` bez błędów; `build/GoodScroll.app/Contents/MacOS/GoodScroll --diagnose` wypisuje pięć wierszy; `open build/GoodScroll.app`, po 3 s `pgrep GoodScroll` zwraca PID; `osascript -e 'quit app id "dev.goodscroll.app"'`, potem `defaults read -g com.apple.swipescrolldirection` → `1`.
- [ ] **Step 4: Kontrola ręczna z użytkownikiem** (wymaga fizycznej myszy i gładzika):
  - ruch myszą → ikona myszy, kółko przewija normalnie, YouTube Shorts działa;
  - dotyk gładzika → ikona dłoni, przewijanie naturalne;
  - `Wstrzymaj` → naturalne, mysz nie przełącza; `Wznów` → przełącza;
  - zmiana w Ustawieniach systemowych przy działającej aplikacji → ikona nadąża, następny sygnał przełącza poprawnie;
  - wyłączenie myszy → naturalne;
  - uśpienie i wybudzenie → dotyk nadal przełącza;
  - `Uruchamiaj przy logowaniu` → wpis widoczny w Ustawienia › Ogólne › Rzeczy otwierane podczas logowania;
  - cofnięcie Monitorowania wejścia → menu pokazuje brak dostępu, aplikacja działa dalej.
- [ ] **Step 5: `README.md`** — do czego służy, budowanie i instalacja, dwa znane ograniczenia ze specyfikacji, uprawnienie Monitorowania wejścia.
- [ ] **Step 6:** Usuń `spike/`. `swift test` → PASS.
- [ ] **Step 7: Commit** `feat: app bundle, install script, docs`.
