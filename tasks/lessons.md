# Lessons Learned - Oracle Free Labs

## 2026-05-18 - Demo Overlays, TNS_ADMIN, Wallet Persistence, Versioned Builds

### docker-compose.override.yml as extension mechanism

Docker Compose merges `docker-compose.override.yml` automatically when it exists in
the same directory - no extra `-f` flag needed. This is the right pattern when a
second repo (talks, demo) needs to add mounts or env vars to a core repo's services
without touching its files. Add it to `.gitignore` in the core repo; the external
repo owns the file and symlinks or copies it in.

### YAML merge key does NOT merge lists - it replaces them

When a service uses `<<: *anchor` and also defines `environment:`, the service's
`environment:` block **replaces** the anchor's `environment:` entirely (it does not
append). Consequence: when overriding environment in a service, always repeat the full
base variable list. Design: use a named anchor (`&env-named`) for extended env sets
and reference it per service group rather than appending to the base anchor.

### Makefile ?= + export to auto-derive docker compose variables

`DB_IMAGE ?= $(BUILD_IMAGE)` combined with `export DB_IMAGE` lets Make derive the
image name from `DB_BASE_IMAGE` and pass it to docker compose via the shell
environment - no separate `DB_IMAGE` entry needed in `.env`. Docker Compose gives
shell environment higher priority than `.env`, so the exported value wins. The `?=`
only sets the variable if it is **undefined**; if `.env` sets `DB_IMAGE` explicitly,
that value is used instead (because `-include .env` sets the Make variable first).

### cdbfree vs named services: different volume layout

`cdbfree` has no explicit `dbconfig` bind mount - its tnsnames/listener files live
inside `/opt/oracle/oradata/dbconfig/FREE/` (which IS bind-mounted via oradata).
Named services have a **separate** `./data/<service>/dbconfig:/opt/oracle/dbconfig`
mount. Any script or symlink that assumes `/opt/oracle/dbconfig/FREE/` must guard
against cdbfree (check `if [[ -d "${DBCONFIG_DIR}" ]]` before acting).

### Dockerfile symlink for dangling paths

Creating a symlink in the Dockerfile that points to a path which only exists at
runtime (via bind mount) is fine. The symlink is dangling until the container starts
with the mount in place, and tools follow it transparently once resolved. Used for
`/opt/oracle/network/admin -> /opt/oracle/dbconfig/FREE`.

### Wallet not bind-mounted by default

`/opt/oracle/admin/FREE/wallet/` (Oracle's default WALLET_ROOT subdirectory) is NOT
in any bind-mounted directory. After a container reset the wallet is lost. Fix: a
startup script that replaces the real directory with a symlink pointing into the
bind-mounted dbconfig area (`/opt/oracle/dbconfig/FREE/wallet/`). Oracle follows
symlinks transparently so no DB parameter change is needed.

### markdownlint config was missing despite being referenced in rules

The CLAUDE.md rules referenced `.markdownlint.json` (line_length 120, MD033 off)
but the file did not exist in the repo. Without it, markdownlint fell back to its
defaults (line_length 80), which caused spurious failures on pre-existing lines.
Always create `.markdownlint.json` at project init; reference the CLAUDE.md rules
as the canonical config content.

### MD024 siblings_only for CHANGELOG

In CHANGELOG files it is standard to have repeated `### Added`, `### Changed`
headings across different version sections. The markdownlint setting
`"MD024": { "siblings_only": true }` allows duplicate headings as long as they are
not siblings (i.e. they appear under different parent headings).

### make -p shows unexpanded variable definitions

`make -p` (print database) outputs raw variable definitions with unexpanded
references (e.g. `BUILD_IMAGE = oracle-free-labs:$(_DB_BASE_TAG)`). The actual
expanded values are correct at recipe execution time. Use `make -n <target>` or
`make <target> --dry-run` to verify the expanded commands, not `make -p`.

## 2026-09-04 - Apostroph in SQL-Kommentaren, zweimal derselbe Fehler [vorgeschlagen -> shell-scripts]

In einem einfach gequoteten Bash-String beendet ein Apostroph den String.
Ich habe das an einem Tag zweimal produziert - "the repo's own" und
"prod's MEK id" - jeweils in einem `--`-SQL-Kommentar innerhalb eines
`lib_run in_dev '...'`-Blocks. shellcheck fing beide (SC1011), aber mein
`git add` stand jeweils in einer eigenen Zeile und lief trotz roter Pruefung.

Regel: in Kommentaren innerhalb gequoteter Blöcke keine Possessive und keine
Apostrophe. "the repo uses", "the MEK id of the source database".

Regel: Commit an die Pruefung koppeln, nicht danebenstellen -
`if shellcheck ... && bash -n ...; then git commit; else echo ROT; fi`.
Ein `&&` nach dem letzten echo schuetzt nichts.

## 2026-09-04 - Ein gespeicherter Schluesselwert beweist keine Neuverschluesselung

`V$ENCRYPTED_TABLESPACES.ENCRYPTEDKEY` aendert sich beim reinen Re-wrap
genauso wie bei neuem Schluesselmaterial. Verdicts, die darauf beruhen,
meldeten zweimal ein falsches Ergebnis:

- Variante D wurde rot, obwohl sie sich korrekt verhielt (MEK absichtlich
  rotiert, also musste der gewrappte TEK abweichen).
- Variante F wurde gruen auf einem Pfad, auf dem Prods Keystore nie ersetzt
  wurde - der TEK unterschied sich durch das Re-wrap, die Daten waren
  unangetastet.

Regel: Aussagen ueber Verschluesselung am **Chiffrat** pruefen, nicht am
gespeicherten Schluessel. Und nur an den Bloecken, die Daten tragen - die
Gesamtzahlen sind von nie benutzten Bloecken dominiert, die RMAN bei jedem
Restore neu schreibt.

## 2026-09-04 - `sqlplus | grep` verschluckt den Exit-Status [vorgeschlagen -> shell-scripts]

Der Status einer Pipe ist der des letzten Glieds. `sqlplus <<SQL | grep`
liefert grep's Status, ein per `WHENEVER SQLERROR EXIT SQL.SQLCODE`
gescheitertes Statement sieht wie Erfolg aus, `set -e` greift nicht.
So lief ein ORA-28374 folgenlos durch und der Schritt blieb gruen.

`set -o pipefail` ist hier die falsche Loesung: ein `grep`, das nichts
findet, liefert 1 und wuerde den Block fälschlich rot machen. Richtig:
Ausgabe zuerst einfangen, dann filtern - oder `${PIPESTATUS[0]}` explizit
pruefen.

## 2026-09-05 - Jedes geschriebene Artefakt braucht ein Aufraeumen davor

Dreimal dieselbe Klasse Fehler in derselben Testreihe, jedes Mal erst beim
zweiten Lauf sichtbar:

| Artefakt | Fehler beim Wiederholen |
|---|---|
| PDB-Archiv (`UNPLUG INTO`) | `ORA-65288` PDB archive file already exists |
| Key-Export (`EXPORT KEYS TO`) | `ORA-46642` key export destination file already exists |
| Keystore-Verzeichnis (`CREATE KEYSTORE`) | `ORA-46630` keystore cannot be created at location |
| Evidence-Fingerabdruck | Paarung scheitert, oder - schlimmer - ein alter Stand wird verglichen |

Oracle weigert sich konsequent, solche Dateien zu ueberschreiben. Wer einen
Schritt idempotent haben will, muss jedes Artefakt vor dem Schreiben
entfernen - und die Entfernung muss **melden, was sie getan hat**. Ein
`rm -f` mit anschliessendem "no leftover" ist eine Luege, wenn gerade eine
Datei geloescht wurde.

verify: fuer jedes `INTO '<pfad>'`, `TO '<pfad>'` und jedes erzeugte
Verzeichnis existiert ein Aufraeum-Schritt davor

## 2026-10-16 - seclab: was die Oracle-Free-Container und SQL*Plus wirklich tun

- `runUserScripts.sh` des Images **sourct** `*.sh` (`. "$f"`). `set -euo pipefail` und
  `exit` im Wrapper gelten danach fuer den Runner. Wrapper-Rumpf in eine Subshell:
  `( set -euo pipefail; ... ) || echo "ERROR: ..." >&2`.
- SQL*Plus erkennt das Kommando **vor** der Substitution: `&_CMD` mit `SHUTDOWN` ergibt
  SP2-0042. Bedingte Kommandos ueber `@&_SKRIPT` (Wahl zwischen zwei Dateien).
- Colima mountet nur `$HOME`. Ein Bind-Mount von ausserhalb wird in der VM still ein
  leeres Verzeichnis, der TNS_ADMIN-Symlink dangelt, DBCA bricht mit DBT-60127 ab.
  Pruefen mit `colima ssh -- test -f <datei>`, nicht `-d`: Docker legt fehlende
  Bind-Quellen als Verzeichnisse an, `-d` ist danach falsch gruen.
- `CREATE TABLESPACE ... DATAFILE SIZE` ohne OMF liefert ORA-02236 auch dann, wenn der
  Tablespace existiert - Oracle prueft den Dateinamen vor dem Namenskonflikt. Existenz
  zuerst pruefen.
- Logon-Abdeckung in Unified Audit: `audit_option IN ('LOGON','LOGOFF')` reicht nicht,
  `ACTIONS ALL` (`audit_option = 'ALL'`, `audit_option_type = 'STANDARD ACTION'`)
  auditiert Logons mit. `audit_option = 'ALL'` allein trifft auch Objekt-Policies.
- 23.26.3: ALLOWED_LOGON_VERSION_SERVER 8/10/11/12 erzeugen alle `11G 12C`, nur `12a`
  nur `12C`. Ein 10G-Verifier ist nicht herstellbar.
- `bump_version.sh` stellt einen leeren `[x.y.z]`-Stub vor `[Unreleased]`. Nach
  `make version-bump-*` den CHANGELOG korrigieren und den Bump-Commit amenden.
- `make tag` verweigert bei jeder Fremdaenderung im Tree. Fremdes nicht anfassen: die
  Guards (VERSION committet, Tag neu, nur Fremddatei dirty) von Hand pruefen, dann
  `git tag -a vX -m "Release vX"` wie im Target.

## 2026-10-20 - Assessment-Tools zeichnen ihre Prozessumgebung auf [vorgeschlagen -> oracle-security]

- `dbsat collect` (DBSAT 4.3) schreibt die Umgebung des Collector-Prozesses in
  `dbsat_<pdb>.json`. Im Container stehen dort `ORACLE_PWD` und alle `SECLAB_*_PWD`
  im Klartext - die Collection ist damit selbst ein Geheimnis. Aufgefallen erst,
  weil ein Review-Agent die Ausgaben gegen die echten Passwortwerte gegrept hat.
- Regel: Assessment-Tools (DBSAT, CIS-CAT, aehnliche) immer ohne Variablen starten,
  deren Name auf ein Geheimnis deutet (`env -u` fuer `*PWD*`, `*PASSW*`, `*SECRET*`,
  `*TOKEN*`; `PWD`/`OLDPWD` ausgenommen) und die entfernten Namen ausgeben. Das
  Passwort des Tools selbst geht ueber stdin oder eine 0600-Datei, nie ueber die
  Umgebung.
- Nachweis am Artefakt, nicht an der Annahme: nach jedem Lauf alle Ausgaben, Logs und
  generierten Konfigurationen mit `grep -rlF` gegen die tatsaechlichen Werte pruefen
  (Werte im Container aus `${!var}`, nie ausgeben). 0 Treffer ist das Kriterium.
- Altbestand gehoert dazu: Collections von vor dem Fix enthalten die Werte weiter -
  loeschen und die betroffenen Passwoerter rotieren.

verify: nach jedem DBSAT- oder CIS-CAT-Lauf liefert ein `grep -rlF` mit den Werten von
`ORACLE_PWD` und `SECLAB_*_PWD` (im Container aus `${!v}`) ueber
`/opt/oracle/oradata/dbsat` und `/opt/oracle/oradata/ciscat` nichts

## 2026-10-24 - Entzugstests: was das Ergebnis verfaelscht

[vorgeschlagen -> claude-code] (Testzweig/Vorbedingung) und [vorgeschlagen -> shell-scripts]
(`CDB$ROOT` im ungequoteten Heredoc); der Rest bleibt repo-spezifisch.

- Ein Testzweig, der nur loggt "ist ein separater Schritt", fuehrt den Test nicht aus.
  `tde_clone.sh --variant b1` importierte den Prod-MEK nie - jeder geskriptete B1-Lauf
  war ein B2-Lauf. Regel: ein Varianten-Zweig stellt seine Vorbedingung her oder bricht
  ab, und das Verdict prueft die Vorbedingung am Ergebnis (`ORA-28374` heisst: B2).
- Leerer Keystore ist kein Entzug: die CDB oeffnet dann `READ WRITE` mit
  `NOT_AVAILABLE`, egal was am Quellschluessel haengt. Entzug heisst: Keystore mit
  genau den eigenen Schluesseln (`EXPORT KEYS ... WITH IDENTIFIER IN`, neu anlegen,
  `IMPORT KEYS`).
- Beobachtet: mit offener abhaengiger Auxiliary-PDB beim Shutdown blieb die CDB mit
  `ORA-28374` auf `MOUNTED`. Die Ursache (die offene PDB blockiert das Oeffnen der CDB)
  ist eine **Hypothese**: sie stuetzt sich auf ein live gelesenes, nicht versioniertes
  Alert-Log, und der Lauf, der es behob, aenderte `CLOSE IMMEDIATE` und `DISCARD STATE`
  zugleich. Mit vorher geschlossener PDB oeffnet die CDB, und nur die Daten dieser PDB
  scheitern. Wer PDBs einzeln beurteilen will, schliesst die erwartet abhaengige vorher.
- Ein fehlender Tablespace-Schluessel erscheint in der Session als `ORA-01187`, nicht
  als `ORA-28374`; die Ursache steht nur im Alert-Log (`not verified due to error
  ORA-28374`). Ein Klassifizierer, der nur nach `ORA-28374` sucht, meldet "unklar".
- `CDB$ROOT` in einem ungequoteten Heredoc wird zu `CDB`, und `WHENEVER SQLERROR
  CONTINUE` laesst das durch. SQL mit `$` und Passwort gehoert in einen gequoteten
  Heredoc mit Platzhalter (`sqlplus_kspwd` in `lib.sh`). Doppelte Anfuehrungszeichen in
  einem SQL-Kommentar innerhalb eines `"..."`-Strings beenden den String - shellcheck
  meldet es als SC2215, der Lauf selbst ueberspringt still den Block.

verify: `grep -l withdraw_keystore_to_keys scripts/tde-verify/tests/*.sh` nennt jeden
Entzugstest ausser dem Altbestand `90_withdrawal_test.sh` (pristiner Dev-Keystore)

## 2026-10-25 - Fehlversuche sind Belege, ihre Logs bleiben [vorgeschlagen -> claude-code]

- Die erste Session vom 2026-10-24 hat zwei Logs von Fehlversuchen geloescht
  (Tempfile `ORA-01187`, Klon-Keystore `ORA-28365`). Die Befunde daraus stehen seitdem
  in `tasks/e2e-facts.md` mit "Zwischenlogs nicht aufbewahrt" - ohne Beleg.
- Regel: jedes Log jedes Laufs bleibt unter `artefacts/`, auch abgebrochene und
  gescheiterte. Ein gescheiterter Lauf ist eine Messung des Zustands davor; wer ihn
  loescht, kann den Befund spaeter nur noch behaupten. Nur die Secret-Pruefung aus
  `artefacts/README.md` entscheidet, ob ein Log bleiben darf (dann wird das Skript
  repariert, nicht das Log versteckt).
- Ein Verdict, das ein Fehlercode-Muster akzeptiert, muss auch das Gegenmuster
  ausschliessen: B2 akzeptierte `ORA-19870` allein, das auch die B1-Signatur
  (`ORA-19870` + `ORA-00600`) traegt. Und ein Exit-Code 1 eines abgestuerzten
  Python-Helpers las sich in `compare_canary_blocks` als "Ciphertext verschieden".

verify: `ls artefacts/run_*.log | wc -l` sinkt nie zwischen zwei Sessions; jeder in
`tasks/e2e-facts.md` zitierte Fehlversuch hat ein Log unter `artefacts/`

## 2026-12-02 - Geteilte Dateien: erst lesen, dann schreiben

### `open(p, "w")` leert die Datei, bevor das Lesen im selben Ausdruck dran ist [vorgeschlagen -> forge-conventions]

`open(p, "w").write(f(open(p).read()))` wertet zuerst den Schreib-Handle aus - die Datei ist
leer, bevor `read()` sie sieht. So wurde `~/notes/state.md` geleert. Der Stand aus `HEAD` war
schnell zurueck, die uncommitteten Zeilen von drei anderen Sessions nicht: sie mussten neu
geschrieben werden. Bei geteilten Dateien immer in drei Schritten: lesen, Ergebnis berechnen
und pruefen, dann schreiben (oder in eine temporaere Datei schreiben und umbenennen).

### Assessment-Tools melden Erfolg auch ohne Teilpruefungen [abgedeckt durch claude-code]

DBSAT 26.1 meldete "completed successfully", obwohl `/usr/bin/perl` fehlte und damit alle
OS-Regeln ausfielen (seclab db26: 130 statt 144 Regeln). Ein Wrapper braucht fuer jede
Voraussetzung einen eigenen Vorab-Check mit `WARN`; die Regelzahl gegen einen Referenzlauf
zu vergleichen, deckte die Luecke auf - nicht der Exit-Code.
