# GoodScroll

Mała aplikacja w pasku menu macOS: mysz przewija „normalnie", gładzik „naturalnie", bez ręcznego przełączania.

macOS ma jedno ustawienie kierunku przewijania wspólne dla myszy i gładzika. GoodScroll przełącza to prawdziwe ustawienie w zależności od tego, po które urządzenie sięgasz:

- ruch, przycisk lub kółko zewnętrznej myszy (USB albo Bluetooth) → przewijanie normalne,
- dotyk gładzika → przewijanie naturalne.

Zdarzenia przewijania nie są przechwytywane ani zmieniane, więc aplikacje zachowują się tak, jak przy zwykłym przełączeniu opcji w Ustawieniach.

## Instalacja

Wymagany macOS 14 lub nowszy i narzędzia Xcode.

```sh
scripts/build-app.sh --install
```

Skrypt buduje `build/GoodScroll.app`, kopiuje ją do `/Applications` i uruchamia. Bez `--install` tylko buduje.

Przy pierwszym uruchomieniu macOS poprosi o **Monitorowanie wejścia** (Ustawienia › Prywatność i ochrona › Monitorowanie wejścia). Bez tego aplikacja nie widzi myszy, a menu pokazuje „Brak dostępu do myszy". Po włączeniu powinna zacząć działać sama; jeśli nie zacznie, uruchom ją ponownie. Systemowy komunikat mówi o „naciśnięciach klawiszy", ale GoodScroll otwiera wyłącznie urządzenia wskazujące i nie czyta klawiatury.

## Menu

- stan: normalne (mysz) / naturalne (gładzik) / wstrzymane,
- **Wstrzymaj / Wznów**,
- **Uruchamiaj przy logowaniu**,
- **Zakończ GoodScroll**.

Przy wyjściu, wstrzymaniu i gdy żadna mysz nie jest podłączona, ustawienie wraca na naturalne.

## Znane ograniczenia

- Pierwszy gest na gładziku wykonany natychmiast po użyciu myszy może pójść w złą stronę — przełączenie przegrywa wyścig z początkiem gestu.
- Kółko użyte bez wcześniejszego ruchu myszy, zaraz po dotknięciu gładzika: pierwszy ruch kółka może pójść w złą stronę.
- Magic Mouse nie jest obsługiwana (jest jednocześnie myszą i powierzchnią dotykową).
- Aplikacja korzysta z prywatnych API macOS, więc nie trafi do App Store, a aktualizacja systemu może ją zepsuć. Wtedy menu pokaże błąd zamiast przełączać.
- Jeśli aplikacja zostanie zabita lub się wysypie w trybie „normalnym", ustawienie zostaje „normalne", dopóki nie uruchomisz jej ponownie albo nie zmienisz go ręcznie w Ustawieniach.
- Bez certyfikatu deweloperskiego skrypt podpisuje aplikację ad hoc; wtedy po każdej przebudowie trzeba ponownie nadać Monitorowanie wejścia.

## Rozwój

```sh
swift test                       # logika przełączania i rozpoznawania urządzeń
swift run GoodScroll --diagnose  # co widać na tym Macu, bez zmian w systemie (z uprawnieniami terminala, nie aplikacji)
```

Projekt i plan: `docs/superpowers/`.
