<p align="center">
  <img src="docs/assets/icon.png" width="128" height="128" alt="Ikona GoodScroll">
</p>

<h1 align="center">GoodScroll</h1>

<p align="center">
  Klasyczne przewijanie dla myszy, naturalne dla gładzika.<br>
  Automatycznie i bez przepisywania zdarzeń przewijania.
</p>

<p align="center"><a href="README.md">English</a></p>

<p align="center">
  <img src="docs/assets/how-it-works.svg" width="880" alt="Ruch myszy wyłącza przewijanie naturalne; dotknięcie gładzika włącza je z powrotem.">
</p>

## Po co

macOS ma jeden przełącznik „Przewijanie naturalne", wspólny dla myszy i gładzika. Jeśli chcesz, żeby kółko przewijało klasycznie, a gładzik podążał za palcami, musisz wybrać jedno i pogodzić się z drugim.

GoodScroll przestawia ten przełącznik za Ciebie, zależnie od urządzenia, po które sięgasz:

- **ruszasz myszą** (albo klikasz, albo kręcisz kółkiem) — przewijanie staje się klasyczne,
- **dotykasz gładzika** — przewijanie znów jest naturalne.

Zanim przewiniesz myszą, zawsze nią ruszysz, a zanim przesuniesz palcami po gładziku, zawsze go dotkniesz. Ustawienie jest więc właściwe, zanim przewijanie się zacznie.

### Czym różni się od innych narzędzi

| Podejście | Przykład | Kompromis |
| --- | --- | --- |
| Przepisywanie zdarzeń przewijania w locie | Scroll Reverser, Mos, LinearMouse | Poprawne od pierwszego zdarzenia, ale aplikacje dostają zmienione zdarzenia; niektóre aplikacje i strony reagują na nie dziwnie |
| Zmiana ustawienia przy podłączeniu myszy | DynamicScrollDirection | Zdarzenia nietknięte, ale gładzik jest odwrócony tak długo, jak mysz jest podłączona |
| **Zmiana ustawienia, gdy sięgasz po urządzenie** | **GoodScroll** | Zdarzenia nietknięte i oba urządzenia działają jak trzeba; rzadko pierwsze przewinięcie może pójść w złą stronę (zob. [Ograniczenia](#ograniczenia)) |

GoodScroll nie zakłada żadnego przechwytywania zdarzeń. Aplikacje widzą dokładnie to, co widziałyby po ręcznym przestawieniu opcji w Ustawieniach systemowych.

## Instalacja

<p align="center">
  <img src="docs/assets/install-window.png" width="640" alt="Okno obrazu dysku GoodScroll: przeciągnij aplikację na folder Applications.">
</p>

1. Pobierz `GoodScroll-<wersja>.dmg` z [Releases](https://github.com/johniak/GoodScroll/releases).
2. Otwórz obraz i przeciągnij **GoodScroll** do **Applications**.
3. Uruchom GoodScroll z folderu Aplikacje. Działa w pasku menu, bez ikony w Docku.
4. macOS poprosi o **Monitorowanie wejścia**. Włącz je w Ustawienia systemowe › Prywatność i ochrona › Monitorowanie wejścia. GoodScroll zauważy uprawnienie w ciągu paru sekund; jeśli nie, zakończ go i uruchom ponownie.
5. Jeśli ma startować razem z Makiem, zaznacz w menu **Uruchamiaj przy logowaniu**.

Aplikacja jest podpisana certyfikatem Developer ID i notaryzowana przez Apple, więc otwiera się bez ostrzeżeń Gatekeepera. To plik uniwersalny; wymaga macOS 14 lub nowszego.

> [!NOTE]
> Komunikat o Monitorowaniu wejścia mówi o „naciśnięciach klawiszy", bo tak macOS opisuje to uprawnienie. GoodScroll otwiera wyłącznie urządzenia wskazujące i nigdy nie czyta klawiatury.

## Używanie

Nie ma czego konfigurować. Ikona w pasku menu pokazuje bieżący tryb:

| Ikona | Znaczenie |
| --- | --- |
| Mysz | Przewijanie klasyczne; ostatnio używana była mysz |
| Dłoń | Przewijanie naturalne; ostatnio używany był gładzik |
| Pauza | Wstrzymane; GoodScroll nie rusza ustawienia |
| Trójkąt ostrzegawczy | Tej wersji macOS brakuje czegoś, czego GoodScroll potrzebuje; menu mówi czego |

W menu są **Wstrzymaj / Wznów**, **Uruchamiaj przy logowaniu** i **Zakończ GoodScroll**. Gdy brakuje Monitorowania wejścia, menu pokazuje wiersz prowadzący do właściwego panelu Ustawień.

Stanem spoczynkowym jest przewijanie naturalne: GoodScroll przywraca je przy wyjściu, przy wstrzymaniu i wtedy, gdy żadna mysz nie jest podłączona.

## Prywatność

- Brak dostępu do sieci. GoodScroll z niczym się nie łączy.
- Nie czyta klawiatury. Otwiera wyłącznie urządzenia wskazujące.
- Nie zmienia zdarzeń. Nie ma przechwytywania zdarzeń; aplikacje dostają dokładnie to, co wysyłają urządzenia.
- Obserwuje dwie rzeczy: czy zewnętrzna mysz zgłosiła ruch, kliknięcie lub obrót kółka oraz czy palec dotknął gładzika. Niczego nie zapisuje.

## Ograniczenia

- **Pierwszy gest na gładziku tuż po myszy.** Jeśli przesuniesz palcami ułamek sekundy po puszczeniu myszy, przełączenie może przegrać wyścig z początkiem gestu i ten jeden gest pójdzie w złą stronę.
- **Kółko bez ruszenia myszy.** Jeśli dotkniesz gładzika, a potem zakręcisz kółkiem, w ogóle nie ruszając myszy, pierwszy ruch kółka może pójść w złą stronę.
- **Magic Mouse nie jest obsługiwana.** Jest jednocześnie myszą i powierzchnią dotykową.
- **Prywatne API macOS.** Nie ma publicznego API do zmiany kierunku przewijania na żywo ani do wykrywania dotyku gładzika, więc GoodScroll korzysta z prywatnych. Nie trafi do Mac App Store, a aktualizacja macOS może go zepsuć. Wtedy pokaże ostrzeżenie w menu, zamiast działać źle.
- **Awarie.** Jeśli GoodScroll zostanie zabity lub się wysypie w trybie klasycznym, ustawienie zostaje klasyczne, dopóki nie uruchomisz go ponownie albo nie zmienisz go w Ustawieniach.

### Stan projektu

To wczesne wydanie. Mechanizm przełączania sprawdzono na macOS 26.3 na Apple Silicon z myszą Logitech MX Master 3 po Bluetooth. Wersja dla Intela jest dołączona, ale nie była uruchamiana na Macu z Intelem. Zgłoszenia z innych konfiguracji są mile widziane w [Issues](https://github.com/johniak/GoodScroll/issues).

## Odinstalowanie

Zakończ GoodScroll z menu i przenieś go do Kosza. Żeby usunąć też wpis uprawnienia:

```sh
tccutil reset ListenEvent io.github.johniak.GoodScroll
```

## Jak to działa i budowanie ze źródeł

Opis mechanizmu jest w [docs/how-it-works.md](docs/how-it-works.md), a instrukcje budowania i wydawania w [README.md](README.md#building-from-source) (po angielsku).

## Licencja

[MIT](LICENSE)
