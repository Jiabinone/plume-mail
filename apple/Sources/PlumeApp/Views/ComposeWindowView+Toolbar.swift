import AppKit
import PlumeModels
import PlumeAppCore
import PlumeComposeUI
import PlumeComposeKit
import SwiftUI

extension ComposeWindowView {
    // MARK: - Floating Footer Toolbar

    var footerToolbar: some View {
        PlumeFloatingBar(
            shape: .rounded(PlumeMetrics.radiusMd),
            borderColor: palette.isDark ? nil : palette.borderSubtle,
            horizontalPadding: 10,
            verticalPadding: PlumeMetrics.space2
        ) {
            ViewThatFits(in: .horizontal) {
                footerToolbarRow(tier: .regular)
                footerToolbarRow(tier: .compactSecondary)
                footerToolbarRow(tier: .compactAllSecondary)
            }
        }
    }

    private func footerToolbarRow(tier: ComposeFooterDensityTier) -> some View {
        HStack(spacing: CGFloat(tier.itemSpacing)) {
            HStack(spacing: 6) {
                let reminder = store.lf("compose.followup_toggle", Int64(followUpDays))
                Toggle(followUpEnabled ? store.l("action.follow_up") : reminder, isOn: $followUpEnabled)
                    .toggleStyle(.checkbox)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.isDark ? palette.inkPrimary.opacity(0.84) : palette.inkSecondary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                if followUpEnabled {
                    Picker(store.l("action.follow_up"), selection: $followUpDays) {
                        ForEach([1, 3, 5, 7], id: \.self) { days in
                            Text(store.lf("compose.followup_days", Int64(days))).tag(days)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 60)
                }
            }
            .fixedSize(horizontal: true, vertical: false)

            Spacer(minLength: CGFloat(tier.spacerMinLength))

            if store.isStreamingDraft {
                HStack(spacing: 6) {
                    if reduceMotion {
                        Circle()
                            .fill(palette.accentAi)
                            .frame(width: 6, height: 6)
                    } else {
                        ProgressView()
                            .controlSize(.mini)
                            .scaleEffect(0.75)
                            .frame(width: 12, height: 12)
                    }
                    Text(store.l("ai.stream.drafting"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentAi)
                        .lineLimit(1)
                    Button {
                        store.cancelActiveDraftStream()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 8.5, weight: .semibold))
                            Text(store.l("ai.stream.stop"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.medium)
                                .lineLimit(1)
                        }
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                                .fill(palette.accentAi.opacity(palette.isDark ? 0.22 : 0.14))
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                    .keyboardShortcut(.cancelAction)
                    .help(store.l("ai.stream.stop_help"))
                    .accessibilityLabel(store.l("ai.stream.stop_help"))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .fill(palette.accentAiSoft)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .strokeBorder(palette.accentAi.opacity(0.28), lineWidth: 1)
                )
                .transition(.opacity)
            }

            if isSending {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.small)
                    Text(store.l("compose.sending"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                .transition(.opacity)
            }

            attachButton

            if tier.usesOverflowPopover {
                // 这些工具各自持有弹窗或工作表，保留 SwiftUI 视图作为稳定的展示锚点。
                ComposeFooterSecondaryActionsPopover(label: store.l("compose.more_actions")) {
                    secondaryActionButtons(tier: tier)
                }
            } else {
                secondaryActionButtons(tier: tier)
            }

            templatesButton(compact: !tier.showsTemplatesLabel)
            polishMenu(compact: !tier.showsPolishLabel)
            translateMenu(compact: !tier.showsTranslateLabel)
            scheduleMenu(compact: !tier.showsScheduleLabel)

            sendPrimaryButton
        }
    }

    private func secondaryActionButtons(tier: ComposeFooterDensityTier) -> some View {
        Group {
            ComposeDraftHistoryButton(store: store, onRestored: {
                draftSaved = false
                scheduleDraftAutosave()
            })
            ComposeMeetingTimesButton(store: store, isMarkdown: formatMode == .markdown, onInserted: {
                draftSaved = false
                scheduleDraftAutosave()
            })
            ComposeCalendarInviteButton(store: store, isMarkdown: formatMode == .markdown, onDraftMutated: {
                draftSaved = false
                scheduleDraftAutosave()
            })
            ComposeMailMergeButton(
                store: store,
                isMarkdown: formatMode == .markdown,
                followUpDays: followUpEnabled ? followUpDays : nil,
                contactStore: contactStore,
                onDraftMutated: {
                    draftSaved = false
                    scheduleDraftAutosave()
                },
                onBatchEnqueued: { autocompleteRevision += 1 }
            )
            ComposeQuoteCleanerButton(store: store, compact: tier == .compactAllSecondary, onMutated: {
                draftSaved = false
                scheduleDraftAutosave()
            })
            ComposeReplyCoverageAiButtonView(store: store, compact: tier == .compactAllSecondary, onDraftMutated: {
                draftSaved = false
                scheduleDraftAutosave()
            })
            ComposeDualLanguageAudienceButtonView(store: store, isMarkdown: formatMode == .markdown, compact: tier == .compactAllSecondary, onDraftMutated: {
                draftSaved = false
                scheduleDraftAutosave()
            })
            ComposeLiveMirrorButtonView(store: store, compact: tier == .compactAllSecondary, onDraftMutated: {
                draftSaved = false
                scheduleDraftAutosave()
            })
            ComposeDiplomaticLadderButtonView(store: store, compact: tier == .compactAllSecondary, onDraftMutated: {
                draftSaved = false
                scheduleDraftAutosave()
            })
            ComposeCommitmentGateButtonView(store: store, compact: tier == .compactAllSecondary, onDraftMutated: {
                draftSaved = false
                scheduleDraftAutosave()
            })
            ComposeNativeProofreaderButtonView(store: store, compact: tier == .compactAllSecondary, onDraftMutated: {
                draftSaved = false
                scheduleDraftAutosave()
            })
            ComposeConsistencyAuditButtonView(store: store, compact: tier == .compactAllSecondary, onDraftMutated: {
                draftSaved = false
                scheduleDraftAutosave()
            })
            ComposeBilingualCowriterButtonView(store: store, compact: tier == .compactAllSecondary, onDraftMutated: {
                draftSaved = false
                scheduleDraftAutosave()
            })
            ComposeFollowUpSequenceButtonView(store: store, compact: tier == .compactAllSecondary, onDraftMutated: {
                draftSaved = false
                scheduleDraftAutosave()
            })
        }
    }

    private var attachButton: some View {
        let count = store.composeState.attachments.count
        let isActive = count > 0
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return Button {
            openAttachmentPicker()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "paperclip")
                    .font(.system(size: 12, weight: .medium))
                if isActive {
                    Text("\(count)")
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(
                            Capsule()
                                .fill(palette.accentPrimary.opacity(palette.isDark ? 0.22 : 0.14))
                        )
                }
            }
            .foregroundStyle(isActive ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, isActive ? 7 : 8)
            .padding(.vertical, 6)
            .background(
                pillShape.fill(isActive ? palette.accentPrimarySoft : palette.surfaceSubtle)
            )
            .overlay(
                pillShape.strokeBorder(
                    isActive
                        ? palette.accentPrimary.opacity(0.32)
                        : palette.borderStrong.opacity(0.72),
                    lineWidth: 1
                )
            )
            .contentShape(pillShape)
        }
        .buttonStyle(PlumePressButtonStyle())
        .fixedSize()
        .help(store.l("compose.attach.button_help"))
        .accessibilityLabel(store.l("compose.attach.button_help"))
    }

    private func templatesButton(compact: Bool) -> some View {
        let isActive = showTemplatesPopover
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return Button {
            showTemplatesPopover.toggle()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "text.insert")
                    .font(.system(size: 12, weight: .medium))
                if !compact {
                    Text(store.l("compose.templates.button"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }
            }
            .foregroundStyle(isActive ? palette.accentPrimary : palette.inkPrimary)
            .padding(.horizontal, compact ? 8 : 8.5)
            .padding(.vertical, 6)
            .background(
                pillShape.fill(isActive ? palette.accentPrimarySoft : palette.surfaceSubtle)
            )
            .overlay(
                pillShape.strokeBorder(
                    isActive
                        ? palette.accentPrimary.opacity(0.32)
                        : palette.borderStrong.opacity(0.72),
                    lineWidth: 1
                )
            )
            .contentShape(pillShape)
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize()
        .help(store.l("compose.templates.help"))
        .accessibilityLabel(store.l("compose.templates.help"))
        .popover(isPresented: $showTemplatesPopover, arrowEdge: .top) {
            ReplyTemplatesPopover(
                store: store,
                onInsert: { template in
                    store.insertReplyTemplateIntoCompose(template)
                    draftSaved = false
                    scheduleDraftAutosave()
                },
                onDismiss: {
                    showTemplatesPopover = false
                }
            )
        }
    }

    var shouldShowDemoAttachmentBudgetBar: Bool {
        ComposeAttachmentBudgetBarView.isDemoBudgetPreviewEnabled(
            isDemoMode: store.isDemoMode || CommandLine.arguments.contains("--demo")
        )
    }

    var attachmentStrip: some View {
        ComposeAttachmentBudgetBarView(
            attachments: store.composeState.attachments,
            localeCode: store.effectiveLocaleCode,
            isDemoMode: store.isDemoMode || CommandLine.arguments.contains("--demo"),
            onRemove: { id in
                Task {
                    await store.removeComposeAttachment(id: id)
                }
            },
            onClearFailed: { ids in
                Task {
                    for id in ids {
                        await store.removeComposeAttachment(id: id)
                    }
                }
            },
            onInspectImagePrivacy: { store.imagePrivacySummary(for: $0) },
            onIsImageCleaned: { store.isComposeImagePrivacyCleaned(id: $0) },
            onLastImageOptimizationResult: { store.lastComposeImageOptimizationResult(id: $0) },
            onOptimizeImage: { id, options in
                await store.optimizeComposeAttachment(id: id, options: options)
            },
            onOptimizeAllImages: { options in
                await store.optimizeAllComposeImages(options: options)
            },
            watermarkRecipientHint: store.watermarkRecipientHint(),
            onIsAttachmentWatermarked: { store.isComposeAttachmentWatermarked(id: $0) },
            onLastWatermarkResult: { store.lastComposeWatermarkResult(id: $0) },
            onLoadWatermarkSourceData: { store.watermarkSourceData(for: $0) },
            onApplyWatermark: { id, options in
                await store.applyWatermarkToComposeAttachment(id: id, options: options)
            },
            composeSubject: store.composeState.subject,
            composeBody: store.composeState.body,
            onIsPdfEncrypted: { store.isComposePdfEncrypted(id: $0) },
            onLastPdfEncryptResult: { store.lastComposePdfEncryptResult(id: $0) },
            onActivePdfPasswords: { store.activePdfPasswordsForLeakGuard() },
            onEncryptPdfAttachment: { id, options in
                await store.encryptComposePdfAttachment(id: id, options: options)
            },
            store: store,
            onInsertCoverNote: { snippet in
                let updated = ComposeAttachmentAiAuditorEngine.insertCoverNote(
                    snippet,
                    into: store.composeState.body,
                    signature: store.activeComposeSignature
                )
                guard updated != store.composeState.body else { return }
                store.composeState.body = updated
                draftSaved = false
                scheduleDraftAutosave()
            }
        )
    }

    var dropTargetOverlay: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return ZStack {
            shape
                .fill(palette.accentPrimarySoft.opacity(palette.isDark ? 0.48 : 0.62))
                .overlay(
                    shape.strokeBorder(
                        palette.accentPrimary.opacity(0.75),
                        style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])
                    )
                )
                .padding(10)

            HStack(spacing: 8) {
                Image(systemName: "paperclip")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                Text(store.l("compose.attach.drop_hint"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                Capsule()
                    .fill(palette.surfaceCard)
            )
            .overlay(
                Capsule()
                    .strokeBorder(palette.accentPrimary.opacity(0.35), lineWidth: 1)
            )
            .plumeShadow(palette.shadowAmbient)
        }
        .allowsHitTesting(false)
        .transition(.opacity)
    }

    private var sendPrimaryButton: some View {
        let isDisabled = !canSendNow
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        return Button {
            Task {
                await performSend(sendAt: nil)
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                Text(store.l("compose.send"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(
                isDisabled
                    ? palette.inkOnAccent.opacity(palette.isDark ? 0.68 : 0.88)
                    : palette.inkOnAccent
            )
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(
                pillShape.fill(
                    isDisabled
                        ? palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.45)
                        : palette.accentPrimary
                )
            )
            .overlay(
                pillShape.strokeBorder(
                    isDisabled
                        ? palette.accentPrimary.opacity(palette.isDark ? 0.32 : 0.24)
                        : Color.white.opacity(palette.isDark ? 0.20 : 0.14),
                    lineWidth: 1
                )
            )
            .plumeShadow(palette.shadowContact)
            .contentShape(pillShape)
        }
        .buttonStyle(PlumePressButtonStyle())
        .fixedSize()
        .keyboardShortcut(.return, modifiers: .command)
        .disabled(isDisabled)
    }

    private func scheduleMenu(compact: Bool = false) -> some View {
        let isDisabled = !canSendNow
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return Menu {
            Button(store.l("compose.send_in_1h")) {
                Task {
                    await performSend(sendAt: Date().addingTimeInterval(3600))
                }
            }
            Button(store.l("compose.tomorrow_9am")) {
                let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
                let nineAm = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
                Task {
                    await performSend(sendAt: nineAm)
                }
            }
            Button(store.l("compose.pick_custom_time")) {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showSchedulePicker.toggle()
                }
            }
        } label: {
            HStack(spacing: compact ? 3.5 : 5) {
                Image(systemName: "calendar.badge.clock")
                    .font(.system(size: 12, weight: .medium))
                if !compact {
                    Text(store.l("compose.schedule"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }
                Image(systemName: "chevron.down")
                    .font(.system(size: compact ? 8 : 8.5, weight: .semibold))
                    .foregroundStyle(isDisabled ? palette.inkSecondary : palette.inkTertiary)
            }
            .foregroundStyle(
                showSchedulePicker
                    ? palette.accentPrimary
                    : (isDisabled ? (palette.isDark ? Color.white : palette.inkPrimary) : palette.inkPrimary)
            )
            .padding(.horizontal, compact ? 7 : 8.5)
            .padding(.vertical, 6)
            .background(
                pillShape.fill(
                    showSchedulePicker
                        ? palette.accentPrimarySoft
                        : (isDisabled && palette.isDark ? Color.white.opacity(0.11) : palette.surfaceSubtle)
                )
            )
            .overlay(
                pillShape.strokeBorder(
                    showSchedulePicker
                        ? palette.accentPrimary.opacity(0.32)
                        : (isDisabled && palette.isDark ? Color.white.opacity(0.20) : palette.borderStrong.opacity(0.72)),
                    lineWidth: 1
                )
            )
            .contentShape(pillShape)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
        .fixedSize()
        .disabled(isDisabled)
        .help(store.l("compose.schedule"))
        .accessibilityLabel(store.l("compose.schedule"))
        .popover(isPresented: $showSchedulePicker, arrowEdge: .top) {
            HStack(spacing: 10) {
                DatePicker("", selection: $scheduleDate, in: Date()...)
                    .labelsHidden()
                    .controlSize(.small)
                Button {
                    Task { await performSend(sendAt: scheduleDate) }
                } label: {
                    Text(store.l("compose.confirm_schedule"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentPrimary.opacity(0.28), lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
                .disabled(!canSendNow)
                .opacity(canSendNow ? 1 : 0.45)
            }
            .padding(12)
            .fixedSize()
        }
    }
}

private struct ComposeFooterSecondaryActionsPopover<Content: View>: View {
    let label: String
    @ViewBuilder let content: Content
    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 30, height: 28)
                .background(.quaternary.opacity(0.5), in: PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .help(label)
        .accessibilityLabel(label)
        .popover(isPresented: $isPresented, arrowEdge: .top) {
            HStack(spacing: PlumeMetrics.space2) {
                content
            }
            .padding(PlumeMetrics.space3)
            .fixedSize()
        }
    }
}
