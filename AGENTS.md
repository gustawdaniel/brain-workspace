# AGENTS.md: brain-workspace

Ten katalog to kod źródłowy i dokumentacja **instalacji Brain OS właściciela**.
Właściciel sam ją konfiguruje, diagnozuje i ulepsza, a zmiany w kodzie wysyła jako
Pull Requesty do publicznych repozytoriów. Twoja rola (agenta): pomóc mu zrozumieć
system, znaleźć przyczynę problemu i przygotować dobry PR.

`./update.sh` aktualizuje całą instalację (kod, serwer, ten komputer, iPhone); szczegóły w README.
`./sync.sh` klonuje lub aktualizuje wszystkie repozytoria obok tego pliku. Uruchom
go na początku sesji, jeśli katalogów brakuje albo są stare.

## Mapa systemu

Na serwerze właściciela działają kontenery z gotowych obrazów
(`ghcr.io/gustawdaniel/brain-*`). Każdy obraz powstaje z jednego repozytorium:

| Katalog | Kontener / miejsce | Zmieniasz tu, gdy… |
|---|---|---|
| `brain-gtd-engine` | `gtd-engine` (API :8777) | notatka trafia nie tam, gdzie trzeba; błąd ClickUp, kalendarza, dziennika, GPS |
| `brain-setup` | `setup` (`/setup`) | panel konfiguracji źle pokazuje stan albo czegoś w nim brakuje |
| `brain-homepage` | `homepage` (`/`) | pulpit startowy |
| `brain-cli` | polecenie `brain` na laptopie i serwerze | `brain doctor` czegoś nie wykrywa; brakuje polecenia |
| `brain-companion` | aplikacja na telefonie i komputerze | nagrywanie, kolejka offline, połączenie kodem QR |
| `llm-archive` | `llm-archive-api`, `llm-archive-web` | archiwum rozmów z AI |
| `window-tracker`, `key-logger`, `network-tracker` | kolektory telemetrii | dane o pracy na komputerze |
| `brain-docs` | dokumentacja (VitePress) | instrukcja jest błędna, niepełna albo jej brak |

Każde repo ma własny `AGENTS.md` ze strukturą plików i poleceniami testów. Przeczytaj
go przed zmianą w tym repo.

Czego tu **nie ma**: szablonów instancji i provisioningu serwera (utrzymuje je
operator). Jak działają, opisuje `brain-docs/instances.md` i `brain-docs/sites.md`.
Problem w tej warstwie = issue w `gustawdaniel/brain-workspace` z objawem, wynikiem
`brain doctor` i propozycją zmiany.

## Kolejność pracy przy problemie

1. **Objaw**: co dokładnie nie działa, od kiedy, przykład (zdanie podyktowane w
   Companion, godzina, oczekiwany i faktyczny wynik).
2. **Diagnoza bez kodu**: `brain doctor`, `brain status`, `brain secrets status`,
   panel `http://<host>/setup`, logi kontenera (`docker logs <kontener>` w instancji `apps`).
3. **Konfiguracja czy kod?** Brakujący klucz, nieprzypisana lista ClickUp, nieudostępniony
   kalendarz itp. naprawia się według `brain-docs` (`client-onboarding.md`,
   `google-calendar.md`, `self-service.md`) i nie wymaga PR.
4. **Kod**: znajdź repo z tabeli, odtwórz błąd testem, popraw, uruchom testy repo.
5. **PR**: zasady poniżej. Jeśli przy okazji dokumentacja okazała się myląca, zrób
   drugi PR do `brain-docs`.

## Pull Request

Repozytoria są lustrami monorepo operatora: PR jest przyjmowany do monorepo
z zachowaniem autorstwa, CI buduje nowy obraz, a serwer pobiera go przy aktualizacji.
Właściciel **nie** buduje ani nie wdraża obrazów sam.

```bash
cd <repo>
gh repo fork --remote                  # raz; origin = fork, upstream = oryginał
git fetch upstream && git switch -c fix/<opis> upstream/main
# zmiana + test
git commit -s -m "fix(<obszar>): <co i po co>"     # -s (DCO) wymagane
git push -u origin HEAD
gh pr create --repo gustawdaniel/<repo> --fill
```

- Jeden PR = jedna sprawa; nowa funkcja i poprawka osobno.
- Opis: objaw → przyczyna → zmiana → jak sprawdzone (polecenie i wynik).
- Nowa funkcja: najpierw krótkie issue z opisem przypadku użycia, jeśli zmienia
  kontrakt między usługami (API, format plików instalacji, zmienne środowiskowe).
- Zmiana obejmująca dwa repo (np. nowe pole w API silnika i w panelu): dwa PR-y,
  w opisie każdego link do drugiego.

## Twarde zasady

- **Dane instalacji nie trafiają do kodu ani do PR**: imiona, ID list ClickUp, adresy
  serwera, tokeny, klucze, treść notatek. Należą do `brain secrets` i plików
  instalacji na serwerze (`~/brain/gtd/*.json`).
- **Nigdy nie wklejaj wartości sekretów** do czatu, issue ani PR. `brain secrets status`
  pokazuje tylko, czy klucz istnieje, i to wystarcza do diagnozy.
- **Bez cichych błędów**: błąd ma być widoczny w logu z kontekstem, a nie zamaskowany
  pustym wynikiem.
- **Zrobione = sprawdzone** na działającej instalacji, nie tylko „kod się kompiluje”.
