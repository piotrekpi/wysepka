<img src="Resources/icon.png" width="96" alt="">

# Wysepka

Interaktywna wyspa wokół notcha w MacBooku, w duchu tej z iPhone'a. Natywna aplikacja w Swifcie,
bez śledzenia i bez połączeń z internetem. Wymaga macOS 14 lub nowszego.

*An interactive island around the MacBook notch. The app speaks English on a non-Polish system.*

## Co potrafi

- **Muzyka z dowolnej aplikacji**: okładka i equalizer przy notchu, a po otwarciu sterowanie,
  przewijanie i przejście do odtwarzacza. Słupki reagują na prawdziwy dźwięk (macOS 14.4+).
- **Minutnik**: odliczanie przy notchu, pauza, +1 minuta, dźwięk na koniec.
- **Dwie rzeczy naraz**: gdy gra muzyka i idzie minutnik, druga aktywność ma własny bąbelek.
- **Głośność i jasność**: opcjonalnie zamiast systemowego wskaźnika.
- **Bateria**: podłączenie, odłączenie, pełne naładowanie, 20% i 10%.
- **Słuchawki i głośniki**: nazwa urządzenia po przełączeniu dźwięku.
- **Odblokowanie Maca**: krótka animacja.
- **Ekrany bez notcha**: pływająca pigułka u góry ekranu.

Ikona w Docku i pod Command-Tab jest widoczna, gdy otwarte jest okno ustawień. Po jego zamknięciu
zostaje sama wysepka i ikona na pasku menu.

| Gest na wysepce | Działanie |
|---|---|
| kliknięcie lub dwa palce w dół | otwórz |
| dwa palce w górę lub zjechanie kursorem | zamknij |
| dwa palce w lewo / w prawo | następny / poprzedni utwór |

## Instalacja

### Ze źródeł

Potrzebne są tylko narzędzia Apple (`xcode-select --install`), bez pełnego Xcode.
W katalogu projektu:

```bash
scripts/install.sh
```

### Gotowa aplikacja

Pobierz `Wysepka.zip` z zakładki Releases, rozpakuj i przenieś do Aplikacji. Aplikacja nie jest
notaryzowana przez Apple (wymaga to płatnego konta deweloperskiego), więc przy pierwszym
uruchomieniu macOS ją zablokuje. Wtedy: **Ustawienia systemowe → Prywatność i ochrona →
Otwórz mimo to**.

## Uprawnienia

- **Nagrywanie dźwięku systemu**, dla equalizera. macOS zapyta o zgodę, gdy pierwszy raz zagra
  muzyka. Dźwięk jest tylko analizowany na bieżąco, nigdy nie jest zapisywany ani wysyłany.
  Bez zgody słupki stoją w miejscu. W ustawieniach można wrócić do rysowanej fali.
- **Dostępność**, tylko dla opcji „Zastąp systemowy wskaźnik”, która musi przechwycić klawisze
  głośności i jasności. Zwykłe klawisze nigdy nie trafiają do aplikacji. Po nadaniu zgody Wysepka
  sama uruchomi się ponownie.

Każdą nową wersję macOS może uznać za inną aplikację. Usuń wtedy Wysepkę z listy uprawnień
i dodaj ją ponownie.

## Czego nie ma

- **Powiadomień z innych aplikacji**: macOS nie udostępnia ich programom.
- **Wysepki na ekranie blokady i trybów skupienia**: wymagają prywatnych mechanizmów systemu.
- **Poziomu baterii słuchawek**: nie ma do tego publicznego interfejsu.

## Jak to działa

| Katalog | Zawartość |
|---|---|
| `Sources/WysepkaCore` | logika bez zależności od macOS: stany, kolejka komunikatów, rozmiary, gesty |
| `Sources/Wysepka/Services` | muzyka, dźwięk, jasność, klawisze, bateria |
| `Sources/Wysepka/Island` | okno przy notchu i widoki |
| `Tests` | testy logiki: `swift test`, także na Linuksie |

Od macOS 15.4 tylko procesy Apple mogą odczytać, co jest odtwarzane. Wysepka korzysta z
[mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) (BSD 3-Clause, kopia
w `Vendor`), który działa wewnątrz systemowego `/usr/bin/perl`. Jasność ustawia prywatna
biblioteka DisplayServices. Przyszła wersja macOS może wyłączyć jedno lub drugie. Reszta aplikacji
będzie wtedy działać dalej.

Obrazy wszystkich stanów wysepki tworzy polecenie:

```bash
build/Wysepka.app/Contents/MacOS/Wysepka --snapshots build/snapshots
```

Nowe wydanie powstaje po wypchnięciu tagu, na przykład `v0.1.0`.

## Licencja

MIT. Wysepka jest niezależnym projektem, niezwiązanym z Apple ani z innymi aplikacjami tego typu.
