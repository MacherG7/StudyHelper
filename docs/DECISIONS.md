# StudyHelper – Entscheidungsprotokoll

Format: Datum · Status (angenommen / offen) · Kontext · Entscheidung · Konsequenzen. Neue Einträge am Ende anhängen, bestehende nicht löschen, sondern Status ändern bzw. durch einen neuen Eintrag ersetzen.

## D-001 XcodeGen ersetzt das Xcode-27-Projektformat

- **Datum:** 2026-11-23
- **Status:** angenommen
- **Kontext:** Das Xcode-Template (Xcode 27) nutzt das neue `project.xcproj`-Format; es ist schwer diffbar und für Skripte/Agenten schlecht pflegbar.
- **Entscheidung:** Das Projekt wird in `project.yml` beschrieben und mit XcodeGen erzeugt. Das generierte `.xcodeproj` wird nicht committet (`.gitignore`); `scripts/bootstrap.sh` erzeugt es. Das alte Projekt wird per `git rm` entfernt.
- **Konsequenzen:** Jede Projektänderung läuft über `project.yml`. Vor Build/Test ist `scripts/bootstrap.sh` nötig. Xcode-Einstellungen, die nur in der IDE geändert werden, gehen beim nächsten Generieren verloren.

## D-002 XcodeGen-Installation

- **Datum:** 2026-11-23
- **Status:** angenommen
- **Kontext:** `brew install xcodegen` scheitert: Die Homebrew-Installation unter `/usr/local` läuft unter Rosetta (x86_64), für macOS 27 gibt es kein Bottle, und die Command Line Tools sind für ein Bauen aus dem Quellcode zu alt. Alternativen waren ein Tool-Package im Repo, ein selbst gebautes oder ein vorgebautes Binary.
- **Entscheidung:** Der Entwickler aktualisiert die Command Line Tools für macOS 27 selbst und installiert XcodeGen danach per `brew install xcodegen`. XcodeGen wird global im `PATH` erwartet.
- **Konsequenzen:** `scripts/common.sh` (`require_xcodegen`) prüft, ob `xcodegen` vorhanden ist, und bricht sonst mit einem Hinweis auf diesen Eintrag ab. Die Package-Tests (`scripts/test.sh --core`) laufen auch ohne XcodeGen.

## D-003 Plattform: iOS 18 Minimum, iPhone + iPad

- **Datum:** 2026-11-23
- **Status:** angenommen
- **Kontext:** Das Template zielte auf iOS 27.2 sowie Mac und visionOS; die Spezifikation verlangt iOS 18 als Mindestversion.
- **Entscheidung:** `deploymentTarget` iOS 18.0, `TARGETED_DEVICE_FAMILY "1,2"` (iPhone + iPad). Kein Mac-, kein visionOS-Ziel.
- **Konsequenzen:** Neuere APIs (Foundation Models ab iOS 26, `RecognizeDocumentsRequest` ab iOS 26, Bilder im On-Device-Modell ab iOS 27) nur hinter `#available`.

## D-004 Swift 6 und Actor-Isolation

- **Datum:** 2026-11-23
- **Status:** angenommen
- **Kontext:** Das Template nutzte Swift 5; Xcode 27 bietet Default-Actor-Isolation und Approachable Concurrency.
- **Entscheidung:** Swift-6-Sprachmodus überall. App-Target mit `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` und `SWIFT_APPROACHABLE_CONCURRENCY`. Package-Code ist nicht MainActor-gebunden.
- **Konsequenzen:** Package-Typen sind explizit `Sendable` bzw. nutzen eigene Isolation und bleiben auf dem Mac testbar. Brücken zwischen App und Package müssen Isolation bewusst deklarieren.

## D-005 Modulschnitt des Core-Packages, macOS als Zusatzplattform

- **Datum:** 2026-11-23
- **Status:** angenommen
- **Kontext:** Fachlogik soll schnell und ohne Simulator testbar sein.
- **Entscheidung:** `Packages/StudyHelperCore` mit `StudyCore` (nur Foundation), `TestFixtures` (nur Tests), `make-fixtures`; später `StudyData`, `StudyImport`, `StudyAI` (siehe `docs/PLAN.md`). Das Package führt zusätzlich `.macOS(.v15)`, **nur** damit `swift test` direkt auf dem Mac läuft; die App selbst ist iOS-only.
- **Konsequenzen:** Code in `StudyCore` darf keine iOS-only-APIs nutzen. Plattformabhängige Module (Vision, VisionKit, UIKit) werden mit `#if canImport` bzw. passenden Plattformbedingungen gehalten.

## D-006 Synthetische Goodnotes-Fixtures mit eigenem PDF-Writer

- **Datum:** 2026-11-23
- **Status:** angenommen
- **Kontext:** PDFKit/CGPDFContext erlauben keine volle Kontrolle über `/InkList`, `/C`, `/BS /W` und `/AP`. Echte Goodnotes-Dateien dürfen nicht ins Repo.
- **Entscheidung:** Eigener minimaler PDF-Writer (`TestFixtures/PDFWriter.swift`), deterministisch (keine Zeitstempel) und unkomprimiert. Pro PDF ein Ground-Truth-JSON (Wort, Farbe, Strichbreite, Bounding Box, Hervorhebungsart, bewusste Erkennungsfehler).
- **Konsequenzen:** Reproduzierbare, diffbare Fixtures; Tests lesen die PDFs roh über `CGPDFDocument`. Der Writer muss gepflegt werden; ein Drift-Test vergleicht mitgelieferte mit frisch erzeugten Dateien.

## D-007 Synthetische Handschrift aus Glyphen-Umrissen

- **Datum:** 2026-11-23
- **Status:** angenommen
- **Kontext:** Für Vision-/Parser-Tests wird handschriftähnlicher Ink gebraucht.
- **Entscheidung:** Glyphen-Umrisse einer Handschrift-Systemschrift (Noteworthy, Fallback Helvetica) per CoreText, Kurven zu Punktlisten abgeflacht; jeder Teilpfad (Kontur) wird eine eigene Ink-Annotation mit genau einem `/InkList`-Eintrag (siehe D-008).
- **Konsequenzen:** **Risiko:** Umriss-Schrift ist keine echte Handschrift (keine Strichreihenfolge, andere Geometrie, Erkennungsraten nicht übertragbar). Parser-Struktur ist testbar, die Erkennungsqualität nicht. Echte Exporte werden manuell geprüft (`docs/MANUAL_TESTS.md`).

## D-008 Ink- und Textmarker-Modell der Fixtures

- **Datum:** 2026-11-23
- **Status:** angenommen
- **Kontext:** Annahmen zur Goodnotes-Struktur stammen aus der Analyse des Nutzers (siehe SPEC, Abschnitt Goodnotes-Import).
- **Entscheidung:** Ein Strich = eine Ink-Annotation. Textmarker = gelbe Ink-Annotation, Breite ca. 18 pt, Blend-Modus Multiply im Appearance Stream.
- **Konsequenzen:** Ob echte Goodnotes-Exporte stattdessen `/CA` (Transparenz) oder einen Blend-Mode setzen, ist ungeklärt; der Parser darf sich nicht auf eine Variante festlegen. Prüfung: `docs/MANUAL_TESTS.md`.

## D-009 Sprachregelung

- **Datum:** 2026-11-23
- **Status:** angenommen
- **Kontext:** Deutsche Schüler als Nutzer, englischsprachige Tooling-Umgebung.
- **Entscheidung:** UI und Dokumentation auf Deutsch; Code-Bezeichner und Code-Kommentare auf Englisch; Testnamen (Swift Testing `displayName`) auf Deutsch.
- **Konsequenzen:** String Catalog mit Quellsprache `de`; `developmentLanguage: de` in `project.yml`.

## D-010 Kein iOS-18-Simulator lokal

- **Datum:** 2026-11-23
- **Status:** angenommen
- **Kontext:** Installiert sind nur Simulatoren mit iOS 27.2; die Mindestversion iOS 18 lässt sich lokal nicht in einer Runtime ausführen.
- **Entscheidung:** Die Mindestversion wird über `#available`-Pfade (Compiler prüft Verfügbarkeit gegen das Deployment-Target 18.0) und eine manuelle Prüfung auf einem iOS-18-Gerät oder einer nachinstallierten Runtime abgesichert.
- **Konsequenzen:** Laufzeitfehler, die nur unter iOS 18 auftreten, werden erst in der manuellen Prüfung entdeckt (`docs/MANUAL_TESTS.md`, Abschnitt Mindestversion).

## D-011 Secrets und lokale Beispiele

- **Datum:** 2026-11-23
- **Status:** angenommen
- **Kontext:** Keine API-Keys, Tokens oder persönlichen Daten im Repo; echte Goodnotes-Exporte sollen lokal prüfbar bleiben.
- **Entscheidung:** Keys nur in der Keychain. `scripts/check-secrets.sh` (Key-Muster in getrackten Dateien) läuft in `scripts/test.sh`. `LocalSamples/` (gitignored) für eigene echte Exporte; ebenfalls ignoriert: `*.goodnotes`, `*.env`, `Secrets*.xcconfig`, Zertifikate.
- **Konsequenzen:** Das Muster-Grep ist eine Heuristik, kein Ersatz für Sorgfalt. Tests nutzen nur Mock-Modelle.

## D-012 SwiftData-Modelle im Package (`StudyData`), versioniertes Schema

- **Datum:** 2026-11-23
- **Status:** angenommen
- **Kontext:** Persistenz soll ohne Simulator testbar sein; die App wird per Sideloading regelmäßig neu installiert und später aktualisiert.
- **Entscheidung:** Alle `@Model`-Typen liegen im Package-Target `StudyData` (`SchemaV1` als `VersionedSchema`, leerer `StudyMigrationPlan`). Zeilen, Hervorhebungen, Metadaten, Quellenverweise und Tabellen werden als JSON-`Data` mit typisierten Accessoren gespeichert. Bilder und PDFs per `.externalStorage`. Store in `Application Support/StudyHelper/` im normalen App-Container.
- **Konsequenzen:** `swift test` prüft Persistenz auf dem Mac. JSON-Felder sind nicht in Predicates filterbar (Filtern im Speicher). Schemaänderungen nur über neue Schema-Versionen.

## D-013 Kein Share-Extension, stattdessen „Öffnen in StudyHelper“

- **Datum:** 2026-11-23
- **Status:** angenommen (Abweichung von SPEC §1)
- **Kontext:** Nur kostenloser Apple-Developer-Account (Personal Team), Installation ausschließlich per Sideloading aus Xcode. App Groups lassen sich damit nicht signieren; eine Share-Extension könnte Dateien nicht an die App übergeben.
- **Entscheidung:** Die App meldet PDF als Dokumenttyp an und übernimmt Dateien per `onOpenURL` (sofort in den eigenen Container kopiert). In Goodnotes: „Teilen → Exportieren → PDF“ → „In StudyHelper öffnen“. Keine Capabilities, die ein Personal Team nicht signieren kann (App Groups, iCloud, Push, Associated Domains).
- **Konsequenzen:** Profile laufen nach 7 Tagen ab; Daten müssen eine Neuinstallation mit gleicher Bundle-ID überstehen (MANUAL_TESTS). Mit einem bezahlten Account kann die Share-Extension später ergänzt werden.

## D-014 Erkennung: Vision-Textzeilen als Quelle, Dokument-API nur für Struktur

- **Datum:** 2026-11-23
- **Status:** angenommen
- **Kontext:** `RecognizeDocumentsRequest` (ab iOS 26) liefert Absätze, Listen und Tabellen, aber auf Handschrift niedrigere Sicherheitswerte und verschluckte Kurzzeilen.
- **Entscheidung:** Text, Sicherheit, Kandidaten und Wortboxen kommen immer aus `VNRecognizeTextRequest` (genau, Revision 3, de-DE, Sprachkorrektur an). Die Dokument-API ergänzt ab iOS 26 nur die Blockart (Liste, Tabelle, Titel); bei Goodnotes-Farbebenen wird sie übersprungen. Unsicher heißt: Sicherheit < 0,5.
- **Konsequenzen:** Unter iOS 18–25 fehlt nur die Blockart. Metadaten speichern Methode, Revision, OS-Version und Gerät pro Erkennung.

## D-015 `customWords`: immer übergeben, aber nicht darauf verlassen

- **Datum:** 2026-11-23
- **Status:** angenommen
- **Kontext:** SPEC verlangt, die Wirkung zu testen. Experiment: `docs/experiments/customWords.md`.
- **Entscheidung:** Bestätigte Fachbegriffe des Fachs werden immer als `customWords` übergeben (wirkt nur mit Sprachkorrektur). Wirkung auf dem Mac klein, aber positiv, ohne Nebenwirkungen; Umlautfehler (ü→a) werden nicht behoben.
- **Konsequenzen:** Unsichere Stellen bleiben über Sicherheitswerte und den Abgleich mit dem reduzierten PDF markiert. Auf dem Gerät erneut prüfen (MANUAL_TESTS).

## D-016 Phase-1-Umfang bei Hervorhebungen und Mehrfacherkennung

- **Datum:** 2026-11-23
- **Status:** angenommen
- **Kontext:** SPEC teilt Hervorhebungen auf Phase 1 und 3 auf und lässt den Standard der Mehrfacherkennung offen.
- **Entscheidung:** In Phase 1 erkennt die App bei Goodnotes Farbe, Textmarker, Unterstreichung, doppelte Unterstreichung und Kreis an Annotationen bzw. Strichform; bei eingebettetem PDF-Text Fett, Farbe und Unterstreichung. Hervorhebungen lassen sich in Phase 1 grundlegend bearbeiten (Art, Farbe, Bedeutung, löschen, neu anlegen); Farblegende, KI-Transkription und Bildanalyse folgen in Phase 3. Vision-Mehrfacherkennung (zweiter Durchlauf mit 0,7-facher Auflösung) ist standardmäßig **aus**.
- **Konsequenzen:** Umrandungen (Rechtecke) werden noch nicht erkannt. Schwellen der Formerkennung sind an synthetischen Strichen kalibriert und an echten Exporten zu prüfen.

## D-017 Eingang für „Öffnen in“ und App-Oberfläche Phase 1b

- **Datum:** 2026-11-23
- **Status:** angenommen
- **Kontext:** Per „Öffnen in“ übergebene PDFs dürfen weder verloren gehen noch Speicher belegen; die Prüfansicht muss bei großen Importen flüssig bleiben.
- **Entscheidung:** Eingehende PDFs werden in `Application Support/StudyHelper/Inbox` übernommen (aus dem eigenen `Documents/Inbox` verschoben, sonst kopiert). Beim Start wird der App-Eingang geleert; in `Documents/Inbox` bleiben nur Dateien jünger als 60 s (Kaltstart über „Öffnen in“). Das Import-Blatt für eingehende Dateien lässt sich nicht wegwischen; Verwerfen fragt nach. Ein Fach mit laufendem Import kann nicht gelöscht werden. Dekodierte Zeilen/Hervorhebungen werden in der UI zwischengespeichert (`DerivedValue`) statt bei jedem Rendern neu gelesen. Die Pipeline steckt in der App hinter dem Protokoll `DigitizingPipeline`, damit `ImportCoordinator` mit einem Mock getestet werden kann.
- **Konsequenzen:** Wird die App während eines offenen Imports beendet, ist die eingehende Datei beim nächsten Start weg und muss erneut geteilt werden. `TestFixtures` lässt sich in App-Tests nicht linken (Ressourcen-Bundle scheitert an der Signierung); App-Tests bauen Testdaten selbst.

## D-018 Themen: Bestätigung, Herkunft und Quellenänderungen (Phase 1c)

- **Datum:** 2026-11-24
- **Status:** angenommen
- **Kontext:** SPEC §5: Ein Thema darf erst nach Bestätigung gelernt werden; jeder Inhalt verweist auf seine Quelle; nach Korrekturen der Digitalisierung bietet die App an, betroffene Themen zu aktualisieren.
- **Entscheidung:** Lernbereit ist ein Thema nur, wenn es bestätigt und seit der Bestätigung nicht geändert wurde (`modifiedAt == nil`). Wird ein unbestätigtes Thema in ein bestätigtes zusammengelegt, ist das Ziel wieder unbestätigt. Wird der Text eines Original-Eintrags bearbeitet, wird er zur „Eigenen Eingabe“, behält aber seinen Quellenverweis; ohne Quellenverweis kann ein Eintrag nicht „Original“ sein. Eine Hervorhebung wird einem übernommenen Eintrag nur zugeordnet, wenn sie mindestens die Hälfte der übernommenen Wörter abdeckt. Ändert sich die Quelle eines Eintrags (Korrektur, Neuerkennung, Version wiederhergestellt, Hervorhebung bearbeitet), markiert die App den Eintrag mit „Quelle geändert“ und bietet „Text aus Quelle übernehmen“ oder „Ignorieren“ an.
- **Konsequenzen:** Lernmodi (ab Phase 5) dürfen nur lernbereite Themen verwenden. Löschen eines Imports nennt die betroffenen Themen; deren Einträge zeigen danach „Quelle nicht mehr vorhanden“.

## D-019 Nachlesen übergangener Handschrift (Befund an echtem Goodnotes-Export)

- **Datum:** 2026-11-24
- **Status:** angenommen
- **Kontext:** Auf einem echten Export (17 Seiten) hat Vision auf der ganzen Seite dichte Handschriftzeilen ausgelassen (z. B. drei Zeilen am Stück) und vereinzelt mehrere Zeilen zu einer Beobachtung mit niedriger Sicherheit und fremden Schriftzeichen verschmolzen. Die Unleserlich-Erkennung fasste die übrige Tinte zu mehrzeiligen Kästen zusammen.
- **Entscheidung:** Nach dem ersten Durchgang wird nicht erklärte Tinte je Stiftfarbe in Textzeilen und Abschnitte zerlegt, einzeln gerendert und noch einmal erkannt (Maßstab 3, sonst 4,5; höchstens `retryCropLimit` = 40 Aufrufe pro Seite). Verdächtige Zeilen (höher als 1,8 Zeilenhöhen und unsicher, fremde Schrift oder mehrere Tintenzeilen) werden verworfen und zeilenweise nachgelesen. Eine Schriftprüfung (`ScriptGuard`) ersetzt Zeilen mit nicht-lateinischen Zeichen durch eine lateinische Alternative oder markiert sie als unsicher. „Unleserlich“ entsteht nur noch je Textzeile.
- **Konsequenzen:** Etwa 5–10 % mehr Rechenzeit pro Seite. Sehr eng gestapelte Listen mit Ziffernspalten werden teilweise noch nicht gelesen. Für Fotos gibt es bisher nur die Schriftprüfung. Die Testdatei bleibt lokal in `LocalSamples/`.

## D-020 Nachgelesene Zeilen sind „unsicher“

- **Datum:** 2026-11-24
- **Status:** angenommen (Entscheidung des Entwicklers)
- **Kontext:** Zeilen aus dem Nachlesen (D-019) behalten Visions Sicherheit, die Textqualität im Ausschnitt ist aber oft nur mittelmäßig („Teilberreichen“, „wusserbauliche“). Ohne Markierung fallen sie in der Prüfansicht nicht auf.
- **Entscheidung:** Jede Zeile, die erst beim Nachlesen erkannt wurde, ist mindestens „unsicher“ mit dem Prüfgrund `reReadSeparately`. Die Wörter behalten ihren eigenen Status, damit innerhalb der Zeile nur zweifelhafte Wörter markiert sind.
- **Konsequenzen:** Mehr offene Stellen in der Prüfansicht (auf der Testdatei 11 von 266 Zeilen). Eine Korrektur oder Bestätigung durch den Nutzer hebt die Markierung wie bei anderen unsicheren Zeilen auf.

## D-021 GitHub-Repository und lokaler Xcode-Checkout

- **Datum:** 2026-11-24
- **Status:** angenommen; Phasen-Tags `phase-N` über `scripts/release.sh` ersetzt durch D-053 (Wunsch des Entwicklers)
- **Kontext:** Bisher blieben alle Commits lokal im Worktree; Xcode öffnete einen veralteten Haupt-Checkout.
- **Entscheidung:** Privates Repository `MacherG7/StudyHelper`, Branch `main`. Nach jedem Commit pusht `scripts/publish.sh` (mit Secret-Check) und zieht den Haupt-Checkout per Fast-Forward nach; ein `post-merge`/`post-checkout`-Hook erzeugt dort das Xcode-Projekt neu. Jede fertige Phase bekommt mit `scripts/release.sh` einen Tag `phase-N` (rückwirkend: `phase-0`, `phase-1`). Das Repository `StudyHelper-Test` wird nicht verwendet.
- **Konsequenzen:** Ohne `gh` gibt es nur Tags, keine Release-Seiten; mit installiertem und angemeldetem `gh` legt `release.sh` sie mit an. Lokale Änderungen im Haupt-Checkout (z. B. von Xcode ergänzte Texte im String-Katalog) können das Nachziehen blockieren; das Skript meldet das.

## D-022 Erkennung an echten Notizen messen und nur Verbesserungen übernehmen

- **Datum:** 2026-11-24
- **Status:** angenommen (Wunsch des Entwicklers)
- **Kontext:** Auf dem echten Export `LocalSamples/GPG_bearbeitbar.pdf` fehlten Wörter („Geosphären“), unterstrichene Wörter wurden falsch gelesen („ikhdrom“ statt „Syndrom“), eingefügte Bilder und eingescannte Arbeitsblätter wurden gar nicht erkannt, und die dichte Länderliste auf S. 8 blieb lückenhaft.
- **Entscheidung:** Jede Änderung der Erkennung wird mit `scripts/bench-recognition.sh <name> --baseline <vorher>` gemessen: echte Pipeline mit Vision auf der lokalen Datei, Vergleich mit einem lokal abgelesenen Referenztext (`*.reference.json`, nie im Repo) per unscharfem Wortabgleich (F1). Übernommen wird nur, was keine Referenzseite verschlechtert und F1 erhöht, oder bei gleichem F1 weniger unmarkierte Fremdzeichen, „unleserlich“- oder „unsicher“-Markierungen bringt; Seiten ohne Referenz werden auf verlorenen Text geprüft. So übernommen (F1 0,777 → 0,969):
  1. **Text in Bildern:** Rasterbilder des Seiteninhalts und Stamp-Annotationen mit Rasterbild (so legt Goodnotes eingefügte Bilder ab; Pfeile sind Stamps ohne Bild) werden ohne Handschrift gerendert, einzeln ausgeschnitten und als Drucktext erkannt (`recognizesImageText`, Standard an). Gilt auch für PDFs mit Textebene.
  2. **Erklärte Tinte:** Ein Strich gilt nur dann als von einem Wort/einer Zeile erklärt, wenn mindestens die Hälfte seiner Höhe im Kasten liegt (flache Striche: Nähe genügt). Sonst „verschluckt“ eine dichte Zeile ein übersprungenes Wort der Zeile darüber.
  3. **Unterstrichene Zeilen** (langer, flacher, gerader Strich in der unteren Zeilenhälfte) werden im Ausschnitt ohne Unterstrich nachgelesen (`rereadsUnderlinedLines`). Unterscheidet sich die Lesung um höchstens einen Buchstaben, bleibt die erste Lesung unverändert und sicher.
  4. **Schriftprüfung** auch für lateinische Buchstaben jenseits von Latin-1 (ą, ę, ś, ạ …; erlaubt bleiben Œ, Š, Ž, ẞ).
  5. **Dichte Zeilen:** Liefert ein Ausschnitt eine zu hohe Zeile, wird er vergrößert erneut gelesen; bleibt ein hoher Ausschnitt leer, wird er an der dünnsten Stelle geteilt und jede Hälfte einzeln gelesen.
  6. **„z.ß“/„2.ß.“ → „z.B.“** (die alte Lesung bleibt als Alternative).
  Verworfen (nicht besser): zweiter Leseversuch ohne Sprachkorrektur.
- **Konsequenzen:** Einzelne Ziffern neben Strichen (S. 8) bleiben „unleserlich“ – so gewollt: was sich nicht lesen lässt, wird nicht geraten. Die Referenz deckt nur vier Seiten ab; die Regeln sind deshalb allgemein gehalten und durch Unit-Tests abgesichert.

## D-023 Absätze: zusammenhängende Zeilen werden gemeinsam gespeichert

- **Datum:** 2026-11-24
- **Status:** angenommen (Wunsch des Entwicklers)
- **Kontext:** Zeilen, die direkt untereinander stehen und einen Text bilden, sollen nach der Digitalisierung zusammengefügt gespeichert werden, mit Position im PDF.
- **Entscheidung:** Jede Zeile trägt eine `paragraphID` (im vorhandenen JSON der Zeilen, kein neues SwiftData-Schema nötig, alte Daten bleiben lesbar). `ParagraphGrouping.assign` setzt sie bei jeder Digitalisierung; `DigitizationResult.paragraphs` und `Digitization.paragraphs` liefern `TextParagraph` (zusammengefügter Text, Rechteck als Vereinigung der Zeilen, Zeilen-IDs, Listenpunkt ja/nein). Der Text wird aus den gespeicherten Zeilen gebildet, Korrekturen einer Zeile erscheinen also im Absatz. Regeln: Eine Zeile setzt den Absatz fort, unter dessen letzter Reihe sie steht (höchstens eine halbe Zeilenhöhe Abstand; bei Drucktext 1,2 eigene Zeilenhöhen), horizontal überlappend, gleiche Farbe, kein neuer Listenpunkt (-, •, 1., „15 Niger“ …). Nach einer kurzen Reihe (Überschrift, Listeneintrag) nur bei Trennstrich oder Kleinbuchstaben. Teile einer Reihe nebeneinander gehören dazu (Blocksatz-Stücke im Druck auch mit großen Lücken). Hängender Einzug trennt Einträge. Trennstriche am Zeilenende werden aufgelöst, Ergänzungsstriche („Schnee- und“) bleiben. Unleserliches ist ein eigener Absatz.
- **Konsequenzen:** Die Prüfansicht bleibt zeilenweise (Korrektur und Markierung pro Zeile). Der Originaltext-Markdown behält die Zeilenumbrüche der Vorlage. Absätze sind die Grundlage für KI-Aufgaben ab Phase 2. Auf der Testdatei werden aus 348 Zeilen 246 Absätze.

## D-024 Verteilung über eine Source für SideStore, AltStore und StikStore

- **Datum:** 2026-11-24
- **Status:** angenommen; Veröffentlichung neuer Versionen geändert durch D-053 (Wunsch des Entwicklers)
- **Kontext:** Bisher nur Installation aus Xcode; Profile des kostenlosen Accounts laufen nach 7 Tagen ab (D-013). SideStore, AltStore (Classic) und StikStore lesen dasselbe JSON-Format („AltSource“, faq.altstore.io „Make a Source“) und signieren Apps mit der Apple-ID des Geräts neu. Source und `.ipa` müssen ohne Anmeldung abrufbar sein; `MacherG7/StudyHelper` ist privat.
- **Entscheidung:**
  1. Eine Source für alle drei: `distribution/source.json` (Hauptkopie im Repo). Format v2 (`versions`, neueste zuerst; `appPermissions` mit `entitlements` und `privacy`), dazu die älteren Felder (`identifier`, `sourceURL`; am App-Eintrag `version`, `versionDate`, `versionDescription`, `downloadURL`, `size`), die die offizielle SideStore-Source ebenfalls führt.
  2. Hosting in einem eigenen **öffentlichen** Repository (Standard `MacherG7/StudyHelper-Source`, änderbar über `SOURCE_REPO`): `source.json` und `icon.png` auf `main` (über raw.githubusercontent.com), jede `.ipa` als Release-Asset mit Tag `v<Version>-<Build>`. Kein Quellcode dort.
  3. Die `.ipa` für die Source ist **unsigniert** (`scripts/build-ipa.sh --unsigned`): Die Store-Apps signieren ohnehin neu; so stehen weder Team-ID noch `get-task-allow` in der Datei, und das Bauen verbraucht keine App-IDs des kostenlosen Accounts.
  4. `scripts/update-source.py` liest alles, was AltStore prüft, aus der `.ipa` selbst: Bundle-ID, `CFBundleShortVersionString`, `CFBundleVersion`, `MinimumOSVersion`, alle `NS…UsageDescription`-Schlüssel und die Entitlements aus der Code-Signatur (auch von App-Erweiterungen). Dazu Größe und SHA-256. AltStore (Code von `VerifyAppOperation` geprüft) lehnt die Installation ab, wenn Bundle-ID, Version, Build oder Hash nicht passen oder ein Entitlement bzw. Datenschutz-Schlüssel der App in der Source fehlt; ignoriert werden nur `application-identifier` und `com.apple.developer.team-identifier`.
  5. `scripts/publish-source.sh` lädt in dieser Reihenfolge hoch: Icon, `.ipa` (Release), zuletzt `source.json`. Eine neue Version erscheint so erst, wenn ihr Download existiert. Jede Version/Build-Kombination nur einmal (sonst `--replace`).
- **Konsequenzen:** Jede Beta braucht eine höhere `MARKETING_VERSION` oder `CURRENT_PROJECT_VERSION` in `project.yml`. Wer die Source-URL kennt, kann die App laden. Neue Berechtigungen (z. B. Mikrofon in einer späteren Phase) gelangen automatisch in die Source. Die App hat noch kein eigenes Icon; `distribution/icon.svg` ist ein Platzhalter. StikStore unterstützt laut Entwickler AltStore-Sources, sein Format ist aber nicht separat dokumentiert (MT-S.3). Skript-Tests (Python, `scripts/tests/`) und `update-source.py --check` laufen in `scripts/test.sh`.

## D-025 Formpfeile in Textzeilen und weitere Erkennungsregeln

- **Datum:** 2026-11-24
- **Status:** angenommen (Wunsch des Entwicklers, gemessen nach D-022)
- **Kontext:** Auf S. 9 der Testdatei fehlte in „Kausalkette (→ B.S.35)“ der Pfeil, und „S.“ wurde als „5.“ gelesen. Auf S. 6 fehlte „Sch“ von „Schädigungen“, und hinter „Globaler Wandel“ stand eine „9“.
- **Entscheidung:**
  1. **Formpfeile:** Pfeile aus dem Goodnotes-Formwerkzeug sind Stamp-Annotationen, keine Tinte; die Texterkennung sieht sie nie. Ihr Erscheinungsbild wird gelesen (Schaft + Spitze als eigener kurzer Pfad, auch beidseitig), die Richtung ergibt „→ ← ↑ ↓ ↔ ↕ ↗ ↘ ↙ ↖“. Liegt ein Pfeil in einer Textzeile (Mitte innerhalb der Zeilenhöhe, höchstens 1,5 Zeilenhöhen hoch, höchstens 1,5 Zeilenhöhen vom Zeilenende), wird das Zeichen an seiner Stelle in den Text eingesetzt (`insertsShapeArrows`, Standard an). Verbindungspfeile zwischen Kästen und Zeilen, Kästen und einfache Linien bleiben Grafik. Korrigierte Zeilen werden nicht verändert.
  2. **„B.5.35“ → „B.S.35“:** „5.“ direkt nach einem einzelnen Großbuchstaben mit Punkt und vor einer Zahl ist die Abkürzung „S.“ (nicht nach „z.B.“). Die alte Lesung bleibt Alternative.
  3. **Nachlesen zeilentreu:** Ein Ausschnitt einer einzelnen Zeile übernimmt angrenzende Striche seiner Zeile (bis 0,6 Zeilenhöhen), auch wenn der zu große Kasten der Zeile darüber sie beansprucht hat. Ein Strich, den Ausschnitte zweier Zeilen beanspruchen (Unterlänge), gehört nur zur näheren Zeile. Hohe Ausschnitte (dichte Listen, die später zeilenweise geteilt werden) bleiben unverändert – sonst gingen die Listennummern auf S. 8 verloren (gemessen, zuerst verworfen).
  4. **Messung:** Pfeile zählen in der Bewertung als Wort („->“, „-->“ gelten als „→“); S. 9 ist jetzt Referenzseite. F1 0,9451 → 0,9613 (Pfeile, S.) → 0,9625 (Nachlesen).
- **Konsequenzen:** Handgezeichnete Pfeile (Tinte) werden weiter von der Texterkennung gelesen oder als Strich übergangen. Offene Fehler auf S. 6: „f“ wird teils als „t“ gelesen („Eingrifte“, „tasst“), ä teils als a; schließende Anführungszeichen werden mitunter als Buchstabe gelesen („Wandeli“).

## D-026 Unterstreichung ohne vermutete Bedeutung

- **Datum:** 2026-11-24
- **Status:** angenommen (Wunsch des Entwicklers)
- **Kontext:** Bisher wurde eine ganz unterstrichene Zeile als „Überschrift“ vorgeschlagen, ein unterstrichener Teil als „Fachbegriff“. Unterstrichen bedeutet aber nicht immer Überschrift.
- **Entscheidung:** Unterstreichungen (einfach und doppelt) bekommen keine vermutete Bedeutung; sie bleibt „Offen“. Ob es eine Überschrift, ein wichtiger Fachbegriff oder eine Kernaussage ist, entscheidet der Nutzer (Bedeutung in der Prüfansicht, Vorschlag in der Themenansicht mit „Als Titel des Themas“, „Als Begriff“, „Als Kernaussage“) oder ab Phase 3 die KI. Andere Hervorhebungen (Textmarker → „wichtig“, Kreis → Begriff, große Schrift im PDF-Text → Überschrift) bleiben unverändert.
- **Konsequenzen:** Der Originaltext-Markdown macht aus unterstrichenen Zeilen keine `##`-Überschrift mehr, solange niemand „Überschrift“ gewählt hat; die Unterstreichung bleibt als `<u>` sichtbar.

## D-027 App-Version A.B.C.D, letzte Stelle pro Commit

- **Datum:** 2026-11-24
- **Status:** ersetzt durch D-053 (Wunsch des Entwicklers)
- **Kontext:** Die Einstellungen sollen die App-Version zeigen. Start bei 0.0.1.0; die letzte Stelle steigt mit jedem Commit. Größere Sprünge (Release, Test-Beta) nur nach Rückfrage. Bisher stand in `Info.plist` fest „1.0“ (Build 1), `MARKETING_VERSION` aus `project.yml` wurde nicht benutzt.
- **Entscheidung:** Die Version hat vier Stellen: A.B.C ist `MARKETING_VERSION` (`CFBundleShortVersionString`, iOS erlaubt dort höchstens drei Zahlen), D ist `CURRENT_PROJECT_VERSION` (Build, `CFBundleVersion`). `Info.plist` übernimmt beide aus `project.yml`. Vor jedem Commit erhöht `scripts/bump-version.sh` den Build (0.0.1.0 → 0.0.1.1) und nimmt `project.yml` in den Commit auf. Eine größere Version setzt `scripts/bump-version.sh --set A.B.C` (Build wieder 0) – nur nach Rückfrage beim Entwickler. `scripts/publish.sh` warnt, wenn ein Push die Version nicht erhöht. Die Einstellungen zeigen unter „Über StudyHelper“ die Version „A.B.C.D“.
- **Konsequenzen:** Jede Version/Build-Kombination ist eindeutig, wie es AltStore für die Source verlangt (D-024). Das Beta-Release v0.1.0-beta.1 trug intern „1.0 (1)“; die neue Zählung beginnt bewusst niedriger bei 0.0.1.0. Die Source enthält noch keine Version, es gibt also keinen Konflikt.

## D-028 Jeder Commit wird als Beta auf GitHub veröffentlicht

- **Datum:** 2026-11-24
- **Status:** ersetzt durch D-053 (Wunsch des Entwicklers)
- **Kontext:** Version 0.0.1.0 erschien nicht unter den Releases: `scripts/publish.sh` hat nur gepusht, eine `.ipa` als Release gab es bisher nur von Hand (v0.1.0-beta.1). Gewünscht ist, dass nach jedem Commit die auf dem Mac gebaute `.ipa` automatisch als Beta unter der vereinbarten Versionsnummer erscheint.
- **Entscheidung:** `scripts/publish.sh` ruft am Ende `scripts/beta-release.sh` auf (seit D-033 nur bei Änderungen an der .ipa). Es baut die `.ipa` (seit D-030 unsigniert, `scripts/build-ipa.sh --unsigned`) und legt das Pre-Release `v<A.B.C.D>` (Version aus `project.yml`, D-027) mit `StudyHelper-<A.B.C.D>.ipa` auf dem Commit an. Die Notizen enthalten die Commit-Nachricht und Installationshinweise. Gibt es das Release zu einer Version schon (Version nicht erhöht), wird übersprungen. Uncommittete App-Änderungen brechen ab, damit die `.ipa` immer dem Commit entspricht. Phasen-Tags (`scripts/release.sh`) bleiben zusätzlich.
- **Konsequenzen:** Jeder Commit dauert durch den Release-Build einige Minuten länger und braucht den angemeldeten Xcode-Account und `gh`. Schlägt der Build fehl, ist der Push schon erfolgt; das Release lässt sich mit `scripts/beta-release.sh` nachholen. 0.0.1.0 wurde nachträglich veröffentlicht. Die Source für SideStore/AltStore/StikStore (D-024) bleibt ein eigener, bewusster Schritt.

## D-029 Commit in der App sichtbar

- **Datum:** 2026-11-24
- **Status:** angenommen (Wunsch des Entwicklers)
- **Kontext:** Neben der Version soll man in der App sehen, aus welchem Commit sie gebaut wurde.
- **Entscheidung:** Eine Build-Phase des App-Targets (`scripts/embed-commit.sh`, in `project.yml`) schreibt bei jedem Build den kurzen Hash von `HEAD` als `StudyHelperCommit` in die gebaute `Info.plist` – in Xcode, bei Tests und bei der Release-`.ipa`. Hat der Build uncommittete Änderungen an `StudyHelper/`, `Packages/` oder `project.yml`, bekommt der Hash ein „+“; die Einstellungen zeigen dann „ec2c94b*“ mit dem Hinweis „Mit lokalen, noch nicht committeten Änderungen gebaut“. Weil die Phase das Git-Repository liest, ist `ENABLE_USER_SCRIPT_SANDBOXING` im App-Target aus.
- **Konsequenzen:** Die Beta-Releases (D-028) werden nach dem Commit gebaut und zeigen dessen Hash ohne Stern. Ohne Git (z. B. Quellcode-Archiv) steht „unbekannt“.

## D-030 Keine E-Mail-Adressen, nur unsignierte .ipa auf GitHub

- **Datum:** 2026-11-24
- **Status:** angenommen; Skriptaufrufe geändert durch D-053 (`build-ipa.sh --channel/--build`) (Wunsch des Entwicklers)
- **Kontext:** Die E-Mail des Entwicklers stand in Dateien, einer Commit-Nachricht, als Autor alter Commits und Tags und – über das Entwicklerzertifikat – in jeder signierten .ipa der Beta-Releases.
- **Entscheidung:** Alle Releases wurden gelöscht, die Git-Historie umgeschrieben (Autor/Committer auf die GitHub-noreply-Adresse, die E-Mail in alten Dateiständen und Nachrichten durch „<Apple-ID>“ ersetzt, Tags neu gesetzt) und per Force-Push ersetzt; der offene PR #2 wurde mit umgeschrieben. Beta-Releases (D-028) enthalten ab jetzt eine unsignierte .ipa (`scripts/build-ipa.sh --unsigned`); installiert wird sie mit SideStore, AltStore, StikStore oder Sideloadly, die mit der eigenen Apple-ID signieren. Es gibt überhaupt keine signierte .ipa mehr, auch nicht lokal: `scripts/build-ipa.sh` baut nur noch unsigniert (`--unsigned` wird nur noch angenommen). Keine E-Mail-Adressen mehr in Dateien, Commits, Tags oder Release-Texten.
- **Konsequenzen:** Alle Commit-Hashes haben sich geändert; Hashes in älteren Texten (z. B. „Commit ec2c94b“) gelten nicht mehr. GitHub hält die alten Commits des gemergten PR #1 (`refs/pull/1/head`) weiter vor – endgültig entfernen kann sie nur der GitHub-Support. Direkt über die Xcode-Geräteliste lässt sich die Release-.ipa nicht mehr installieren; dafür aus Xcode bauen.

## D-032 Beta und Vollversion: Markierung statt eigener Nummer

- **Datum:** 2026-11-24
- **Status:** ersetzt durch D-053 (Entscheidung des Entwicklers)
- **Kontext:** Bisher war jeder Commit eine Beta (D-027, D-028). Es braucht ein Schema für Vollversionen, das AltStore/SideStore richtig sortieren (Version und Build müssen steigen).
- **Entscheidung:**
  - **Betas:** Version A.B.C plus Build pro Commit wie bisher (z. B. 1.0.0.1 … 1.0.0.7), GitHub-Pre-Release `v1.0.0.N`, Titel „StudyHelper 1.0 Beta N“ (N = Build). Die App zeigt „1.0.0.3 (Beta)“.
  - **Vollversion:** dieselbe Version mit dem nächsten Build (z. B. 1.0.0.8, nie Build 0 – sonst wäre sie für AltStore/SideStore älter als die Betas), normales Release `v1.0.0.8` (kein Pre-Release, „Latest“), Titel „StudyHelper 1.0“, zusätzlich Tag `v1.0.0` auf demselben Commit. Die App zeigt „1.0.0.8“ ohne „(Beta)“. Veröffentlichen mit `scripts/publish.sh --final` (ruft `scripts/beta-release.sh --final`), nur wenn der Entwickler es sagt.
  - Beta/Final ist eine Markierung, keine Stelle der Nummer: Build-Einstellung `STUDYHELPER_CHANNEL` (Standard `Beta`, `scripts/build-ipa.sh --final` setzt `Final`), in der App als `StudyHelperChannel` in der `Info.plist`.
  - Titel: „1.0.0“ heißt „1.0“, „1.0.1“ bleibt „1.0.1“.
  - Danach weiter mit `scripts/bump-version.sh --set 1.0.1` (Fehlerkorrekturen) bzw. `--set 1.1.0` (neue Funktionen); `--set` weiterhin nur nach Rückfrage.
- **Konsequenzen:** `scripts/beta-release.sh --final` bricht ab, wenn der Build schon veröffentlicht ist oder es `v<A.B.C>` schon gibt; `--dry-run` zeigt vorher Tag, Titel und Art. Xcode-Builds gelten immer als Beta.

## D-033 Release nur bei Änderungen an der .ipa

- **Datum:** 2026-11-24
- **Status:** ersetzt durch D-053 (Wunsch des Entwicklers)
- **Kontext:** Bisher wurde jeder Commit als Beta veröffentlicht (D-028), auch wenn sich nur Doku, Tests oder Skripte geändert hatten – die .ipa war dann bis auf den eingetragenen Commit dieselbe.
- **Entscheidung:** `scripts/beta-release.sh` (aus `scripts/publish.sh`) veröffentlicht eine Beta nur, wenn sich seit dem letzten Release (neuester Tag `vA.B.C.D` vor dem Commit) etwas geändert hat, das in die .ipa gehört: `StudyHelper/`, die verlinkten Bibliotheken `Packages/StudyHelperCore/Sources/StudyCore`, `StudyImport`, `StudyData`, `StudyAI` (seit Phase 2) und `Package.swift`, `project.yml` ohne die Versionszeilen sowie `scripts/build-ipa.sh` und `scripts/embed-commit.sh`. Sonst meldet es „kein neues Release“. `--force` erzwingt eine Beta; eine Vollversion (`--final`, D-032) wird immer gebaut.
- **Konsequenzen:** Die Version steigt weiter mit jedem Commit (D-027); zwischen zwei Releases können deshalb Build-Nummern fehlen (z. B. 0.0.1.7 → 0.0.1.9). AltStore/SideStore stört das nicht, sie vergleichen nur auf größer.

## D-034 Öffentliches Repository mit der Source darin

- **Datum:** 2026-11-24
- **Status:** angenommen; Eintragen in die Source geändert durch D-053 (`scripts/release.sh`, Push nur nach OK) (Wunsch des Entwicklers)
- **Kontext:** Die Source-Datei soll im StudyHelper-Repository liegen. Das Repository war privat; ohne Anmeldung (so rufen StikStore, SideStore und AltStore ab) lieferte GitHub für Source und .ipa nur 404. Zudem zeigten die geschlossenen PRs #1 und #2 des alten Repositorys noch Commits mit der E-Mail des Entwicklers (D-030), die nur der GitHub-Support entfernen kann.
- **Entscheidung:** Das alte Repository wurde in `StudyHelper-alt` umbenannt; ein neues, **öffentliches** `MacherG7/StudyHelper` enthält die bereinigte Historie (Branch `main`, Tags, Branch von PR #3), die Releases v0.0.1.3–v0.0.1.7 wurden mit ihren unsignierten .ipa neu angelegt; danach wird das alte Repository gelöscht. Die Source ist `distribution/source.json` (URL `https://raw.githubusercontent.com/MacherG7/StudyHelper/main/distribution/source.json`), die Downloads zeigen auf die Releases `v<A.B.C.D>`. Nach jedem Release trägt `scripts/beta-release.sh` die Version ein und committet/pusht das als „Source: …“ (einziger Commit ohne Versionserhöhung); `--source-only --tag=…` trägt ein vorhandenes Release nach. `scripts/publish-source.sh` und das separate Repository `MacherG7/StudyHelper-Source` werden nicht mehr gebraucht.
- **Konsequenzen:** Quellcode, Historie und Doku sind öffentlich; Prüfung vor dem Umzug: keine Schlüssel, keine echten Notizen, nur noreply-Adressen. PR #3 (D-031, Workflow für das separate Source-Repository) ist damit überholt. Wer die Source-URL kennt, kann die App installieren.

## D-035 Source ohne SHA-256

- **Datum:** 2026-11-24
- **Status:** angenommen (Fehler in StikStore)
- **Kontext:** StikStore brach die Installation mit „The download doesn't match the checksum its source published“ ab, obwohl die heruntergeladene .ipa genau die SHA-256 der Source hatte (ohne Anmeldung nachgeprüft, auch über die Weiterleitung von GitHub). Wie StikStore die Prüfsumme bildet, ist nicht dokumentiert und der Code nicht öffentlich.
- **Entscheidung:** `scripts/update-source.py` schreibt kein `sha256` mehr in die Versionen (das Feld ist im AltSource-Format optional). Größe, Version, Build, Mindest-iOS, Entitlements und Datenschutz-Texte bleiben.
- **Konsequenzen:** Die Store-Apps prüfen die .ipa nicht mehr gegen eine Prüfsumme; die Datei kommt über HTTPS direkt aus dem Release. Funktioniert StikStore damit, bleibt es so (MT-S.3); sonst liegt der Fehler woanders und das Feld kann zurückkommen.

## D-036 KI-Anbieter (Phase 2)

- **Datum:** 2026-11-25
- **Status:** angenommen
- **Kontext:** Phase 2 legt alle KI-Anbieter hinter ein gemeinsames Protokoll (SPEC „Technische Vorgaben“, §3, §10). API-Parameter stammen aus der am 2026-11-24 gelesenen offiziellen Doku (`docs/API-REFERENZ.md`).
- **Entscheidung:**
  - Eigenes Package-Target `StudyAI` (abhängig nur von `StudyCore`): `ModelProvider` mit einheitlichem `ResponseMetadata`, Streaming (`AsyncThrowingStream`), Tool-Aufrufen; Anbieter Claude (Messages API), OpenAI (Responses API), OpenAI-kompatibel (Chat Completions, Ollama-Erkennung über `/api/tags` + `/api/show`), Apple Foundation Models (`#available(iOS 26)`, Verfügbarkeitsprüfung), Mock.
  - Konfigurationen ohne Geheimnisse als JSON in UserDefaults; API-Keys nur in der Keychain (`WhenUnlockedThisDeviceOnly`, Dienst `MiloG.StudyHelper1.apikeys`); Löschen eines Anbieters löscht seinen Key. UI-Tests nutzen nur einen Speicher im Arbeitsspeicher.
  - Denktiefe: Claude-Stufen kommen je Modell aus `/v1/models` (adaptives Denken + `effort`; „Aus“ nur bei `disabled` oder `between_tools`). OpenAI liefert keine Fähigkeiten → Tabelle nach Modellfamilie (`OpenAIModelTable`), Fakten aus der Doku markiert, Stufenlisten pro Modell sind **Annahmen** (MT-2.7). Ollama: Fähigkeit `thinking`.
  - Wiederholung nur vor dem ersten Byte eines Streams (429 mit `Retry-After`, 5xx, 529); Spend-/Guthabenlimits werden nicht wiederholt.
  - Preise: Tabelle in `StudyCore/Pricing.swift` mit Standardpreisen aus der Doku, in den Einstellungen überschreibbar; Claude zählt Cache-Tokens getrennt von `input_tokens`, OpenAI enthält sie; Reasoning steckt bei beiden in den Output-Tokens. Wechselkurs USD→EUR einstellbar (Standard 0,86, kein Live-Kurs). Kosten immer „geschätzt“.
  - Anfrage-Log in SwiftData (`SchemaV2.RequestLog`, leichte Migration V1→V2, an einem echten V1-Store geprüft); jede Anfrage wird geloggt, auch Fehler; Header und Keys nie im Log oder Export, Bilder nur als Platzhalter.
  - Nach dem Review: Denkblöcke (Claude, mit Signatur) und Reasoning-Items (OpenAI) werden als `MessageContent.reasoning` unverändert zurückgegeben, damit Tool-Schleifen mit Denken funktionieren; fehlgeschlagene Anfragen werden mit Teil-Metadaten (Tokens, Kosten, gesendete Anfrage) geloggt; unlesbare Einstellungen einer neueren Version werden nur übersprungen und gesichert, nie überschrieben; die Denktiefe bietet „Modell-Standard“; ein beim Bearbeiten getesteter Key wird erst beim Sichern gespeichert; Bilder an Modelle ohne Bildfähigkeit werden abgelehnt; Zugangsdaten in URLs werden in Logs entfernt.
- **Konsequenzen:** Der Rest der App spricht nur `ModelProvider`/`AIService` an (`AIService.respond(_:decoding:)` setzt Parsing-Fehler in Metadaten und Log). Guided Generation/Tools beim Apple-Modell und Bilder ab iOS 27 folgen mit den ersten KI-Aufgaben (Phase 4). Ollama `reasoning_effort: "none"` für „Aus“ ist eine Annahme (MT-2.6).

## D-037 Digitale Seite: PDF mit unsichtbarer Textebene (Phase 3)

- **Datum:** 2026-11-25
- **Status:** angenommen (Wunsch des Entwicklers)
- **Kontext:** Die erkannten Texte sollen in einem neuen PDF mit ihrer Position und den zugehörigen Skizzen und Bildern gespeichert werden, als Ansichtsmodus in der App und für die spätere Verwendung durch die KI. Zur Wahl standen eine getippte Neusetzung der Seite (Handschrift ersetzt) und das Original mit unsichtbarer Textebene; der Entwickler hat das Original mit Textebene gewählt.
- **Entscheidung:**
  - Pro Seite ein PDF in Originalgröße: PDF-/Goodnotes-Seiten werden unverändert übernommen (Seiteninhalt und Annotationen), Fotos/Scans als Bild. Skizzen, Bilder, Formen und Textmarker bleiben dadurch exakt erhalten, ohne sie vom Text trennen zu müssen.
  - Darüber eine unsichtbare Textebene aus dem gespeicherten Originaltext samt Korrekturen, je Wort (sonst je Zeile) an der Bounding Box; eine fremde Textebene (reduziertes Goodnotes-PDF) wird nicht übernommen.
  - Die digitale Seite ist abgeleitet und nie Quelle der Wahrheit (die bleibt die Digitalisierung in SwiftData). Sie wird zwischengespeichert und nach Korrektur, Neuerkennung oder Wiederherstellung neu erzeugt.
  - KI: Aufgaben, die die Seite selbst brauchen, senden das PDF an Modelle mit PDF-Eingabe (Fähigkeit pro Anbieter/Modell, Parameter vor der Umsetzung aus der aktuellen offiziellen Doku), sonst Bild + gespeicherter Text. Alle anderen Aufgaben bekommen weiterhin nur den gespeicherten Text (spart Tokens).
  - Nachtrag (Wunsch des Entwicklers): In der Ansicht schaltet „Handschrift | Text“ um. Im Modus „Text“ wird die Handschrift ausgeblendet und die Textebene sichtbar gezeichnet; Skizzen, Bilder, Formen und Textmarker bleiben. Bei Goodnotes werden dafür die Ink-Striche ausgelassen, die zu erkannten Zeilen gehören (Zuordnung über Zeilenboxen, wie bei der Ink-Erkennung); bei Fotos/Scans werden die Zeilenbereiche mit der umgebenden Papierfarbe überdeckt. Gespeichert wird weiterhin nur die Fassung mit unsichtbarer Textebene; der Modus „Textebene“ entsteht beim Anzeigen.
  - Nachtrag Umsetzung (3a): Seiten mit fremder unsichtbarer Textebene (reduziertes Goodnotes-PDF, OCR-Scans) werden für das PDF 3× gerastert (JPEG), damit nur unser Text durchsuchbar ist; bei hochauflösenden Scans kostet das etwas Schärfe. Text in eingebetteten Bildern steht nur unsichtbar im PDF, das Bild bleibt unverändert; Bilder ab 80 % der Seitenfläche gelten als Scan. Formpfeile, die als „→“ in Zeilen stehen, sind durchsuchbar, werden im Modus „Textebene“ aber nicht doppelt gezeichnet.
- **Konsequenzen:** Die Erzeugung liegt in `StudyImport` (PDFKit/CoreGraphics). Striche, die eine Zeile und eine Skizze berühren, können falsch zugeordnet werden (MT-3.14). Ein Export/Teilen des PDFs ist damit leicht möglich, ist aber nicht beauftragt. Bei Fotos ist die Seite so groß wie das Bild; die Qualität der Textebene hängt direkt an der Erkennung (Verbesserung Phase 8).

## D-038 Plan-Erweiterungen nach Phase 2

- **Datum:** 2026-11-25
- **Status:** angenommen (Auswahl des Entwicklers)
- **Kontext:** Nach Phase 2 wurden Ergänzungen und eine bessere Gliederung des Plans vorgeschlagen; der Entwickler hat ausgewählt. Nicht gewählt: Karteikarten ohne KI schon nach Phase 3 und ein fester Gerätetest-Meilenstein vor Phase 4 (Gerätetests laufen nebenbei).
- **Entscheidung:**
  - **Datensicherung** als 3b, direkt nach der digitalen Seite: Ohne iCloud (kostenloser Account) und bei sideloadeten Apps wären sonst alle Daten mit der App weg. Eine Datei mit Formatversion, ohne Keys; jede spätere Phase erweitert das Format um ihre Daten.
  - **Formeln** in 3c (Darstellung) und 3f (KI liefert sie): gespeichert als LaTeX-Teil im Markdown, der Darstellungsweg wird bei der Umsetzung entschieden.
  - **Warteschlange, Kostenschutz, Datenschutz** als 3e, vor der ersten echten KI-Aufgabe (Transkription in 3f), damit schon die erste teure Massenaufgabe geschützt ist.
  - **Phase 4 in 4a/4b/4c** aufgeteilt; **Rückgängig für KI-Änderungen** in 4b. **Suchindex und Embeddings** wandern nach Phase 6, weil erst die Chat-Tools sie brauchen; dort zusätzlich als Suche für den Nutzer.
  - **Diktieren und Vorlesen** in Phase 5 (Chat-Diktat in 6), **Prüfungstermin, Erinnerungen, Probeklausur, Fehlerheft** in Phase 7, weil sie auf Leitner und Auswertung aufbauen.
- **Konsequenzen:** Phase 3 wird größer (sechs Teilschritte, je ein Commit und eine Beta). Lokale Mitteilungen und Spracherkennung brauchen Berechtigungen (Info.plist-Texte); beide funktionieren mit dem kostenlosen Account. Widgets und iCloud bleiben ausgeschlossen (D-013).

## D-039 Neue Version nur bei Änderungen an der App

- **Datum:** 2026-11-25
- **Status:** ersetzt durch D-053 (Wunsch des Entwicklers, ändert D-027)
- **Kontext:** Reine Plan-/Doku-Commits (z. B. 0.0.2.1–0.0.2.3) erhöhten die Version, obwohl sich die App nicht änderte und kein Release entstand.
- **Entscheidung:** `scripts/bump-version.sh` erhöht D nur, wenn Index oder Arbeitskopie etwas ändern, das in die .ipa gehört (`IPA_PATHS` in `scripts/common.sh`, dieselbe Liste wie für Releases, D-033; `project.yml` ohne die Versionszeilen). Sonst meldet es „Version bleibt“. `--force` erhöht trotzdem. `publish.sh` warnt nur noch, wenn die App sich geändert hat und die Version nicht.
- **Konsequenzen:** Doku-, Test- und Skript-Commits tragen die Version des letzten App-Commits. Die bereits vergebenen 0.0.2.1–0.0.2.3 bleiben in der Historie; der nächste App-Commit wird 0.0.2.4.

## D-040 Digitale Seite in der vorhandenen Prüfansicht (Phase 3a)

- **Datum:** 2026-11-26
- **Status:** angenommen (Wunsch des Entwicklers: „auf der Prüfansicht aufbauen“)
- **Kontext:** Der Plan sah einen eigenen Ansichtsmodus „Digitale Seite“ mit PDFKit vor. Die Prüfansicht aus Phase 1 hat schon Seitenbild, Zoom, Zeilenmarkierungen und Tippen ↔ Zeile.
- **Entscheidung:** Der Umschalter „Handschrift | Textebene“ sitzt im vorhandenen Seitenbild (Prüfansicht und Quellen-Panel der Themen) und tauscht nur das Bild; die Auswahl gilt pro Fach. Das PDF mit unsichtbarer Textebene öffnet „Als PDF ansehen“ in der Systemvorschau (QuickLook: suchen, markieren, kopieren, teilen), für den ganzen Import oder eine Version. Bild der Textebene und PDF sind abgeleitet und liegen im Cache (`Caches/DigitalPages/`, Schlüssel aus Digitalisierung und Inhalt, Aufräumen nach 30 Tagen bzw. 300 MB). Sichtbarer Text: eine Schriftgröße pro Zeile, Wörter links an ihrer Position, nur leicht skaliert. PDFs gehen nur an Modelle mit Bild- bzw. PDF-Fähigkeit (Claude, OpenAI); sonst Bild + gespeicherter Text.
- **Nachtrag (Gerätetest, Seiten 2 und 3 der echten Datei):** Sichtbarer Text bekommt nur den freien Streifen zwischen den Nachbarzeilen; alle erkannten Zeilen, auch nicht neu gezeichnete (gedruckter Text, Text in Bildern), gelten als Hindernis, und ein Absatz hat eine Schriftgröße. Auf Goodnotes-Seiten mit Tinte bleibt gedruckter Text eines Arbeitsblatt-Scans unverändert (nur ein Scan ohne Tinte wird übermalt); ein ausgeblendeter Strich zählt nur für die eine Zeile, zu der er am besten passt.
- **Konsequenzen:** Keine eigene PDF-Ansicht in der Fach-Übersicht; „Wort im PDF antippen → Zeile“ gibt es in der Systemvorschau nicht, in der Prüfansicht über die Zeilenmarkierungen. Ein eigenes Feld „PDF gesendet“ im Anfrage-Log folgt mit der Datenschutz-Ansicht (3e); bis dahin zählt ein PDF als „Bild gesendet“.

## D-041 Bruchstücke einer Reihe werden eine Zeile

- **Datum:** 2026-11-26
- **Status:** angenommen (gemessen nach D-022)
- **Kontext:** Auf S. 2 der Testdatei stand eine Reihe dichter Handschrift als zwei Zeilen da: das nachgelesene Wort „„Geosphären"" (D-019) neben der Vision-Zeile „zusammen. Diese beeinflussen …“. Ebenso „- unterer Teil: klimatische Prozesse“ und „→ für Klima verantwortlich“, die die Referenz als eine Zeile führt (der Formpfeil ist keine Tinte und lässt eine Lücke).
- **Entscheidung:** Nach Nachlesen, Abgleich und Formpfeilen werden handschriftliche Zeilen einer Seite zusammengeführt, wenn sie Bruchstücke einer Reihe sind (`LineMerging.mergeRowFragments`, `mergesRowFragments`, Standard an): Mitten höchstens 0,35 der kleineren Höhe auseinander (oder 0,45, wenn der kleinere Kasten zu 90 % im größeren liegt), nebeneinander ohne Überlappung (höchstens eine halbe Zeilenhöhe), Lücke höchstens eine Höhe der höheren Zeile, mit Pfeil an der Nahtstelle 2,5; gleiche Farbe, nicht unleserlich, nicht korrigiert. Drucktext (Textebene, Textboxen, Text in Bildern) bleibt außen vor. Die Zeile übernimmt den schlechtesten Status und alle Prüfgründe (nachgelesen bleibt „unsicher“), Text und Wörter von links nach rechts; Lesereihenfolge und Absätze entstehen danach wie bisher.
- **Konsequenzen:** Testdatei: 348 → 333 Zeilen (S. 2, 4, 6, 7, 8, 12, 13), F1 unverändert 0,9625, keine Seite schlechter; alle Zusammenführungen geprüft und richtig (z. B. „weltweit zu Schädigungen. Diese fasst man …“, „8 Sudan und Südsudan“). Getrennte Spalten (S. 6: „deutlich schneller als früher;“ | „Syndrom“, gleiche Lücke ohne Pfeil) bleiben getrennt.

## D-042 Source mit Kanälen: neueste, neueste stabile und Beta

- **Datum:** 2026-11-26
- **Status:** ersetzt durch D-053 (Kanäle neu: einer pro Stufe) (Auswahl des Entwicklers)
- **Kontext:** In der Source sollen „latest“, „latest-stable“ und „beta“ unterscheidbar und in StikStore sichtbar sein, wie bei Utsuro. StikStore (eigene Source `StikStore/site-2/apps.json`) und Utsuro (`Leviidev/Husk/altsource.json`) markieren einen ganzen App-Eintrag mit `"beta": true`; einzelne Versionen kennen keinen Kanal. StikStore gibt seinem Beta-Eintrag eine eigene App-ID.
- **Entscheidung:** Zwei Einträge mit **derselben** App-ID `MiloG.StudyHelper1`, damit es eine App mit denselben Daten bleibt: „StudyHelper Beta“ (`beta: true`) mit jeder Version (oberste = neueste insgesamt) und „StudyHelper“ (`beta: false`) nur mit Vollversionen (oberste = neueste stabile), angelegt automatisch mit der ersten Vollversion (`publish.sh --final`; bis dahin gibt es ihn nicht). Eine Vollversion steht in beiden Einträgen. Die News „Aktuelle Versionen“ (`studyhelper-versionen`) nennt bei jedem Release neueste, neueste stabile und neueste Beta; eigene News bleiben. `update-source.py --channel beta|final`, `beta-release.sh` setzt den Kanal (bei `--source-only` aus dem GitHub-Release). Die Prüfung erlaubt je App-ID höchstens einen stabilen und einen Beta-Eintrag.
- **Konsequenzen:** Ob SideStore, AltStore und StikStore zwei Einträge mit gleicher App-ID sauber anzeigen und installieren, ist erst mit der ersten Vollversion prüfbar (MT-S.9); falls nicht, bekommt die Beta eine eigene App-ID (dann eigene Daten). Phasen-Releases sind Pre-releases ohne .ipa und erscheinen nicht in der Source.

## D-043 Erkennungsfehler melden (Developer-Modus)

- **Datum:** 2026-11-26
- **Status:** angenommen (Wunsch des Entwicklers)
- **Kontext:** Der Entwickler soll genau zeigen können, wo die Erkennung falsch liegt, damit sie mit dem Benchmark nachgestellt und verbessert werden kann.
- **Entscheidung:** Im Developer-Modus gibt es „Fehler melden“ (Zeile) und „Bereich als Fehler markieren“ (Rechteck im Seitenbild) mit Art, „Richtig wäre“, Notiz, „gehört hinter“ und optionalem Bildausschnitt. Berichte liegen als JSON (`RecognitionReport`, Format `studyhelper-recognition-report` Version 1, StudyCore) in Application Support; Export als Chat-Text („Bericht kopieren“, mit JSON-Kurzform am Ende) oder als Datei. Korrekturen können automatisch als „falsch gelesen“ mitgehen. Auf dem Mac stellt `scripts/recognition-reports.py` Berichte neben einen Benchmark-Lauf und trägt „Richtig wäre“ auf Wunsch in die lokale Referenz ein (`--into-reference`, erst mit `--write`).
- **Konsequenzen:** Keine Schema-Änderung. Berichte enthalten nur, was der Nutzer selbst teilt (Text, Positionen, optional Bildausschnitt), keine Keys oder E-Mail-Adressen.

## D-044 Unsichere Wörter einzeln markieren, Vorschläge erst beim Antippen

- **Datum:** 2026-11-26
- **Status:** angenommen (Wunsch des Entwicklers)
- **Kontext:** Die Erkennung muss nicht perfekt sein; schlampige Wörter bessert der Nutzer aus. Bisher markierte die Prüfansicht ganze Zeilen, Vision liefert keine Sicherheit pro Wort, und viele Fehler galten als „sicher“ („Eingrifte“, „tasst“).
- **Entscheidung:**
  - Markiert werden einzelne Wörter (`WordReview`, StudyCore): vom Erkenner als unsicher markierte Wörter und Wörter, die die deutsche Rechtschreibprüfung (`UITextChecker`) nicht kennt und die keine Fachbegriffe des Fachs sind (auch zusammengesetzte Wörter aus bekannten Teilen und Trennungen am Zeilenende gelten als bekannt). Nie markiert: Zahlen, Satzzeichen, Pfeile, Aufzählungszeichen, eingebetteter PDF-Text und Textfelder – erkannt an der gespeicherten Herkunft der Zeile (`RecognizedLine.origin`: pdfText, freeText, recognizer, ai; ältere Digitalisierungen ohne Herkunft werden wie Handschrift geprüft). Die Prüfung läuft beim Anzeigen, gespeicherte Daten bleiben gleich; der Zähler zählt offene Wörter plus unleserliche Stellen.
  - „Wort korrigieren“ zeigt den Bildausschnitt des Worts und Vorschläge: sofort aus Fachbegriffen, Alternativen des Erkenners und Rechtschreibprüfung; erst beim Öffnen bis zu 5 Vorschläge des Apple-Modells auf dem Gerät mit etwa 8 Wörtern davor und danach (feste Anweisung: nur Lesarten des Geschriebenen, nichts erfinden; Antwort als JSON, robust gelesen). Das Modell braucht keinen eingerichteten Anbieter (kostenlos, lokal) und steht im Anfrage-Log (Aufgabe „Wortvorschläge“); ohne Apple Intelligence bleibt es bei den lokalen Vorschlägen.
  - Eine Wortkorrektur (`correctWord`) erledigt nur dieses Wort; die übrigen Markierungen bleiben. „Korrigieren“ für die ganze Zeile erledigt die ganze Zeile.
- **Konsequenzen:** Die Rechtschreibprüfung erkennt echte, aber falsche Wörter nicht („Manschen“ ist ein Wort). Fachbegriffe werden markiert, bis sie gemerkt sind („Als Fachbegriff merken“). Guided Generation des Apple-Modells folgt weiter mit Phase 4 (D-036).

## D-045 Nightly vor den Tests

- **Datum:** 2026-11-26
- **Status:** ersetzt durch D-053 (Wunsch des Entwicklers)
- **Kontext:** Der Entwickler möchte neue Stände sofort selbst auf dem Gerät testen, ohne auf die automatischen Tests (vor allem die UI-Tests, rund 10 Minuten) zu warten.
- **Entscheidung:** Bei Änderungen an der App: `bump-version.sh`, dann `scripts/nightly-release.sh` – baut die unsignierte .ipa mit Kanal „Nightly“ (App zeigt „A.B.C.D (Nightly)“, Commit mit „*“ bei nicht committeten Änderungen), ersetzt das rollende GitHub-Pre-release `nightly` (nur die neueste Nightly bleibt; Asset `StudyHelper-nightly.ipa`) und trägt sie als einzige Version im Source-Eintrag „StudyHelper Nightly“ (`beta: true`, `channel: nightly`, gleiche App-ID) ein. Der Source-Commit entsteht in einem temporären Worktree auf `origin/main`, damit nie lokale, ungetestete Arbeit gepusht wird; `publish.sh` setzt danach automatisch auf solche reinen Source-Commits auf. Danach Tests, Commit und `publish.sh` (getestete Beta in „StudyHelper Beta“). Die News „Aktuelle Versionen“ nennt auch die Nightly.
- **Konsequenzen:** Nightlys sind ungetestet und können Fehler enthalten. Ändert sich nach der Nightly noch etwas an der App, bekommt die Beta eine neue Build-Nummer. Drei Einträge mit derselben App-ID: Verhalten der Store-Apps auf dem Gerät prüfen (MT-S.10).

## D-046 Wortvorschläge aus erneutem Lesen der Tinte, Modell nur bei knapper Wahl

- **Datum:** 2026-11-27
- **Status:** angenommen (ersetzt die freien Modellvorschläge aus D-044)
- **Kontext:** Messung mit `word-review-bench` an der echten Testdatei (25 falsche Wörter mit Referenz): lokale Vorschläge Top-1 48 %, Top-5 80 %; freie Vorschläge des Apple-Modells 28 %/32 % (erfindet Wörter). Vision liefert bei Handschrift fast immer Sicherheit 1,0, also kein Signal pro Wort. Wortrahmen sind höher als der Zeilenabstand, Ausschnitte zeigen sonst zwei bis drei Zeilen.
- **Entscheidung:**
  - `VisionWordCandidateProvider` (StudyImport) liest das Wort neu: bei bearbeitbaren Goodnotes-PDFs nur die Striche, deren Mitte im Band der eigenen Zeile liegt (±0,7 Wortrahmenhöhen, höchstens 80 % des Abstands zur Nachbarzeile), sonst ein Ausschnitt der Seite oder des Fotos, begrenzt auf das Zeilenband (`WordGeometry.bandRect`, auch für Rahmen in der App); Zeilenhöhe im Ausschnitt etwa 150 px. Gelesen werden Wort- und Zeilenausschnitt, je mit Sprachkorrektur (Fachbegriffe als `customWords`) und ohne, 10 Kandidaten; Vision läuft auf einer eigenen Queue und bricht mit der Aufgabe ab, Zeilenlesungen werden pro Zeile gemerkt.
  - Rangfolge (`WordCandidateRanking`, StudyCore): Rang und Übereinstimmung der Lesungen, Bonus für bekannte Wörter, Abzug für weit entfernte Lesungen; lokale Vorschläge (Fachbegriffe, Zeilenalternativen, Rechtschreibung) mit weniger Gewicht. Unsinn fällt weg (fremde Schrift, zusammengeklebte Wörter, einzelne Buchstaben). Nähe-Filter: normierter Abstand ≤ 0,5 zum geschriebenen Wort oder ≤ 0,34 zu einer Lesung des anderen Ausschnitts. Das geschriebene Wort wird nie vorgeschlagen; höchstens 8.
  - Das Apple-Modell ordnet nur um (`WordSuggestions.rerankRequest`, feste Anweisung, Antwort als JSON-Liste, unbekannte Wörter werden ignoriert, 2 s Zeitlimit) und wird nur gefragt, wenn neben dem Besten bekannte Wörter mit mindestens 60 % seiner Bewertung stehen. Mit allen Kandidaten bevorzugte es Nicht-Wörter (Top-1 96 % → 76 %).
  - Fachbegriff-Vorschläge (`TermSuggestions`): unbekannte Wörter, die mindestens zweimal vorkommen oder in einer Überschrift stehen (Titelblock oder kurze, deutlich größer geschriebene Zeile); einmalige Lesefehler bekannter Wörter („Wandeli“) nicht.
  - `WordReview`: Abkürzungen mit Punkt bis 5 Buchstaben und Trennstrich-Fragmente, die ein folgendes Wort ergänzt („Atmo-, Hydro- und Biosphäre“, Fortsetzung bis drei Zeilen später), gelten nicht als Fehler.
- **Ergebnis (Mac, echte Testdatei):** Top-1 96 %, Top-5 100 %, keine fremden Vorschläge (auch nicht bei Zeilen mit ≤ 2 Wörtern), Median 0,12 s pro Wort ohne Modell, 0,19 s mit Modell (gefragt bei 4 von 41 Wörtern). Markierung: Präzision 0,76 → 0,81 mit übernommenen Fachbegriff-Vorschlägen, Recall unverändert 0,79.
- **Konsequenzen:** Die freie Anfrage `WordSuggestions.request` bleibt nur für Vergleiche. Gerätemessung (iPhone/iPad, Latenz und Trefferquote) steht aus. Fehlt der Punkt einer Abkürzung in der Erkennung („(medz)“), wird sie weiter markiert.

**Nachtrag (App, 0.0.2.9):** Ein Tipp auf ein markiertes Wort öffnet „Wort prüfen“ (keine Chips mehr); der beste Vorschlag steht als „→ Wort?“ neben dem Wort (Hintergrund-Vorberechnung, niedrige Priorität, höchstens 2 parallel) und wird mit einem Tipp übernommen. Das Blatt zeigt einen scharfen Ausschnitt nur des Wortes. „Mögliche Fachbegriffe“ erscheinen als Hinweis in der Prüfansicht. Die Zusammenfassungen (Fächer, Importe, Seiten) werden nicht mehr im ersten Render auf dem Hauptthread berechnet, sondern von `PageSummaryLoader` (nebenläufig, mit Zwischenspeicher).

## D-047 Fehlalarme senken: bestätigte Lesung, häufige Wörter, nur plausible Kandidaten

- **Datum:** 2026-11-27
- **Status:** angenommen (Rückmeldung des Entwicklers zu 0.0.2.9)
- **Kontext:** Rechtschreibfehler werden erkannt, aber zu viele richtige Wörter markiert: Fachbegriffe und Namen („Lithosphäre“, „Aralsee-Syndrom“), lange Zusammensetzungen, normale Wörter, eigene Schreibfehler, die die Erkennung richtig gelesen hat, und kurze Wörter wie „ab“ mit Unsinns-Vorschlägen („db“). Die Markierung soll Lesefehler der Erkennung finden, nicht die Rechtschreibung des Schreibers prüfen. Messung an der echten Testdatei: 34 Markierungen, Präzision 0,76, Recall 0,79; die Vorschlagslisten richtiger Wörter bestanden aus Mutationen („Lithosphäre“ → „Litosphäre“, „Lithophäre“).
- **Entscheidung:**
  - **Bestätigte Lesung** (`WordCandidateRanking.isConfirmed`, `WordRereadResult.readingConfirmed`): Das erneute Lesen der Tinte (vier Lesungen, D-046) bestätigt das geschriebene Wort, wenn es (ohne Groß/klein und Satzzeichen) die stärkste Lesung ist (Rang und Übereinstimmung, ohne Wörterbuch-Bonus), mindestens zwei Lesungen es zuerst lesen und keine Lesung zuerst ein anderes echtes Wort liest („fasst“ für „tasst“, „Eingriffe“ für „Eingrifte“ – genau so verraten sich Lesefehler, die die übrigen Lesungen wiederholen). Bestätigt werden können Rechtschreib-Markierungen und Erkenner-Markierungen echter Wörter (`WordReview.Result.confirmable`); sie zählen dann nicht mehr als offen und werden nicht hervorgehoben. Die Vorberechnung im Hintergrund liest die markierten Wörter der sichtbaren Seite (wie bisher) und merkt das Ergebnis im Speicher (je Digitalisierung, Zeile, Wort und Text); Zähler und Zusammenfassungen folgen, die Vorberechnung selbst richtet sich weiter nach den gespeicherten Markierungen (keine Neustarts). Noch nicht gelesene Wörter bleiben markiert. „Wort prüfen“ zeigt bei bestätigter Lesung „Lesung bestätigt – Wort ist wahrscheinlich richtig“ mit „Wort ist richtig“ zuerst.
  - **Häufige Wörter** (`WordReview.review(…, acceptsRepeatedWords:, otherPageWords:)`): Ein unbekanntes Wort aus mindestens 4 Buchstaben (nur Buchstaben und Bindestrich, genau gleich ohne Groß/klein) gilt als gewollt, wenn es zweimal auf der Seite oder auch auf einer anderen Seite des Fachs vorkommt. Die Wörter der Seiten sammelt `SubjectWords` im Hintergrund (`PageSummaryLoader`), je Seite, damit eine neue Erkennung sie ersetzt; der Zwischenspeicher der Seitenprüfung berücksichtigt sie im Schlüssel. Die Fachbegriff-Vorschläge prüfen ohne diese Regel (sie suchen gerade solche Wörter).
  - **Nur plausible Kandidaten** (`WordCandidateRanking.plausible`): Vorschläge sind echte Wörter (Wörterbuch, Fachbegriffe, Zusammensetzungen und Bindestrich-Wörter aus bekannten Teilen) oder der beste Kandidat, wenn mindestens zwei Lesungen ihn lesen (unbekannter Fachbegriff wie „Pedosphäre“); höchstens 5. Ist das geschriebene Wort selbst ein echtes Wort, braucht ein Vorschlag eine Lesung der Tinte (keine Nachbarn aus der Rechtschreibprüfung); nach bestätigter Lesung nur echte Wörter. „→ Wort?“ erscheint nur für solche Vorschläge, nicht für bestätigte Wörter und nicht für reine Groß/klein-Varianten. Bleibt nichts, zeigt das Blatt nur „Wort ist richtig“ und das Eingabefeld.
  - **„ab“** wurde markiert, weil die „Mehrfacherkennung“ (Einstellung, zweiter Durchgang, standardmäßig aus, D-016) Wörter, deren Rahmen sich zwischen den Durchgängen um weniger als 40 % überdecken oder anders gelesen werden, als unsicher markiert – bei winzigen Wörtern oft. An der Testdatei mit Mehrfacherkennung: „ab“, „Das“, „durch“, „Bodenschätze“, „geschehen“, „eines“ u. a. Gleiches gilt für Zeilen mit geringer Sicherheit (Vision liefert keine Sicherheit pro Wort). Regel: Ein bekanntes Wort mit höchstens 3 Buchstaben, das der Erkenner nur so schwach anzweifelt (geringe Zeilensicherheit, anders im zweiten Durchgang), wird nicht markiert; längere bekannte Wörter bleiben markiert, bis die Lesung sie bestätigt.
- **Ergebnis (Mac, echte Testdatei, ohne Modell):** Markierung 34 → 25, Präzision 0,76 → 1,00, Recall 0,79 → 0,76 (häufige Wörter allein: 0,81/0,79; verloren geht nur „Eritred“ für „Eritrea“, das alle Lesungen gleich lesen). Mit Mehrfacherkennung: 0,64/0,82 → 0,89/0,76 („ab“ und „Das“ nicht mehr markiert; zusätzlich verloren „Manschen“, ein echtes Wort). Vorschläge für die 25 falschen Wörter: Top-1 96 %, Top-5 100 % (unverändert), keine fremden Vorschläge, im Schnitt 2,4 statt 5,8 Vorschläge. Gemessen auf den 5 Seiten mit Referenz (andere Seiten = die übrigen 4); keiner der echten Fehler kommt auf den 12 übrigen Seiten der Datei vor. Von den vom Entwickler genannten Lesefehlern wird nur „lauch“ (für „auch“) bestätigt; es ist ohnehin nicht markiert (bekanntes Wort „Lauch“).
- **Konsequenzen:** Lesefehler, die alle Lesungen gleich machen und die kein echtes Wort nahelegt, bleiben unentdeckt (wie „Eritred“); echte, aber falsche Wörter („Manschen“) findet weiterhin nur der Nutzer. Bestätigungen gelten für die Sitzung (im Speicher); nach einem Neustart werden die sichtbaren Seiten erneut gelesen. Die Wörter anderer Seiten kennt die Prüfansicht erst, wenn die Zusammenfassungen sie gesammelt haben (Fach- oder Importansicht); bis dahin gilt nur die Wiederholung auf der Seite. Gelöschte Seiten bleiben bis zum Neustart im Wortindex. Gerätemessung steht aus.


## Offene Punkte (spätere Phasen)

- **NLEmbedding für Deutsch verfügbar?** Prüfen und Ergebnis hier festhalten; sonst kleines lokales Embedding-Modell (Phase 4).
- **Vision-Verhalten unter iOS 27 auf echten Geräten:** berichtete Verschlechterung des genauen Modus nur auf Geräten; Messung und Dokumentation (Phase 1, später Qualitätstest Phase 8).
- **Apple Foundation Models:** Bilder erst ab iOS 27; `tokenCount(for:)` und `contextSize` ab iOS 26.4; Verhalten auf iOS 26.0–26.3 klären (Phase 2, Phase 8).
- **Format-Erkennung echter Goodnotes-Exporte:** Reicht `/Producer` bzw. `/Creator`, oder sind strukturelle Merkmale nötig? (Phase 1; Daten aus `docs/MANUAL_TESTS.md`). Die Fixtures tragen bewusst einen synthetischen `/Producer`; die Erkennung muss daher primär strukturell arbeiten (Ink-/FreeText-/Stamp-Annotationen vs. Textebene ohne Annotationen).

## D-048 Datensicherung nach Phase 8, KI-Transkription entfällt

- **Datum:** 2026-11-28
- **Status:** angenommen (Wunsch des Entwicklers, ändert D-038)
- **Kontext:** Die Datensicherung (3b) müsste mit jeder Phase um neue Daten erweitert werden (Lernstand, Prompts, Fehlerheft, Prüfungstermine). Die KI-Transkription (3f) sollte die Erkennung verbessern; das leisten inzwischen die digitale Seite (3a) und die Wortprüfung mit Neu-Lesen und Vorschlägen (D-044–D-047).
- **Entscheidung:** Die Datensicherung wandert unverändert in Phase 8, wenn sich das Datenmodell kaum noch ändert. 3f entfällt samt „Mit anderem Modell neu erkennen“ und zwei KI-Durchläufen; Formeln werden von Hand eingegeben (3c). Warteschlange, Kostenschutz und Datenschutz (3e) bleiben vor Phase 4, deren Aufgaben sie als erste nutzen.
- **Konsequenzen:** Bis Phase 8 gibt es keine Sicherung: Daten liegen nur in der App und gehen beim Löschen der App verloren; ein Update per SideStore/StikStore behält sie. Neue SwiftData-Schemaversionen müssen bestehende Daten weiter migrieren. Geräteprüfungen MT-3.9/3.10 heißen jetzt MT-8.7/8.8; MT-3.2 und MT-3.13 (Transkription) sind entfallen.

## D-049 Einzelne Wörter hervorheben und unterstrichene Einzelwörter erkennen
- **Datum:** 2026-11-28
- **Status:** angenommen (Wunsch des Entwicklers)
- **Kontext:** Hervorhebungen ließen sich nur über Zeile → Sheet → Wortliste anlegen, und ein einzeln unterstrichenes kurzes Wort („ist“) wurde bei Goodnotes-Seiten nicht erkannt (Mindestlänge des Strichs 1,2 Zeilenhöhen).
- **Entscheidung:** (1) In der Leiste der gewählten Zeile gibt es „Wörter markieren“: Wörter antippen, dann „Unterstreichen“ oder „Textmarker“ (gelb); „Mehr …“ öffnet das bisherige Sheet für Art, Farbe und Bedeutung. (2) Die Goodnotes-Erkennung akzeptiert kurze Striche ab 0,6 Zeilenhöhen, aber nur unter genau einem Wort, knapp unterhalb der Grundlinie, das Wort zu mindestens 80 % deckend und ohne mehr als 0,5 Zeilenhöhen Überstand; das Ergebnis ist „unsicher“.
- **Konsequenzen:** Kurze Striche unter einem Wort können in seltenen Fällen Bindestriche oder Zierstriche sein; sie bleiben als „unsicher“ markiert und lassen sich löschen. Fotos: Hervorhebungs-Bildanalyse bleibt Phase 3c/3d.

## D-050 Mehrfacherkennung: weniger Fehlalarme beim Vergleich der Durchläufe
- **Datum:** 2026-11-28
- **Status:** angenommen (Wunsch des Entwicklers: Mehrfacherkennung verschlechtert die Handschrift-Erkennung)
- **Kontext:** Der zweite Durchlauf (0,7-faches Bild) ändert nie den Text, er markiert nur Wörter als „unsicher“, die anders gelesen wurden. Da er schlechter auflöst als der erste, entstanden viele Fehlalarme: Rahmen, die sich um weniger als 40 % deckten (in beide Richtungen), anders getrennte Wörter („Boden schätze“ / „Bodenschätze“) und winzige Wörter, die im kleineren Bild verloren gehen.
- **Entscheidung:** Ein Wort gilt als stabil, wenn der zweite Durchlauf am selben Ort (≥ 50 % Überdeckung in einer Richtung) denselben Text las, auch wenn er Wörter anders trennte oder zusammenzog. Fehlt am Ort jedes Wort, wird ein Wort mit höchstens 3 Buchstaben nicht markiert. Anders gelesene Wörter bleiben markiert. Skalierung 0,7 unverändert.
- **Konsequenzen:** Nicht an der echten Datei gemessen (LocalSamples fehlt in dieser Umgebung): bitte mit `scripts/bench-recognition.sh` und der Einstellung an vergleichen (MT-3.27, MT-3.37). Der Text selbst wird durch die Mehrfacherkennung weiterhin nicht verbessert; ein echter Gewinn bräuchte, dass der zweite Durchlauf Alternativen für unsichere Wörter liefert.

## D-051 Farblegende pro Fach, Rangfolge zur Lesezeit
- **Datum:** 2026-11-29
- **Status:** angenommen (Phase 3c-1, Version 0.0.3)
- **Kontext:** Die Bedeutung einer Hervorhebung (Definition, Wichtig, Überschrift …) war nur eine Vermutung aus Farbe und Art. Schüler nutzen pro Fach feste Farben.
- **Entscheidung:** Pro Fach gibt es eine Farblegende (Farbe, Geltung Stift/Textmarker/beides, Bedeutung); die App schlägt die genutzten Farben vor, eigene lassen sich hinzufügen. Farbabgleich über den Farbabstand (ΔE76, Toleranz 20). Rangfolge **beim Lesen**, nicht gespeichert: 1. ausdrücklich gewählte Bedeutung des Nutzers (aus den Korrekturen abgeleitet), 2. Legende (nur Stift und Textmarker, nie Unterstreichung; „Überschrift“ per Stift nur bei ganzer Zeile), 3. Vermutung. `originalMarkdown` bleibt ohne Legende. Eigenes Modell `SubjectColorLegend` in SchemaV3 (leichtgewichtige Migration V2→V3, Fixture `StoreV2`). Die Position einer Hervorhebung lässt sich anpassen (`HighlightField.rect`, `newRect`); nach erneutem Erkennen wird sie über Überdeckung zugeordnet.
- **Konsequenzen:** Legende ändern wirkt sofort rückwirkend auf alle Seiten des Fachs. Bekannte Lücke: Wird eine selbst angelegte Hervorhebung auf „Offen“ zurückgesetzt, greift wieder die Legende.

## D-052 Release-Notizen wie bei SideStore
- **Datum:** 2026-11-29
- **Status:** ersetzt durch D-053 (Wunsch des Entwicklers)
- **Entscheidung:** Beta-, Nightly- und Vollversions-Releases tragen Notizen im Aufbau der SideStore-Releases: Hinweis (bei Beta und Nightly „experimentell“), „Build-Info“ (Zeit UTC, Datum, Commit, Version), „Änderungen“ (Betreffzeilen der Commits seit dem letzten Versions-Tag, ohne automatische „Source:“-Commits) und „Vollständiger Verlauf“ (Compare-Link), danach „Installieren“. Die Bausteine stehen in `scripts/common.sh` (`release_build_info`, `release_changes`, `release_full_changelog`) und werden von `beta-release.sh` und `nightly-release.sh` benutzt. Titel und .ipa-Namen bleiben (die Source verweist darauf).
- **Konsequenzen:** Die Notizen älterer Releases bleiben im alten Aufbau, bis sie bei Bedarf nachgezogen werden.

## D-053 Release-Stufen Nightly, Alpha, Beta, RC, Release

- **Datum:** 2026-11-29
- **Status:** angenommen (Vorgabe und Auswahl des Entwicklers; ersetzt D-027, D-028, D-032, D-033, D-039, D-045, D-052, die Kanäle aus D-042 und die Phasen-Tags aus D-021)
- **Kontext:** Bisher war jeder Commit mit App-Änderung eine Beta mit Version A.B.C.D, eine Vollversion nur eine Markierung. Der Entwickler will stattdessen Stufen mit klaren Voraussetzungen, Veröffentlichung nur nach seinem OK und Release-Notes für Nutzer.
- **Entscheidung:**
  - Version `MAJOR.MINOR.PATCH` = `MARKETING_VERSION`; Stufe und laufende Nummer (pro Version ab 1) nur im Tag: `v0.0.3-nightly.1`, `-alpha.N`, `-beta.N`, `-rc.N`, finales Release `v0.0.3`. Start mit 0.0.3 (neben den alten Tags `v0.0.x.y`, die bleiben).
  - Voraussetzungen: Nightly – Commit ändert App-Code, Projekt baut; Alpha – Tests der neuen/geänderten Funktionen grün; Beta – nach Alphas, alle Tests grün, keine offenen schweren Bugs; RC – seit der Beta nur Bugfixes, alle Tests grün; Release – nur nach ausdrücklichem OK, aus unverändertem RC. Fehlgeschlagener Test: kein Tag, Meldung an den Entwickler.
  - Jede Stufe (auch Nightly, Nachfrage beim Entwickler) bekommt ein GitHub Release mit der unsignierten `.ipa` (`StudyHelper-<Version>[-<stufe>.<n>].ipa`), alle außer dem finalen als Pre-release, und einen Eintrag in `distribution/source.json`. Keine `CHANGELOG.md`.
  - Source: ein App-Eintrag pro Stufe („StudyHelper“ ohne Beta-Markierung, „StudyHelper RC“, „StudyHelper Beta“, „StudyHelper Alpha“, „StudyHelper Nightly“, gleiche App-ID). Ein Release steht in seinem Eintrag und in jedem niedrigeren, dessen neueste Version (MAJOR.MINOR.PATCH) nicht höher ist (gleiche Version zählt als nicht höher). Einträge entstehen mit ihrer ersten Version. Die News nennt die neueste Version jeder Stufe.
  - Build-Nummer (`CFBundleVersion`): fortlaufend über alle Einträge der Source, beim Bau des Releases vergeben (`update-source.py --next-build`); `project.yml` bleibt bei Build 0, es gibt keine Versions-Commits. Das finale Release wird aus dem RC-Commit gebaut, mit neuer Build-Nummer.
  - Die App zeigt die Version wie den Tag: „0.0.3-alpha.2 (Build 17)“, „0.0.3 (Build 18)“, Builds aus Xcode „0.0.3 (Entwicklung)“ (`StudyHelperChannel` `dev`, `alpha.2`, `final`).
  - Release-Notes: für Nutzer, kurz, Deutsch, Abschnitte „Neu“, „Geändert“, „Behoben“; derselbe Text im GitHub Release und in der Source.
  - Ablauf: `scripts/release.sh <stufe> --notes=DATEI` bereitet alles lokal vor (Prüfungen, Tests – ab Alpha mit UI-Tests –, `.ipa`, Source-Commit, Tag) und zeigt die Notes; `scripts/release.sh push <tag>` pusht erst Tags und GitHub Releases mit `.ipa`, zuletzt die Commits mit der Source – nur nach OK des Entwicklers. `push` bricht ab, wenn die Source noch andere, nicht freigegebene Releases enthält; `scripts/release.sh discard <tag>` verwirft ein vorbereitetes Release. Das finale Release braucht zusätzlich `--confirmed` (nicht für `--dry-run`). `scripts/publish.sh` pusht nur Commits und lehnt Source-Änderungen ohne `--with-source` ab. `beta-release.sh` und `nightly-release.sh` entfallen, `bump-version.sh` kennt nur noch `--show` und `--set`.
- **Konsequenzen:** Vor dem ersten Release nach neuem Schema sind die alten Einträge „StudyHelper Beta“ (Betas 0.0.1–0.0.3) und „StudyHelper Nightly“ (rollende Nightly) noch da; neue Versionen kommen oben dazu, das rollende Release `nightly` bleibt für die alte Version bestehen. Geräteprüfungen MT-S.8–MT-S.10 angepasst.

## D-054 Mehrfacherkennung: zweite Lesung am Wort, das Wörterbuch entscheidet über die Markierung

- **Datum:** 2026-11-29
- **Status:** angenommen (Wunsch des Entwicklers: Die Mehrfacherkennung ist in vielen Punkten schlechter als die einfache Erkennung, liest aber auch Wörter richtig, die die einfache falsch liest; sie soll beides können)
- **Kontext:** Der zweite Durchlauf (0,7-fache Auflösung) änderte den Text nie, er markierte nur Wörter als „unsicher“ (D-016, D-050). Zwei Schwächen: (1) Jeder Unterschied markierte das Wort, auch wenn der zweite Durchlauf Unsinn las, nichts oder ein ganz anderes Wort am ähnlichen Ort. Durch den Status „unsicher“ umgingen diese Wörter die Rechtschreibprüfung samt Fachbegriffen und Wiederholungen (D-047); bekannte Wörter blieben markiert. (2) Die oft bessere zweite Lesung ging verloren: gemessen mit echter Vision auf den synthetischen Fixtures las der zweite Durchlauf „grüne“, „Blätter“, „tree“ richtig, wo der erste „grune“, „Blatter“, „free“ las – der Nutzer sah davon nichts.
- **Entscheidung:**
  - `RecognizedWord.secondReading` (nur gespeichert, wenn gesetzt; alte Daten bleiben lesbar): wie der zweite Durchlauf das Wort am selben Ort las, wenn er es anders las. Der **Text bleibt der des ersten Durchlaufs**; er wird nie automatisch ausgetauscht (ein Wörterbuch-Austausch würde echte Schreibfehler und Fachbegriffe überschreiben, D-047).
  - `LineMerging.markVariation`: stabil ist ein Wort bei gleichem Text am selben Ort, auch anders getrennt oder zusammengesetzt (wie bisher). Neu: ein Wort ohne Gegenstück im zweiten Durchlauf, mit einer ganz anderen Lesung (normierter Abstand > 0,5) oder nur einem Wortstück (Länge unter 60 % bzw. über 160 %) oder nur einem anderen anhängenden Symbol („Summe=“ – „Summe“) ist **kein Beleg** gegen den ersten Durchlauf und wird nicht markiert (die Sonderregel für winzige Wörter entfällt dadurch). Nur eine nahe, aber andere Lesung setzt „unsicher“ + `variesBetweenPasses` + `secondReading`.
  - `WordReview` entscheidet bei Wörtern, deren einziger Zweifel diese Abweichung ist, mit dem Wörterbuch (inklusive Fachbegriffen): beide Lesungen echte Wörter („auch“ – „Lauch“) → markiert (winzige Wörter nicht); erstes unbekannt, zweites echtes Wort → markiert, außer das erste ist durch eine Regel gedeckt (Kürzel, Fachbegriff, auf der Seite wiederholt); erstes bekannt, zweites kein Wort → **nicht markiert**; beide unbekannt → wie ein sicheres Wort geprüft (Rechtschreibung, Fachbegriffe, Wiederholung). Mit weiterem Zweifel (Zeilensicherheit, Abweichung vom reduzierten PDF; die Übereinstimmung mit dem reduzierten PDF ist kein Zweifel) oder ohne gespeicherte Lesung (ältere Daten) gilt die bisherige Regel. Bestätigt die Tinten-Lesung das Wort (D-047), verschwindet die Marke weiter.
  - Die zweite Lesung ist eine eigene Quelle der Vorschläge (`WordCandidateSource.secondPass`, Gewicht 0,8 zwischen Nachlesen = 1 und Zeilenalternativen = 0,5; in `localSuggestions` gleich nach den Fachbegriffen), steht also meist ganz oben als „→ Wort?“. Sie bleibt auch dann unter den plausiblen Vorschlägen, wenn das geschriebene Wort selbst ein echtes Wort ist (sonst fielen genau die Fälle „auch“ – „Lauch“ weg); wird eine Zeile oder ein Wort korrigiert, entfällt die zweite Lesung des geänderten Wortes.
  - Seitenwarnung umformuliert (die Zahl zählt Wörter mit zweiter Lesung, nicht Markierungen); Einstellungstext angepasst; `recognition-bench` kennt `BENCH_MULTIPASS=1`, `BENCH_SECOND_SCALE=<x>` und schreibt die zweiten Lesungen („erste → zweite“) ins Ergebnis.
- **Messung (Mac, echte Vision, synthetische Fixtures, nicht echte Handschrift):** Bei 0,7 liest der zweite Durchlauf die sauberen Fixtures gleich (keine Abweichung, Text identisch). Mit stark verkleinertem zweitem Durchlauf (`BENCH_SECOND_SCALE=0.3`) bleibt der Text in allen 67 Zeilen identisch zur einfachen Erkennung; abweichende Lesungen: „grune → grüne“, „Blatter → Blätter“, „free → tree“ (zweiter Durchlauf richtig, jetzt Vorschlag) und „Blätter → Blatter“, „grane → grune“ (zweiter Durchlauf falsch; Wort bekannt bzw. beide unbekannt, nicht als Unsinn markiert). Auf echter Handschrift nicht gemessen (`LocalSamples/` fehlt in dieser Umgebung).
- **Konsequenzen:** Die Mehrfacherkennung kann den Text nicht mehr verschlechtern (er ist immer der der einfachen Erkennung) und markiert weniger falsche Wörter; ihr Gewinn ist die zweite Lesung als Vorschlag. Offen: Messung an echter Handschrift mit `BENCH_MULTIPASS=1 scripts/bench-recognition.sh` (Text muss gleich bleiben) und `word-review-bench dump … --multipass` + `measure` (Markierungen, Vorschläge) gegen den Lauf ohne `--multipass` (MT-3.27, MT-3.37, MT-3.38). Eine Rangfolge der Vorschläge nach Zeilenalternativen des zweiten Durchlaufs oder ein dritter Durchlauf bei anderer Auflösung wären die nächsten Hebel, aber erst nach der Gerätemessung.
