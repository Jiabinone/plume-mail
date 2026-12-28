import PlumeModels
import SwiftUI
import Translation

struct MessageDetailView: View {
    @Bindable var store: AppStore
    @Environment(\.openWindow) private var openWindow
    @State private var translationConfiguration: TranslationSession.Configuration? = nil

    var body: some View {
        Group {
            if case .smart(.tempMail) = store.selection {
                TempMailMessagesDetailView(store: store)
            } else if case .smart(.scheduled) = store.selection {
                if let item = store.outboxItems.first(where: { $0.id == store.selectedOutboxId }) {
                    scheduledDetailView(item)
                } else {
                    ContentUnavailableView(
                        store.l("scheduled.empty_detail.title"),
                        systemImage: "calendar.badge.clock",
                        description: Text(store.l("scheduled.empty_detail.description"))
                    )
                }
            } else if let detail = store.selectedDetail {
                VStack(spacing: 0) {
                    detailHeader(detail)
                    Divider()

                    // Verification Code Hero Banner
                    if let code = detail.summary.otpCode {
                        otpBanner(code: code, service: detail.summary.otpService)
                    }

                    // Remote Content / Tracker Privacy Banner
                    if detail.blockedRemoteCount > 0 && !detail.remoteAllowed {
                        privacyBanner(detail)
                    }

                    // Native Translation Control Bar
                    if store.showTranslationBar {
                        translationBar(detail)
                        Divider()
                    }

                    // Collapsible AI Assistant Drawer
                    if store.showAiPanel {
                        aiDrawer(detail)
                        Divider()
                    }

                    // Attachments Strip
                    if !detail.attachments.isEmpty {
                        attachmentsStrip(detail)
                        Divider()
                    }

                    // Thread History Bar
                    if store.threadMessages.count > 1 {
                        HStack(spacing: 6) {
                            Image(systemName: "bubble.left.and.bubble.right")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(store.lf("detail.conversation_count", Int64(store.threadMessages.count)))
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                        .background(Color.primary.opacity(0.025))
                        Divider()
                    }

                    // Body Renderer: Bilingual / Translated Reader, or Original (Sandboxed WKWebView / plain text)
                    if let translation = store.activeTranslation,
                       translation.messageId == detail.summary.id,
                       store.translationDisplayMode != .original {
                        if store.translationDisplayMode == .bilingual {
                            bilingualBodyView(detail: detail, translation: translation)
                        } else {
                            translatedBodyView(translation: translation)
                        }
                    } else if let html = detail.sanitizedHtml, !html.isEmpty {
                        EmailWebView(html: html, allowRemote: detail.remoteAllowed)
                            .padding(.horizontal, 16)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView {
                            Text(detail.textBody)
                                .font(.body)
                                .textSelection(.enabled)
                                .lineSpacing(5)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(22)
                        }
                    }
                }
            } else {
                ContentUnavailableView(
                    store.l("detail.empty.title"),
                    systemImage: "envelope.open",
                    description: Text(store.l("detail.empty.description"))
                )
            }
        }
        .onChange(of: store.systemTranslationRequestNonce) { _, _ in
            guard let pending = store.pendingSystemTranslation else { return }
            let targetLang = pending.target.localeLanguage
            if translationConfiguration == nil || translationConfiguration?.target != targetLang {
                translationConfiguration = TranslationSession.Configuration(source: nil, target: targetLang)
            } else {
                translationConfiguration?.invalidate()
            }
        }
        .translationTask(translationConfiguration) { session in
            nonisolated(unsafe) let nonIsolatedSession = session
            guard let pending = store.pendingSystemTranslation else { return }

            var requests: [TranslationSession.Request] = []
            if !pending.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                requests.append(TranslationSession.Request(sourceText: pending.subject, clientIdentifier: "subject"))
            }
            for (idx, paragraph) in pending.paragraphs.enumerated() {
                requests.append(TranslationSession.Request(sourceText: paragraph, clientIdentifier: "p-\(idx)"))
            }

            do {
                let responses = try await Self.performTranslations(nonIsolatedSession, requests: requests)
                var translatedSubject = pending.subject
                var translatedMap: [Int: String] = [:]
                var detectedSource: String? = nil

                for resp in responses {
                    if detectedSource == nil {
                        detectedSource = resp.sourceLanguage.minimalIdentifier
                    }
                    if resp.clientIdentifier == "subject" {
                        translatedSubject = resp.targetText
                    } else if let cid = resp.clientIdentifier, cid.hasPrefix("p-"),
                              let idx = Int(cid.dropFirst(2)) {
                        translatedMap[idx] = resp.targetText
                    }
                }

                let paired = pending.paragraphs.enumerated().map { idx, orig in
                    TranslatedParagraph(id: idx, original: orig, translated: translatedMap[idx] ?? orig)
                }
                let result = EmailTranslationResult(
                    messageId: pending.messageId,
                    engine: .system,
                    sourceLanguageCode: detectedSource,
                    targetLanguage: pending.target,
                    translatedSubject: translatedSubject,
                    paragraphs: paired
                )
                store.completeSystemTranslation(result)
            } catch {
                store.failSystemTranslation(
                    messageId: pending.messageId,
                    message: error.localizedDescription
                )
            }
        }
    }

    private struct SendableSessionBox: @unchecked Sendable {
        let session: TranslationSession
    }

    nonisolated private static func performTranslations(
        _ session: TranslationSession,
        requests: [TranslationSession.Request]
    ) async throws -> [TranslationSession.Response] {
        let box = SendableSessionBox(session: session)
        nonisolated(unsafe) let reqs = requests
        return try await box.session.translations(from: reqs)
    }

    private func scheduledDetailView(_ item: OutboxItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    Text(item.subject.isEmpty ? store.l("common.no_subject") : item.subject)
                        .font(.title3.weight(.semibold))
                        .textSelection(.enabled)
                    Spacer()
                    Text(item.status.localizedTitle(localeCode: store.effectiveLocaleCode))
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.blue.opacity(0.15))
                        .foregroundStyle(.blue)
                        .clipShape(Capsule())
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(store.lf("common.to_prefix", item.to.map(\.address).joined(separator: ", ")))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if let sendAt = item.sendAtTs {
                        let formatted = Date(timeIntervalSince1970: TimeInterval(sendAt)).formatted(
                            Date.FormatStyle(date: .abbreviated, time: .shortened, locale: store.effectiveLocale)
                        )
                        Label(store.lf("scheduled.send_at", formatted), systemImage: "calendar.badge.clock")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                    }
                    if let err = item.lastError, !err.isEmpty {
                        Label(err, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }

                if item.status == .scheduled || item.status == .undoWindow {
                    HStack {
                        Button(role: .destructive) {
                            Task { await store.undoSend(outboxId: item.id) }
                        } label: {
                            Label(store.l("action.cancel_send"), systemImage: "xmark.circle")
                        }
                        .buttonStyle(.bordered)
                        .tint(.red)
                        Spacer()
                    }
                    .padding(.top, 4)
                }
            }
            .padding(24)

            Divider()
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func detailHeader(_ detail: MessageDetail) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                Text(detail.summary.subject)
                    .font(.title3.weight(.semibold))
                    .textSelection(.enabled)
                Spacer()
                HStack(spacing: 5) {
                    // Reply cluster
                    Button {
                        store.prepareReply(detail: detail, replyAll: false)
                        openWindow(id: "compose")
                    } label: {
                        Image(systemName: "arrowshape.turn.up.left")
                    }
                    .help(store.l("action.reply_help"))

                    Button {
                        store.prepareReply(detail: detail, replyAll: true)
                        openWindow(id: "compose")
                    } label: {
                        Image(systemName: "arrowshape.turn.up.left.2")
                    }
                    .help(store.l("action.reply_all"))

                    Divider()
                        .frame(height: 14)
                        .padding(.horizontal, 2)

                    // Triage cluster
                    Menu {
                        Button(store.l("snooze.1h")) { Task { await store.snoozeMessage(detail.summary, hours: 1) } }
                        Button(store.l("snooze.4h")) { Task { await store.snoozeMessage(detail.summary, hours: 4) } }
                        Button(store.l("snooze.tomorrow_9am")) { Task { await store.snoozeMessage(detail.summary, hours: 18) } }
                        Button(store.l("snooze.next_week_short")) { Task { await store.snoozeMessage(detail.summary, hours: 168) } }
                    } label: {
                        Image(systemName: "clock")
                    }
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help(store.l("action.snooze"))

                    Button {
                        Task { await store.toggleStar(detail.summary) }
                    } label: {
                        Image(systemName: detail.summary.isStarred ? "star.fill" : "star")
                            .foregroundStyle(detail.summary.isStarred ? .orange : .primary)
                    }
                    .help(store.l("action.star"))

                    Button {
                        Task { await store.archiveMessage(detail.summary) }
                    } label: {
                        Image(systemName: "archivebox")
                    }
                    .help(store.l("action.archive_help"))

                    Divider()
                        .frame(height: 14)
                        .padding(.horizontal, 2)

                    // Intelligence cluster
                    Button {
                        if store.showTranslationBar {
                            store.dismissTranslation()
                        } else {
                            Task { await store.requestTranslation(for: detail) }
                        }
                    } label: {
                        Image(systemName: "translate")
                            .foregroundStyle(store.showTranslationBar ? .blue : .primary)
                    }
                    .tint(store.showTranslationBar ? .blue : nil)
                    .help(store.l("translation.button_help"))

                    Button {
                        withAnimation(PlumeMotion.standard) {
                            store.showAiPanel.toggle()
                        }
                    } label: {
                        Image(systemName: "sparkles")
                            .foregroundStyle(store.showAiPanel ? .indigo : .primary)
                    }
                    .tint(store.showAiPanel ? .indigo : nil)
                    .help(store.l("ai.title"))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            HStack(spacing: 12) {
                Circle()
                    .fill(deterministicAvatarColor(for: detail.summary.from.address).gradient)
                    .frame(width: 36, height: 36)
                    .overlay(
                        Text(initials(for: detail.summary.from.displayLabel))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(detail.summary.from.displayLabel)
                            .font(.subheadline.weight(.semibold))
                        Text("<\(detail.summary.from.address)>")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    let toStr = detail.summary.to.map(\.displayLabel).joined(separator: ", ")
                    Text(store.lf("common.to_prefix", toStr.isEmpty ? store.l("common.me") : toStr))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(detail.summary.date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: store.effectiveLocale)))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }

    private func translationBar(_ detail: MessageDetail) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "translate")
                    .foregroundStyle(.blue)

                Picker("", selection: $store.translationDisplayMode) {
                    ForEach(TranslationDisplayMode.allCases) { mode in
                        Text(mode.localizedTitle(localeCode: store.effectiveLocaleCode)).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)
                .frame(maxWidth: 220)

                Spacer(minLength: 8)

                Menu {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Button {
                            Task {
                                await store.requestTranslation(
                                    for: detail,
                                    target: lang,
                                    engine: store.activeTranslationEngine
                                )
                            }
                        } label: {
                            HStack {
                                Text(lang.nativeName)
                                if lang == store.activeTranslationTarget {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(store.activeTranslationTarget.nativeName)
                            .font(.caption.weight(.medium))
                    }
                }
                .fixedSize()
                .controlSize(.small)
                .help(store.l("translation.target_label"))

                Menu {
                    ForEach(TranslationEngine.allCases) { engine in
                        Button {
                            Task {
                                await store.requestTranslation(
                                    for: detail,
                                    target: store.activeTranslationTarget,
                                    engine: engine
                                )
                            }
                        } label: {
                            HStack {
                                Text(engine.localizedTitle(localeCode: store.effectiveLocaleCode))
                                if engine == store.activeTranslationEngine {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    Text(store.activeTranslationEngine.localizedTitle(localeCode: store.effectiveLocaleCode))
                        .font(.caption.weight(.medium))
                }
                .fixedSize()
                .controlSize(.small)
                .help(store.l("translation.engine_label"))

                Button {
                    store.dismissTranslation()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(store.l("translation.close"))
            }

            if store.translationLoading {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(
                        store.activeTranslationEngine == .system
                            ? store.l("translation.loading_system")
                            : store.l("translation.loading_ai")
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }

            if let err = store.translationError {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                    Text(err)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    Spacer()
                    Button(store.l("translation.retry")) {
                        Task {
                            await store.requestTranslation(
                                for: detail,
                                target: store.activeTranslationTarget,
                                engine: store.activeTranslationEngine
                            )
                        }
                    }
                    .controlSize(.small)
                    if store.activeTranslationEngine == .system {
                        Button(store.l("translation.try_ai")) {
                            Task {
                                await store.requestTranslation(
                                    for: detail,
                                    target: store.activeTranslationTarget,
                                    engine: .ai
                                )
                            }
                        }
                        .controlSize(.small)
                        .buttonStyle(.borderedProminent)
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 9)
        .background(Color.blue.opacity(0.07))
    }

    private func bilingualBodyView(detail: MessageDetail, translation: EmailTranslationResult) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(detail.summary.subject)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                    Text(translation.translatedSubject)
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.045))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                ForEach(translation.paragraphs) { paragraph in
                    VStack(alignment: .leading, spacing: 6) {
                        if !paragraph.original.isEmpty {
                            Text(paragraph.original)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .lineSpacing(4)
                                .textSelection(.enabled)
                        }
                        if !paragraph.translated.isEmpty {
                            HStack(alignment: .top, spacing: 10) {
                                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                    .fill(Color.accentColor.opacity(0.75))
                                    .frame(width: 2.5)
                                Text(paragraph.translated)
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                    .lineSpacing(5)
                                    .textSelection(.enabled)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(22)
        }
    }

    private func translatedBodyView(translation: EmailTranslationResult) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(translation.translatedSubject)
                    .font(.title3.weight(.semibold))
                    .textSelection(.enabled)

                ForEach(translation.paragraphs) { paragraph in
                    if !paragraph.translated.isEmpty {
                        Text(paragraph.translated)
                            .font(.body)
                            .lineSpacing(6)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(22)
        }
    }

    private func otpBanner(code: String, service: String?) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "key.fill")
                .foregroundStyle(.teal)
            VStack(alignment: .leading, spacing: 1) {
                Text(service.map { store.lf("otp.banner_service", $0) } ?? store.l("otp.banner_detected"))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(code)
                    .font(.title3.monospaced().weight(.bold))
                    .textSelection(.enabled)
            }
            Spacer()
            Button {
                store.copyOtp(code)
            } label: {
                Label(store.l("action.copy_code"), systemImage: "doc.on.doc")
            }
            .buttonStyle(.borderedProminent)
            .tint(.teal)
            .controlSize(.small)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(Color.teal.opacity(0.10))
    }

    private func privacyBanner(_ detail: MessageDetail) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "shield.lefthalf.filled")
                .foregroundStyle(.orange)
            Text(store.lf("privacy.blocked_banner", Int64(detail.blockedRemoteCount)))
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button(store.l("privacy.load_once")) {
                Task { await store.loadMessageDetail(id: detail.summary.id, allowRemote: true) }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            Button(store.l("privacy.trust_sender")) {
                Task { await store.trustSenderAndReload(detail.summary.from.address) }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(Color.orange.opacity(0.09))
    }

    private func attachmentsStrip(_ detail: MessageDetail) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(detail.attachments) { att in
                    Button {
                        Task { await store.downloadAndPreviewAttachment(messageId: detail.summary.id, partId: att.partId) }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "doc.fill")
                                .foregroundStyle(.blue)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(att.filename)
                                    .font(.caption.weight(.medium))
                                Text(ByteCountFormatter.string(fromByteCount: Int64(att.sizeBytes), countStyle: .file))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.primary.opacity(0.05))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
        }
    }

    private func aiDrawer(_ detail: MessageDetail) -> some View {
        let targetLang = store.preferredAiTargetLanguage
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Label(store.l("ai.title"), systemImage: "sparkles")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.indigo)
                Spacer()
                Button(store.l("ai.summarize")) { Task { await store.runAiSummarize() } }
                Button(store.l("ai.translate")) {
                    Task {
                        let mapped = TranslationTargetLanguage.from(code: targetLang)
                        await store.requestTranslation(for: detail, target: mapped, engine: .ai)
                    }
                }
                Button(store.l("ai.extract_todos")) { Task { await store.runAiTodos() } }
                Button(store.l("ai.draft_reply")) {
                    Task {
                        if let draft = await store.runAiDraftReply() {
                            store.composeState = ComposeDraftState(
                                accountId: detail.summary.accountId,
                                to: detail.summary.from.address,
                                subject: draft.subject,
                                body: draft.body,
                                inReplyTo: detail.summary.messageIdHeader
                            )
                            openWindow(id: "compose")
                        }
                    }
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            if store.aiLoading {
                ProgressView(store.l("ai.analyzing"))
                    .controlSize(.small)
            }
            if let err = store.aiError {
                Text(err).font(.caption).foregroundStyle(.red)
            }
            if let sum = store.aiSummary {
                VStack(alignment: .leading, spacing: 4) {
                    Text(sum.tldr).font(.callout.weight(.medium))
                    ForEach(sum.bulletPoints, id: \.self) { bp in
                        Text("• \(bp)").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            if !store.aiTodos.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(store.l("ai.action_items")).font(.caption.weight(.semibold))
                    ForEach(store.aiTodos) { todo in
                        HStack {
                            Image(systemName: "checklist")
                            Text(todo.task)
                            if let due = todo.dueHint {
                                Text("(\(due))").foregroundStyle(.secondary)
                            }
                        }
                        .font(.caption)
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color.indigo.opacity(0.06))
    }
}
