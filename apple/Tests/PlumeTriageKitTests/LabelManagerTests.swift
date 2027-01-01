import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

@Test func labelManagerL10nEnAndZhKeysAndPlaceholdersAreAligned() {
    let enKeys = Set(LabelManagerL10n.enTable.keys)
    let zhKeys = Set(LabelManagerL10n.zhHansTable.keys)
    #expect(!enKeys.isEmpty)
    #expect(enKeys == zhKeys)
    #expect(LabelManagerL10n.allKeys == enKeys)

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:[0-9]+\\$)?(?:lld|@|d|f|s)")
    let normalizeSpec: (String) -> String = { raw in
        raw.replacingOccurrences(of: #"^[0-9]+\$"#, with: "", options: .regularExpression)
    }

    for key in enKeys {
        let enVal = LabelManagerL10n.enTable[key]!
        let zhVal = LabelManagerL10n.zhHansTable[key]!
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        let enMatches = placeholderRegex.matches(
            in: enVal,
            range: NSRange(enVal.startIndex..., in: enVal)
        ).map { normalizeSpec(String(enVal[Range($0.range, in: enVal)!]).replacingOccurrences(of: "%", with: "")) }.sorted()
        let zhMatches = placeholderRegex.matches(
            in: zhVal,
            range: NSRange(zhVal.startIndex..., in: zhVal)
        ).map { normalizeSpec(String(zhVal[Range($0.range, in: zhVal)!]).replacingOccurrences(of: "%", with: "")) }.sorted()
        #expect(enMatches == zhMatches, "Placeholder mismatch for key: \(key)")
    }
}

@Test func labelManagerDetectsEmptyLabelsNearDuplicatesAndShareRatios() {
    let labels = [
        MailLabel(id: "1", name: "Client-A", color: "indigo", position: 0, messageCount: 6),
        MailLabel(id: "2", name: "Client A", color: "blue", position: 1, messageCount: 2),
        MailLabel(id: "3", name: "client_a", color: "teal", position: 2, messageCount: 0),
        MailLabel(id: "4", name: "Invoices / 2026", color: "amber", position: 3, messageCount: 4),
        MailLabel(id: "5", name: "invoices-2026", color: "green", position: 4, messageCount: 0),
        MailLabel(id: "6", name: "VIP", color: "purple", position: 5, messageCount: 8),
    ]

    let overview = LabelManagerEngine.overview(for: labels)
    #expect(overview.totalLabels == 6)
    #expect(overview.totalAssignments == 20)
    #expect(overview.emptyLabelCount == 2)
    #expect(overview.duplicateGroupCount == 2)
    #expect(overview.topLabel?.id == "6")

    let empties = LabelManagerEngine.detectEmptyLabels(labels)
    #expect(empties.map(\.id) == ["3", "5"])

    let groups = LabelManagerEngine.detectNearDuplicateGroups(labels)
    #expect(groups.count == 2)
    #expect(groups[0].canonicalKey == "client a")
    #expect(groups[0].labels.map(\.id) == ["1", "2", "3"])
    #expect(groups[1].canonicalKey == "invoices 2026")
    #expect(groups[1].labels.map(\.id) == ["4", "5"])

    #expect(abs(LabelManagerEngine.shareRatio(for: labels[5], in: labels) - 0.4) < 0.0001)
    #expect(LabelManagerEngine.shareRatio(for: labels[2], in: labels) == 0.0)
    #expect(LabelManagerEngine.shareRatio(for: MailLabel(id: "x", name: "Solo"), in: []) == 0.0)
}

@Test func labelManagerExportImportBundleDeduplicatesNormalizesAndValidates() throws {
    let existing = [
        MailLabel(id: "a", name: "Finance", color: "amber", position: 0, messageCount: 5),
        MailLabel(id: "b", name: "Work", color: "indigo", position: 3, messageCount: 2),
    ]

    let exported = LabelManagerEngine.makeExportBundle(from: existing, nowTs: 1_767_500_000)
    let encoded = try LabelManagerEngine.encodeExportBundle(exported)
    let roundTrip = try LabelManagerEngine.previewImport(from: encoded, existingLabels: existing)
    #expect(roundTrip.labelsToImport.isEmpty)
    #expect(roundTrip.duplicateSkippedCount == 2)
    #expect(roundTrip.invalidSkippedCount == 0)

    let longName = String(repeating: "x", count: 49)
    let rawJSON = """
    {
      "schema_version": 1,
      "exported_at_ts": 1767500100,
      "labels": [
        { "name": "finance", "color": "red", "position": 0 },
        { "name": "  Travel  ", "color": "NEON_PINK", "position": 1 },
        { "name": "travel", "color": "teal", "position": 2 },
        { "name": "\(longName)", "color": "blue", "position": 3 },
        { "name": "   ", "color": "green", "position": 4 },
        { "name": "Priority", "color": "ORANGE", "position": 5 }
      ]
    }
    """.data(using: .utf8)!

    let preview = try LabelManagerEngine.previewImport(from: rawJSON, existingLabels: existing)
    #expect(preview.labelsToImport.count == 2)
    #expect(preview.duplicateSkippedCount == 2)
    #expect(preview.invalidSkippedCount == 2)
    #expect(preview.labelsToImport[0].name == "Travel")
    #expect(preview.labelsToImport[0].color == "indigo")
    #expect(preview.labelsToImport[0].position == 4)
    #expect(preview.labelsToImport[1].name == "Priority")
    #expect(preview.labelsToImport[1].color == "orange")
    #expect(preview.labelsToImport[1].position == 5)

    let badSchema = #"{"schema_version":99,"exported_at_ts":0,"labels":[]}"#.data(using: .utf8)!
    #expect(throws: LabelBundleError.unsupportedSchema(99)) {
        _ = try LabelManagerEngine.previewImport(from: badSchema, existingLabels: [])
    }
}

@Test func labelManagerDemoMergeAndReorderSemantics() {
    let initial = [
        MailLabel(id: "l1", name: "Alpha", color: "indigo", position: 0, messageCount: 3),
        MailLabel(id: "l2", name: "alpha-dup", color: "teal", position: 1, messageCount: 2),
        MailLabel(id: "l3", name: "Beta", color: "amber", position: 2, messageCount: 5),
    ]

    // Self-merge rejected
    #expect(
        LabelManagerEngine.simulateDemoMerge(
            labels: initial,
            sourceIds: ["l1"],
            targetId: "l1",
            deleteSources: true
        ) == nil
    )

    // Non-destructive merge keeps source
    let keep = LabelManagerEngine.simulateDemoMerge(
        labels: initial,
        sourceIds: ["l2"],
        targetId: "l1",
        deleteSources: false,
        nowTs: 1_767_600_000
    )!
    #expect(keep.mergedSourceCount == 1)
    #expect(keep.migratedLinks == 2)
    #expect(keep.targetLabel.messageCount == 5)
    #expect(keep.labels.count == 3)

    // Destructive merge removes source
    let deleted = LabelManagerEngine.simulateDemoMerge(
        labels: initial,
        sourceIds: ["l2"],
        targetId: "l1",
        deleteSources: true,
        nowTs: 1_767_600_100
    )!
    #expect(deleted.labels.count == 2)
    #expect(deleted.labels.map(\.id) == ["l1", "l3"])

    // Reorder puts specified IDs first and appends omitted labels cleanly
    let reordered = LabelManagerEngine.simulateDemoReorder(
        labels: initial,
        orderedIds: ["l3", "missing", "l3"],
        nowTs: 1_767_600_200
    )
    #expect(reordered.map(\.id) == ["l3", "l1", "l2"])
    #expect(reordered.map(\.position) == [0, 1, 2])
}
