import Foundation
import StudyCore
import SwiftData
import Testing

@testable import StudyData

@MainActor
private func makeRepo() throws -> StudyRepository {
    StudyRepository(container: try ModelContainerFactory.makeContainer(inMemory: true))
}

@MainActor
@Suite("Anfrage-Log")
struct RequestLogTests {
    @Test("Einträge werden gespeichert und neueste zuerst gelistet")
    func addAndList() throws {
        let repo = try makeRepo()
        for i in 0..<3 {
            try repo.addRequestLog(RequestLogEntry(
                date: Date(timeIntervalSince1970: Double(i) * 100), task: "chat", providerKind: "mock",
                providerName: "Mock", model: "m\(i)", inputTokens: i))
        }
        let all = try repo.requestLogs()
        #expect(all.map(\.model) == ["m2", "m1", "m0"])
        #expect(try repo.requestLogs(limit: 2).count == 2)
        #expect(all[0].inputTokens == 2)
        #expect(all[0].outputTokens == nil)
    }

    @Test("Fehlgeschlagene Anfragen werden mit Fehlertext gespeichert")
    func failedRequest() throws {
        let repo = try makeRepo()
        try repo.addRequestLog(RequestLogEntry(
            task: "query", providerKind: "claude", providerName: "Claude", model: "x",
            errorMessage: "Der API-Key wurde abgelehnt."))
        #expect(try repo.requestLogs()[0].errorMessage == "Der API-Key wurde abgelehnt.")
    }

    @Test("Alle Einträge löschen")
    func deleteAll() throws {
        let repo = try makeRepo()
        try repo.addRequestLog(RequestLogEntry(task: "chat", providerKind: "mock", providerName: "M", model: "m"))
        try repo.deleteAllRequestLogs()
        #expect(try repo.requestLogs().isEmpty)
    }

    @Test("Export: Array mit Detail als JSON, nicht Base64")
    func export() throws {
        let repo = try makeRepo()
        let detail = Data(#"{"rawRequest":"hallo","units":["a","b"]}"#.utf8)
        try repo.addRequestLog(RequestLogEntry(
            task: "chat", providerKind: "mock", providerName: "M", model: "m", costUSD: 0.5, costKnown: true,
            detailJSON: detail))
        try repo.addRequestLog(RequestLogEntry(
            task: "chat", providerKind: "mock", providerName: "M", model: "kaputt", detailJSON: Data("kein json".utf8)))
        let data = try repo.exportRequestLogsJSON()
        let array = try #require(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        #expect(array.count == 2)
        let withDetail = try #require(array.first { $0["model"] as? String == "m" })
        let parsed = try #require(withDetail["detail"] as? [String: Any])
        #expect(parsed["rawRequest"] as? String == "hallo")
        #expect(parsed["units"] as? [String] == ["a", "b"])
        #expect(withDetail["costUSD"] as? Double == 0.5)
        let broken = try #require(array.first { $0["model"] as? String == "kaputt" })
        #expect(broken["detailText"] as? String == "kein json")
    }
}

@MainActor
@Suite("Schema-Migration")
struct MigrationTests {
    /// Copies a committed store fixture to a temp directory (never opened in place).
    ///
    /// - `StoreV1`: made with the shipped V1 code (Phase 1).
    /// - `StoreV2`: made with the SchemaV2 code (before SchemaV3 existed) through `ModelContainerFactory.makeContainer(url:)`
    ///   by a temporary test gated by an environment variable, then removed. Steps: subject "Chemie" with confirmed
    ///   term "Mol"; batch `.pdf` "Skript.pdf", originalPDF [5, 5], one page with image 300_000 × byte 6 (external
    ///   storage); digitization of the lines "Stoffmenge in Mol" and "Masse durch molare Masse" with a yellow
    ///   highlighter `.term` on "Mol"; `setHighlightMeaning(.definition)` on it (modify correction);
    ///   `addHighlight` red `.coloredPen` `.rule` on "Masse" (add correction); `correctLine` of line 2 to
    ///   "Masse durch molare Masse!"; topic "Stöchiometrie" with the source and a term entry "Mol" /
    ///   "Einheit der Stoffmenge" (reference to line 1, highlighter yellow); RequestLog model "fixture-model",
    ///   42 input tokens. The container was released afterwards, so the WAL is checkpointed (empty).
    private func copyFixture(_ name: String) throws -> (URL, URL) {
        let source = try #require(Bundle.module.url(forResource: "Resources/\(name)", withExtension: nil))
        let dir = FileManager.default.temporaryDirectory.appending(path: "Migration-\(UUID().uuidString)")
        try FileManager.default.copyItem(at: source, to: dir)
        return (dir, dir.appending(path: "StudyHelper.store"))
    }

    private let legend = ColorLegend(entries: [
        .init(color: RGBColor(red: 1, green: 1, blue: 0), scope: .highlighter, meaning: .term),
    ])

    @Test("V1-Datenbank wird geöffnet, alle Daten bleiben erhalten, Anfrage-Log und Legende nutzbar")
    func migratesV1() throws {
        let (dir, url) = try copyFixture("StoreV1")
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(FileManager.default.fileExists(atPath: dir.appending(path: ".StudyHelper_SUPPORT").path))

        let container = try ModelContainerFactory.makeContainer(url: url)
        let repo = StudyRepository(container: container)
        let subject = try #require(try repo.subjects().first)
        #expect(subject.name == "Physik")
        #expect(subject.confirmedTerms == ["Impuls"])
        let batch = try #require(subject.imports.first)
        #expect(batch.originalFileName == "Notiz.pdf")
        #expect(batch.originalPDF == Data([9, 9]))
        #expect(batch.reducedPDF == Data([8]))
        let source = try #require(batch.sources.first)
        #expect(source.imageData == Data(repeating: 7, count: 300_000))
        let digitization = try #require(source.currentDigitization)
        #expect(digitization.lines[0].text == "Kraft gleich Masse mal Beschleunigung")
        #expect(!digitization.hasUnreadableData)
        let topic = try #require(subject.topics.first)
        #expect(topic.title == "Mechanik")
        #expect(topic.sources.map(\.id) == [source.id])
        #expect(topic.entries[0].tableData?.headers == ["x"])

        try repo.addRequestLog(RequestLogEntry(task: "chat", providerKind: "mock", providerName: "M", model: "m"))
        #expect(try repo.requestLogs().count == 1)
        #expect(repo.colorLegend(for: subject) == ColorLegend())
        try repo.setColorLegend(legend, for: subject)
        #expect(repo.colorLegend(for: subject) == legend)
    }

    @Test("V2-Datenbank wird geöffnet, alle Daten bleiben erhalten, Legende nutzbar")
    func migratesV2() throws {
        let (dir, url) = try copyFixture("StoreV2")
        defer { try? FileManager.default.removeItem(at: dir) }

        let repo = StudyRepository(container: try ModelContainerFactory.makeContainer(url: url))
        let subject = try #require(try repo.subjects().first)
        #expect(subject.name == "Chemie")
        #expect(subject.confirmedTerms == ["Mol"])
        let batch = try #require(subject.imports.first)
        #expect(batch.kind == .pdf)
        #expect(batch.originalFileName == "Skript.pdf")
        #expect(batch.originalPDF == Data([5, 5]))
        let source = try #require(batch.sources.first)
        #expect(source.imageData == Data(repeating: 6, count: 300_000))
        let digitization = try #require(source.currentDigitization)
        #expect(!digitization.hasUnreadableData)
        #expect(digitization.lines.map(\.text) == ["Stoffmenge in Mol", "Masse durch molare Masse!"])
        let highlights = digitization.highlights
        #expect(highlights.count == 2)
        let modified = try #require(highlights.first { $0.text == "Mol" })
        #expect(modified.kind == .highlighter)
        #expect(modified.suggestedMeaning == .definition)
        let added = try #require(highlights.first { $0.kind == .coloredPen })
        #expect(added.suggestedMeaning == .rule)
        #expect(source.highlightCorrections.count == 2)
        #expect(source.corrections.count == 1)
        #expect(Set(source.highlightCorrections.compactMap(\.value?.action)) == [.modify, .add])
        #expect(repo.userSetMeaningIDs(for: source) == [modified.id, added.id])

        let topic = try #require(subject.topics.first)
        #expect(topic.title == "Stöchiometrie")
        #expect(topic.sources.map(\.id) == [source.id])
        let entry = try #require(topic.entries.first)
        #expect(entry.term == "Mol")
        #expect(entry.definition == "Einheit der Stoffmenge")
        #expect(entry.sourceReferences.first?.sourceID == source.id)
        #expect(entry.highlight?.kind == .highlighter)

        let log = try #require(try repo.requestLogs().first)
        #expect(log.model == "fixture-model")
        #expect(log.inputTokens == 42)

        #expect(repo.colorLegend(for: subject) == ColorLegend())
        try repo.setColorLegend(legend, for: subject)
        #expect(repo.colorLegend(for: subject) == legend)
    }

    @Test("Nach der Migration überleben alle Datenbestände ein erneutes Öffnen", arguments: ["StoreV1", "StoreV2"])
    func reopenAfterMigration(fixture: String) throws {
        let (dir, url) = try copyFixture(fixture)
        defer { try? FileManager.default.removeItem(at: dir) }
        do {
            let repo = StudyRepository(container: try ModelContainerFactory.makeContainer(url: url))
            try repo.addRequestLog(RequestLogEntry(task: "chat", providerKind: "mock", providerName: "M", model: "m"))
            try repo.setColorLegend(legend, for: try #require(try repo.subjects().first))
        }
        let repo = StudyRepository(container: try ModelContainerFactory.makeContainer(url: url))
        let subject = try #require(try repo.subjects().first)
        #expect(try repo.subjects().count == 1)
        #expect(try repo.requestLogs().count == (fixture == "StoreV1" ? 1 : 2))
        #expect(repo.colorLegend(for: subject) == legend)
    }
}
