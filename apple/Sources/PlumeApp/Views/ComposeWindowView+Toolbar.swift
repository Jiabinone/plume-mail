import AppKit
import PlumeModels
import SwiftUI

extension ComposeWindowView {
    // MARK: - Floating Footer Toolbar

    var footerToolbar: some View {
        PlumeFloatingBar(
            shape: .rounded(PlumeMetrics.radiusMd),
            borderColor: palette.isDark ? nil : palette.borderSubtle,
            horizontalPadding: 9,
            verticalPadding: PlumeMetrics.space2
        ) {
            HStack(spacing: 5) {
                HStack(spacing: 6) {
                    Toggle(store.lf("compose.followup_toggle", Int64(followUpDays)), isOn: $followUpEnabled)
                        .toggleStyle(.checkbox)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.isDark ? palette.inkPrimary.opacity(0.84) : palette.inkSecondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    if followUpEnabled {
                        Picker("", selection: $followUpDays) {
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

                Spacer(minLength: 6)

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

                templatesButton

                polishMenu

                translateMenu

                if showSchedulePicker {
                    DatePicker("", selection: $scheduleDate, in: Date()...)
                        .labelsHidden()
                        .controlSize(.small)

                    Button {
                        Task {
                            await performSend(sendAt: scheduleDate)
                        }
                    } label: {
                        Text(store.l("compose.confirm_schedule"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(palette.accentPrimarySoft)
                            )
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .strokeBorder(palette.accentPrimary.opacity(0.28), lineWidth: 1)
                            )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .disabled(!canSendNow)
                    .opacity(canSendNow ? 1 : 0.45)
                }

                scheduleMenu

                sendPrimaryButton
            }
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

    private var templatesButton: some View {
        let isActive = showTemplatesPopover
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return Button {
            showTemplatesPopover.toggle()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "text.insert")
                    .font(.system(size: 12, weight: .medium))
                Text(store.l("compose.templates.button"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
            .foregroundStyle(isActive ? palette.accentPrimary : palette.inkPrimary)
            .padding(.horizontal, 8.5)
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

    func slashExpansionBar(
        token: String,
        template: ReplyTemplate
    ) -> some View {
        let pillShape = Capsule()
        return HStack(spacing: PlumeMetrics.space2) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    if store.expandTrailingSlashInCompose() {
                        draftSaved = false
                        scheduleDraftAutosave()
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "text.insert")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)

                    Text(store.lf("compose.templates.expand_slash", token, template.title))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentPrimary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(pillShape.fill(palette.accentPrimarySoft))
                .overlay(
                    pillShape.strokeBorder(
                        palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.28),
                        lineWidth: 1
                    )
                )
                .contentShape(pillShape)
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .focusEffectDisabled()

            Spacer()
        }
    }

    var attachmentStrip: some View {
        let attachments = store.composeState.attachments
        let totalSize = ComposeAttachmentLimits.totalBytes(of: attachments)
        return HStack(spacing: PlumeMetrics.space2) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: PlumeMetrics.space2) {
                    ForEach(attachments) { att in
                        attachmentPill(att)
                    }
                }
                .padding(.vertical, 1)
            }

            if attachments.count > 1 {
                Text(store.lf(
                    "compose.attach.total_size",
                    Int64(attachments.count),
                    ComposeAttachment.formattedByteSize(totalSize)
                ))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .fixedSize()
            }
        }
    }

    private func attachmentPill(_ att: ComposeAttachment) -> some View {
        let hasError = att.error != nil
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return HStack(spacing: 6) {
            if att.isUploading {
                ProgressView()
                    .controlSize(.mini)
                    .scaleEffect(0.72)
                    .frame(width: 12, height: 12)
            } else {
                Image(systemName: hasError ? "exclamationmark.triangle.fill" : att.sfSymbolName)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(hasError ? palette.accentDanger : palette.accentPrimary)
            }

            Text(att.filename)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(hasError ? palette.accentDanger : palette.inkPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 160, alignment: .leading)

            Text(att.formattedSize)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(hasError ? palette.accentDanger.opacity(0.85) : palette.inkTertiary)
                .fixedSize()

            Button {
                Task {
                    await store.removeComposeAttachment(id: att.id)
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(hasError ? palette.accentDanger : palette.inkTertiary)
                    .frame(width: 15, height: 15)
                    .contentShape(Circle())
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.90))
            .help(store.lf("compose.attach.remove_help", att.filename))
            .accessibilityLabel(store.lf("compose.attach.remove_help", att.filename))
        }
        .padding(.leading, 8)
        .padding(.trailing, 5)
        .padding(.vertical, 5)
        .background(
            pillShape.fill(hasError ? palette.accentDangerSoft : palette.surfaceCard)
        )
        .overlay(
            pillShape.strokeBorder(
                hasError
                    ? palette.accentDanger.opacity(palette.isDark ? 0.45 : 0.34)
                    : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .help(att.error ?? "\(att.filename) (\(att.formattedSize))")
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

    private var scheduleMenu: some View {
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
            HStack(spacing: 5) {
                Image(systemName: "calendar.badge.clock")
                    .font(.system(size: 12, weight: .medium))
                Text(store.l("compose.schedule"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(isDisabled ? palette.inkSecondary : palette.inkTertiary)
            }
            .foregroundStyle(
                showSchedulePicker
                    ? palette.accentPrimary
                    : (isDisabled ? (palette.isDark ? Color.white : palette.inkPrimary) : palette.inkPrimary)
            )
            .padding(.horizontal, 8.5)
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
    }
}
