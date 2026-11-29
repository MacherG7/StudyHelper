# App-Source für SideStore, AltStore und StikStore

SideStore, AltStore (Classic) und StikStore lesen dasselbe Source-Format („AltSource“, JSON). Eine Source
reicht für alle drei. Die App wird beim Installieren mit der Apple-ID des jeweiligen Geräts signiert
und von der Store-App alle 7 Tage aufgefrischt. Hintergrund: `docs/DECISIONS.md` D-024, D-034 und D-053.

| Datei | Zweck |
|---|---|
| `source.json` | Die Source. Jedes Release trägt sich hier ein (`scripts/release.sh`, D-053). |
| `icon.svg`, `icon.png` | Icon der Source und der App in der Source (1024 × 1024, Platzhalter) |

Das Repository `MacherG7/StudyHelper` ist öffentlich: Source, Icon und die `.ipa` der Releases sind ohne
Anmeldung abrufbar, wie es die Store-Apps brauchen. Die `.ipa` ist immer unsigniert (D-030).

## Neue Version in die Source

`scripts/release.sh <stufe> --notes=DATEI` (Stufe `nightly`, `alpha`, `beta`, `rc` oder `final`) baut die `.ipa` mit
der nächsten Build-Nummer, trägt sie mit Größe, Mindest-iOS, Datenschutz-Texten, Entitlements und den Release-Notes
in `source.json` ein und committet das lokal als „Source: …“. Hochgeladen wird erst nach OK des Entwicklers mit
`scripts/release.sh push <tag>`: erst Tag und GitHub Release mit der `.ipa` (`StudyHelper-<Tag ohne v>.ipa`), zuletzt
der Commit mit der Source – so zeigt die Source nie auf eine fehlende `.ipa`. Ein abgelehntes Release verwirft
`scripts/release.sh discard <tag>`.
Ablauf und Voraussetzungen der Stufen: `CLAUDE.md`, Abschnitt „Release-Prozess“.

## Ein Eintrag pro Stufe (D-053)

StikStore markiert einen ganzen App-Eintrag als Beta (`"beta": true`), nicht einzelne Versionen (D-042). Die Source
hat deshalb einen Eintrag pro Stufe, alle mit derselben App-ID `MiloG.StudyHelper1` (eine App, dieselben Daten):

| Eintrag | `beta` | `channel` |
|---|---|---|
| „StudyHelper“ | `false` | `release` |
| „StudyHelper RC“ | `true` | `rc` |
| „StudyHelper Beta“ | `true` | `beta` (ältere Source ohne `channel`) |
| „StudyHelper Alpha“ | `true` | `alpha` |
| „StudyHelper Nightly“ | `true` | `nightly` |

Ein Release steht in seinem Eintrag und in jedem niedrigeren (Release → RC → Beta → Alpha → Nightly), dessen neueste
Version (MAJOR.MINOR.PATCH) nicht höher ist: Release 0.0.4 erscheint auch unter Nightly, wenn dort 0.0.4-nightly.5
steht, Release 0.0.3 nicht. Ein Eintrag entsteht mit seiner ersten Version. Die Build-Nummer läuft über alle
Einträge weiter (`scripts/update-source.py --next-build`), damit Version und Build nie doppelt vorkommen. Die News
„Aktuelle Versionen“ nennt die neueste Version jeder Stufe.

Prüfen ohne Änderung: `scripts/update-source.py --check distribution/source.json` (läuft auch in `scripts/test.sh`).

## Source auf dem Gerät hinzufügen

Source-URL:

```
https://raw.githubusercontent.com/MacherG7/StudyHelper/main/distribution/source.json
```

- **SideStore:** Tab „Sources“ → „+“ → URL einfügen → StudyHelper installieren.
- **AltStore (Classic):** Tab „Sources“ → „+“ → URL einfügen.
- **StikStore:** Bereich für Sources/Repositories → URL hinzufügen.

Hinweise zum kostenlosen Apple-Account: höchstens 3 aktive sideloaded Apps (die Store-App zählt mit) und
10 App-IDs pro 7 Tage. Die Installation aus der Source ist eine eigene App neben der aus Xcode installierten,
wenn die Store-App die Bundle-ID anpasst; Daten werden dann nicht übernommen (MT-S.4).

## App-Icon

Das App-Icon liegt als Icon-Composer-Datei in `StudyHelper/Resources/AppIcon.icon` (in Xcode doppelklicken öffnet Icon
Composer). Hintergrund ist ein Farbverlauf, darüber die Ebenen `Buch.svg` (Gruppe „Buch“), `Zeilen.svg` und `Markierung.svg`
(Gruppe „Text“); Ebenen, Hintergrund sowie Dunkel- und Tönungs-Varianten lassen sich dort ändern. Das Source-Icon (`distribution/icon.png`) für SideStore, AltStore und StikStore ist eine eigene
Datei und wird bei Bedarf von Hand nachgezogen.
