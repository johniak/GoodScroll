# GoodScroll — projekt

Data: 2026-12-04. Status: zaakceptowany przez użytkownika.

## Po co

Na macOS kierunek przewijania jest jednym ustawieniem (`com.apple.swipescrolldirection`) wspólnym dla myszy i gładzika. Użytkownik chce: mysz przewija „normalnie", gładzik „naturalnie", bez ręcznego przełączania.

Istniejące narzędzia odpadają:
- **Scroll Reverser i podobne** przepisują zdarzenia przewijania w locie; w niektórych aplikacjach (np. YouTube Shorts) przewijanie zachowuje się wtedy dziwnie. Użytkownik z tego powodu przestał go używać.
- **DynamicScrollDirection** przełącza ustawienie tylko przy podłączeniu/odłączeniu myszy USB, więc przy podłączonej myszy gładzik też jest odwrócony.

## Cele

- Ruch myszy przełącza system na przewijanie normalne; dotyk gładzika na naturalne.
- Przełączane jest prawdziwe ustawienie macOS. Zdarzenia przewijania nie są modyfikowane ani przechwytywane.
- Działa z myszą po USB i po Bluetooth.
- Działa w tle od logowania, bez uwagi użytkownika.

## Nie-cele

- Magic Mouse (jest jednocześnie myszą i powierzchnią dotykową).
- App Store i sandbox (prywatne API tego nie pozwala).
- Okno ustawień, konfiguracja per urządzenie, wygładzanie przewijania.

## Anty-cele

- Jakiekolwiek przepisywanie zdarzeń przewijania.
- Gładzik pozostawiony w trybie „normalnym", gdy aplikacja nie działa.

## Podejścia

1. **Przepisywanie zdarzeń (event tap)** — poprawne od pierwszego zdarzenia, ale to dokładnie mechanizm, który użytkownik odrzucił. Odpada.
2. **Przełączanie ustawienia przy podłączeniu myszy** (DynamicScrollDirection) — proste, ale gładzik jest odwrócony przy podłączonej myszy. Odpada.
3. **Przełączanie ustawienia po aktywności urządzenia** — wybrane. Kierunek zgadywany jest z sygnału poprzedzającego przewijanie (ruch myszy, dotyk gładzika).

Podejście 3 sprawdzono prototypem (`spike/main.swift`) na macOS 26.3 z MX Master 3 po Bluetooth: użytkownik potwierdził, że kółko i YouTube Shorts działają dobrze; 18 przełączeń, 0 przypadków kółka przed ruchem myszy; przełączenie trwa 3–41 ms.

## Znane, zaakceptowane ograniczenia

- Pierwszy gest na gładziku wykonany natychmiast po użyciu myszy może pójść w złą stronę (przełączenie przegrywa wyścig z początkiem gestu). Użytkownik zdecydował to zignorować.
- Kółko użyte bez wcześniejszego ruchu myszy po dotknięciu gładzika: pierwszy ruch kółka może pójść w złą stronę.

## Jak to działa

**Forma.** Aplikacja w pasku menu (`LSUIElement`, bez Docka, bez okna). Ikona pokazuje bieżący tryb (normalne / naturalne / wstrzymane). Menu: Wstrzymaj, Uruchamiaj przy logowaniu, Zakończ.

**Mysz → normalne.** `IOHIDManager` dopasowany do urządzeń GenericDesktop/Mouse i GenericDesktop/Pointer, niezależnie od transportu. Sygnałem jest dowolny niezerowy raport ruchu (X/Y), kółka, kółka poziomego lub przycisku. Urządzenia wbudowane oraz z „trackpad" w nazwie są pomijane.

**Gładzik → naturalne.** Prywatny `MultitouchSupport.framework` (`MTDeviceCreateList`, `MTRegisterContactFrameCallback`, `MTDeviceStart`). Sygnałem jest zbocze: liczba palców przechodzi z 0 na ≥1. Wywołanie zwrotne przychodzi na wątku frameworka i jest przekazywane na wątek główny.

**Przełączenie.** Tylko gdy stan się zmienia, w tej kolejności:
1. `CGSSetSwipeScrollDirection(_CGSDefaultConnection(), natural)` (prywatne, SkyLight),
2. `CFPreferencesSetAppValue("com.apple.swipescrolldirection", …, kCFPreferencesAnyApplication)` + synchronizacja,
3. rozproszone powiadomienie `SwipeScrollDirectionDidChangeNotification`.

Symbole ładowane przez `dlopen`/`dlsym`; ich brak to czytelny błąd w menu, nie crash.

**Stan spoczynkowy = naturalne.** Przy wyjściu, wstrzymaniu i odłączeniu ostatniej myszy aplikacja ustawia naturalne. Przy starcie przyjmuje stan z preferencji.

**Odporność.** Po wybudzeniu z uśpienia ponowna rejestracja urządzeń wielodotykowych. Podłączanie i odłączanie myszy obsługuje `IOHIDManager`.

**Uprawnienia.** W prototypie dostęp do HID działał z przyznanym Monitorowaniem wejścia; nie sprawdzono, czy bez niego odczyt raportów samej myszy też działa. Aplikacja sprawdza `IOHIDCheckAccess`, w razie potrzeby prosi przez `IOHIDRequestAccess` i pokazuje stan w menu.

## Decyzje wykonawcy (nie użytkownika)

- Swift, AppKit (`NSStatusItem`), Swift Package Manager + skrypt składający `.app`; bez projektu Xcode.
- Logika przełączania (kto wygrywa, kiedy przełączać, stan spoczynkowy) wydzielona jako czysty typ z testami jednostkowymi; warstwy HID, multitouch i prywatne API za cienkimi protokołami.
- Jeden palec jako próg dotyku (więcej czasu przed gestem; przypadkowe muśnięcie naprawia następny ruch myszy).
- Autostart przez `SMAppService.mainApp`.
- Podpis: lokalny certyfikat deweloperski, jeśli jest; inaczej ad hoc (uprawnienie Monitorowania wejścia trzeba wtedy nadać ponownie po każdej przebudowie).

## Zostaje wykonawcy

Wygląd ikon, teksty menu, układ plików, nazwa pakietu (`GoodScroll`, identyfikator `dev.goodscroll.app`).
