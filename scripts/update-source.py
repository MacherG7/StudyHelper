#!/usr/bin/env python3
"""Maintains the app source for SideStore, AltStore and StikStore (distribution/source.json).

    scripts/update-source.py --ipa build/release/v0.0.3-alpha.1/StudyHelper-0.0.3-alpha.1.ipa \
        --source distribution/source.json --repo MacherG7/StudyHelper --tag v0.0.3-alpha.1 \
        --notes-file notes.md [--output OUT.json] [--date ISO] [--replace]
    scripts/update-source.py --next-build distribution/source.json
    scripts/update-source.py --describe v0.0.3-alpha.1
    scripts/update-source.py --check distribution/source.json

Stage releases (docs/DECISIONS.md D-053, CLAUDE.md "Release-Prozess"): the tag carries version and stage,
v<MAJOR.MINOR.PATCH>-<nightly|alpha|beta|rc>.<n> or v<MAJOR.MINOR.PATCH> for the final release. The .ipa of a
release is StudyHelper-<tag without v>.ipa on the GitHub release <tag>.

Update mode reads bundle ID, version, build, minimum iOS, privacy keys and entitlements straight from the .ipa
and adds a version entry (newest first) with size; the URLs point at the public repository. Format:
faq.altstore.io "Make a Source" (D-024). AltStore refuses to install an app whose bundle ID, version, build or
hash differ from the source, or whose entitlements/privacy keys are not all listed in the source.

Channels (D-053): one source with one app entry per stage, all with the same bundle ID: "StudyHelper" (release,
"beta": false), "StudyHelper RC", "StudyHelper Beta", "StudyHelper Alpha" and "StudyHelper Nightly" ("beta":
true; StikStore marks whole entries, D-042). A release goes into the entry of its stage and into every entry of a
lower stage whose newest version (MAJOR.MINOR.PATCH) is not higher than its own: a final 0.0.4 also appears under
Nightly when the newest nightly there is 0.0.4-nightly.5, a final 0.0.3 does not. Entries are created with their
first version. Build numbers run across all entries (--next-build), so version and build never repeat.
A news item "studyhelper-versionen" names the newest version of every channel.
"""
import argparse, datetime, hashlib, json, plistlib, posixpath, re, shlex, struct, sys, zipfile

# AltStore ignores these entitlements when comparing the app with the source (VerifyAppOperation).
IGNORED_ENTITLEMENTS = {"application-identifier", "com.apple.developer.team-identifier"}
# Same rule as AltStore: "NS" + name + "UsageDescription" + optional suffix.
PRIVACY_KEY = re.compile(r"^NS.+UsageDescription.*$")
CATEGORIES = {"developer", "entertainment", "games", "lifestyle", "other", "photo-video", "social", "utilities"}

FAT_MAGIC, FAT_MAGIC_64 = 0xCAFEBABE, 0xCAFEBABF
MH_MAGIC, MH_MAGIC_64 = 0xFEEDFACE, 0xFEEDFACF
LC_CODE_SIGNATURE = 0x1D
CSMAGIC_EMBEDDED_SIGNATURE = 0xFADE0CC0
CSMAGIC_EMBEDDED_ENTITLEMENTS = 0xFADE7171


class SourceError(Exception):
    pass


# --- Reading the .ipa --------------------------------------------------------------------------

def entitlements_of(binary):
    """Entitlement keys from the code signature of a (fat or thin) Mach-O; empty when unsigned."""
    if len(binary) < 8:
        raise SourceError("Programmdatei ist zu kurz für Mach-O.")
    keys = set()
    for start in _slice_offsets(binary):
        keys |= set(_slice_entitlements(binary, start))
    return keys


def _slice_offsets(data):
    magic, count = struct.unpack_from(">II", data, 0)
    if magic == FAT_MAGIC:
        return [struct.unpack_from(">iiIII", data, 8 + 20 * i)[2] for i in range(count)]
    if magic == FAT_MAGIC_64:
        return [struct.unpack_from(">iiQQII", data, 8 + 32 * i)[2] for i in range(count)]
    return [0]


def _slice_entitlements(data, start):
    magic = struct.unpack_from("<I", data, start)[0]
    if magic == MH_MAGIC_64:
        offset = start + 32
    elif magic == MH_MAGIC:
        offset = start + 28
    else:
        raise SourceError("Programmdatei ist kein Mach-O (Magic %#x)." % magic)
    ncmds = struct.unpack_from("<I", data, start + 16)[0]
    for _ in range(ncmds):
        cmd, size = struct.unpack_from("<II", data, offset)
        if cmd == LC_CODE_SIGNATURE:
            dataoff = struct.unpack_from("<I", data, offset + 8)[0]
            return _signature_entitlements(data, start + dataoff)
        if size < 8:
            raise SourceError("Beschädigter Mach-O-Ladebefehl.")
        offset += size
    return {}


def _signature_entitlements(data, base):
    magic, _length, count = struct.unpack_from(">III", data, base)
    if magic != CSMAGIC_EMBEDDED_SIGNATURE:
        return {}
    for i in range(count):
        _slot, blob_offset = struct.unpack_from(">II", data, base + 12 + 8 * i)
        blob_magic, blob_length = struct.unpack_from(">II", data, base + blob_offset)
        if blob_magic == CSMAGIC_EMBEDDED_ENTITLEMENTS:
            start = base + blob_offset + 8
            return plistlib.loads(data[start:base + blob_offset + blob_length])
    return {}


def read_ipa(path):
    """Metadata AltStore checks, read from the .ipa itself (never from project.yml)."""
    with open(path, "rb") as f:
        raw = f.read()
    with zipfile.ZipFile(path) as ipa:
        names = ipa.namelist()
        apps = sorted({n.split("/")[1] for n in names if re.match(r"^Payload/[^/]+\.app/Info\.plist$", n)})
        if len(apps) != 1:
            raise SourceError("Die .ipa muss genau eine App in Payload/ enthalten (gefunden: %d)." % len(apps))
        app_dir = "Payload/" + apps[0]
        bundles = [app_dir] + sorted(
            posixpath.dirname(n) for n in names
            if re.match(re.escape(app_dir) + r"/PlugIns/[^/]+\.appex/Info\.plist$", n))
        entitlements, privacy, main_info = set(), {}, None
        for bundle in bundles:
            info = plistlib.loads(ipa.read(bundle + "/Info.plist"))
            if bundle == app_dir:
                main_info = info
            for key, value in info.items():
                if PRIVACY_KEY.match(key):
                    privacy.setdefault(key, value)
            executable = info.get("CFBundleExecutable")
            if not executable:
                raise SourceError("%s/Info.plist hat kein CFBundleExecutable." % bundle)
            entitlements |= entitlements_of(ipa.read(bundle + "/" + executable))
    for key in ("CFBundleIdentifier", "CFBundleShortVersionString", "CFBundleVersion"):
        if not main_info.get(key):
            raise SourceError("Info.plist der App hat kein %s." % key)
    return {
        "bundleIdentifier": main_info["CFBundleIdentifier"],
        "version": main_info["CFBundleShortVersionString"],
        "buildVersion": main_info["CFBundleVersion"],
        "minOSVersion": main_info.get("MinimumOSVersion"),
        "entitlements": sorted(entitlements - IGNORED_ENTITLEMENTS),
        "privacy": dict(sorted(privacy.items())),
        "size": len(raw),
        "sha256": hashlib.sha256(raw).hexdigest(),
    }


# --- Stages, tags and names ----------------------------------------------------------------------

STAGES = ("nightly", "alpha", "beta", "rc", "release")      # lowest first
PRERELEASE_STAGES = STAGES[:-1]
TAG_PATTERN = re.compile(r"^v(\d+\.\d+\.\d+)(?:-(nightly|alpha|beta|rc)\.([1-9]\d*))?$")
STAGE_LABELS = {"nightly": "Nightly", "alpha": "Alpha", "beta": "Beta", "rc": "RC", "release": "Release"}
ENTRY_NAMES = {"release": "StudyHelper", "rc": "StudyHelper RC", "beta": "StudyHelper Beta",
               "alpha": "StudyHelper Alpha", "nightly": "StudyHelper Nightly"}
SUBTITLES = {"release": "Lernstoff digitalisieren und lernen",
             "rc": "Release-Kandidat: nur noch Fehlerkorrekturen",
             "beta": "Vorabversion ohne bekannte schwere Fehler",
             "alpha": "Neue Funktionen, getestet, noch nicht fertig",
             "nightly": "Ungetesteter Stand zum Ausprobieren"}
# Closing paragraph of an entry's description (replaces the one that names the minimum iOS).
CLOSING = {"release": "Benötigt iOS %s oder neuer.",
           "rc": "Release-Kandidat, benötigt iOS %s oder neuer.",
           "beta": "Beta-Version, benötigt iOS %s oder neuer.",
           "alpha": "Alpha-Version: neue Funktionen, getestet, aber noch nicht fertig. Benötigt iOS %s oder neuer.",
           "nightly": "Ungetesteter Zwischenstand, kann Fehler enthalten. Benötigt iOS %s oder neuer."}
NEWS_ID = "studyhelper-versionen"


def parse_tag(tag):
    """(version, stage, number) of a release tag; stage "release" and number None for the final release."""
    match = TAG_PATTERN.match(tag or "")
    if not match:
        raise SourceError("Tag muss vA.B.C oder vA.B.C-<nightly|alpha|beta|rc>.<n> sein: %r" % tag)
    version, stage, number = match.groups()
    return version, stage or "release", int(number) if number else None


def asset_name(tag):
    parse_tag(tag)
    return "StudyHelper-%s.ipa" % tag[1:]


def display_name(tag):
    """Release name as on GitHub: "0.0.3 Alpha 2", "0.0.3 RC 1", "0.0.3" (final)."""
    version, stage, number = parse_tag(tag)
    return version if stage == "release" else "%s %s %d" % (version, STAGE_LABELS[stage], number)


def version_key(version):
    try:
        return tuple(int(part) for part in str(version).split("."))
    except ValueError:
        raise SourceError("Version ist nicht MAJOR.MINOR.PATCH: %r" % version)


def tag_of(entry):
    """Release tag a version entry downloads from (its downloadURL), or None."""
    match = re.search(r"/releases/download/([^/]+)/[^/]+$", entry.get("downloadURL", ""))
    return match.group(1) if match else None


def version_name(entry):
    tag = tag_of(entry)
    if tag and TAG_PATTERN.match(tag):
        return display_name(tag)
    return "%s (%s)" % (entry.get("version"), entry.get("buildVersion"))   # releases before D-053


# --- Updating the source -----------------------------------------------------------------------

def urls(repo):
    if not re.match(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", repo):
        raise SourceError("Repository muss die Form Besitzer/Name haben: %r" % repo)
    raw = "https://raw.githubusercontent.com/%s/main/distribution" % repo
    return {
        "source": raw + "/source.json",
        "icon": raw + "/icon.png",
        "website": "https://github.com/" + repo,
        "download": "https://github.com/%s/releases/download/{tag}/{asset}" % repo,
    }


def channel_of(app):
    """Stage of an app entry; entries from before D-053 have no "channel" (then "beta" decides)."""
    return app.get("channel") or ("beta" if app.get("beta") else "release")


def entry(source, bundle_id, stage):
    return next((a for a in source.get("apps", [])
                 if a.get("bundleIdentifier") == bundle_id and channel_of(a) == stage), None)


def _new_entry(source, bundle_id, stage):
    """App entry for `stage`, copied from another entry of the app; inserted so that higher stages come first."""
    apps = source.setdefault("apps", [])
    model = next((a for a in apps if a.get("bundleIdentifier") == bundle_id), None)
    if model is None:
        raise SourceError("Bundle-ID %s der .ipa steht nicht in der Source." % bundle_id)
    app = {k: v for k, v in model.items()
           if k not in ("versions", "name", "subtitle", "beta", "channel", "version", "versionDate",
                        "versionDescription", "downloadURL", "size")}
    app["name"] = ENTRY_NAMES[stage]
    app["beta"] = stage != "release"
    app["channel"] = stage
    app["versions"] = []
    rank = STAGES.index(stage)
    position = next((i for i, a in enumerate(apps)
                     if a.get("bundleIdentifier") == bundle_id and STAGES.index(channel_of(a)) < rank), len(apps))
    apps.insert(position, app)
    return app


def _label_entry(app, stage, min_os):
    """Stage-specific subtitle, "channel" and closing line of the description (entries copied from another stage
    or from before D-053 would otherwise describe themselves as beta)."""
    app["channel"] = stage
    app["subtitle"] = SUBTITLES[stage]
    major = (min_os or "18").split(".")[0]
    paragraphs = [p for p in str(app.get("localizedDescription", "")).split("\n\n") if p.strip()]
    if paragraphs and "benötigt ios" in paragraphs[-1].lower():
        paragraphs.pop()
    app["localizedDescription"] = "\n\n".join(paragraphs + [CLOSING[stage] % major])


def _insert(app, version_entry, replace):
    versions = app.setdefault("versions", [])
    key = (version_entry["version"], version_entry["buildVersion"])
    same = [v for v in versions if (v.get("version"), v.get("buildVersion")) == key]
    if same and not replace:
        raise SourceError(
            "Version %s (%s) steht schon in „%s“. Build-Nummer mit --next-build vergeben (oder --replace)."
            % (key + (app.get("name"),)))
    versions[:] = [v for v in versions if v not in same]
    versions.insert(0, dict(version_entry))
    # Legacy fields mirrored from the newest version for older SideStore/AltStore releases.
    app["version"] = version_entry["version"]
    app["versionDate"] = version_entry["date"]
    app["versionDescription"] = version_entry["localizedDescription"]
    app["downloadURL"] = version_entry["downloadURL"]
    app["size"] = version_entry["size"]


def targets_for(source, bundle_id, version, stage):
    """Stages whose entry gets the release: its own, and every lower one whose newest version is not higher."""
    targets = [stage]
    for lower in STAGES[:STAGES.index(stage)]:
        app = entry(source, bundle_id, lower)
        newest = (app or {}).get("versions") or []
        if not newest or version_key(version) >= version_key(newest[0].get("version")):
            targets.append(lower)
    return targets


def add_version(source, meta, repo, tag, notes, date, replace=False):
    """Adds the release `tag` (.ipa metadata `meta`) to its channels; returns their stages. Mutates `source`."""
    version, stage, _ = parse_tag(tag)
    if meta["version"] != version:
        raise SourceError("Die .ipa hat Version %s, der Tag %s gehört zu %s." % (meta["version"], tag, version))
    links = urls(repo)
    bundle_id = meta["bundleIdentifier"]
    if not any(a.get("bundleIdentifier") == bundle_id for a in source.get("apps", [])):
        raise SourceError("Bundle-ID %s der .ipa steht nicht in der Source." % bundle_id)
    version_entry = {
        "version": meta["version"],
        "buildVersion": meta["buildVersion"],
        "date": date,
        "localizedDescription": notes,
        "downloadURL": links["download"].format(tag=tag, asset=asset_name(tag)),
        "size": meta["size"],
        # No "sha256": it is optional in the AltSource format, and StikStore rejected the matching hash
        # ("doesn't match the checksum its source published") although file and source agreed (D-035).
    }
    if meta.get("minOSVersion"):
        version_entry["minOSVersion"] = meta["minOSVersion"]
    stages = targets_for(source, bundle_id, version, stage)
    for target in stages:
        app = entry(source, bundle_id, target) or _new_entry(source, bundle_id, target)
        _label_entry(app, target, meta.get("minOSVersion"))
        _insert(app, version_entry, replace)
        app["appPermissions"] = {"entitlements": meta["entitlements"], "privacy": meta["privacy"]}
        app["iconURL"] = links["icon"]
    update_news(source, bundle_id, date)
    source["sourceURL"] = links["source"]
    source["iconURL"] = links["icon"]
    source["website"] = links["website"]
    return stages


def remove_tag(source, tag):
    """Removes every version of release `tag` (a prepared release that is discarded); entries that become empty
    and were created for the stage scheme disappear. Returns the number of removed versions."""
    parse_tag(tag)
    removed = 0
    for app in list(source.get("apps", [])):
        versions = app.get("versions", [])
        keep = [v for v in versions if tag_of(v) != tag]
        removed += len(versions) - len(keep)
        if len(keep) == len(versions):
            continue
        app["versions"] = keep
        if keep:
            newest = keep[0]
            app["version"] = newest["version"]
            app["versionDate"] = newest["date"]
            app["versionDescription"] = newest.get("localizedDescription", "")
            app["downloadURL"] = newest["downloadURL"]
            app["size"] = newest["size"]
        elif sum(a.get("bundleIdentifier") == app.get("bundleIdentifier") for a in source["apps"]) > 1:
            source["apps"].remove(app)
    if removed:
        bundles = {a.get("bundleIdentifier") for a in source.get("apps", [])}
        news = [n for n in source.get("news", []) if n.get("identifier") == NEWS_ID]
        for bundle_id in bundles:
            update_news(source, bundle_id, news[0]["date"] if news else "")
    return removed


def new_tags(old, new):
    """Release tags that versions in `new` download from but no version in `old` does (sorted)."""
    def tags(source):
        return {tag_of(v) for a in source.get("apps", []) for v in a.get("versions", []) if tag_of(v)}
    return sorted(tags(new) - tags(old))


def next_build(source):
    """Next build number: one above every build in the source (all entries), at least 1."""
    builds = [int(v["buildVersion"]) for a in source.get("apps", []) for v in a.get("versions", [])
              if str(v.get("buildVersion", "")).isdigit()]
    return max(builds, default=0) + 1


def update_news(source, bundle_id, date):
    """News item naming the newest version of every channel (D-053)."""
    apps = [a for a in source.get("apps", []) if a.get("bundleIdentifier") == bundle_id]
    if not any(a.get("versions") for a in apps):
        return
    parts = []
    for stage in reversed(STAGES):
        app = entry(source, bundle_id, stage)
        newest = (app or {}).get("versions") or []
        parts.append("%s: %s" % (STAGE_LABELS[stage], version_name(newest[0]) if newest else "noch keine"))
    item = {
        "title": "Aktuelle Versionen", "identifier": NEWS_ID, "caption": " · ".join(parts), "date": date,
        "tintColor": apps[0].get("tintColor", "#2F64E0"), "appID": bundle_id, "notify": False,
    }
    news = [n for n in source.get("news", []) if n.get("identifier") != NEWS_ID]
    source["news"] = [item] + news


def check(source):
    """Problems that would make SideStore/AltStore/StikStore reject or misread the source."""
    problems = []
    if not isinstance(source, dict):
        return ["Die Source muss ein JSON-Objekt sein."]
    if not source.get("name"):
        problems.append("Source: name fehlt.")
    apps = source.get("apps")
    if not isinstance(apps, list):
        return problems + ["Source: apps fehlt oder ist keine Liste."]
    ids = [a.get("bundleIdentifier") for a in apps]
    # One bundle ID appears once per stage (StikStore marks entries, D-042, D-053).
    channels = [(a.get("bundleIdentifier"), channel_of(a)) for a in apps]
    if len(channels) != len(set(channels)):
        problems.append("Source: Bundle-IDs sind nicht eindeutig (je ID höchstens ein Eintrag pro Stufe).")
    for app in apps:
        label = "App %s" % app.get("bundleIdentifier", "?")
        for key in ("name", "bundleIdentifier", "developerName", "localizedDescription", "iconURL"):
            if not app.get(key):
                problems.append("%s: %s fehlt." % (label, key))
        if channel_of(app) not in STAGES:
            problems.append("%s: unbekannte Stufe %r." % (label, app.get("channel")))
        if "beta" in app and not isinstance(app["beta"], bool):
            problems.append("%s: beta muss true oder false sein." % label)
        elif channel_of(app) in STAGES and bool(app.get("beta")) != (channel_of(app) != "release"):
            problems.append("%s: „%s“ muss beta %s haben." % (
                label, app.get("name"), "false" if channel_of(app) == "release" else "true"))
        perms = app.get("appPermissions")
        if not isinstance(perms, dict) or not isinstance(perms.get("entitlements"), list) \
                or not isinstance(perms.get("privacy"), dict):
            problems.append("%s: appPermissions braucht entitlements (Liste) und privacy (Objekt)." % label)
        if app.get("category") and app["category"] not in CATEGORIES:
            problems.append("%s: unbekannte category %r." % (label, app["category"]))
        versions = app.get("versions")
        if not isinstance(versions, list):
            problems.append("%s: versions fehlt oder ist keine Liste." % label)
            continue
        seen = set()
        for v in versions:
            key = (v.get("version"), v.get("buildVersion"))
            if key in seen:
                problems.append("%s: Version %s (%s) doppelt." % (label, *key))
            seen.add(key)
            for field in ("version", "buildVersion", "date", "downloadURL"):
                if not v.get(field):
                    problems.append("%s: Version %s ohne %s." % (label, key[0], field))
            if not isinstance(v.get("size"), int) or v["size"] <= 0:
                problems.append("%s: Version %s ohne gültige size." % (label, key[0]))
            if not str(v.get("downloadURL", "")).startswith("https://"):
                problems.append("%s: downloadURL von %s muss https sein." % (label, key[0]))
    for ident in source.get("featuredApps", []):
        if ident not in ids:
            problems.append("featuredApps: %s ist keine App der Source." % ident)
    return problems


def load(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def save(source, path):
    with open(path, "w", encoding="utf-8") as f:
        json.dump(source, f, ensure_ascii=False, indent=2)
        f.write("\n")


def describe(tag):
    """Shell assignments for scripts/release.sh: TITLE, ASSET, PRERELEASE (1 or 0), STAGE."""
    _, stage, _ = parse_tag(tag)
    return [("TITLE", "StudyHelper " + display_name(tag)), ("ASSET", asset_name(tag)),
            ("PRERELEASE", "0" if stage == "release" else "1"), ("STAGE", stage)]


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", metavar="SOURCE", help="nur prüfen, nichts ändern")
    parser.add_argument("--next-build", metavar="SOURCE", help="nächste freie Build-Nummer ausgeben")
    parser.add_argument("--describe", metavar="TAG", help="Titel, .ipa-Name und Pre-release-Markierung ausgeben")
    parser.add_argument("--new-tags", nargs=2, metavar=("OLD", "NEW"),
                        help="Release-Tags, die NEW gegenüber OLD neu referenziert, ausgeben")
    parser.add_argument("--remove-tag", metavar="TAG", help="alle Versionen dieses Releases aus --source entfernen")
    parser.add_argument("--ipa")
    parser.add_argument("--source")
    parser.add_argument("--tag", help="Release-Tag, z. B. v0.0.3-alpha.1")
    parser.add_argument("--output", help="Ziel (Standard: --source überschreiben)")
    parser.add_argument("--repo", help="öffentliches Repository Besitzer/Name")
    parser.add_argument("--notes", default="", help="Release-Notes (Markdown)")
    parser.add_argument("--notes-file", help="Release-Notes aus Datei")
    parser.add_argument("--date", help="Datum ISO 8601 (Standard: jetzt, UTC)")
    parser.add_argument("--replace", action="store_true", help="gleiche Version/Build ersetzen")
    args = parser.parse_args(argv)

    try:
        if args.check:
            problems = check(load(args.check))
            for p in problems:
                print("Fehler: " + p, file=sys.stderr)
            if not problems:
                print("Source in Ordnung: %s" % args.check, file=sys.stderr)
            return 1 if problems else 0
        if args.next_build:
            print(next_build(load(args.next_build)))
            return 0
        if args.new_tags:
            for tag in new_tags(load(args.new_tags[0]), load(args.new_tags[1])):
                print(tag)
            return 0
        if args.remove_tag:
            if not args.source:
                parser.error("--remove-tag braucht --source.")
            source = load(args.source)
            removed = remove_tag(source, args.remove_tag)
            problems = check(source)
            if problems:
                raise SourceError("Source nach dem Entfernen ungültig: " + " ".join(problems))
            save(source, args.output or args.source)
            print("%d Version(en) von %s entfernt." % (removed, args.remove_tag), file=sys.stderr)
            return 0
        if args.describe:
            for key, value in describe(args.describe):
                print("%s=%s" % (key, shlex.quote(value)))
            return 0

        if not (args.ipa and args.source and args.repo and args.tag):
            parser.error("--ipa, --source, --repo und --tag sind nötig (oder --check, --next-build, --describe).")
        notes = args.notes
        if args.notes_file:
            with open(args.notes_file, encoding="utf-8") as f:
                notes = f.read()
        notes = notes.strip()
        if not notes:
            raise SourceError("Release-Notes fehlen (--notes oder --notes-file).")
        source = load(args.source)
        meta = read_ipa(args.ipa)
        date = args.date or datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        stages = add_version(source, meta, args.repo, args.tag, notes, date, args.replace)
        problems = check(source)
        if problems:
            raise SourceError("Source nach dem Update ungültig: " + " ".join(problems))
        save(source, args.output or args.source)
        print("%s: Version %s (Build %s), %d Bytes, in %s. Entitlements: %s, Datenschutz: %s" % (
            args.tag, meta["version"], meta["buildVersion"], meta["size"],
            ", ".join(ENTRY_NAMES[s] for s in stages),
            ", ".join(meta["entitlements"]) or "keine", ", ".join(meta["privacy"]) or "keine"), file=sys.stderr)
        for key, value in describe(args.tag):
            print("%s=%s" % (key, shlex.quote(value)))
        return 0
    except (SourceError, OSError, ValueError, KeyError, zipfile.BadZipFile, struct.error) as error:
        print("Fehler: %s" % error, file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
