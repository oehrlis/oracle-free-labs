# Evolve-Promotions - oracle-free-labs

## Welle 2026-12

Auftrag ai-toolkit-1, Lauf von oracle-free-labs-1 am 2026-12-03. Nur Analyse und Vorschlag - nichts in
ai-toolkit geschrieben. Quelle: `tasks/lessons.md` (247 Zeilen). `tasks/corrections.jsonl` fehlt in diesem
Repo. Abgeglichen gegen die Rules in `~/Repos/own/oehrlis/ai-toolkit/claude/rules/` mit Stand 2026-12-03
(shell-scripts 0.14.0, claude-code 0.22.0, docker 0.1.0, oracle-security 0.3.0, forge-conventions).

### Schon abgedeckt (nicht vorgeschlagen)

- DBSAT meldet Erfolg ohne Teilpruefungen (Lesson 2026-12-02): abgedeckt durch `claude-code.md` / "Ein Filter,
  der still zurueckhaelt, ist ein Fehler" (DBSAT-Beispiel steht dort schon)
- `.markdownlint.json` fehlte (Lesson 2026-05-18): abgedeckt durch `markdown-lint.md`, erste Zeile (Konfiguration
  in `.markdownlint.json`)
- Nachweis am Artefakt statt an der Annahme (Lesson 2026-10-20, Teil): abgedeckt durch `claude-code.md` /
  "Verification Patterns" - Vorschlag 3 ergaenzt nur den Secret-Fall
- `rm -f` mit "no leftover" verschweigt das Loeschen (Lesson 2026-09-05, Teil): abgedeckt durch `claude-code.md`
  / "Ein Filter, der still zurueckhaelt" (Skip/Filter endet in einer Ausgabe)

### Bleibt in lessons.md (repo-spezifisch)

YAML-Merge-Key ersetzt Listen, Makefile `?=` + `export`, cdbfree-Volume-Layout, Dockerfile-Symlink, Wallet-Pfad,
`make -p`, Chiffrat statt `ENCRYPTEDKEY`, Oracle-Artefakte vor dem Schreiben entfernen (ORA-65288/46642/46630),
seclab-Containerdetails (`runUserScripts.sh` sourct, SQL*Plus-Substitution, Colima nur `$HOME`, ORA-02236,
Logon-Audit, Verifier 23.26.3), `bump_version.sh`/`make tag`, Entzugstests (B1/B2, leerer Keystore). Kandidat
fuer eine spaetere Welle, falls oradba-labs es wiederholt: Colima/`runUserScripts.sh` nach `labs.md`.

### Vorschlag 1 - Exit-Status einer Pipe nach Heredoc

- Ziel-Datei: `ai-toolkit/claude/rules/shell-scripts.md`
- Abschnitt: neu, "`cmd <<EOF | grep` verschluckt den Exit-Status" - direkt nach "Kein `head` / `grep -q` am Ende
  einer langen Pipe unter `pipefail`" (Gegenstueck dazu)
- Text:

  > - Der Status einer Pipe ist der des letzten Glieds: `sqlplus ... <<SQL | grep -v x` liefert den Status von
  >   grep. Ein per `WHENEVER SQLERROR EXIT` gescheitertes Statement sieht wie Erfolg aus, `set -e` greift nicht
  > - `pipefail` ist hier falsch: ein Filter, der nichts findet, liefert 1 und macht den Schritt rot
  > - Richtig: `${PIPESTATUS[0]}` in derselben Zeile pruefen
  >   (`... | grep -v x; rc=${PIPESTATUS[0]}; [ "$rc" -eq 0 ] || exit "$rc"`) oder Ausgabe erst einfangen, dann
  >   filtern. Ausnahme nur mit Kommentar (bewusst `SQLERROR CONTINUE`, Ergebnis wird danach geprueft)

- Warum: oracle-free-labs 2026-09-04 - ein ORA-28374 lief in `tde-verify` folgenlos durch, der Schritt blieb gruen
- verify: `grep -rnE '<<[^|]*\| *(grep|tee|awk|sed)' --include='*.sh' . | grep -v PIPESTATUS` - jeder Treffer hat
  einen Ausnahme-Kommentar. Ausgefuehrt 2026-12-03 hier: 21 Treffer, 18 mit PIPESTATUS, 3 ohne - alle geprueft
  und gutartig (2x `docker exec ... | grep` als reiner Ausgabefilter, das innere Skript endet auf `rm`; 1x
  `65_pdb_p4_remote.sh:277` mit `SQLERROR CONTINUE`, im Kommentar davor begruendet). PASS
- Token-Aufwand: ca. 120 Tokens

### Vorschlag 2 - SQL mit `$` in Shell: gequoteter Heredoc

- Ziel-Datei: `ai-toolkit/claude/rules/shell-scripts.md`
- Abschnitt: neu, "SQL in Shell-Strings und Heredocs"
- Text:

  > - Ungequoteter Heredoc expandiert `$`: `CDB$ROOT` wird `CDB`, `v$database` wird `v`. Mit
  >   `WHENEVER SQLERROR CONTINUE` faellt das nicht auf. SQL mit `$` oder Passwort gehoert in `<<'SQL'` mit
  >   Platzhalter, der danach ersetzt wird - oder jedes `$` escapen (`v\$database`)
  > - In einem `'...'`- bzw. `"..."`-Block (z.B. `docker exec ... bash -c '...'`) beendet ein Apostroph bzw. ein
  >   doppeltes Anfuehrungszeichen im SQL-Kommentar den String (SC1011, SC2215). In solchen Kommentaren keine
  >   Possessive und keine Zitate: "the MEK id of the source", nicht "the source's MEK id"
  > - Commit an die Pruefung koppeln: `if shellcheck f && bash -n f; then git commit ...; fi` - ein `git add` auf
  >   eigener Zeile laeuft auch nach roter Pruefung

- Warum: oracle-free-labs 2026-09-04 (zwei Apostroph-Fehler an einem Tag, beide trotz rotem shellcheck gestaged)
  und 2026-10-24 (`CDB$ROOT` im ungequoteten Heredoc, Block still uebersprungen)
- verify: `rg -n -U --pcre2 '<<-?\s*([A-Z_]+)\n(?:(?!\1\n)[^\n]*\n)*?[^\n]*CDB\$ROOT' --glob '*.sh' .` liefert
  nichts. Ausgefuehrt 2026-12-03 hier ueber `scripts/` und `config/`: 0 Treffer. PASS
- Token-Aufwand: ca. 150 Tokens

### Vorschlag 3 - Assessment-Tools ohne Secret-Variablen starten

- Ziel-Datei: `ai-toolkit/claude/rules/oracle-security.md`
- Abschnitt: neu, "Assessment-Tools (DBSAT, CIS-CAT)"
- Text:

  > - Assessment-Tools zeichnen ihre Prozessumgebung auf: `dbsat collect` schreibt sie in `dbsat_<pdb>.json`,
  >   samt `ORACLE_PWD` im Klartext. Start immer mit `env -u` fuer jede Variable mit `*PWD*`, `*PASSW*`,
  >   `*SECRET*`, `*TOKEN*` im Namen (`PWD`/`OLDPWD` ausgenommen), die entfernten Namen ausgeben. Das Passwort
  >   des Tools selbst ueber stdin oder eine 0600-Datei
  > - Nachweis nach jedem Lauf am Artefakt: `grep -rlF` mit den echten Werten (im Container aus `${!v}`, nie
  >   ausgeben) ueber alle Ausgaben, Logs und Konfigurationen - 0 Treffer. Zuerst pruefen, dass das
  >   Ausgabeverzeichnis existiert und Dateien hat
  > - Collections von vor dem Fix loeschen und die betroffenen Passwoerter rotieren

- Warum: oracle-free-labs 2026-10-20 - DBSAT-4.3-Collection mit `ORACLE_PWD` und allen `SECLAB_*_PWD` im
  Klartext, gefunden nur durch einen Review-Agent, der gegen die echten Werte grepte
- verify: `grep -n 'env -u\|PASSW\|SECRET\|TOKEN' config/common/scripts/lib_assess.sh` zeigt die Scrub-Liste
  (ausgefuehrt: Zeilen 78 und 93, PASS). Artefakt-Pruefung ausgefuehrt 2026-12-03: `ORACLE_PWD` aus
  `seclab-db26` und `seclab-db19` gegen `artefacts/` (12 Dateien unter `dbsat-lab/`) - 0 Treffer. Einschraenkung:
  in beiden Containern existieren `/opt/oracle/oradata/dbsat` und `.../ciscat` nicht, dort wurde also nichts
  geprueft; das Sample stammt von 2026-10-23 und evtl. aus einem Lab mit anderem Passwort. Teil-PASS
- Token-Aufwand: ca. 140 Tokens

### Vorschlag 4 - Testlaeufe: Logs bleiben, Verdicts schliessen das Gegenmuster aus

- Ziel-Datei: `ai-toolkit/claude/rules/claude-code.md`
- Abschnitt: "Verification Patterns", neue Unterpunkte
- Text:

  > - Logs gescheiterter und abgebrochener Laeufe bleiben: ein Fehlversuch misst den Zustand davor, ohne Log ist
  >   der Befund spaeter nur noch behauptet. Ob ein Log bleiben darf, entscheidet nur die Secret-Pruefung - dann
  >   wird das Skript repariert, nicht das Log geloescht
  > - Ein Verdict, das ein Fehlermuster akzeptiert, schliesst das Gegenmuster aus (B2 akzeptierte `ORA-19870`,
  >   das auch die B1-Signatur traegt); ein Exit-Code eines abgestuerzten Helpers ist kein Ergebnis
  > - Ein Testzweig stellt seine Vorbedingung her oder bricht ab - ein Zweig, der nur loggt "separater Schritt",
  >   testet nichts, und das Verdict prueft die Vorbedingung am Ergebnis

- Warum: oracle-free-labs 2026-10-24/25 - zwei Logs von Fehlversuchen geloescht, Befunde stehen seither ohne
  Beleg in `e2e-facts.md`; `tde_clone.sh --variant b1` importierte den Prod-MEK nie, jeder B1-Lauf war ein B2-Lauf
- verify: `grep -rnE 'rm (-[a-z]+ )?[^ ]*(artefacts|logs)/' --include='*.sh' --include=Makefile .` liefert nichts
  und `git log --diff-filter=D --name-only --format= -- artefacts | grep -c '\.log$'` = 0. Ausgefuehrt
  2026-12-03 hier: 0 und 0, `artefacts/run_*.log` = 15. PASS
- Token-Aufwand: ca. 150 Tokens

### Vorschlag 5 - Geteilte Dateien: lesen, berechnen, dann schreiben

- Ziel-Datei: `ai-toolkit/claude/rules/forge-conventions.md`
- Abschnitt: "When writing or editing PKM files", neuer Punkt vor "Geteilte Dateien"
- Text:

  > - **Erst lesen, dann schreiben - nie im selben Ausdruck:** `open(p, "w").write(f(open(p).read()))` oeffnet
  >   zuerst den Schreib-Handle, die Datei ist leer, bevor `read()` sie sieht (ebenso `cmd < f > f`). Bei
  >   geteilten Dateien drei Schritte: lesen, Ergebnis berechnen und pruefen (nicht leer, eigene Zeile drin),
  >   dann schreiben - oder in eine temporaere Datei und `mv`

- Warum: oracle-free-labs 2026-12-02 - so wurde `~/notes/state.md` geleert; `HEAD` war schnell zurueck, die
  uncommitteten Zeilen von drei anderen Sessions mussten neu geschrieben werden
- verify: `grep -rnE 'open\([^)]*"w"\)\.write\([^)]*open\(' ~/Repos/own/oehrlis/ai-toolkit --include='*.py'`
  liefert nichts. Ausgefuehrt 2026-12-03: 0 Treffer. PASS (Muster ist ein Ad-hoc-Einzeiler, kein Code im Repo;
  die Rule wirkt auf Sessions, der Check nur auf Tooling)
- Token-Aufwand: ca. 90 Tokens

### Repo-Befund am Rand

`oracle-free-labs` ist public, `tasks/` ist aber noch ein normaler, committeter Ordner (nicht nach `worknotes`
umgestellt, `git check-ignore tasks` leer). Diese Datei ist deshalb im Repo selbst committet, wie der Rest von
`tasks/`. Umstellung per `aitk repo worknotes` steht laut Rule `claude-code` / "Public Repos" an - nicht Teil
dieses Auftrags.
