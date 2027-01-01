import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeComposeKit

private func makeStudioTemplate(
    id: String,
    title: String,
    shortcut: String,
    body: String,
    usageCount: UInt64 = 0,
    updatedAtTs: Int64 = 0
) -> ReplyTemplate {
    ReplyTemplate(
        id: id,
        title: title,
        shortcut: shortcut,
        body: body,
        usageCount: usageCount,
        createdAtTs: updatedAtTs,
        updatedAtTs: updatedAtTs
    )
}

@Test func shortcutSanitizationAndConflictDetection() {
    #expect(ReplyTemplatesStudioEngine.sanitizeShortcut("  ///Follow_Up 2026! ") == "follow_up-2026")
    #expect(ReplyTemplatesStudioEngine.sanitizeShortcut("/Intro") == "intro")
    #expect(ReplyTemplatesStudioEngine.sanitizeShortcut("   ///   ") == "")
    #expect(ReplyTemplatesStudioEngine.sanitizeShortcut("My   Cool  Tag") == "my-cool-tag")
    let veryLong = String(repeating: "a", count: 40)
    #expect(ReplyTemplatesStudioEngine.sanitizeShortcut(veryLong).count == ReplyTemplatesStudioEngine.maxShortcutLength)

    let existing = [
        makeStudioTemplate(id: "t1", title: "Intro", shortcut: "intro", body: "Hello"),
        makeStudioTemplate(id: "t2", title: "No Shortcut", shortcut: "", body: "Body"),
    ]

    let conflict = ReplyTemplatesStudioEngine.detectShortcutConflict(
        shortcut: "/INTRO",
        excludingId: "t3",
        in: existing
    )
    #expect(conflict?.id == "t1")

    let selfExcluded = ReplyTemplatesStudioEngine.detectShortcutConflict(
        shortcut: "/intro",
        excludingId: "t1",
        in: existing
    )
    #expect(selfExcluded == nil)

    let emptyNoConflict = ReplyTemplatesStudioEngine.detectShortcutConflict(
        shortcut: "   ",
        excludingId: nil,
        in: existing
    )
    #expect(emptyNoConflict == nil)
}

@Test func filterAndSortAcrossCategoriesFavoritesAndFourSortOrders() {
    let templates = [
        makeStudioTemplate(id: "a", title: "Zebra Note", shortcut: "znote", body: "Alpha body", usageCount: 2, updatedAtTs: 100),
        makeStudioTemplate(id: "b", title: "Alpha Meeting", shortcut: "ameet", body: "Calendar sync", usageCount: 10, updatedAtTs: 50),
        makeStudioTemplate(id: "c", title: "Beta Followup", shortcut: "bfollow", body: "Quote follow-up", usageCount: 5, updatedAtTs: 300),
        makeStudioTemplate(id: "d", title: "Support Ack", shortcut: "", body: "Received", usageCount: 5, updatedAtTs: 200),
    ]
    let metadata: [String: ReplyTemplateMetadata] = [
        "a": ReplyTemplateMetadata(templateId: "a", category: .general, isFavorite: false, customTags: ["urgent"]),
        "b": ReplyTemplateMetadata(templateId: "b", category: .meeting, isFavorite: true, customTags: ["sync"]),
        "c": ReplyTemplateMetadata(templateId: "c", category: .followUp, isFavorite: false, customTags: ["sales"]),
        "d": ReplyTemplateMetadata(templateId: "d", category: .support, isFavorite: true, customTags: []),
    ]

    // Usage order with favorites pinned first
    let byUsagePinned = ReplyTemplatesStudioEngine.filterAndSort(
        templates: templates,
        metadataById: metadata,
        category: nil,
        favoritesOnly: false,
        query: "",
        sortOrder: .usage,
        pinFavoritesFirst: true
    )
    #expect(byUsagePinned.map(\.id) == ["b", "d", "c", "a"])

    // Pure sort orders without favorite pinning
    let byTitle = ReplyTemplatesStudioEngine.filterAndSort(
        templates: templates,
        metadataById: metadata,
        category: nil,
        favoritesOnly: false,
        query: "",
        sortOrder: .title,
        pinFavoritesFirst: false
    )
    #expect(byTitle.map(\.id) == ["b", "c", "d", "a"])

    let byUpdated = ReplyTemplatesStudioEngine.filterAndSort(
        templates: templates,
        metadataById: metadata,
        category: nil,
        favoritesOnly: false,
        query: "",
        sortOrder: .updatedAt,
        pinFavoritesFirst: false
    )
    #expect(byUpdated.map(\.id) == ["c", "d", "a", "b"])

    let byShortcut = ReplyTemplatesStudioEngine.filterAndSort(
        templates: templates,
        metadataById: metadata,
        category: nil,
        favoritesOnly: false,
        query: "",
        sortOrder: .shortcut,
        pinFavoritesFirst: false
    )
    #expect(byShortcut.map(\.id) == ["b", "c", "a", "d"])

    // Filter by category, favorites, and custom tag query
    let favOnly = ReplyTemplatesStudioEngine.filterAndSort(
        templates: templates,
        metadataById: metadata,
        category: nil,
        favoritesOnly: true,
        query: "",
        sortOrder: .title
    )
    #expect(favOnly.map(\.id) == ["b", "d"])

    let meetingOnly = ReplyTemplatesStudioEngine.filterAndSort(
        templates: templates,
        metadataById: metadata,
        category: .meeting,
        favoritesOnly: false,
        query: "",
        sortOrder: .usage
    )
    #expect(meetingOnly.map(\.id) == ["b"])

    let tagHit = ReplyTemplatesStudioEngine.filterAndSort(
        templates: templates,
        metadataById: metadata,
        category: nil,
        favoritesOnly: false,
        query: "urgent",
        sortOrder: .usage
    )
    #expect(tagHit.map(\.id) == ["a"])

    let slashHit = ReplyTemplatesStudioEngine.filterAndSort(
        templates: templates,
        metadataById: metadata,
        category: nil,
        favoritesOnly: false,
        query: "/bfol",
        sortOrder: .usage
    )
    #expect(slashHit.map(\.id) == ["c"])
}

@Test func previewRenderingAndBilingualStarterPacks() {
    var fixedDateComponents = DateComponents()
    fixedDateComponents.year = 2027
    fixedDateComponents.month = 1
    fixedDateComponents.day = 15
    let fixedDate = Calendar(identifier: .gregorian).date(from: fixedDateComponents) ?? Date()

    let ctx = ReplyTemplatePreviewContext(
        recipientName: "Alex Rivera",
        recipientEmail: "alex.rivera@acme.com",
        subject: "Re: Fwd: Q2 Roadmap",
        myName: "Jordan Lee",
        date: fixedDate,
        customValues: ["company": "Acme"]
    )
    let body = "Hi {{first_name}} ({{name}} <{{email}}>), about {{subject}} on {{date}} for {{company}}. — {{my_name}} / {{sender_name}}"
    let rendered = ReplyTemplatesStudioEngine.renderPreview(body: body, sampleContext: ctx)
    #expect(rendered == "Hi Alex (Alex Rivera <alex.rivera@acme.com>), about Q2 Roadmap on 2027-01-15 for Acme. — Jordan Lee / Alex Rivera")

    // Starter packs EN & ZH-Hans: 6 distinct valid shortcuts, no overlap with demoTemplates
    let demoShortcuts = Set(ComposeSnippetEngine.demoTemplates(localeCode: "en").map {
        ReplyTemplatesStudioEngine.sanitizeShortcut($0.shortcut)
    })

    for locale in ["en", "zh-Hans"] {
        let pack = ReplyTemplatesStudioEngine.starterPacks(localeCode: locale)
        #expect(pack.count == 6)
        let shortcuts = pack.map { ReplyTemplatesStudioEngine.sanitizeShortcut($0.shortcut) }
        #expect(shortcuts.allSatisfy { !$0.isEmpty })
        #expect(Set(shortcuts).count == 6)
        #expect(Set(shortcuts).isDisjoint(with: demoShortcuts))
        #expect(pack.allSatisfy { !$0.title.isEmpty && !$0.body.isEmpty })
    }
}

@Test func jsonBundleRoundtripImportPlanAndDuplicateNaming() throws {
    let existing = [
        makeStudioTemplate(id: "t1", title: "Meeting Confirmation", shortcut: "confirm", body: "Old body", usageCount: 4, updatedAtTs: 10),
        makeStudioTemplate(id: "t2", title: "Quick Ack", shortcut: "ack", body: "Got it", usageCount: 1, updatedAtTs: 20),
    ]
    let meta: [String: ReplyTemplateMetadata] = [
        "t1": ReplyTemplateMetadata(templateId: "t1", category: .meeting, isFavorite: true, customTags: ["cal"]),
    ]

    let data = try ReplyTemplatesStudioEngine.exportBundle(
        templates: existing,
        metadataById: meta,
        exportedAtTs: 1_700_000_000
    )
    let decoded = try ReplyTemplatesStudioEngine.decodeBundle(from: data)
    #expect(decoded.version == 1)
    #expect(decoded.exportedAtTs == 1_700_000_000)
    #expect(decoded.items.count == 2)
    #expect(decoded.items[0].category == .meeting)
    #expect(decoded.items[0].isFavorite == true)
    #expect(decoded.items[0].customTags == ["cal"])

    // Decode errors
    #expect(throws: ReplyTemplateStudioImportError.invalidJSON) {
        _ = try ReplyTemplatesStudioEngine.decodeBundle(from: Data("not json".utf8))
    }
    #expect(throws: ReplyTemplateStudioImportError.unsupportedVersion(99)) {
        _ = try ReplyTemplatesStudioEngine.decodeBundle(from: Data(#"{"version":99,"items":[]}"#.utf8))
    }
    #expect(throws: ReplyTemplateStudioImportError.emptyBundle) {
        _ = try ReplyTemplatesStudioEngine.decodeBundle(from: Data(#"{"version":1,"items":[]}"#.utf8))
    }

    // Import plan conflict detection
    let incomingBundle = ReplyTemplateStudioBundle(items: [
        ReplyTemplatePortableItem(title: "New Thanks", shortcut: "thanks", body: "Thank you!", category: .gratitude),
        ReplyTemplatePortableItem(title: "Updated Conf", shortcut: "/CONFIRM", body: "New body", category: .meeting),
        ReplyTemplatePortableItem(title: "Quick Ack", shortcut: "ack2", body: "Title collision"),
        ReplyTemplatePortableItem(title: "   ", shortcut: "empty", body: "Invalid"),
    ])

    let skipPlan = ReplyTemplatesStudioEngine.buildImportPlan(bundle: incomingBundle, existing: existing, policy: .skipConflicts)
    #expect(skipPlan.totalItems == 4)
    #expect(skipPlan.insertCount == 1)
    #expect(skipPlan.conflictCount == 2)
    #expect(skipPlan.skippedCount == 2)
    #expect(skipPlan.updateCount == 0)
    #expect(skipPlan.invalidItemsCount == 1)
    #expect(skipPlan.conflicts.map(\.reason) == [.shortcut, .title])

    let overwritePlan = ReplyTemplatesStudioEngine.buildImportPlan(bundle: incomingBundle, existing: existing, policy: .overwriteExisting)
    #expect(overwritePlan.insertCount == 1)
    #expect(overwritePlan.skippedCount == 0)
    #expect(overwritePlan.updateCount == 2)
    #expect(overwritePlan.actionableCount(for: .overwriteExisting) == 3)

    // Duplicate generates unique title and unique shortcut
    let dup1 = ReplyTemplatesStudioEngine.makeDuplicate(
        of: existing[0],
        metadata: meta["t1"],
        existing: existing,
        localeCode: "en"
    )
    #expect(dup1.draft.id.isEmpty)
    #expect(dup1.draft.title == "Meeting Confirmation (Copy)")
    #expect(dup1.draft.shortcut == "confirm-copy")
    #expect(dup1.category == .meeting)

    let withDup1 = existing + [
        makeStudioTemplate(id: "t3", title: dup1.draft.title, shortcut: dup1.draft.shortcut, body: dup1.draft.body)
    ]
    let dup2 = ReplyTemplatesStudioEngine.makeDuplicate(
        of: existing[0],
        metadata: meta["t1"],
        existing: withDup1,
        localeCode: "en"
    )
    #expect(dup2.draft.title == "Meeting Confirmation (Copy 2)")
    #expect(dup2.draft.shortcut == "confirm-copy-2")
}

@MainActor
@Test func storeDiskPersistenceAndDemoIsolation() throws {
    let tempDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("plume-reply-studio-tests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tempDir) }

    let fileURL = tempDir.appendingPathComponent("studio-meta.json")
    let storeA = ReplyTemplatesStudioStore(storageURL: fileURL, isDemoMode: false)
    storeA.setCategory(.meeting, for: "tpl-1")
    storeA.toggleFavorite(for: "tpl-1")
    storeA.setCustomTags(["vip", "q2", "vip"], for: "tpl-1")

    let storeB = ReplyTemplatesStudioStore(storageURL: fileURL, isDemoMode: false)
    let loaded = storeB.metadata(for: "tpl-1")
    #expect(loaded.category == .meeting)
    #expect(loaded.isFavorite == true)
    #expect(loaded.customTags == ["vip", "q2"])

    storeB.removeMetadata(for: "tpl-1")
    let storeC = ReplyTemplatesStudioStore(storageURL: fileURL, isDemoMode: false)
    #expect(storeC.metadata(for: "tpl-1").category == .general)
    #expect(storeC.metadata(for: "tpl-1").isFavorite == false)

    // Verify demo vs prod default storage URLs are distinct
    let prodURL = ReplyTemplatesStudioStore.defaultStorageURL(
        environment: ["PLUME_HOME": tempDir.path],
        isDemoMode: false,
        commandLineArguments: []
    )
    let demoURL = ReplyTemplatesStudioStore.defaultStorageURL(
        environment: ["PLUME_HOME": tempDir.path],
        isDemoMode: true,
        commandLineArguments: []
    )
    #expect(prodURL.lastPathComponent == "reply-templates-studio.json")
    #expect(demoURL.lastPathComponent == "reply-templates-studio-demo.json")
    #expect(prodURL != demoURL)

    // In-memory demo mode never touches production file
    let demoStore = ReplyTemplatesStudioStore(storageURL: nil, isDemoMode: true)
    #expect(demoStore.metadata(for: "demo-var-intro").isFavorite == true)
    let savedFallback = demoStore.saveDemoFallbackTemplate(
        ReplyTemplate(id: "", title: "Demo Note", shortcut: "/Demo Note", body: "Hello")
    )
    #expect(!savedFallback.id.isEmpty)
    #expect(savedFallback.shortcut == "demo-note")
    let effectiveAfterSave = demoStore.effectiveTemplates(base: [], isDemoMode: true, localeCode: "en")
    #expect(effectiveAfterSave.contains(where: { $0.id == savedFallback.id }))

    demoStore.dismissDemoTemplate(id: "demo-var-intro")
    let effectiveAfterDismiss = demoStore.effectiveTemplates(base: [], isDemoMode: true, localeCode: "en")
    #expect(!effectiveAfterDismiss.contains(where: { $0.id == "demo-var-intro" }))
}

@Test func localizationEnAndZhHansKeysAreFullyAligned() {
    let enKeys = Set(ReplyTemplatesStudioL10n.enTable.keys)
    let zhKeys = Set(ReplyTemplatesStudioL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    for (key, value) in ReplyTemplatesStudioL10n.enTable {
        #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty EN value for \(key)")
    }
    for (key, value) in ReplyTemplatesStudioL10n.zhHansTable {
        #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty ZH value for \(key)")
    }
}

@Test func liveReplyTemplateRendererExpandsStudioVariablesAndStarterPacks() {
    let context = ReplyTemplateRenderer.Context(
        senderName: "Alex Chen",
        senderEmail: "alex.chen@acme.io",
        subject: "Re: Q2 Roadmap",
        myName: "Jiabin",
        date: Date(timeIntervalSince1970: 1_767_225_600)
    )
    let rendered = ReplyTemplateRenderer.render(
        body: "Hi {{first_name}} ({{name}} <{{email}}>) — {{subject}}",
        context: context
    )
    #expect(rendered == "Hi Alex (Alex Chen <alex.chen@acme.io>) — Q2 Roadmap")

    let emailOnlyContext = ReplyTemplateRenderer.Context(
        senderName: nil,
        senderEmail: "ops@acme.io",
        subject: "Invoice",
        myName: "Jiabin"
    )
    #expect(
        ReplyTemplateRenderer.render(body: "Hi {{first_name}} / {{name}}", context: emailOnlyContext)
            == "Hi ops / ops"
    )

    for locale in ["en", "zh-Hans"] {
        for item in ReplyTemplatesStudioEngine.starterPacks(localeCode: locale) {
            let out = ReplyTemplateRenderer.render(body: item.body, context: context)
            #expect(!out.contains("{{"), "Unexpanded placeholder in \(item.title) (\(locale)): \(out)")
            #expect(!out.contains("}}"), "Unexpanded placeholder in \(item.title) (\(locale)): \(out)")
        }
    }
}
