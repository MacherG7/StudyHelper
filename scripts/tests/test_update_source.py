"""Tests for scripts/update-source.py (run: python3 -m unittest discover -s scripts/tests)."""
import hashlib, importlib.util, io, json, os, plistlib, struct, tempfile, unittest, zipfile
from contextlib import redirect_stderr, redirect_stdout

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
_spec = importlib.util.spec_from_file_location("update_source", os.path.join(ROOT, "scripts", "update-source.py"))
us = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(us)

REPO = "MacherG7/StudyHelper"
BUNDLE_ID = "MiloG.StudyHelper1"


def macho(entitlements=None, cputype=0x0100000C):
    """Minimal thin 64-bit Mach-O; with a code signature carrying `entitlements` if given."""
    other_cmd = struct.pack("<II", 0x2, 24) + bytes(16)   # unrelated load command first
    if entitlements is None:
        header = struct.pack("<IiiIIIII", us.MH_MAGIC_64, cputype, 0, 2, 1, len(other_cmd), 0, 0)
        return header + other_cmd
    ent = plistlib.dumps(entitlements)
    blob = struct.pack(">II", us.CSMAGIC_EMBEDDED_ENTITLEMENTS, 8 + len(ent)) + ent
    code_dir = struct.pack(">II", 0xFADE0C02, 8)          # placeholder blob before the entitlements
    first = 12 + 8 * 2
    superblob = struct.pack(">III", us.CSMAGIC_EMBEDDED_SIGNATURE, first + len(code_dir) + len(blob), 2) \
        + struct.pack(">II", 0, first) + struct.pack(">II", 5, first + len(code_dir)) + code_dir + blob
    sig_cmd_size = 16
    dataoff = 32 + len(other_cmd) + sig_cmd_size
    sig_cmd = struct.pack("<IIII", us.LC_CODE_SIGNATURE, sig_cmd_size, dataoff, len(superblob))
    header = struct.pack("<IiiIIIII", us.MH_MAGIC_64, cputype, 0, 2, 2, len(other_cmd) + sig_cmd_size, 0, 0)
    return header + other_cmd + sig_cmd + superblob


def fat(*slices):
    offset = 0x4000
    arches, body = b"", b""
    for i, data in enumerate(slices):
        start = offset + len(body)
        arches += struct.pack(">iiIII", 0x0100000C, i, start, len(data), 14)
        body += data + bytes((-len(data)) % 0x4000)
    head = struct.pack(">II", us.FAT_MAGIC, len(slices)) + arches
    return head + bytes(offset - len(head)) + body


def make_ipa(directory, version="0.1.0", build="1", entitlements=None, bundle_id=BUNDLE_ID, extra_info=None,
             extension=None):
    info = {
        "CFBundleIdentifier": bundle_id,
        "CFBundleShortVersionString": version,
        "CFBundleVersion": build,
        "CFBundleExecutable": "StudyHelper",
        "MinimumOSVersion": "18.0",
        "NSCameraUsageDescription": "Kamera für Lernstoff",
    }
    info.update(extra_info or {})
    path = os.path.join(directory, "StudyHelper-%s-%s.ipa" % (version, build))
    with zipfile.ZipFile(path, "w") as z:
        z.writestr("Payload/StudyHelper.app/Info.plist", plistlib.dumps(info, fmt=plistlib.FMT_BINARY))
        z.writestr("Payload/StudyHelper.app/StudyHelper", macho(entitlements))
        if extension:
            ext_info, ext_entitlements = extension
            z.writestr("Payload/StudyHelper.app/PlugIns/Share.appex/Info.plist", plistlib.dumps(ext_info))
            z.writestr("Payload/StudyHelper.app/PlugIns/Share.appex/Share", macho(ext_entitlements))
    return path


def template():
    """The real source without its published versions (it is the live source, D-034)."""
    with open(os.path.join(ROOT, "distribution", "source.json"), encoding="utf-8") as f:
        source = json.load(f)
    for app in source.get("apps", []):
        app["versions"] = []
    return source


class EntitlementTests(unittest.TestCase):
    def test_unsigned_binary_has_no_entitlements(self):
        """Unsignierte Programmdatei: keine Entitlements"""
        self.assertEqual(us.entitlements_of(macho()), set())

    def test_reads_entitlements_from_signature(self):
        """Entitlements aus der Code-Signatur lesen"""
        keys = us.entitlements_of(macho({"get-task-allow": True, "application-identifier": "T.x"}))
        self.assertEqual(keys, {"get-task-allow", "application-identifier"})

    def test_fat_binary_merges_slices(self):
        """Universal-Binary: Entitlements aller Slices"""
        data = fat(macho({"a": True}), macho({"b": True}))
        self.assertEqual(us.entitlements_of(data), {"a", "b"})

    def test_rejects_non_macho(self):
        """Keine Mach-O-Datei wird abgelehnt"""
        with self.assertRaises(us.SourceError):
            us.entitlements_of(b"#!/bin/sh\necho hi\n")


class UpdateTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = self.tmp.name

    def tearDown(self):
        self.tmp.cleanup()

    def test_adds_version_with_metadata_from_ipa(self):
        """Neue Version mit Daten aus der .ipa, Größe und Download aus dem Release des Tags"""
        ipa = make_ipa(self.dir, entitlements={"application-identifier": "T.MiloG.StudyHelper1",
                                               "com.apple.developer.team-identifier": "T",
                                               "get-task-allow": True, "keychain-access-groups": ["T.*"]})
        meta = us.read_ipa(ipa)
        source = template()
        stages = us.add_version(source, meta, REPO, "v0.1.0-beta.1", "### Neu\n- Absätze", "2026-11-24T12:00:00Z")
        self.assertEqual(stages, ["beta", "nightly", "alpha"])
        app = us.entry(source, BUNDLE_ID, "beta")
        newest = app["versions"][0]
        with open(ipa, "rb") as f:
            raw = f.read()
        self.assertEqual(newest["version"], "0.1.0")
        self.assertEqual(newest["buildVersion"], "1")
        self.assertEqual(newest["size"], len(raw))
        self.assertNotIn("sha256", newest)  # optional; StikStore rejected it (D-035)
        self.assertEqual(newest["minOSVersion"], "18.0")
        self.assertEqual(newest["downloadURL"],
                         "https://github.com/%s/releases/download/v0.1.0-beta.1/StudyHelper-0.1.0-beta.1.ipa" % REPO)
        # AltStore ignores only application-identifier and the team identifier.
        self.assertEqual(app["appPermissions"]["entitlements"], ["get-task-allow", "keychain-access-groups"])
        self.assertEqual(app["appPermissions"]["privacy"], {"NSCameraUsageDescription": "Kamera für Lernstoff"})
        self.assertEqual(app["downloadURL"], newest["downloadURL"])
        self.assertEqual(app["versionDate"], "2026-11-24T12:00:00Z")
        self.assertEqual(source["sourceURL"], "https://raw.githubusercontent.com/%s/main/distribution/source.json" % REPO)
        self.assertEqual(us.check(source), [])

    def test_newest_version_first(self):
        """Neueste Version steht vorn"""
        source = template()
        us.add_version(source, us.read_ipa(make_ipa(self.dir, build="1")), REPO, "v0.1.0-alpha.1", "a",
                       "2026-11-24T12:00:00Z")
        us.add_version(source, us.read_ipa(make_ipa(self.dir, build="2")), REPO, "v0.1.0-alpha.2", "b",
                       "2026-11-25T12:00:00Z")
        alpha = us.entry(source, BUNDLE_ID, "alpha")
        self.assertEqual([v["buildVersion"] for v in alpha["versions"]], ["2", "1"])
        self.assertEqual(alpha["versionDescription"], "b")

    def test_duplicate_version_rejected_unless_replace(self):
        """Gleiche Version und Build nur mit --replace"""
        source = template()
        meta = us.read_ipa(make_ipa(self.dir))
        us.add_version(source, meta, REPO, "v0.1.0-alpha.1", "a", "2026-11-24T12:00:00Z")
        with self.assertRaises(us.SourceError):
            us.add_version(source, meta, REPO, "v0.1.0-alpha.2", "b", "2026-11-24T13:00:00Z")
        us.add_version(source, meta, REPO, "v0.1.0-alpha.1", "b", "2026-11-24T13:00:00Z", replace=True)
        alpha = us.entry(source, BUNDLE_ID, "alpha")
        self.assertEqual(len(alpha["versions"]), 1)
        self.assertEqual(alpha["versions"][0]["localizedDescription"], "b")

    def test_tag_must_match_ipa_version(self):
        """Tag und Version der .ipa müssen zusammenpassen"""
        meta = us.read_ipa(make_ipa(self.dir, version="0.1.0"))
        with self.assertRaises(us.SourceError):
            us.add_version(template(), meta, REPO, "v0.2.0-alpha.1", "a", "2026-11-24T12:00:00Z")

    def test_unknown_bundle_id_rejected(self):
        """Fremde Bundle-ID wird abgelehnt"""
        meta = us.read_ipa(make_ipa(self.dir, bundle_id="MiloG.Other"))
        with self.assertRaises(us.SourceError):
            us.add_version(template(), meta, REPO, "v0.1.0-alpha.1", "a", "2026-11-24T12:00:00Z")

    def test_extension_permissions_included(self):
        """Berechtigungen von App-Erweiterungen kommen mit"""
        ext_info = {"CFBundleExecutable": "Share", "CFBundleIdentifier": BUNDLE_ID + ".Share",
                    "NSMicrophoneUsageDescription": "Mikrofon"}
        meta = us.read_ipa(make_ipa(self.dir, extension=(ext_info, {"com.apple.security.application-groups": []})))
        self.assertEqual(meta["entitlements"], ["com.apple.security.application-groups"])
        self.assertEqual(set(meta["privacy"]), {"NSCameraUsageDescription", "NSMicrophoneUsageDescription"})
        self.assertEqual(meta["bundleIdentifier"], BUNDLE_ID)

    def test_invalid_repo_rejected(self):
        """Repository muss Besitzer/Name sein"""
        with self.assertRaises(us.SourceError):
            us.add_version(template(), us.read_ipa(make_ipa(self.dir)), "https://evil/x", "v0.1.0-alpha.1", "a", "d")

    def test_main_writes_output_and_shell_assignments(self):
        """Kommandozeile: schreibt Source und Shell-Variablen, Notes aus Datei"""
        ipa = make_ipa(self.dir, version="0.2.0", build="7")
        src = os.path.join(self.dir, "source.json")
        us.save(template(), src)
        notes = os.path.join(self.dir, "notes.md")
        with open(notes, "w", encoding="utf-8") as f:
            f.write("### Behoben\n- Text mit 'Quote'\n")
        out = os.path.join(self.dir, "out.json")
        stdout, stderr = io.StringIO(), io.StringIO()
        with redirect_stdout(stdout), redirect_stderr(stderr):
            code = us.main(["--ipa", ipa, "--source", src, "--output", out, "--repo", REPO,
                            "--tag", "v0.2.0-rc.3", "--notes-file", notes])
        self.assertEqual(code, 0, stderr.getvalue())
        self.assertIn("TITLE='StudyHelper 0.2.0 RC 3'", stdout.getvalue())
        self.assertIn("ASSET=StudyHelper-0.2.0-rc.3.ipa", stdout.getvalue())
        self.assertIn("PRERELEASE=1", stdout.getvalue())
        self.assertEqual(us.entry(us.load(src), BUNDLE_ID, "rc"), None)   # input untouched
        rc = us.entry(us.load(out), BUNDLE_ID, "rc")
        self.assertEqual(rc["versions"][0]["localizedDescription"], "### Behoben\n- Text mit 'Quote'")

    def test_main_requires_notes(self):
        """Ohne Release-Notes kein Eintrag"""
        ipa = make_ipa(self.dir)
        src = os.path.join(self.dir, "source.json")
        us.save(template(), src)
        stderr = io.StringIO()
        with redirect_stderr(stderr), redirect_stdout(io.StringIO()):
            code = us.main(["--ipa", ipa, "--source", src, "--repo", REPO, "--tag", "v0.1.0-alpha.1"])
        self.assertEqual(code, 1)
        self.assertIn("Release-Notes", stderr.getvalue())

    def test_main_reports_errors_without_traceback(self):
        """Kaputte .ipa: Fehlermeldung statt Absturz"""
        bad = os.path.join(self.dir, "bad.ipa")
        with open(bad, "wb") as f:
            f.write(b"kein zip")
        src = os.path.join(self.dir, "source.json")
        us.save(template(), src)
        stderr = io.StringIO()
        with redirect_stderr(stderr), redirect_stdout(io.StringIO()):
            code = us.main(["--ipa", bad, "--source", src, "--repo", REPO, "--tag", "v0.1.0-alpha.1", "--notes", "x"])
        self.assertEqual(code, 1)
        self.assertIn("Fehler:", stderr.getvalue())


class TagTests(unittest.TestCase):
    def test_parse_tags(self):
        """Tags: vA.B.C mit Stufe und Nummer, das finale Release ohne"""
        self.assertEqual(us.parse_tag("v1.2.0-nightly.7"), ("1.2.0", "nightly", 7))
        self.assertEqual(us.parse_tag("v1.2.0-rc.1"), ("1.2.0", "rc", 1))
        self.assertEqual(us.parse_tag("v1.2.0"), ("1.2.0", "release", None))
        for bad in ("v1.2.0.3", "1.2.0", "v1.2.0-gamma.1", "v1.2.0-alpha.0", "v1.2.0-alpha", "nightly"):
            with self.assertRaises(us.SourceError, msg=bad):
                us.parse_tag(bad)

    def test_names(self):
        """Titel und .ipa-Name aus dem Tag"""
        self.assertEqual(us.display_name("v0.0.3-alpha.2"), "0.0.3 Alpha 2")
        self.assertEqual(us.display_name("v0.0.3-rc.1"), "0.0.3 RC 1")
        self.assertEqual(us.display_name("v1.0.0"), "1.0.0")
        self.assertEqual(us.asset_name("v0.0.3-nightly.4"), "StudyHelper-0.0.3-nightly.4.ipa")
        self.assertEqual(dict(us.describe("v1.0.0"))["PRERELEASE"], "0")
        self.assertEqual(dict(us.describe("v1.0.0-beta.2"))["PRERELEASE"], "1")

    def test_next_build_runs_across_entries(self):
        """Build-Nummer: eins über der höchsten in allen Einträgen"""
        source = template()
        self.assertEqual(us.next_build(source), 1)
        us.entry(source, BUNDLE_ID, "beta")["versions"] = [{"version": "0.0.2", "buildVersion": "16"}]
        us.entry(source, BUNDLE_ID, "nightly")["versions"] = [{"version": "0.0.3", "buildVersion": "3"}]
        self.assertEqual(us.next_build(source), 17)


class ChannelTests(unittest.TestCase):
    """One entry per stage; a release also goes into lower stages unless they are ahead (D-053)."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = self.tmp.name
        self.build = 0

    def tearDown(self):
        self.tmp.cleanup()

    def add(self, source, tag, date="2026-11-26T12:00:00Z"):
        self.build += 1
        version = us.parse_tag(tag)[0]
        meta = us.read_ipa(make_ipa(self.dir, version=version, build=str(self.build)))
        return us.add_version(source, meta, REPO, tag, "Notes %s" % tag, date)

    def tags(self, source, stage):
        app = us.entry(source, BUNDLE_ID, stage)
        return [us.tag_of(v) for v in app["versions"]] if app else None

    def test_template_has_legacy_beta_and_nightly(self):
        """Die bisherige Source hat Beta- und Nightly-Eintrag, beide mit Beta-Markierung"""
        source = template()
        self.assertEqual(us.entry(source, BUNDLE_ID, "beta")["name"], "StudyHelper Beta")
        self.assertTrue(us.entry(source, BUNDLE_ID, "beta")["beta"])
        self.assertEqual(us.entry(source, BUNDLE_ID, "nightly")["name"], "StudyHelper Nightly")
        self.assertIsNone(us.entry(source, BUNDLE_ID, "release"))

    def test_nightly_only_in_nightly(self):
        """Eine Nightly landet nur im Nightly-Eintrag"""
        source = template()
        self.assertEqual(self.add(source, "v0.0.3-nightly.1"), ["nightly"])
        self.assertEqual(self.tags(source, "nightly"), ["v0.0.3-nightly.1"])
        self.assertEqual(self.tags(source, "beta"), [])
        self.assertIsNone(us.entry(source, BUNDLE_ID, "alpha"))

    def test_release_flows_down_to_every_stage(self):
        """Ein Release steht in allen Einträgen; fehlende werden angelegt, höhere Stufen stehen vorn"""
        source = template()
        self.add(source, "v0.0.3-nightly.1")
        self.assertEqual(self.add(source, "v0.0.3"), ["release", "nightly", "alpha", "beta", "rc"])
        for stage in us.STAGES:
            self.assertEqual(self.tags(source, stage)[0], "v0.0.3", stage)
        release = us.entry(source, BUNDLE_ID, "release")
        self.assertEqual(release["name"], "StudyHelper")
        self.assertIs(release["beta"], False)
        self.assertEqual(us.entry(source, BUNDLE_ID, "rc")["name"], "StudyHelper RC")
        self.assertIs(us.entry(source, BUNDLE_ID, "alpha")["beta"], True)
        order = [us.channel_of(a) for a in source["apps"]]
        self.assertEqual(order, ["release", "rc", "beta", "alpha", "nightly"])
        self.assertEqual(us.check(source), [])

    def test_lower_stage_ahead_is_skipped(self):
        """Ist eine niedrigere Stufe schon bei einer höheren Version, kommt das ältere Release dort nicht hinein"""
        source = template()
        self.add(source, "v0.0.4-nightly.2")
        self.add(source, "v0.0.4-alpha.1")
        self.assertEqual(self.add(source, "v0.0.3"), ["release", "beta", "rc"])
        self.assertEqual(self.tags(source, "nightly")[0], "v0.0.4-alpha.1")
        self.assertEqual(self.tags(source, "alpha"), ["v0.0.4-alpha.1"])

    def test_same_version_counts_as_not_lower(self):
        """Gleiche Version zählt: Release 0.0.4 kommt in Nightly, auch wenn dort 0.0.4-nightly.5 steht"""
        source = template()
        self.add(source, "v0.0.4-nightly.5")
        self.assertIn("nightly", self.add(source, "v0.0.4-rc.1"))
        self.assertEqual(self.tags(source, "nightly"), ["v0.0.4-rc.1", "v0.0.4-nightly.5"])

    def test_news_names_every_channel(self):
        """News nennt die neueste Version jeder Stufe"""
        source = template()
        self.add(source, "v0.0.3-nightly.1")
        self.add(source, "v0.0.3-beta.1")
        news = source["news"][0]
        self.assertEqual(news["identifier"], us.NEWS_ID)
        self.assertEqual(news["caption"], "Release: noch keine · RC: noch keine · Beta: 0.0.3 Beta 1 · "
                                          "Alpha: 0.0.3 Beta 1 · Nightly: 0.0.3 Beta 1")
        self.assertEqual(len([n for n in source["news"] if n["identifier"] == us.NEWS_ID]), 1)

    def test_other_news_kept(self):
        """Eigene News bleiben erhalten"""
        source = template()
        source["news"] = [{"title": "Hallo", "identifier": "eigene", "caption": "x", "date": "2026-11-25"}]
        self.add(source, "v0.0.3-alpha.1")
        self.assertEqual([n["identifier"] for n in source["news"]], [us.NEWS_ID, "eigene"])

    def test_entries_describe_their_stage(self):
        """Jeder Eintrag beschreibt seine Stufe: das finale Release ohne „Beta“, alte Einträge werden angepasst"""
        source = template()
        self.add(source, "v0.0.3")
        release = us.entry(source, BUNDLE_ID, "release")
        self.assertEqual(release["subtitle"], "Lernstoff digitalisieren und lernen")
        self.assertTrue(release["localizedDescription"].endswith("\n\nBenötigt iOS 18 oder neuer."))
        self.assertNotIn("Beta", release["localizedDescription"])
        self.assertIn("StudyHelper digitalisiert", release["localizedDescription"])
        nightly = us.entry(source, BUNDLE_ID, "nightly")
        self.assertTrue(nightly["localizedDescription"].endswith("Benötigt iOS 18 oder neuer."))
        self.assertIn("Ungetesteter Zwischenstand", nightly["localizedDescription"])
        self.assertEqual(nightly["localizedDescription"].count("benötigt iOS") + nightly["localizedDescription"].count("Benötigt iOS"), 1)
        self.assertEqual(us.entry(source, BUNDLE_ID, "beta")["channel"], "beta")

    def test_remove_prepared_release(self):
        """Ein verworfenes Release verschwindet aus allen Einträgen; leere neue Einträge fallen weg"""
        source = template()
        self.add(source, "v0.0.3-beta.1")
        before = json.loads(json.dumps(source))
        self.add(source, "v0.0.3-rc.1")
        self.assertEqual(us.new_tags(before, source), ["v0.0.3-rc.1"])
        self.assertEqual(us.remove_tag(source, "v0.0.3-rc.1"), 4)
        self.assertIsNone(us.entry(source, BUNDLE_ID, "rc"))
        self.assertEqual(self.tags(source, "beta"), ["v0.0.3-beta.1"])
        self.assertEqual(us.entry(source, BUNDLE_ID, "beta")["downloadURL"],
                         us.entry(source, BUNDLE_ID, "beta")["versions"][0]["downloadURL"])
        self.assertIn("RC: noch keine", source["news"][0]["caption"])
        self.assertEqual(us.new_tags(before, source), [])
        self.assertEqual(us.check(source), [])

    def test_check_one_entry_per_stage(self):
        """Pro Stufe ein Eintrag; Release ohne, alle anderen mit Beta-Markierung"""
        source = template()
        self.add(source, "v1.0.0")
        self.assertEqual(us.check(source), [])
        source["apps"].append(json.loads(json.dumps(us.entry(source, BUNDLE_ID, "rc"))))
        self.assertIn("eindeutig", " ".join(us.check(source)))
        source["apps"].pop()
        us.entry(source, BUNDLE_ID, "release")["beta"] = True
        self.assertIn("beta false", " ".join(us.check(source)))
        us.entry(source, BUNDLE_ID, "rc")["beta"] = "ja"
        self.assertIn("true oder false", " ".join(us.check(source)))


class CheckTests(unittest.TestCase):
    def test_repository_source_is_valid(self):
        """distribution/source.json ist gültig"""
        self.assertEqual(us.check(template()), [])

    def test_repository_source_matches_project(self):
        """Bundle-ID und Kamera-Text wie in project.yml"""
        with open(os.path.join(ROOT, "project.yml"), encoding="utf-8") as f:
            project = f.read()
        app = us.entry(template(), BUNDLE_ID, "beta")
        self.assertIn("PRODUCT_BUNDLE_IDENTIFIER: %s\n" % app["bundleIdentifier"], project)
        for key, text in app["appPermissions"]["privacy"].items():
            self.assertIn("%s: %s\n" % (key, text), project)

    def test_detects_problems(self):
        """Fehlende Felder und doppelte Versionen werden gemeldet"""
        source = template()
        app = source["apps"][0]
        del app["developerName"]
        app["category"] = "education"
        version = {"version": "1", "buildVersion": "1", "date": "d", "downloadURL": "http://x", "size": 0}
        app["versions"] = [version, dict(version)]
        problems = " ".join(us.check(source))
        for fragment in ("developerName", "category", "doppelt", "size", "https"):
            self.assertIn(fragment, problems)


if __name__ == "__main__":
    unittest.main()
