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
scripts/publish.sh          # nach jedem Commit: Secret-Check, Commits pushen, Xcode-Checkout nachziehen (keine Tags/Releases)
scripts/release.sh nightly --notes=DATEI   # Stufe lokal vorbereiten: nightly|alpha|beta|rc (--dry-run zum Prüfen)
scripts/release.sh final --notes=DATEI --confirmed   # finales Release, nur nach ausdrücklichem OK des Entwicklers
scripts/release.sh push <tag>...   # nach OK: Tags, GitHub Releases mit .ipa, zuletzt Commits mit Source veröffentlichen
scripts/release.sh discard <tag>   # vorbereitetes, nicht veröffentlichtes Release verwerfen
scripts/bump-version.sh --set A.B.C   # neue Version, nur nach Rückfrage (--show zeigt die aktuelle)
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

Stufen nach D-053; ersetzt den früheren Ablauf (A.B.C.D, automatische Beta nach jedem Commit, `--final`). Es gibt keine
`CHANGELOG.md`.

**Version und Tag.** Semantic Versioning `MAJOR.MINOR.PATCH` = `MARKETING_VERSION` in `project.yml` (ändern nur mit
`scripts/bump-version.sh --set`, nach Rückfrage). Die Stufe steht nur im Git-Tag als Suffix mit fortlaufender Nummer:
`v<Version>-<stufe>.<n>`, nur das finale Release heißt `v<Version>`. Die Nummer zählt pro Version und Stufe hoch und
beginnt bei einer neuen Version wieder bei 1. Tags sind annotiert. Die Build-Nummer vergibt `release.sh` beim Bau
fortlaufend über die ganze Source; `project.yml` bleibt bei Build 0. Die App zeigt die Version wie den Tag
(„0.0.3-alpha.2 (Build 17)“, aus Xcode „0.0.3 (Entwicklung)“).

| Stufe | Wann | Voraussetzung | Tag |
|---|---|---|---|
| Nightly | nach jedem Commit, der App-Code ändert | Projekt baut; keine Testläufe nötig | `v1.2.0-nightly.7` |
| Alpha | nachdem neue Funktionen hinzugefügt oder bestehende geändert wurden | Tests für diese Funktionen geschrieben/angepasst und grün | `v1.2.0-alpha.3` |
| Beta | nach mehreren Alphas, sobald eine Alpha ohne bekannte schwere Fehler läuft | alle Tests grün (`scripts/test.sh --ui`), keine offenen schweren Bugs | `v1.2.0-beta.1` |
| Release Candidate | wenn die Beta keine bekannten kritischen Bugs mehr hat | seit der Beta nur Bugfixes, keine neuen Funktionen; alle Tests grün | `v1.2.0-rc.1` |
| Release | nur nach ausdrücklichem OK des Entwicklers | aus einem unveränderten RC; alle Tests grün | `v1.2.0` |

**Regeln für mich:**
- Commits, die nur Doku, Kommentare oder Konfiguration außerhalb des App-Codes ändern, bekommen keine Nightly.
- Jede Stufe, auch Nightly, bekommt einen Git-Tag, ein GitHub Release mit `.ipa` und einen Source-Eintrag (D-053).
- Vorbereiten mit `scripts/release.sh <stufe> --notes=DATEI`: prüft die Voraussetzung, lässt ab Alpha alle Tests mit
  UI-Tests laufen, baut die `.ipa`, trägt sie in die Source ein (lokaler Commit „Source: …“), setzt den Tag und zeigt
  die Notes. Lehnt der Entwickler ab: `scripts/release.sh discard <tag>`. Ob eine Alpha alle neuen/geänderten Funktionen mit Tests abdeckt und ob seit der
  Beta nur Bugfixes kamen, prüfe ich selbst vorher.
- Schlägt bei Alpha, Beta oder RC ein Test fehl: nicht taggen (das Skript bricht ab), dem Entwickler den Fehler melden.
- Das finale Release nie selbstständig erstellen; nur vorschlagen, wenn ein RC bereit ist (`final --confirmed` erst
  nach seinem OK).
- Tags pushen (auch Nightly-Tags), GitHub Releases erstellen und die geänderte Source-Datei pushen nur nach OK des
  Entwicklers (`scripts/release.sh push <tag>`; es lehnt ab, solange die Source noch andere, nicht freigegebene
  Releases enthält). Bis dahin liegt alles lokal (`build/release/<tag>/`); ich zeige ihm
  die Release-Notes. Normale Commits pusht `scripts/publish.sh`; Commits mit Source-Änderung lehnt es ab.

**GitHub Release:** Tag `<tag>`, Titel „StudyHelper 1.2.0 Alpha 3“ bzw. „StudyHelper 1.2.0“, Asset
`StudyHelper-<Tag ohne v>.ipa` (unsigniert, D-030), Notes aus der Datei. Nightly, Alpha, Beta und RC als Pre-release,
nur das finale Release nicht (dann „Latest“).

**Source-Eintrag** in `distribution/source.json`: neuer Eintrag **oben** in `apps[].versions[]` mit `version`,
`buildVersion`, `date`, `localizedDescription` (die Release-Notes), `downloadURL`
(`https://github.com/MacherG7/StudyHelper/releases/download/<tag>/<asset>`) und `size`. Ein App-Eintrag pro Stufe
(„StudyHelper“, „StudyHelper RC“, „… Beta“, „… Alpha“, „… Nightly“); ein Release steht in seinem Eintrag und in jedem
niedrigeren, dessen neueste Version nicht höher ist (`distribution/README.md`).

**Release-Notes:** für Nutzer, kurz, auf Deutsch, gegliedert in „Neu“, „Geändert“ und „Behoben“ (als Überschriften,
leere Abschnitte weglassen). GitHub Release und Source-Eintrag haben denselben Text.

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
- **Wortebene:** einzelne Wörter markieren und einzeln unterstrichene Wörter erkennen (D-049); Mehrfacherkennung ändert den
  Text nie, speichert die zweite Lesung am Wort und lässt das Wörterbuch über die Markierung entscheiden (D-050, D-054).
- **Release-Stufen (D-053):** Nightly/Alpha/Beta/RC/Release mit `scripts/release.sh`, ein Source-Eintrag pro Stufe,
  Build-Nummer beim Release; ersetzt das automatische Beta-Release. Erste Tags nach neuem Schema ab 0.0.3.
- **Nächster Schritt:** Phase 3c-2 Formeln (Version nach Rückfrage; 0.0.4 ist die Alpha der Mehrfacherkennung). Datensicherung
  (früher 3b) kommt in Phase 8, KI-Transkription (früher 3f) entfällt (D-048).
