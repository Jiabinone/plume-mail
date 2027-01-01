import Foundation
import PlumeModels
@testable import PlumeProductivityKit
import Testing

// MARK: - Helpers

private func makeActionTestDetail(
    id: String = "work:INBOX:500",
    subject: String = "Project Update",
    fromName: String? = "Alice Chen",
    fromAddress: String = "alice@studio.example.com",
    folderPath: String = "INBOX",
    isDraft: Bool = false,
    otpCode: String? = nil,
    category: MailCategory = .primary,
    textBody: String = "",
    htmlBody: String? = nil
) -> MessageDetail {
    let summary = MessageSummary(
        id: id,
        accountId: "work",
        folderPath: folderPath,
        uid: 500,
        threadId: "thread-500",
        subject: subject,
        from: EmailAddress(name: fromName, address: fromAddress),
        to: [EmailAddress(name: "Jiabin", address: "jiabin@studio.example.com")],
        dateTs: 1_767_168_000,
        snippet: String(textBody.prefix(80)),
        isRead: false,
        isStarred: false,
        isDraft: isDraft,
        hasAttachments: false,
        needsReply: true,
        otpCode: otpCode,
        category: category
    )
    return MessageDetail(
        summary: summary,
        cc: [],
        textBody: textBody,
        htmlBody: htmlBody
    )
}

private func makeTempTaskStoreURL(name: String = UUID().uuidString) -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent("plume-action-tasks-tests-\(name)", isDirectory: true)
        .appendingPathComponent("action-tasks.json")
}

// MARK: - Extraction Tests

@Test("Extracts English imperative & request action items with due hints")
func extractsEnglishActionItems() {
    let detail = makeActionTestDetail(
        subject: "Q1 Contract & Budget",
        textBody: """
        Hi Jiabin,

        Please review the attached contract before 5pm.
        Could you approve the Q1 budget by Friday?
        - [ ] Confirm vendor onboarding details

        Let me know if you have any questions.
        """
    )

    let tasks = EmailActionTaskExtractor.extract(from: detail)
    #expect(tasks.count == 3)
    #expect(tasks[0].title.contains("review the attached contract"))
    #expect(tasks[0].dueHint?.lowercased() == "before 5pm")
    #expect(tasks[0].dueDateTs != nil)
    #expect(tasks[1].title.contains("approve the Q1 budget"))
    #expect(tasks[1].dueHint?.lowercased() == "by friday")
    #expect(tasks[1].dueDateTs != nil)
    #expect(tasks[2].title == "Confirm vendor onboarding details")
}

@Test("Extracts Simplified Chinese action items and contextual numbered list")
func extractsChineseActionItemsAndListContext() {
    let detail = makeActionTestDetail(
        subject: "Re: Plume macOS 原生客户端视觉与交互定稿评审",
        fromName: "林知遥",
        fromAddress: "zhiyao.lin@studio.example.com",
        textBody: """
        Hi Jiabin,

        三栏毛玻璃和验证码胶囊的质感很克制，整体阅读节奏很舒服。

        附件是更新后的图标规范与快捷键对照表，有两个细节需要你拍板：
        1. 撤销发送默认窗口是否保持 5 秒（可在偏好设置调成 10 秒/20 秒）
        2. 远程追踪像素默认拦截后，是否同时在邮件顶部提供「始终信任此发件人」一键按钮

        方便的话今天下午 4 点前回复确认一下？

        Best,
        知遥
        """
    )

    let tasks = EmailActionTaskExtractor.extract(from: detail)
    #expect(tasks.count == 3)
    #expect(tasks[0].title.contains("撤销发送默认窗口是否保持 5 秒"))
    #expect(tasks[1].title.contains("始终信任此发件人"))
    #expect(tasks[2].title.contains("今天下午 4 点前回复确认一下"))
    #expect(tasks[2].dueHint == "今天下午 4 点前")
    #expect(tasks[2].dueDateTs != nil)
}

@Test("Strips quoted replies and signatures cleanly")
func stripsQuotedRepliesAndSignatures() {
    let detail = makeActionTestDetail(
        textBody: """
        Please send the signed NDA by tomorrow.

        -- 
        Alice Chen
        Please call my assistant if needed.

        On Wed, Dec 30, 2026 at 10:00 AM Bob wrote:
        > Could you review the old draft?
        > TODO: Old quoted task that must be ignored
        """
    )

    let tasks = EmailActionTaskExtractor.extract(from: detail)
    #expect(tasks.count == 1)
    #expect(tasks[0].title.contains("signed NDA"))
    #expect(tasks[0].dueHint?.lowercased() == "by tomorrow")
}

@Test("Falls back to HTML stripping when plain text is empty")
func extractsFromHtmlWhenTextEmpty() {
    let detail = makeActionTestDetail(
        textBody: "",
        htmlBody: """
        <div>
          <p>Hi team,</p>
          <ul>
            <li>Please verify the release checksums before EOD</li>
            <li>Submit final release notes</li>
          </ul>
          <blockquote><p>Please ignore old quoted task</p></blockquote>
        </div>
        """
    )

    let tasks = EmailActionTaskExtractor.extract(from: detail)
    #expect(tasks.count == 2)
    #expect(tasks[0].title.contains("verify the release checksums"))
    #expect(tasks[0].dueHint?.lowercased() == "before eod")
    #expect(tasks[1].title == "Submit final release notes")
}

@Test("Suppresses OTP, promotional, newsletter, draft, and automated emails")
func suppressesNoiseCategoriesAndSenders() {
    let otp = makeActionTestDetail(
        fromAddress: "noreply@github.com",
        otpCode: "482910",
        textBody: "Please enter verification code 482910."
    )
    let promo = makeActionTestDetail(
        fromAddress: "offers@store.example.com",
        category: .promotions,
        textBody: "Please confirm your 50% discount before midnight!"
    )
    let newsletter = makeActionTestDetail(
        fromAddress: "digest@weekly.io",
        category: .newsletters,
        textBody: "1. Review top stories of the week."
    )
    let draft = makeActionTestDetail(
        isDraft: true,
        textBody: "TODO: Finish draft before sending."
    )
    let automated = makeActionTestDetail(
        fromAddress: "no-reply@alerts.example.com",
        textBody: "Please check your account activity."
    )

    #expect(EmailActionTaskExtractor.extract(from: otp).isEmpty)
    #expect(EmailActionTaskExtractor.extract(from: promo).isEmpty)
    #expect(EmailActionTaskExtractor.extract(from: newsletter).isEmpty)
    #expect(EmailActionTaskExtractor.extract(from: draft).isEmpty)
    #expect(EmailActionTaskExtractor.extract(from: automated).isEmpty)
}

@Test("Caps extracted tasks at 6 and deduplicates repeated items")
func capsAndDeduplicatesTasks() {
    let detail = makeActionTestDetail(
        textBody: """
        - [ ] Please review doc 1
        - [ ] Please review doc 1
        - [ ] Please review doc 2
        - [ ] Please review doc 3
        - [ ] Please review doc 4
        - [ ] Please review doc 5
        - [ ] Please review doc 6
        - [ ] Please review doc 7
        """
    )

    let tasks = EmailActionTaskExtractor.extract(from: detail)
    #expect(tasks.count == 6)
}

// MARK: - Persistence & Markdown Export Tests

@Test("EmailActionTaskStore persists CRUD, dismissal, and export markers")
func storePersistsCrudAndDismissals() {
    let url = makeTempTaskStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

    let msgId = "work:INBOX:201"
    let extracted = [
        EmailActionTask(id: "task-a", title: "Confirm design sign-off", dueHint: "by Friday"),
        EmailActionTask(id: "task-b", title: "Share release checklist"),
    ]

    let store = EmailActionTaskStore(storageURL: url)
    var current = store.tasks(for: msgId, extracted: extracted)
    #expect(current.count == 2)

    current = store.toggleCompleted(messageId: msgId, taskId: "task-a", currentTasks: current)
    #expect(current.first(where: { $0.id == "task-a" })?.isCompleted == true)

    current = store.addTask(messageId: msgId, title: "Follow up with QA", currentTasks: current)
    #expect(current.count == 3)
    #expect(current.last?.isUserCreated == true)

    current = store.deleteTask(messageId: msgId, taskId: "task-b", currentTasks: current)
    #expect(current.count == 2)

    current = store.markExported(messageId: msgId, taskIds: Set(["task-a"]), currentTasks: current)
    #expect(current.first(where: { $0.id == "task-a" })?.exportedToReminders == true)

    // Reload from disk and merge with original extracted list: dismissed task-b stays hidden
    let reloaded = EmailActionTaskStore(storageURL: url)
    let merged = reloaded.tasks(for: msgId, extracted: extracted)
    #expect(merged.count == 2)
    #expect(merged.contains(where: { $0.id == "task-b" }) == false)
    #expect(merged.first(where: { $0.id == "task-a" })?.isCompleted == true)
    #expect(merged.first(where: { $0.id == "task-a" })?.exportedToReminders == true)
    #expect(merged.contains(where: { $0.title == "Follow up with QA" && $0.isUserCreated }))

    // Reset restores dismissed extracted item while preserving user-created task
    let restored = reloaded.resetExtracted(messageId: msgId, extracted: extracted)
    #expect(restored.count == 3)
    #expect(restored.contains(where: { $0.id == "task-b" }))
    #expect(restored.contains(where: { $0.title == "Follow up with QA" }))
}

@Test("Storage URL honors PLUME_HOME and isolates --demo from Application Support")
func storagePathHonorsPlumeHomeAndDemoIsolation() {
    let customHome = "/tmp/plume-custom-home-test"
    let homeURL = EmailActionTaskStore.defaultStorageURL(
        environment: ["PLUME_HOME": customHome],
        isDemoMode: false,
        commandLineArguments: ["PlumeApp"]
    )
    #expect(homeURL.path == "\(customHome)/action-tasks.json")

    let demoURL = EmailActionTaskStore.defaultStorageURL(
        environment: [:],
        isDemoMode: true,
        commandLineArguments: ["PlumeApp"],
        pid: 4242
    )
    #expect(demoURL.path.contains("plume-demo-4242"))
    #expect(!demoURL.path.contains("Application Support"))

    let flagDemoURL = EmailActionTaskStore.defaultStorageURL(
        environment: [:],
        isDemoMode: false,
        commandLineArguments: ["PlumeApp", "--demo"],
        pid: 9001
    )
    #expect(flagDemoURL.path.contains("plume-demo-9001"))

    let prodURL = EmailActionTaskStore.defaultStorageURL(
        environment: [:],
        isDemoMode: false,
        commandLineArguments: ["PlumeApp"]
    )
    #expect(prodURL.path.hasSuffix("PlumeMail/action-tasks.json"))
}

@Test("Exports standard Markdown checklist with plume:// deep link")
func exportsMarkdownChecklistWithDeepLink() {
    let tasks = [
        EmailActionTask(id: "t1", title: "Review contract", dueHint: "by Friday", isCompleted: false),
        EmailActionTask(id: "t2", title: "Send reply", isCompleted: true),
    ]
    let markdown = EmailActionTaskExtractor.exportMarkdownChecklist(
        subject: "Q1 Review",
        messageId: "work:INBOX:207",
        accountId: "work",
        tasks: tasks
    )

    #expect(markdown.contains("### Q1 Review ([Plume](plume://message/work%3AINBOX%3A207?account=work))"))
    #expect(markdown.contains("- [ ] Review contract (by Friday)"))
    #expect(markdown.contains("- [x] Send reply"))
}

// MARK: - Localization Parity Tests

@Test("EmailActionTaskL10n maintains 100% EN / ZH-Hans key parity")
func l10nKeysAreAlignedBetweenEnglishAndChinese() {
    let enKeys = Set(EmailActionTaskL10n.enTable.keys)
    let zhKeys = Set(EmailActionTaskL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    for key in enKeys {
        let enValue = EmailActionTaskL10n.string(key, localeCode: "en")
        let zhValue = EmailActionTaskL10n.string(key, localeCode: "zh-Hans")
        #expect(!enValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zhValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }
}
