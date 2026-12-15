# Plan: ein Test-Framework für Autotest, test.VR und mptest

Stand: 2026-12-15. Grundlage: ZRN-Mod-Template (Commit `44658a6`), Immersive Cigs (`CVO-Org/immersive-cigs-rewrite`) und ZEIC (`CVO-Org/ZEIC`), jeweils der Stand von `main` an diesem Tag.

## Ziel

Alle Tests im Spiel sehen gleich aus, loggen gleich und werden von einem Werkzeug ausgewertet, egal ob eine Maschine sie entscheidet oder ein Spieler.

- Jeder Test ist eine Aufgabe auf der Karte, jede Suite eine Aufgabengruppe. Checks sind Zeilen im Aufgabentext, keine Unteraufgaben.
- Während eines unbeaufsichtigten Laufs zeigt ein Hint, welcher Test läuft, seit wann, mit welchem Timeout und wie seine Checks stehen.
- Tests mit Spieler behalten alles, was mptest heute hat: Warum, Wer, nummerierte Schritte (die erkannten mit Kästchen), Erwartet, Links, Antwortknöpfe, Notiz und Checkliste.
- Die RPT-Zeilen bleiben die einzige Quelle für das Ergebnis. Aufgaben und Hint sind nur die Anzeige.

## Entscheidungen

| Frage | Entscheidung |
|---|---|
| Basis | das mptest-Framework (`framework\` in `mptest.VR` und `test.VR`, beide identisch) |
| Präfix | `zt_`: Funktionen `zt_fnc_*`, Variablen `zt_*`, Stringtable `STR_zt_*` |
| Altes Suite-Format `[name, code, timeout]` | fällt weg, keine Aliase `autotest_fnc_*`. CIGS und ZEIC werden umgestellt |
| Checks | Zeilen im Aufgabentext |
| Rückmeldung während des Laufs | Hint mit Test n von m, ID, Titel, Sekunden und Timeout, Zähler der Checks, letzter Check |
| systemChat pro Test | fällt weg |

## Was es heute gibt

| | `autotest.VR` | `test.VR` / `mptest.VR` |
|---|---|---|
| Framework | `autotest\fn_*.sqf`, Tag `autotest` | `framework\fn_*.sqf`, Tag `mptest`, in beiden Missionen identisch |
| Testliste | eine Funktion pro Suite in `CfgFunctions >> autotest_suite`, gibt `[name, code, timeout]` zurück | `functions\fn_tests.sqf` gibt eine Liste von Hashmaps zurück |
| IDs | aus der Position, `T<suite>.<test>` | fest, ein Buchstabe und zwei Ziffern (`X01`) |
| Texte | Englisch im Code | Stringtable (`STR_mptest_<id>_title`, …) |
| Log | `[ T1.02    ] [ BEGIN ] …` | `[TAG] UTC \| Session \| Rechner \| Test \| PASS/FAIL/INFO/MARK \| Details` |
| Anzeige | systemChat bei Start und Ende, Hint mit Sekundenzähler | Aufgaben, Tagebuch, Checkliste, Benachrichtigungen |
| Auswertung | `tools\autotest.ps1` (startet und wertet aus) | `tools\mptest-report.ps1` (wertet aus), `mptest-local.ps1` und `mptest-pack.ps1` |

In den Mods:

- **CIGS:** `autotest.VR` mit 24 Suites, etwa 5300 Zeilen, grob 90 Tests. Dazu ein eigenes `test.VR` und `test.altis` (nicht das der Vorlage) und mehrere Screenshot-Missionen.
- **ZEIC:** `autotest.Altis` mit 27 Suites und dem Helfer `helpers\fn_spawn.sqf`. Dazu ein eigenes `test.VR` und `test.Altis`. Die Migration aus dem alten In-Mod-Selbsttest ist schon erledigt.
- Keine der beiden Mods nutzt das Aufgaben-Framework bisher.

## Zielbild

### Ordner

```
.hemtt/missions/
  autotest.VR/
    description.ext      zt_logTag, zt_mode = "auto", CfgFunctions
    init.sqf             Vorlage: startet zt_fnc_run, beendet die Mission
    init3DEN.sqf         Vorlage: Vorschau starten, Spiel beenden (wie heute)
    initServer.sqf       pro Mod: Einstellungen und Aufbau vor den Tests
    framework\           geteilt, in allen drei Missionen gleich
    tests\fn_<suite>.sqf pro Mod
    stringtable.xml      Paket zt_framework (geteilt) + Texte der Mod (optional)
  test.VR/
    framework\           geteilt
    functions\           scene, setup, back, clean (pro Mod)
    tests\fn_<suite>.sqf pro Mod
    stringtable.xml
  mptest.VR/
    framework\           geteilt
    functions\           scenario, scenarioClient, runChecks, … (pro Mod)
    tests\fn_<suite>.sqf pro Mod
    stringtable.xml
```

Jede Mission hat ihre eigene Testliste. Eine gemeinsame Liste über Missionen hinweg gibt es nicht: Die Missionen sind getrennte Ordner, und was eine Mission testet, unterscheidet sich ohnehin.

### `description.ext`

```cpp
zt_logTag = "~PREFIX~_AUTOTEST";  // ~PREFIX~_TEST, ~PREFIX~_MPTEST
zt_mode   = "auto";               // "auto": unbeaufsichtigt, "look": test.VR, "mp": mptest

class CfgFunctions {
    class zt {
        class framework { file = "framework"; class run {}; class check {}; /* … */ };
        class core      { file = "functions"; /* pro Mod */ };
    };
    // die Suites in dieser Reihenfolge: Gruppen auf der Karte und Reihenfolge im Lauf
    class zt_suite {
        class suites {
            file = "tests";
            class queue {};
            class dialog {};
        };
    };
};
```

`zt_mode` steuert, was sich zwischen den Missionen unterscheidet: Benachrichtigungen, Hint, welcher Test die aktuelle Aufgabe ist und ob `run` von selbst startet.

### Eintrag

Eine Suite-Datei gibt eine Liste von Einträgen zurück. Ein Eintrag ist eine Hashmap mit den Feldern von heute, ergänzt um `run` und `timeout`:

| Feld | Bedeutung | neu? |
|---|---|---|
| `id` | fest, nie wiederverwendet, siehe „IDs“ | |
| `title` | Stringtable-Key oder Klartext | Klartext neu |
| `group` | Standard: die Suite. Titel aus `STR_zt_group_<suite>`, sonst der Name der Suite | Standard neu |
| `type` | Symbol der Aufgabe | |
| `why`, `who`, `expected` | Texte für den Spieler | |
| `steps` | `[[key], …]` macht der Spieler, `[key, "server"/"client", {Bedingung}]` erkennt das Spiel | |
| `question`, `answers`, `reports` | Frage an die Spieler | |
| `target`, `links` | wohin, und Links im Text | |
| `task` | `false`: keine Aufgabe | |
| `run` | Code mit Checks, bekommt `_ctx` (Hashmap der Suite) | **ja** |
| `timeout` | Sekunden für `run`, Standard 120 | **ja** |

Für die vielen rein automatischen Tests gibt es eine Kurzform als Array, die das Framework in eine Hashmap umwandelt:

```sqf
// tests\fn_queue.sqf
[
    ["Q01", "Fill through the processing queue", {
        params ["_ctx"];
        // …
        ["queue finished within 30 s", _done] call zt_fnc_check;
    }, 60],

    // voll: automatischer Teil, dann urteilt ein Mensch (nur in test.VR sinnvoll)
    createHashMapFromArray [
        ["id", "Q02"], ["title", "STR_zt_Q02_title"],
        ["run", { params ["_ctx"]; ["model loaded", !isNull _obj] call zt_fnc_check }],
        ["question", "STR_zt_Q02_question"], ["answers", YES_NO]
    ]
]
```

Kurzform: `[id, title, code, timeout?, weitereFelder?]`. Die alte Form ohne ID wird abgelehnt: Das Framework meldet die Suite beim Start als fehlerhaft, und der Test zählt als FAILED.

### Welche Mission was nimmt

| | `run` | Schritte und Frage |
|---|---|---|
| `autotest.VR` (`auto`) | läuft der Reihe nach von selbst | werden nicht angeboten; ein Eintrag nur mit Frage bleibt im Bericht OPEN |
| `test.VR` (`look`) | läuft beim Link „Aufbauen und hinbringen“ nach der Szene | wie heute |
| `mptest.VR` (`mp`) | nur über den Link „Ausführen“, auf dem Server | wie heute; das Szenario mit zwei Clients bleibt eigener Code |

### IDs

- Vorschlag: ein bis drei Großbuchstaben pro Suite, dazu zwei Ziffern: `Q01`, `VL12`, `LM03`. Regex `^[A-Z]{1,3}\d{2}$`. Bei 24 Suites in CIGS reicht ein Buchstabe nicht.
- Fest vergeben: Ein neuer Test bekommt die nächste freie Nummer seiner Suite, egal wo er in der Datei steht. Die Regel „nur am Ende anfügen“ fällt weg.
- Eine ID wird nie wiederverwendet, auch nicht nach dem Löschen eines Tests.
- Beim Start prüft das Framework, dass jede ID eindeutig ist und zum Muster passt. Sonst schreibt es eine FAIL-Zeile mit der ID `RUN`.
- Die Läufer filtern nach Suite (`-Suite queue`) und neu auch nach ID (`-Test Q01,Q03`).

### Logzeile

Ein Format für alle Missionen, das heutige von mptest, ergänzt um weitere Status:

```
[<zt_logTag>] <UTC mit ms> | <Session> | <Rechner> | <ID> | <Status> | <Details>
```

| Status | Bedeutung | Details |
|---|---|---|
| `BEGIN` | `run` startet | `<Titel> \| timeout <s>` |
| `PASS`, `FAIL` | ein Check | `<Name> \| <Detail>` |
| `SKIP` | Test übersprungen | `<Grund>` |
| `INFO` | Nachricht, gemessener Wert | frei |
| `END` | `run` ist fertig | `PASSED\|FAILED\|SKIPPED \| <bestanden>/<gesamt> checks \| <s> s \| <Hinweis>` |
| `MARK` | Antwort eines Spielers | wie heute |
| `INIT`, `DONE` | Anfang und Ende eines Laufs, ID `RUN` | wie heute im Autotest, mit `partial: …` |

- Die **Session** kommt aus der `preInit` des Servers, die ins Framework wandert (`zt_fnc_preInit`). Im Autotest startet jede Vorschau eine neue Session. Der Bericht nimmt die letzte Session mit `DONE`. Damit ist die Falle „die Mission startet 2 bis 3 Mal in einer Spielsitzung“ gelöst.
- Den **Titel** schreibt die `BEGIN`-Zeile mit. Der Bericht braucht dann für automatische Tests keine Stringtable.
- Die festen Spaltenbreiten von heute fallen weg. Das RPT selbst ist dadurch weniger schön, aber der Bericht formatiert ohnehin.

### Funktionen

| Funktion | Ersetzt | Argumente |
|---|---|---|
| `zt_fnc_check` | `autotest_fnc_check` und das `_fnc_check` im Szenario | Name, ok, Detail, ID (optional: Standard ist der laufende Test) |
| `zt_fnc_checkEqual` | `autotest_fnc_checkEqual` | Name, Ist, Soll, ID (optional) |
| `zt_fnc_skip` | `autotest_fnc_skip` | Grund |
| `zt_fnc_waitFor` | `autotest_fnc_waitFor` und das `_fnc_waitFor` im Szenario | Bedingung, Timeout, Argumente |
| `zt_fnc_info` | `autotest_fnc_log` (Nachricht im Test) | Text |
| `zt_fnc_log` | `mptest_fnc_log` | ID, Status, Details, Rechner |
| `zt_fnc_run` | `autotest_fnc_runAll` | nur diese Suites, nur diese IDs |
| `zt_fnc_test` | `mptest_fnc_test` | ID oder `""` für alle; sammelt die Suites und wandelt Kurzformen um |
| `zt_fnc_banner` | `autotest_fnc_banner` | – |
| `zt_fnc_task*`, `zt_fnc_mark`, `zt_fnc_openChecklist`, `zt_fnc_machineId`, … | `mptest_fnc_*` | wie heute |

### Anzeige im Spiel

**Zustand.** `zt_taskState` (heute `mptest_taskState`) bekommt pro Eintrag zwei Felder dazu: die Checks des letzten Laufs (`[[status, name, detail], …]`) und die Zeiten `[start, end]`. Der Zustand wird erst am Ende eines Tests aktualisiert. Was sich während eines Tests ändert, also Sekunden, Zähler und letzter Check, steht in `zt_running`. Das wird nicht per `publicVariable` verteilt.

**Aufgaben.**

- Suite → Gruppe. Den Titel mit `(erledigt/gesamt)` setzt `taskClient` schon heute.
- Läuft ein Test, ist seine Aufgabe die aktuelle. In `auto` ersetzt das die heutige Regel „die nächste offene Aufgabe“.
- Am Ende eines Tests: PASSED → SUCCEEDED, FAILED → FAILED, SKIPPED → CANCELED.
- Benachrichtigungen: in `auto` nur bei FAILED, in `look` und `mp` wie heute. Ein Schalter `zt_notify` in `description.ext` kann das überschreiben.

**Text einer automatischen Aufgabe.** `zt_fnc_taskText` bekommt einen Teil für `run`:

```
Warum            (wenn gesetzt)
Status           läuft seit 14 s (Timeout 60 s)   |   FAILED nach 3 s, 2/3 Checks
Checks           ✗ queue finished within 30 s — got false, expected true
                 ✓ all houses furnished
                 ✓ …
[ Noch einmal ausführen ]
```

Die fehlgeschlagenen Checks stehen oben. Gibt es mehr als 30 Checks, zeigt der Text alle fehlgeschlagenen und die Zahl der übrigen. Den laufenden Test schreibt `taskClient` jede Sekunde neu, die anderen nur, wenn sich ihr Zustand ändert.

**Hint.** Nur in `auto`, solange ein Test läuft:

```
Autotest · Test 7 von 23 · Q03
Fill through the processing queue
läuft seit 14 s (Timeout 60 s)
Checks: 3 ✓  0 ✗
zuletzt: ✓ all houses furnished
```

Nach dem Lauf zeigt der Hint die DONE-Zeile, wie heute.

### Auswerten: `tools\test-report.ps1`

Das heutige `mptest-report.ps1`, umbenannt und erweitert um das, was heute nur `autotest.ps1` kann:

- Script-Fehler (`Error in expression`) und Warn-Popups (`Warning Message`) werden pro RPT dem Test zugeordnet, der gerade lief, also zwischen seinem `BEGIN` und `END`. Ein Test, der PASSED meldet, aber einen Fehler hatte, zählt als FAILED.
- `Updating base class` aus den Addons der Mod.
- `-Full`, `-Grep`, PARTIAL gelb.
- Ohne `DONE` gilt ein `auto`-Lauf als FAILED.
- Die Titel kommen aus den `BEGIN`-Zeilen, sonst aus der Stringtable.
- Die Logik für Konflikte zwischen Antworten und automatischen Checks bleibt wie heute.

`autotest.ps1` bleibt der Starter (Belegt-Prüfung, Junction, `suites.txt`, Warten, RPT finden) und ruft danach `test-report.ps1` auf. Die Datei `suites.txt` kann neben Suite-Namen auch IDs enthalten. `mptest-local.ps1` ruft ebenfalls `test-report.ps1` auf.

### Gleichstand des Frameworks prüfen

Ein neues Skript `tools\test-framework-check.ps1` vergleicht `framework\` und das Stringtable-Paket `zt_framework` über alle Missionen, die einen `framework\`-Ordner haben. Bei einem Unterschied gibt es eine Warnung und Exit-Code 1. Die Prüfung, die heute in `mptest-pack.ps1` steckt, wandert dorthin. `autotest.ps1`, `mptest-local.ps1` und `mptest-pack.ps1` rufen das Skript vor dem Start auf.

## Schritte

Jeder Schritt in der Vorlage ist ein eigener PR. Arma kann ich in diesem Container nicht starten. `hemtt check` für den SQF-Lint sollte gehen (HEMTT gibt es für Linux), das habe ich aber noch nicht ausprobiert. Jede Abnahme im Spiel machst du.

### Schritt 1: Vorlage, Framework umbenennen und Einträge in Suites (test.VR, mptest.VR)

- `mptest_` → `zt_` in `framework\`, `functions\`, Stringtable und `description.ext` beider Missionen. `mptest_logTag` wird zu `zt_logTag`.
- Die Testliste wandert von `functions\fn_tests.sqf` nach `tests\fn_<suite>.sqf` mit `CfgFunctions >> zt_suite`. `zt_fnc_test` sammelt die Suites.
- Die Stringtable bekommt das Paket `zt_framework` (Texte des Frameworks) und ein Paket für die Texte der Mod.
- `mptest-report.ps1` wird zu `test-report.ps1`, mit den neuen Status und dem neuen Tag.
- `fn_preInit` (Session) wandert ins Framework.
- **Abnahme:** `hemtt check` ohne Fehler; lokale MP-Runde grün; in test.VR beide Beispielaufgaben durchgespielt; Bericht wie vorher.

### Schritt 2: Vorlage, Autotest auf das Framework

- `autotest.VR` bekommt `framework\` und `zt_mode = "auto"`. Der Ordner `autotest\` entfällt.
- `zt_fnc_run` aus `autotest_fnc_runAll`: sammelt über `zt_fnc_test`, schreibt die neuen Logzeilen, setzt `zt_running`, aktualisiert am Ende eines Tests `zt_taskState`, kümmert sich um Timeout und Abbruch wie heute.
- `check`, `checkEqual`, `skip`, `waitFor` und `info` kommen ins Framework.
- Das Beispiel `tests\fn_example.sqf` wird auf die Kurzform mit IDs umgestellt.
- `autotest.ps1` ruft `test-report.ps1` auf; der eigene Parser fällt weg.
- Noch ohne Aufgaben: zuerst muss nachgewiesen sein, dass Log und Ergebnis stimmen.
- **Abnahme:** Autotest der Vorlage grün; ein absichtlich kaputter Check gibt FAILED; ein Script-Fehler landet beim richtigen Test; `-Suite` und `-Test` funktionieren.

### Schritt 3: Vorlage, Autotest als Aufgaben und Hint

- `zt_fnc_taskText` mit dem Teil für `run`; `taskClient` mit der Regel für die aktuelle Aufgabe in `auto` und mit Benachrichtigungen nur bei FAILED.
- Der Hint aus `zt_running`; systemChat pro Test fällt weg.
- Der Link „Noch einmal ausführen“: `[[], ["Q01"]] spawn zt_fnc_run`, setzt vorher die Aufgabe zurück.
- `test-framework-check.ps1`.
- **Abnahme:** Lauf mit `zt_keepOpen`, Karte öffnen: Gruppen, Zustände und Checks stimmen; ein Test noch einmal ausgeführt; Laufzeit eines vollen CIGS-Laufs höchstens 5 % länger als vorher (Messung vor und nach der Migration).

### Schritt 4: Skill `arma3-testing` (dieses Repo)

- `arma3-autotest`, `arma3-mp-test` und `arma3-screenshots` gehen in `skills/arma3-testing/` auf. SKILL.md: welche Testart wann, was immer gilt, Verweise auf die Fälle.
- Referenzen: `framework.md` (Einträge, IDs, Funktionen, Logzeile), `autotest.md`, `tasks.md`, `mp-local.md`, `mp-players.md`, `screenshots.md` mit `camera.md` und `runner.md`, `shared-machine.md`, `unattended-launch.md`, `pitfalls.md`.
- Veraltetes korrigieren: `migration.md` (ZEIC ist migriert) entfällt und wird durch die Anleitung „altes Format → zt_“ ersetzt; CIGS hat 24 Suites.
- `cigs-mouth-cover` verweist auf den neuen Skill; der Name der Suite `mouthCovered` bleibt.
- README, `plugin.json` und `marketplace.json` anpassen (dabei die abweichende Beschreibung im Marketplace angleichen).
- Mitnehmen: die Platzhalter `TAG` und `FOLDERNAME` in der Anleitung der Screenshot-Vorlage, `sourceName="headgear"` in deren `mission.sqm`, die Erklärung zu `a3ref lint_sqf`.

### Schritt 5: CIGS migrieren

- Template-Sync (Framework, Missions-Rahmen, Werkzeuge).
- 24 Suites: IDs vergeben (Präfix pro Suite, Tabelle im PR), Kurzform, `autotest_fnc_*` → `zt_fnc_*`. Das ist mechanisch und lässt sich mit einem Skript erledigen, das ich vor dem PR schreibe und dessen Ergebnis wir durchsehen.
- `initServer.sqf` bleibt (Einstellungen für die Tests).
- **Abnahme:** voller Lauf mit `default` und `all` vor und nach der Migration; gleiche Zahl an Checks und an Tests, gleiche Ergebnisse.
- Offen: das eigene `test.VR` und `test.altis` von CIGS auf das `test.VR` der Vorlage umstellen, oder später.

### Schritt 6: ZEIC migrieren

- Wie CIGS, mit `autotest.Altis` (27 Suites). Der Helfer `autotest_helper_fnc_spawn` behält sein eigenes Tag, denn er gehört der Mod. Umbenennen nur, wenn du das willst.
- **Abnahme:** wie bei CIGS.

## Risiken

| Risiko | Gegenmaßnahme |
|---|---|
| `taskClient` (Schleife jede Sekunde) bremst Tests im Scheduler | Text nur bei Änderung neu setzen, den laufenden Test höchstens einmal pro Sekunde; Laufzeit messen (Schritt 3) |
| Über 100 Aufgaben verlangsamen den Start oder die Karte | Einmal mit CIGS messen; zur Not nur die Gruppen beim Start anlegen und die Aufgaben einer Gruppe, wenn sie dran ist |
| Tests, bei denen es auf den Frame ankommt, oder Dialog-Tests werden gestört | Aufgaben nur zwischen den Tests ändern, keine Benachrichtigungen in `auto` |
| Ob die Karte eine dritte Ebene ordentlich zeigt | nicht nötig: Checks sind Text |
| Das RPT ist ohne feste Spalten schwerer zu lesen | Der Bericht formatiert; `-Timeline` zeigt alle Zeilen |
| Mods auf einem alten Sync | Breaking Change; `test-framework-check.ps1` und die Fehlermeldung zur alten Kurzform zeigen sofort, was fehlt |
| Ich kann hier nicht im Spiel testen | Kleine PRs mit Abnahme durch dich nach jedem Schritt |

## Offene Fragen

1. **IDs:** ein bis drei Buchstaben pro Suite und zwei Ziffern, passt das?
2. **Name des Berichts:** `tools\test-report.ps1`? `autotest.ps1`, `mptest-local.ps1` und `mptest-pack.ps1` behalten ihren Namen.
3. **Benachrichtigungen im Autotest:** nur bei FAILED oder gar keine?
4. **`run` in mptest:** nur über den Link (Vorschlag) oder beim Missionsstart auf dem Server?
5. **Titel automatischer Tests:** Klartext erlaubt (Vorschlag) oder immer Stringtable?
6. **Eigene test.VR/test.Altis von CIGS und ZEIC:** gleich bei der Migration auf die Vorlage umstellen oder später?
