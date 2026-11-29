import Foundation
import Testing
@testable import StudyHelper

@MainActor
@Suite("App-Version in den Einstellungen")
struct AppVersionTests {
    @Test("Anzeige wie der Release-Tag: Stufe und Build, finales Release ohne Stufe, Xcode-Build als Entwicklung")
    func display() {
        func info(_ version: String, _ build: String?, channel: String?) -> [String: Any] {
            var info: [String: Any] = ["CFBundleShortVersionString": version]
            if let build { info["CFBundleVersion"] = build }
            if let channel { info["StudyHelperChannel"] = channel }
            return info
        }
        #expect(AppVersion.display(info: info("0.0.3", "17", channel: "alpha.2")) == "0.0.3-alpha.2 (Build 17)")
        #expect(AppVersion.display(info: info("1.2.0", "40", channel: "rc.1")) == "1.2.0-rc.1 (Build 40)")
        #expect(AppVersion.display(info: info("0.0.3", "18", channel: "nightly.7")) == "0.0.3-nightly.7 (Build 18)")
        #expect(AppVersion.display(info: info("1.2.0", "41", channel: "final")) == "1.2.0 (Build 41)")
        #expect(AppVersion.display(info: info("0.0.3", "0", channel: "dev")) == "0.0.3 (Entwicklung)")
        #expect(AppVersion.display(info: info("0.0.3", "0", channel: nil)) == "0.0.3 (Entwicklung)")
        // Unknown or old channel values ("Beta", "alpha.0") count as development builds.
        #expect(AppVersion.display(info: info("0.0.2", "7", channel: "Beta")) == "0.0.2 (Entwicklung)")
        #expect(AppVersion.stage(info: ["StudyHelperChannel": "alpha.0"]) == .development)
        #expect(AppVersion.display(info: ["StudyHelperChannel": "final"]) == "unbekannt")
    }

    @Test("Builds aus Xcode und den Tests tragen die Version aus project.yml und gelten als Entwicklung")
    func bundleVersion() {
        let current = AppVersion.current
        #expect(current.wholeMatch(of: /\d+\.\d+\.\d+ \(Entwicklung\)/) != nil, "\(current)")
        #expect(Bundle.main.infoDictionary?["StudyHelperChannel"] as? String == "dev")
    }

    @Test("Commit: kurzer Hash, „*“ heißt lokale Änderungen, fehlt er, steht „unbekannt“")
    func commit() {
        #expect(AppVersion.commit(info: ["StudyHelperCommit": "ec2c94b"]) == "ec2c94b")
        #expect(AppVersion.commit(info: ["StudyHelperCommit": "ec2c94b+"]) == "ec2c94b*")
        #expect(AppVersion.hasLocalChanges(info: ["StudyHelperCommit": "ec2c94b+"]))
        #expect(!AppVersion.hasLocalChanges(info: ["StudyHelperCommit": "ec2c94b"]))
        #expect(AppVersion.commit(info: ["StudyHelperCommit": "unbekannt"]) == "unbekannt")
        #expect(AppVersion.commit(info: nil) == "unbekannt")
    }

    @Test("Die gebaute App trägt den Commit, aus dem sie gebaut wurde")
    func bundleCommit() {
        let raw = Bundle.main.infoDictionary?["StudyHelperCommit"] as? String ?? ""
        #expect(raw.wholeMatch(of: /[0-9a-f]{7}\+?/) != nil, "\(raw)")
    }
}
