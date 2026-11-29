# brain-workspace

Punkt startowy dla właściciela instalacji Brain OS: kod wszystkich usług, które działają
na serwerze, oraz dokumentacja, w jednym katalogu, gotowe dla agenta AI.

```bash
git clone https://github.com/gustawdaniel/brain-workspace ~/brain-src
cd ~/brain-src && ./sync.sh
claude      # albo inny agent; czyta AGENTS.md
```

- `repos.txt`: lista repozytoriów (katalog, repo, opis)
- `sync.sh`: klonuje brakujące i aktualizuje istniejące (pomija repo z Twoimi zmianami)
- `AGENTS.md`: mapa systemu, kolejność diagnozy, zasady Pull Requestów

Dokumentacja: `brain-docs/` po synchronizacji, w szczególności `self-service.md`.

Problemy z provisioningiem serwera (szablony instancji nie są publiczne) zgłaszaj
jako issue w tym repozytorium.
