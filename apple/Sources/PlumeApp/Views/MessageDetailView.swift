import PlumeModels
import SwiftUI

struct MessageDetailView: View {
    @Bindable var store: AppStore
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if case .smart(.tempMail) = store.selection {
            TempMailView(store: store)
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
                        Text("Conversation · \(store.threadMessages.count) messages")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .background(Color.primary.opacity(0.025))
                    Divider()
                }

                // Body Renderer (Sandboxed WKWebView for HTML or crisp native ScrollView for plain text)
                if let html = detail.sanitizedHtml, !html.isEmpty {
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
                "Select a Message",
                systemImage: "envelope.open",
                description: Text("Choose an email from the list or press ⌘N to compose.")
            )
        }
    }

    private func detailHeader(_ detail: MessageDetail) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                Text(detail.summary.subject)
                    .font(.title3.weight(.semibold))
                    .textSelection(.enabled)
                Spacer()
                HStack(spacing: 6) {
                    Button {
                        store.prepareReply(detail: detail, replyAll: false)
                        openWindow(id: "compose")
                    } label: {
                        Image(systemName: "arrowshape.turn.up.left")
                    }
                    .help("Reply (⌘R)")

                    Button {
                        store.prepareReply(detail: detail, replyAll: true)
                        openWindow(id: "compose")
                    } label: {
                        Image(systemName: "arrowshape.turn.up.left.2")
                    }
                    .help("Reply All")

                    Menu {
                        Button("In 1 Hour") { Task { await store.snoozeMessage(detail.summary, hours: 1) } }
                        Button("Later Today (4h)") { Task { await store.snoozeMessage(detail.summary, hours: 4) } }
                        Button("Tomorrow 9:00 AM") { Task { await store.snoozeMessage(detail.summary, hours: 18) } }
                        Button("Next Week") { Task { await store.snoozeMessage(detail.summary, hours: 168) } }
                    } label: {
                        Image(systemName: "clock")
                    }
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Snooze")

                    Button {
                        Task { await store.toggleStar(detail.summary) }
                    } label: {
                        Image(systemName: detail.summary.isStarred ? "star.fill" : "star")
                            .foregroundStyle(detail.summary.isStarred ? .yellow : .primary)
                    }
                    .help("Star")

                    Button {
                        Task { await store.archiveMessage(detail.summary) }
                    } label: {
                        Image(systemName: "archivebox")
                    }
                    .help("Archive (E)")

                    Button {
                        withAnimation(PlumeMotion.standard) {
                            store.showAiPanel.toggle()
                        }
                    } label: {
                        Image(systemName: "sparkles")
                            .foregroundStyle(store.showAiPanel ? .indigo : .primary)
                    }
                    .help("AI Assistant")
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
                    Text("To: \(toStr.isEmpty ? "Me" : toStr)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(detail.summary.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }

    private func otpBanner(code: String, service: String?) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "key.fill")
                .foregroundStyle(.teal)
            VStack(alignment: .leading, spacing: 1) {
                Text(service.map { "\($0) Verification Code" } ?? "Verification Code Detected")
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
                Label("Copy Code", systemImage: "doc.on.doc")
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
            Text("Blocked \(detail.blockedRemoteCount) remote images/tracking pixels to protect your privacy.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Load Once") {
                Task { await store.loadMessageDetail(id: detail.summary.id, allowRemote: true) }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            Button("Always Trust Sender") {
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
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Label("AI Assistant", systemImage: "sparkles")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.indigo)
                Spacer()
                Button("Summarize") { Task { await store.runAiSummarize() } }
                Button("Translate (ZH)") { Task { await store.runAiTranslate(lang: "zh-CN") } }
                Button("Extract Todos") { Task { await store.runAiTodos() } }
                Button("Draft Reply") {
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
                ProgressView("Analyzing email...")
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
            if let tr = store.aiTranslation {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Translation (\(tr.targetLanguage)): \(tr.translatedSubject)")
                        .font(.caption.weight(.semibold))
                    Text(tr.translatedBody)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(6)
                }
            }
            if !store.aiTodos.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Action Items").font(.caption.weight(.semibold))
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
