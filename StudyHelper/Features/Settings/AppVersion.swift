import Foundation

/// The app version as shown in the settings, like the release tag (docs/DECISIONS.md D-053):
/// "0.0.3-alpha.2 (Build 17)" for a stage release, "0.0.3 (Build 18)" for the final release and
/// "0.0.3 (Entwicklung)" for a build from Xcode. The version (CFBundleShortVersionString) comes from project.yml;
/// stage and build number are set by scripts/build-ipa.sh when a release is built (StudyHelperChannel
/// "alpha.2" or "final", CFBundleVersion).
enum AppVersion {
    enum Stage: Equatable {
        case development
        /// "nightly.3", "alpha.2", "beta.1" or "rc.1" – the suffix of the release tag.
        case prerelease(String)
        case final
    }

    static func stage(info: [String: Any]?) -> Stage {
        guard let channel = info?["StudyHelperChannel"] as? String else { return .development }
        if channel == "final" { return .final }
        if channel.wholeMatch(of: /(nightly|alpha|beta|rc)\.[1-9][0-9]*/) != nil { return .prerelease(channel) }
        return .development
    }

    static func display(info: [String: Any]?) -> String {
        let version = (info?["CFBundleShortVersionString"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "unbekannt"
        let build = (info?["CFBundleVersion"] as? String).flatMap { $0.isEmpty || $0 == "0" ? nil : $0 }
        let buildSuffix = build.map { " (Build \($0))" } ?? ""
        switch stage(info: info) {
        case .development: return "\(version) (Entwicklung)"
        case .prerelease(let suffix): return "\(version)-\(suffix)\(buildSuffix)"
        case .final: return "\(version)\(buildSuffix)"
        }
    }

    static var current: String { display(info: Bundle.main.infoDictionary) }

    /// Short git commit the app was built from (written by scripts/embed-commit.sh, D-029); a trailing "+" means
    /// the build had uncommitted changes.
    static func commit(info: [String: Any]?) -> String {
        guard let value = info?["StudyHelperCommit"] as? String, !value.isEmpty, value != "unbekannt" else {
            return "unbekannt"
        }
        return value.hasSuffix("+") ? "\(value.dropLast())*" : value
    }

    /// The build contained uncommitted changes (shown as "*" after the commit).
    static func hasLocalChanges(info: [String: Any]?) -> Bool {
        (info?["StudyHelperCommit"] as? String)?.hasSuffix("+") ?? false
    }

    static var currentCommit: String { commit(info: Bundle.main.infoDictionary) }
}
