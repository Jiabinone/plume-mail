import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeProductivityKit

@Suite("AiCustomPromptsTests")
struct AiCustomPromptsTests {
    private func makeSuiteDefaults(_ suffix: String) -> (defaults: UserDefaults, suiteName: String) {
        let suiteName = "plume.tests.aiCustomPrompts.\(suffix).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return (defaults, suiteName)
    }

    @Test func builtInTemplatesResolveDynamicallyInEnAndZhHans() {
        let builtins = AiCustomPromptEngine.builtInTemplates()
        #expect(builtins.count == 6)
        #expect(builtins.allSatisfy { $0.isBuiltIn })
        #expect(builtins.filter { $0.isPinned }.count == 3)

        for item in builtins {
            let enName = item.resolvedName(localeCode: "en")
            let zhName = item.resolvedName(localeCode: "zh-Hans")
            let enInst = item.resolvedInstruction(localeCode: "en")
            let zhInst = item.resolvedInstruction(localeCode: "zh-Hans")

            #expect(!enName.isEmpty)
            #expect(!zhName.isEmpty)
            #expect(enName != zhName)
            #expect(!enInst.isEmpty)
            #expect(!zhInst.isEmpty)
            #expect(enInst != zhInst)
        }
    }

    @Test func placeholderInterpolationHandlesVariablesFallbacksTruncationAndSinglePass() {
        let template = AiCustomPromptTemplate(
            id: "custom-vars",
            name: "Vars",
            category: .custom,
            mode: .draftReply,
            instructionTemplate: "Reply in {{output_language}} to {{sender}} on {{subject}} ({{date}}):\n{{snippet}}"
        )
        let context = AiPromptRenderContext(
            sender: "Alice <alice@example.com>",
            subject: "Incident #42",
            dateText: "2027-01-01 08:15",
            outputLanguage: "English",
            bodyText: "Body mentions literal {{subject}} token and extra details beyond limit."
        )

        let rendered = AiCustomPromptEngine.renderInstruction(
            template: template,
            context: context,
            localeCode: "en",
            maxBodyChars: 42
        )
        #expect(rendered.contains("Reply in English to Alice <alice@example.com> on Incident #42 (2027-01-01 08:15):"))
        // Single-pass safety: literal {{subject}} inside body must not be re-replaced
        #expect(rendered.contains("Body mentions literal {{subject}} token"))
        #expect(rendered.hasSuffix("…"))

        let emptyContext = AiPromptRenderContext(
            sender: "   ",
            subject: "",
            dateText: "\n",
            outputLanguage: "",
            bodyText: ""
        )
        let fallbackZh = AiCustomPromptEngine.renderInstruction(
            template: template,
            context: emptyContext,
            localeCode: "zh-Hans"
        )
        #expect(fallbackZh.contains("（未知发件人）"))
        #expect(fallbackZh.contains("（无主题）"))
        #expect(fallbackZh.contains("（未知日期）"))
        #expect(fallbackZh.contains("简体中文"))
        #expect(fallbackZh.contains("（邮件正文为空）"))
    }

    @Test func copyPromptWithoutSnippetPlaceholderAppendsCompactExcerpt() {
        let template = AiCustomPromptTemplate(
            id: "copy-no-snippet",
            name: "Quick Triage",
            category: .review,
            mode: .copyPrompt,
            instructionTemplate: "Evaluate urgency for {{sender}} regarding {{subject}}."
        )
        let context = AiPromptRenderContext(
            sender: "Bob <bob@acme.test>",
            subject: "Server Alert",
            dateText: "2027-01-01 09:00",
            outputLanguage: "English",
            bodyText: "CPU stayed above 95% for 10 minutes."
        )
        let rendered = AiCustomPromptEngine.renderInstruction(
            template: template,
            context: context,
            localeCode: "en"
        )
        #expect(rendered.contains("Evaluate urgency for Bob <bob@acme.test> regarding Server Alert."))
        #expect(rendered.contains("CPU stayed above 95% for 10 minutes."))
    }

    @Test func renderContextBuildsFromMessageDetail() {
        let detail = MessageDetail(
            summary: MessageSummary(
                id: "msg-1",
                accountId: "acc-1",
                folderPath: "INBOX",
                uid: 12,
                threadId: "thr-1",
                subject: "Roadmap Review",
                from: EmailAddress(name: "Claire", address: "claire@studio.dev"),
                to: [EmailAddress(address: "me@studio.dev")],
                dateTs: 1_798_765_200,
                snippet: "Fallback snippet",
                isRead: false,
                isStarred: false,
                isDraft: false,
                hasAttachments: false,
                needsReply: true
            ),
            cc: [],
            textBody: "Full body text for roadmap review."
        )
        let ctx = AiPromptRenderContext(detail: detail, outputLanguage: "zh-CN", localeCode: "en")
        #expect(ctx.sender == "Claire <claire@studio.dev>")
        #expect(ctx.subject == "Roadmap Review")
        #expect(!ctx.dateText.isEmpty)
        #expect(ctx.outputLanguage == "简体中文")
        #expect(ctx.bodyText == "Full body text for roadmap review.")
    }

    @Test func filterSortsPinnedFirstThenUsageAndMatchesLocalizedText() {
        let items = [
            AiCustomPromptTemplate(
                id: "unpinned-high",
                name: "Alpha Audit",
                category: .review,
                mode: .copyPrompt,
                instructionTemplate: "Check SLA",
                isBuiltIn: false,
                isPinned: false,
                usageCount: 9
            ),
            AiCustomPromptTemplate(
                id: "pinned-low",
                name: "Beta Reply",
                category: .reply,
                mode: .draftReply,
                instructionTemplate: "Say thanks",
                isBuiltIn: false,
                isPinned: true,
                usageCount: 1
            ),
            AiCustomPromptTemplate(
                id: "pinned-high",
                name: "Gamma Brief",
                category: .extract,
                mode: .copyPrompt,
                instructionTemplate: "Bullets",
                isBuiltIn: false,
                isPinned: true,
                usageCount: 5
            ),
        ]

        let sortedAll = AiCustomPromptEngine.filter(templates: items, localeCode: "en")
        #expect(sortedAll.map(\.id) == ["pinned-high", "pinned-low", "unpinned-high"])

        let pinnedOnly = AiCustomPromptEngine.filter(templates: items, pinnedOnly: true, localeCode: "en")
        #expect(pinnedOnly.map(\.id) == ["pinned-high", "pinned-low"])

        let searchMatch = AiCustomPromptEngine.filter(templates: items, query: "sla", localeCode: "en")
        #expect(searchMatch.map(\.id) == ["unpinned-high"])

        let categoryMatch = AiCustomPromptEngine.filter(templates: items, category: .reply, localeCode: "en")
        #expect(categoryMatch.map(\.id) == ["pinned-low"])
    }

    @Test func jsonExportImportRoundTripAndRejectsInvalidPayloads() throws {
        let custom = AiCustomPromptTemplate(
            id: "custom-1",
            name: "Linear\u{0007} Bug",
            icon: "ticket",
            category: .extract,
            mode: .copyPrompt,
            instructionTemplate: "Create ticket for {{subject}}\n{{snippet}}",
            isBuiltIn: false,
            isPinned: true,
            usageCount: 4,
            updatedAtTs: 1_700_000_500
        )
        let exported = try AiCustomPromptEngine.exportJSON(templates: [custom], nowTs: 1_700_000_600)
        let decodedDoc = try JSONDecoder().decode(AiPromptLibraryExportDocument.self, from: exported)
        #expect(decodedDoc.schemaVersion == 1)

        let imported = try AiCustomPromptEngine.importJSON(data: exported)
        #expect(imported.skippedCount == 0)
        #expect(imported.templates.count == 1)
        #expect(imported.templates[0].name == "Linear Bug")
        #expect(imported.templates[0].isBuiltIn == false)

        // Malformed JSON
        #expect(throws: AiPromptLibraryError.invalidJSON) {
            try AiCustomPromptEngine.importJSON(data: Data("{not json".utf8))
        }

        // Unsupported schemaVersion
        let badSchemaDoc = AiPromptLibraryExportDocument(schemaVersion: 99, templates: [custom])
        let badSchemaData = try JSONEncoder().encode(badSchemaDoc)
        #expect(throws: AiPromptLibraryError.unsupportedSchemaVersion(99)) {
            try AiCustomPromptEngine.importJSON(data: badSchemaData)
        }

        // Oversized payload (> 512 KiB)
        let oversized = Data(repeating: 0x20, count: AiCustomPromptEngine.maxImportPayloadBytes + 1)
        #expect(throws: AiPromptLibraryError.payloadTooLarge) {
            try AiCustomPromptEngine.importJSON(data: oversized)
        }

        // Too many templates (> 100)
        let tooMany = (0..<101).map { idx in
            AiCustomPromptTemplate(id: "t-\(idx)", name: "N\(idx)", instructionTemplate: "Do \(idx)")
        }
        let tooManyData = try AiCustomPromptEngine.exportJSON(templates: tooMany)
        #expect(throws: AiPromptLibraryError.tooManyTemplates(101)) {
            try AiCustomPromptEngine.importJSON(data: tooManyData)
        }

        // All invalid entries -> noValidTemplates
        let emptyItem = AiCustomPromptTemplate(id: "bad", name: "   ", instructionTemplate: "   ")
        let noValidData = try AiCustomPromptEngine.exportJSON(templates: [emptyItem])
        #expect(throws: AiPromptLibraryError.noValidTemplates) {
            try AiCustomPromptEngine.importJSON(data: noValidData)
        }
    }

    @Test @MainActor func storeCrudPinUsageBuiltInProtectionRestoreAndDemoIsolation() throws {
        let (defaults, suiteName) = makeSuiteDefaults("crud")
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = AiCustomPromptStore(defaults: defaults, isDemoMode: false)
        #expect(store.templates.count == 6)

        // Built-in delete protection
        let builtInId = store.templates[0].id
        #expect(store.deleteCustomTemplate(id: builtInId) == false)
        #expect(store.templates.count == 6)

        // Add, update, duplicate, pin, usage, delete custom
        let created = try store.addCustomTemplate(
            name: "Bug Triage",
            category: .extract,
            mode: .copyPrompt,
            icon: "ant",
            instructionTemplate: "Triage {{subject}}",
            isPinned: false
        )
        #expect(store.templates.count == 7)
        #expect(store.pinnedTemplates(localeCode: "en").contains(where: { $0.id == created.id }) == false)

        store.togglePin(id: created.id)
        store.recordUsage(id: created.id)
        #expect(store.templates.first(where: { $0.id == created.id })?.isPinned == true)
        #expect(store.templates.first(where: { $0.id == created.id })?.usageCount == 1)

        let duplicated = store.duplicateTemplate(id: builtInId, localeCode: "en")
        #expect(duplicated != nil)
        #expect(duplicated?.isBuiltIn == false)
        #expect(store.templates.count == 8)

        // Edit a built-in template and verify restoreBuiltIns restores it while preserving customs
        _ = try store.updateTemplate(
            id: builtInId,
            name: "Renamed Starter",
            category: .extract,
            mode: .copyPrompt,
            icon: "sparkles",
            instructionTemplate: "Custom override",
            isPinned: true,
            localeCode: "en"
        )
        #expect(store.templates.first(where: { $0.id == builtInId })?.resolvedName(localeCode: "zh-Hans") == "Renamed Starter")

        store.restoreBuiltIns()
        let restored = store.templates.first(where: { $0.id == builtInId })
        #expect(restored?.localizedNameKey == "builtin.exec_brief.name")
        #expect(restored?.resolvedName(localeCode: "zh-Hans") == "三要点高管简报")
        #expect(store.templates.contains(where: { $0.id == created.id }))

        // Reload from UserDefaults verifies persistence
        let reloaded = AiCustomPromptStore(defaults: defaults, isDemoMode: false)
        #expect(reloaded.templates.contains(where: { $0.id == created.id }))

        #expect(store.deleteCustomTemplate(id: created.id) == true)
        #expect(store.deleteCustomTemplate(id: duplicated!.id) == true)
        #expect(store.templates.count == 6)

        // Strict --demo isolation: never reads or writes UserDefaults
        let (demoDefaults, demoSuite) = makeSuiteDefaults("demo")
        defer { demoDefaults.removePersistentDomain(forName: demoSuite) }

        let demoStore = AiCustomPromptStore(defaults: demoDefaults, isDemoMode: true)
        #expect(demoStore.isDemoMode == true)
        #expect(demoStore.templates.count == 7) // 6 built-ins + 1 demo custom template
        _ = try demoStore.addCustomTemplate(
            name: "Demo Ephemeral",
            category: .custom,
            mode: .draftReply,
            instructionTemplate: "Reply {{sender}}"
        )
        #expect(demoDefaults.data(forKey: AiCustomPromptStore.defaultsKey) == nil)
    }

    @Test func l10nHasExactEnAndZhKeyAndPlaceholderParity() {
        let enKeys = Set(AiCustomPromptsL10n.enTable.keys)
        let zhKeys = Set(AiCustomPromptsL10n.zhHansTable.keys)
        #expect(enKeys == zhKeys)

        for key in enKeys {
            let en = AiCustomPromptsL10n.enTable[key] ?? ""
            let zh = AiCustomPromptsL10n.zhHansTable[key] ?? ""
            #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            for placeholder in AiPromptPlaceholder.allCases {
                let enHas = en.contains(placeholder.token)
                let zhHas = zh.contains(placeholder.token)
                #expect(enHas == zhHas, "Placeholder mismatch for \(key): \(placeholder.token)")
            }
        }
    }
}
