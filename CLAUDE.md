# StudyHelper – Hinweise für Claude

iOS-App für Schüler: Lernstoff (Fotos, PDFs, Goodnotes-Exporte) wird einmalig
digitalisiert, dauerhaft als Text mit Hervorhebungen gespeichert, in Themen
strukturiert und mit KI-Abfragen, Chat und Karteikarten gelernt.

- Anforderungen (Quelle der Wahrheit): `docs/SPEC.md`
- Architektur: `docs/PLAN.md` · Phasen und Abnahme: `docs/PHASES.md`
- Entscheidungen: `docs/DECISIONS.md` · Geräte-Prüfungen: `docs/MANUAL_TESTS.md`

## Oberste Regel

**Nur Inhalte aus dem Lernstoff.** Jede KI-Aufgabe nutzt ausschließlich den
importierten Lernstoff; Lücken füllt die KI nur als markierte, vom Nutzer
einzeln zu bestätigende „KI-Ergänzung“. Diese Regel ist fester, nicht
editierbarer Teil jedes System-Prompts und wird technisch geprüft
(Quellenverweise). Details: `docs/SPEC.md`, Abschnitt „Grundregel“.

## Befehle

```bash
scripts/bootstrap.sh        # StudyHelper.xcodeproj aus project.yml erzeugen (XcodeGen)
scripts/build.sh            # App für den iOS-Simulator bauen (--ipad: iPad-Ziel)
scripts/test.sh             # Secret-Check, Package-Tests (Mac + Simulator), App-Unit-Tests
scripts/test.sh --core      # nur Secret-Check + Package-Tests auf dem Mac (schnell, ohne XcodeGen)
scripts/test.sh --ui        # zusätzlich XCTest-UI-Tests
SKIP_VISION_TESTS=1 scripts/test.sh   # ohne Tests mit echter Vision-Texterkennung
scripts/make-fixtures.sh    # synthetische Goodnotes-Test-PDFs neu erzeugen
scripts/check-secrets.sh    # nach API-Keys in Dateien suchen
scripts/bench-recognition.sh v2 --baseline v1   # Erkennung auf LocalSamples/ messen und vergleichen (D-022)
scripts/build-ipa.sh        # unsignierte .ipa nach build/ipa/ (eine signierte gibt es nicht, D-030)
```

Simulator: `SIM_DEVICE` (Standard „iPhone 17“), iPad: `IPAD_DEVICE`.
Das `.xcodeproj` ist generiert und nicht im Repo – nach Änderungen an
`project.yml` oder neuen Dateien `scripts/bootstrap.sh` ausführen.

## Struktur

```
project.yml                     XcodeGen-Spezifikation
StudyHelper/                    App-Target (SwiftUI, nur UI und Navigation)
StudyHelperTests/               App-Unit-Tests (Swift Testing)
StudyHelperUITests/             UI-Tests (XCTest)
Packages/StudyHelperCore/       Swift-Package
  Sources/StudyCore/            Kernlogik, nur Foundation
  Sources/TestFixtures/         synthetische Goodnotes-PDFs + Ground Truth (nur Tests)
  Sources/make-fixtures/        Generator für die Fixtures
scripts/                        Build-, Test- und Hilfsskripte (Python-Tests in scripts/tests/)
distribution/                   Source für SideStore/AltStore/StikStore (source.json, Icon, README)
docs/                           Spezifikation, Plan, Phasen, Entscheidungen, manuelle Tests
```

## Konventionen

- Eine .ipa wird nie signiert, auch nicht lokal: Eine signierte .ipa enthält die Apple-ID (E-Mail) des
  Entwicklerzertifikats. `scripts/build-ipa.sh` baut immer unsigniert; installiert wird mit SideStore, AltStore,
  StikStore oder Sideloadly. Auf dem eigenen Gerät ohne diese Apps: aus Xcode starten (D-030).
- iOS 18 Minimum, iPhone + iPad, SwiftUI, SwiftData. Swift 6 Sprachmodus;
  App-Target mit Default-Isolation `MainActor`, Package-Code nicht.
- Unit-Tests mit Swift Testing, XCTest nur für UI-Tests. Testnamen (`@Test("…")`) auf Deutsch.
- Tests rufen nie echte Modelle oder APIs auf – nur das Mock-Modell.
- API-Keys nur in der Keychain; nie in UserDefaults, Code, Logs oder im Repo.
  `scripts/check-secrets.sh` läuft in `scripts/test.sh`.
- Keine echten Goodnotes-Dateien im Repo. Eigene Exporte nur in `LocalSamples/` (ignoriert).
- App-Sprache und Doku Deutsch; Code-Bezeichner und Code-Kommentare Englisch.
- Apple Foundation Models nur hinter `#available(iOS 26, *)` und nach Prüfung von
  `SystemLanguageModel.default.availability`.
- KI-Ausgaben strukturiert anfordern und robust parsen; fehlerhafte Ausgaben dürfen nie abstürzen.
- API-Parameter (Modelle, Reasoning, Usage, Streaming) aus der aktuellen offiziellen
  Doku von Anthropic und OpenAI, nicht aus dem Gedächtnis.
- Keine E-Mail-Adressen in Dateien, Commits, Tags oder Releases (auch nicht die des Entwicklers, D-030).
- Agenten: Aufgaben, die nicht voneinander abhängen, laufen **parallel**, jede in einem eigenen Git-Worktree
  (eigene Builds, kein fremder halbfertiger Code, kein gemeinsamer Simulator) mit getrennten Dateien. Nur was auf dem
  Ergebnis einer anderen Aufgabe aufbaut, läuft danach. Agenten committen nicht; die Hauptsitzung führt zusammen, testet
  alles gemeinsam (`scripts/test.sh --ui`) und committet. Danach keine übrigen Prozesse oder gebooteten Simulatoren
  (`docs/PLAN.md`, Abschnitt 7).
- Neue Entscheidungen in `docs/DECISIONS.md`, neue Geräte-Prüfpunkte in `docs/MANUAL_TESTS.md`.
- Ein Commit pro abgeschlossener Phase (bei großen Phasen pro Teilschritt). GitHub `MacherG7/StudyHelper`, öffentlich;
  Branch `main`. Das Repository `StudyHelper-Test` nie anfassen. Der Haupt-Checkout
  (für Xcode; erster Eintrag von `git worktree list`) wird per Fast-Forward nachgezogen; der Hook
  `scripts/git-hooks/post-merge` erzeugt dort das Xcode-Projekt neu (`git config core.hooksPath scripts/git-hooks`).

## Release-Prozess

Dieser Abschnitt ersetzt den früheren Ablauf (A.B.C.D-Versionen, automatische Beta-Releases nach jedem Commit,
`publish.sh --final`, D-027/D-028/D-032/D-033/D-039/D-045). Es gibt keine `CHANGELOG.md`.

**Version und Tag.** Semantic Versioning `MAJOR.MINOR.PATCH` = `MARKETING_VERSION` in `project.yml`. Die Stufe steht
nur im Git-Tag als Suffix mit fortlaufender Nummer: `v<Version>-<stufe>.<n>`, nur das finale Release heißt `v<Version>`.
Die Nummer zählt pro Version und Stufe hoch und beginnt bei einer neuen Version wieder bei 1. Tags sind annotiert
(`git tag -a`).

| Stufe | Wann | Voraussetzung | Tag |
|---|---|---|---|
| Nightly | nach jedem Commit, der App-Code ändert | Projekt baut (`scripts/build.sh`); keine Testläufe nötig | `v1.2.0-nightly.7` |
| Alpha | nachdem neue Funktionen hinzugefügt oder bestehende geändert wurden | Tests für diese Funktionen geschrieben/angepasst und grün | `v1.2.0-alpha.3` |
| Beta | nach mehreren Alphas, sobald eine Alpha ohne bekannte schwere Fehler läuft | alle Tests grün (`scripts/test.sh --ui`), keine offenen schweren Bugs | `v1.2.0-beta.1` |
| Release Candidate | wenn die Beta keine bekannten kritischen Bugs mehr hat | seit der Beta nur Bugfixes, keine neuen Funktionen; alle Tests grün | `v1.2.0-rc.1` |
| Release | nur nach ausdrücklichem OK des Entwicklers | aus einem unveränderten RC; alle Tests grün | `v1.2.0` |

**Regeln für mich:**
- Commits, die nur Doku, Kommentare oder Konfiguration außerhalb des App-Codes ändern, bekommen keine Nightly.
- Nightly: nur der Git-Tag – kein GitHub Release, kein Source-Eintrag.
- Alpha, Beta, RC und Release bekommen beides: GitHub Release und Source-Eintrag (unten).
- Schlägt bei Alpha, Beta oder RC ein Test fehl: nicht taggen, dem Entwickler den Fehler melden.
- Das finale Release nie selbstständig erstellen; nur vorschlagen, wenn ein RC bereit ist.
- Tags pushen (auch Nightly-Tags), GitHub Releases erstellen und die geänderte Source-Datei pushen nur nach OK des
  Entwicklers. Bis dahin alles lokal vorbereiten (Tag, `.ipa`, Release-Notes, Source-Eintrag) und die Release-Notes zeigen.

**GitHub Release** (ab Alpha): `gh release create <tag> build/ipa/<datei>.ipa --title "StudyHelper <Version> <Stufe> <n>"
--notes-file <notes>`; Alpha, Beta und RC mit `--prerelease`, nur das finale Release ohne. Die `.ipa` kommt unsigniert
aus `scripts/build-ipa.sh` (D-030) und hängt als Asset am Release.

**Source-Eintrag** (ab Alpha) in `distribution/source.json`: neuer Eintrag in `apps[].versions[]`, **oben** in der
Liste, mit `version`, `date` (ISO 8601), `localizedDescription` (die Release-Notes), `downloadURL`
(`https://github.com/MacherG7/StudyHelper/releases/download/<tag>/<datei>.ipa`) und `size` (Bytes der `.ipa`).

**Release-Notes:** für Nutzer, kurz, auf Deutsch, gegliedert in „Neu“, „Geändert“ und „Behoben“ (leere Abschnitte
weglassen). GitHub Release und Source-Eintrag haben denselben Text.

**Noch offen / Übergang:** `scripts/bump-version.sh`, `nightly-release.sh`, `publish.sh`, `beta-release.sh` und
`release.sh` setzen noch den alten Ablauf um und werden für Releases nicht benutzt, bis sie angepasst sind; bis dahin
Tag, GitHub Release und Source-Eintrag von Hand. Mit dem Entwickler klären: welcher App-Eintrag der Source (bisher
„StudyHelper Beta“ und „StudyHelper Nightly“) welche Stufe bekommt, und wie `buildVersion`/`CURRENT_PROJECT_VERSION`
pro Stufe gesetzt wird, damit SideStore/AltStore die Einträge unterscheiden.

## Stand

Vor Sitzungsende oder bei knappem Kontext hier aktualisieren.

- **Fertig:** Phase 0 und Phase 1 (1a Datenmodell/Import/Erkennung, 1b Fächer/Import-UI/Prüfansicht/
  „Öffnen in“, 1c manuelle Strukturierung mit Quellenverweisen, „Quelle geändert“, Bestätigung).
  Kostenloser Developer-Account: keine Share-Extension/App Groups (D-013).
  Nach Gerätetest: übergangene Handschrift wird zeilenweise nachgelesen, Schriftprüfung (D-019),
  nachgelesene Zeilen sind „unsicher“ (D-020). Erkennung an der echten Testdatei gemessen und verbessert
  (D-022: Text in Bildern/Stamps, unterstrichene Zeilen, dichte Zeilen; F1 0,78 → 0,97). Bekannte Grenze:
  einzelne Ziffern neben Strichen bleiben unleserlich; Fotos nur mit Schriftprüfung.
  Zusammenhängende Zeilen werden als Absätze gespeichert (`paragraphID` je Zeile, D-023).
  Verteilung über eine Source für SideStore, AltStore und StikStore vorbereitet (D-024,
  `distribution/README.md`). Das Repository ist öffentlich; die Source liegt in `distribution/source.json`, jedes
  Release trägt sich dort selbst ein (D-034).
  Formpfeile in Zeilen werden als „→“ eingesetzt, Nachlesen zeilentreu (D-025, F1 0,9625 mit S. 9 als
  Referenz). Unterstreichungen ohne vermutete Bedeutung, Nutzer oder KI entscheidet (D-026).
  App-Version 0.0.1.x in den Einstellungen, letzte Stelle pro Commit (D-027); jeder Commit mit
  Änderungen an der App wird als Beta-Release v<Version> mit .ipa auf GitHub veröffentlicht (D-028, D-033); die Einstellungen zeigen auch den
  Commit (D-029). Beta/Vollversion als Markierung, `publish.sh --final` (D-032).
- **Phase 2 fertig:** Paket `StudyAI` mit Anbieter-Protokoll, Claude (Messages API), OpenAI (Responses API),
  OpenAI-kompatibel/Ollama, Apple Foundation Models, Mock; Keys in der Keychain; Anfrage-Log (SchemaV2) mit
  geschätzten Kosten; Einstellungen und Developer-Modus in der App (D-036, `docs/API-REFERENZ.md`).
- **Phase 3a fertig:** digitale Seite (D-037, D-040): `StudyImport/DigitalPage` erzeugt Seitenbild ohne Handschrift
  („Textebene“) und PDF mit unsichtbarer Textebene; Umschalter „Handschrift | Textebene“ im Seitenbild der Prüfansicht
  und der Themen, „Als PDF ansehen“ (QuickLook), „Text kopieren“; Cache in `Caches/DigitalPages/`. StudyAI kann PDFs
  senden (Claude, OpenAI; sonst Bild + Text, `PageContent`). Tests aufgeräumt (UI-Tests 25 → 21).
- **Danach:** Seiten 2/3 der echten Datei (D-041, Nachtrag D-040); Source-Kanäle stabil/Beta (D-042); Erkennungsfehler
  melden im Developer-Modus (D-043, `scripts/recognition-reports.py`); unsichere Wörter einzeln markiert mit
  Vorschlägen (Rechtschreibung, Fachbegriffe, Apple-Modell erst beim Antippen; Herkunft pro Zeile, D-044); Nightly vor
  den Tests (D-045, `scripts/nightly-release.sh`); Wortvorschläge durch erneutes Lesen der Tinte, ein Tipp öffnet das Wort,
  schneller Start (D-046, 0.0.2.9).
- **Offen:** Geräteprüfungen MT-1.1–1.48, MT-2.1–2.12, MT-3.4–3.8, MT-3.14/3.15 und MT-S.1–S.7 (macht der Entwickler).
  Vorschläge zu `scripts/test.sh` (Simulator-Package-Lauf optional, UI-Tests parallel/filterbar) warten auf Entscheidung.
- **3c-1 fertig (0.0.3):** Farblegende pro Fach, Hervorhebungs-Overlay, Position anpassen, gestylte Themen (D-051, SchemaV3).
- **Nächster Schritt:** Phase 3c-2 Formeln (0.0.4). Datensicherung
  (früher 3b) kommt in Phase 8, KI-Transkription (früher 3f) entfällt (D-048).
