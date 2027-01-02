import AppKit
import PlumeModels
import PlumeAppCore
import PlumeAttachmentsKit
import SwiftUI
import UniformTypeIdentifiers

package struct PdfPrivacyInspectorSheetView: View {
    package let item: IndexedAttachmentItem
    @Bindable package var store: AppStore

    @Environment(\.dismiss) var dismiss
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.openWindow) var openWindow
    @Environment(\.openSettings) var openSettings

    @State private var sourceData: Data?
    @State var inspectionReport: PdfPrivacyInspectionReport?
    @State var scrubOptions = PdfScrubOptions()
    @State var scrubResult: PdfScrubResult?
    @State private var isLoading = true
    @State private var isScrubbing = false
    @State private var errorMessage: String?
    @State var feedbackMessage: String?
    @State var feedbackIsError = false

    // AI Privacy Risk Auditor, Bilingual Translator & Clearance Studio state
    @State var showAiDrawer = false
    @State var aiDrawerTab: PdfAiDrawerTab = .audit
    @State var aiTargetLanguage: TranslationTargetLanguage = .zhHans
    @State var aiLanguageInitialized = false
    @State var aiAuditReport: PdfAiAuditReport?
    @State var aiBilingualTranslation: PdfAiBilingualTranslation?
    @State var isRunningAiAudit = false
    @State var isRunningAiTranslation = false
    @State var aiErrorMessage: String?
    @State var previousScrubOptions: PdfScrubOptions?
    @State var showAiClearanceSheet = false
    @State var aiAuditTask: Task<Void, Never>?
    @State var aiTranslationTask: Task<Void, Never>?

    var localeCode: String { store.effectiveLocaleCode }
    var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }

    private var estimatedRemovalCount: Int {
        guard let report = inspectionReport else { return 0 }
        var total = 0
        for field in report.metadataFields {
            switch field.kind {
            case .author, .subject, .title, .keywords: if scrubOptions.stripAuthorAndSubject { total += 1 }
            case .creator, .producer: if scrubOptions.stripSoftwareIdentity { total += 1 }
            case .creationDate, .modificationDate: if scrubOptions.stripTimestamps { total += 1 }
            }
        }
        if scrubOptions.removeCommentAnnotations { total += report.annotationFindings.count }
        if scrubOptions.stripOutlineBookmarks { total += report.outlineBookmarkCount }
        if scrubOptions.stripFormFields { total += report.formFieldCount }
        return total
    }


    package init(
        item: IndexedAttachmentItem,
        store: AppStore
    ) {
        self.item = item
        self.store = store
    }
    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            if isLoading {
                loadingState
            } else if let errorMessage {
                errorState(errorMessage)
            } else if let report = inspectionReport {
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        summaryStrip(report)
                        Divider().overlay(palette.borderSubtle)
                        if report.isDemoSample {
                            demoBanner
                            Divider().overlay(palette.borderSubtle)
                        }
                        HStack(alignment: .top, spacing: 0) {
                            findingsColumn(report).frame(maxWidth: .infinity, maxHeight: .infinity)
                            Rectangle().fill(palette.borderSubtle).frame(width: 1)
                            policyColumn(report).frame(width: 286).frame(maxHeight: .infinity)
                        }
                        if let result = scrubResult {
                            Divider().overlay(palette.borderSubtle)
                            comparisonBanner(result)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if showAiDrawer {
                        Rectangle().fill(palette.borderSubtle).frame(width: 1)
                        aiAuditorDrawerPane(report)
                            .frame(width: 320)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if let feedbackMessage {
                Divider().overlay(palette.borderSubtle)
                feedbackBar(feedbackMessage, isError: feedbackIsError)
            }
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: showAiDrawer ? 1080 : 760, height: 560)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .task(id: item.id) { await loadAndInspect() }
        .onChange(of: aiTargetLanguage) { _, _ in handleAiTargetLanguageChange() }
        .onChange(of: aiDrawerTab) { _, newTab in handleAiDrawerTabChange(newTab) }
        .onChange(of: scrubResult) { _, _ in handleScrubResultChange() }
        .onDisappear { cancelAiTasks() }
        .sheet(isPresented: $showAiClearanceSheet) { aiClearanceSheetContent }
    }

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.35 : 0.22), lineWidth: 1)
                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("pdf_privacy.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    if inspectionReport?.isDemoSample == true {
                        Text(l("pdf_privacy.demo.badge"))
                            .font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentPrimarySoft))
                    }
                }
                Text(l("pdf_privacy.sheet.subtitle"))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)
            aiAuditorToggleButton
            PlumeIconButton(
                systemImage: "xmark", size: 26, iconSize: 11,
                helpText: l("pdf_privacy.action.close"), accessibilityLabelText: l("pdf_privacy.action.close")
            ) { dismiss() }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    private func summaryStrip(_ report: PdfPrivacyInspectionReport) -> some View {
        HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "doc.richtext").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accentDanger)
            Text(report.filename)
                .plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                .lineLimit(1).truncationMode(.middle)
            Spacer(minLength: PlumeMetrics.space2)
            HStack(spacing: PlumeMetrics.space2) {
                statPill(lf("pdf_privacy.summary.pages", report.pageCount))
                statPill(AttachmentSizeFormatter.format(bytes: UInt64(max(0, report.byteSize)), localeCode: localeCode))
                statPill(l(report.isEncrypted ? "pdf_privacy.summary.encrypted" : "pdf_privacy.summary.unencrypted"))
                severityPill(report.overallSeverity, count: report.sensitiveFieldCount)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList)
    }

    private var demoBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            Text(l("pdf_privacy.demo.banner")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(2)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 6)
        .background(palette.accentPrimarySoft.opacity(0.65))
    }

    private func findingsColumn(_ report: PdfPrivacyInspectionReport) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                sectionTitle(l("pdf_privacy.section.metadata"), count: report.metadataFields.count)
                if report.metadataFields.isEmpty {
                    emptyCard(l("pdf_privacy.section.metadata_empty"))
                } else {
                    VStack(spacing: 6) { ForEach(report.metadataFields) { metadataRow($0) } }
                }

                sectionTitle(l("pdf_privacy.section.annotations"), count: report.annotationFindings.count)
                if report.annotationFindings.isEmpty {
                    emptyCard(l("pdf_privacy.section.annotations_empty"))
                } else {
                    VStack(spacing: 6) { ForEach(report.annotationFindings) { annotationRow($0) } }
                }

                sectionTitle(l("pdf_privacy.section.structure"), count: report.outlineBookmarkCount + report.formFieldCount)
                HStack(spacing: PlumeMetrics.space2) {
                    structureStatCard(icon: "list.bullet.indent", title: l("pdf_privacy.structure.outlines"), count: report.outlineBookmarkCount)
                    structureStatCard(icon: "rectangle.and.pencil.and.ellipsis", title: l("pdf_privacy.structure.forms"), count: report.formFieldCount)
                }
            }
            .padding(PlumeMetrics.space4)
        }
        .background(palette.canvasDetail)
    }

    private func metadataRow(_ field: PdfMetadataField) -> some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            severityDot(field.severity).padding(.top, 5)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("pdf_privacy.field.\(field.kind.rawValue)"))
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Text(field.rawKey).font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundStyle(palette.inkTertiary)
                }
                Text(field.value)
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
        }
        .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func annotationRow(_ finding: PdfAnnotationFinding) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                severityDot(finding.severity)
                Text(lf("pdf_privacy.annotation.page", finding.pageIndex + 1))
                    .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(finding.annotationType)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 5).padding(.vertical, 1.5).background(Capsule().fill(palette.accentPrimarySoft))
                if finding.hasExternalLink {
                    Text(l("pdf_privacy.annotation.external_link"))
                        .font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentWarning)
                        .padding(.horizontal, 5).padding(.vertical, 1.5).background(Capsule().fill(palette.accentWarningSoft))
                }
                Spacer()
                if let author = finding.userName {
                    Text(author).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
                }
            }
            Text(finding.contentsPreview ?? l("pdf_privacy.annotation.no_text"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(finding.contentsPreview == nil ? palette.inkTertiary : palette.inkPrimary)
                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func structureStatCard(icon: String, title: String, count: Int) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                .foregroundStyle(count > 0 ? palette.accentWarning : palette.inkTertiary)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
                Text(lf("pdf_privacy.structure.count", count))
                    .plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).monospacedDigit()
            }
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 8).frame(maxWidth: .infinity)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func policyColumn(_ report: PdfPrivacyInspectionReport) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                Text(l("pdf_privacy.section.policy")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                policyToggle(isOn: $scrubOptions.stripAuthorAndSubject, title: l("pdf_privacy.toggle.author_subject"), detail: l("pdf_privacy.toggle.author_subject_detail"))
                policyToggle(isOn: $scrubOptions.stripSoftwareIdentity, title: l("pdf_privacy.toggle.software"), detail: l("pdf_privacy.toggle.software_detail"))
                policyToggle(isOn: $scrubOptions.stripTimestamps, title: l("pdf_privacy.toggle.timestamps"), detail: l("pdf_privacy.toggle.timestamps_detail"))
                policyToggle(isOn: $scrubOptions.removeCommentAnnotations, title: l("pdf_privacy.toggle.comments"), detail: l("pdf_privacy.toggle.comments_detail"))
                policyToggle(isOn: $scrubOptions.stripOutlineBookmarks, title: l("pdf_privacy.toggle.outlines"), detail: l("pdf_privacy.toggle.outlines_detail"))
                policyToggle(isOn: $scrubOptions.stripFormFields, title: l("pdf_privacy.toggle.forms"), detail: l("pdf_privacy.toggle.forms_detail"))

                Text(scrubOptions.hasAnyEnabled ? lf("pdf_privacy.preview.estimated_remove", estimatedRemovalCount) : l("pdf_privacy.preview.none_selected"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(scrubOptions.hasAnyEnabled ? palette.inkSecondary : palette.accentWarning)
                    .fixedSize(horizontal: false, vertical: true)

                Button { runScrubPreview(report: report) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.shield").font(.system(size: 11.5, weight: .semibold))
                        Text(l("pdf_privacy.action.preview_scrub")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity).foregroundStyle(palette.inkPrimary).padding(.vertical, 7)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
                .disabled(!scrubOptions.hasAnyEnabled || isScrubbing || report.isEncrypted)
            }
            .padding(PlumeMetrics.space4)
        }
        .background(palette.canvasList)
        .onChange(of: scrubOptions) { _, _ in scrubResult = nil }
    }

    private func policyToggle(isOn: Binding<Bool>, title: String, detail: String) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(detail).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .toggleStyle(.checkbox)
    }

    private func comparisonBanner(_ result: PdfScrubResult) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "checkmark.seal.fill").font(.system(size: 13)).foregroundStyle(palette.accentSuccess)
                Text(l("pdf_privacy.result.banner_title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Spacer()
                severityPill(result.after.overallSeverity, count: result.after.sensitiveFieldCount)
            }
            HStack(spacing: PlumeMetrics.space2) {
                statPill(lf("pdf_privacy.result.removed_meta", result.removedMetadataCount))
                statPill(lf("pdf_privacy.result.removed_notes", result.removedAnnotationCount))
                statPill(lf("pdf_privacy.result.removed_outlines", result.removedOutlineCount))
                let beforeSize = AttachmentSizeFormatter.format(bytes: UInt64(max(0, result.before.byteSize)), localeCode: localeCode)
                let afterSize = AttachmentSizeFormatter.format(bytes: UInt64(max(0, result.after.byteSize)), localeCode: localeCode)
                statPill(lf("pdf_privacy.result.size_delta", beforeSize, afterSize))
            }
            if result.after.metadataFields.contains(where: { $0.kind == .producer }) {
                Text(l("pdf_privacy.result.quartz_note"))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 9)
        .background(palette.accentSuccessSoft.opacity(palette.isDark ? 0.45 : 0.65))
    }

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button { copyMarkdownReport() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "doc.on.doc").font(.system(size: 11, weight: .semibold))
                    Text(l("pdf_privacy.action.copy_report")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                }
                .foregroundStyle(palette.inkPrimary).padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 6.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().disabled(inspectionReport == nil)

            Spacer()

            Button { dismiss() } label: {
                Text(l("pdf_privacy.action.close")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary).padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 6.5)
            }
            .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()

            Button { scrubAndSaveAs() } label: {
                HStack(spacing: 6) {
                    if isScrubbing {
                        ProgressView().controlSize(.small).scaleEffect(0.75).frame(width: 12, height: 12)
                    } else {
                        Image(systemName: "lock.shield").font(.system(size: 11.5, weight: .semibold))
                    }
                    Text(l(isScrubbing ? "pdf_privacy.action.scrubbing" : "pdf_privacy.action.scrub_and_save"))
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                }
                .foregroundStyle(palette.inkOnAccent).padding(.horizontal, PlumeMetrics.space3 + 4).padding(.vertical, 7)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimary))
            }
            .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
            .disabled(sourceData == nil || isScrubbing || !scrubOptions.hasAnyEnabled || inspectionReport?.isEncrypted == true)
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3).background(palette.canvasDetail)
    }

    private var loadingState: some View {
        VStack(spacing: PlumeMetrics.space3) {
            Spacer(); ProgressView().controlSize(.regular)
            Text(l("pdf_privacy.loading")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary); Spacer()
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorState(_ message: String) -> some View {
        VStack(spacing: PlumeMetrics.space3) {
            Spacer(); Image(systemName: "exclamationmark.triangle").font(.system(size: 28, weight: .medium)).foregroundStyle(palette.accentWarning)
            Text(message).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center).frame(maxWidth: 420); Spacer()
        }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(PlumeMetrics.space5)
    }

    private func sectionTitle(_ title: String, count: Int) -> some View {
        HStack(spacing: 6) {
            Text(title).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
            Text("\(count)").font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 6).padding(.vertical, 1.5).background(Capsule().fill(palette.surfaceSubtle))
            Spacer()
        }
    }

    private func emptyCard(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle").font(.system(size: 12)).foregroundStyle(palette.accentSuccess)
            Text(message).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary); Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 9)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func statPill(_ text: String) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(Capsule().fill(palette.surfaceSubtle)).overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func severityPill(_ severity: PdfRiskSeverity, count: Int) -> some View {
        let (fg, bg) = severityColors(severity)
        let label = severity == .clean ? l("pdf_privacy.severity.clean") : "\(l("pdf_privacy.severity.\(severity.rawValue)")) · \(count)"
        return Text(label).font(.system(size: 11, weight: .semibold)).foregroundStyle(fg)
            .padding(.horizontal, 8).padding(.vertical, 3).background(Capsule().fill(bg)).fixedSize(horizontal: true, vertical: false)
    }

    private func severityDot(_ severity: PdfRiskSeverity) -> some View {
        Circle().fill(severityColors(severity).0).frame(width: 7, height: 7)
    }

    private func severityColors(_ severity: PdfRiskSeverity) -> (Color, Color) {
        switch severity {
        case .clean: return (palette.accentSuccess, palette.accentSuccessSoft)
        case .low: return (palette.accentPrimary, palette.accentPrimarySoft)
        case .medium: return (palette.accentWarning, palette.accentWarningSoft)
        case .high: return (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func feedbackBar(_ message: String, isError: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 11.5)).foregroundStyle(isError ? palette.accentDanger : palette.accentSuccess)
            Text(message).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).lineLimit(1); Spacer()
            Button { feedbackMessage = nil } label: {
                Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 6)
        .background(isError ? palette.accentDangerSoft : palette.accentSuccessSoft)
    }

    private func loadAndInspect() async {
        resetAiStateForReload()
        if !aiLanguageInitialized {
            aiTargetLanguage = TranslationTargetLanguage.from(code: localeCode)
            aiLanguageInitialized = true
        }
        isLoading = true; errorMessage = nil; scrubResult = nil; feedbackMessage = nil
        var resolvedData: Data?
        var resolvedDemo = false

        do {
            let download = try await store.client.downloadAttachment(messageId: item.messageId, partId: item.partId)
            if let decoded = Data(base64Encoded: download.dataBase64, options: .ignoreUnknownCharacters),
               PdfPrivacyEngine.inspect(data: decoded, filename: item.filename) != nil {
                resolvedData = decoded
            }
        } catch {
            if !isDemoActive {
                errorMessage = lf("pdf_privacy.error.load_failed", error.localizedDescription); isLoading = false; return
            }
        }

        if resolvedData == nil && isDemoActive {
            resolvedData = PdfPrivacyEngine.makeDemoSensitivePDF(); resolvedDemo = true
        }
        guard let data = resolvedData,
              let report = PdfPrivacyEngine.inspect(data: data, filename: item.filename, isDemoSample: resolvedDemo) else {
            errorMessage = l("pdf_privacy.error.invalid_pdf"); isLoading = false; return
        }

        sourceData = data; inspectionReport = report
        if report.isEncrypted { errorMessage = l("pdf_privacy.error.encrypted") }
        isLoading = false
    }

    private func runScrubPreview(report: PdfPrivacyInspectionReport) {
        guard let data = sourceData else { return }
        isScrubbing = true; defer { isScrubbing = false }
        guard let result = PdfPrivacyEngine.scrub(data: data, filename: item.filename, options: scrubOptions, isDemoSample: report.isDemoSample) else {
            feedbackMessage = l("pdf_privacy.error.scrub_failed"); feedbackIsError = true; return
        }
        scrubResult = result; feedbackMessage = nil
    }

    private func scrubAndSaveAs() {
        guard let data = sourceData, let report = inspectionReport else { return }
        isScrubbing = true
        let result = scrubResult ?? PdfPrivacyEngine.scrub(data: data, filename: item.filename, options: scrubOptions, isDemoSample: report.isDemoSample)
        scrubResult = result; isScrubbing = false
        guard let result else { feedbackMessage = l("pdf_privacy.error.scrub_failed"); feedbackIsError = true; return }

        let panel = NSSavePanel()
        panel.title = l("pdf_privacy.save_panel.title"); panel.canCreateDirectories = true
        panel.allowedContentTypes = [.pdf]; panel.nameFieldStringValue = result.suggestedFilename
        guard panel.runModal() == .OK, let destURL = panel.url else { return }
        do {
            try result.data.write(to: destURL, options: .atomic)
            feedbackMessage = lf("pdf_privacy.feedback.saved", destURL.lastPathComponent); feedbackIsError = false
        } catch {
            feedbackMessage = lf("pdf_privacy.error.save_failed", error.localizedDescription); feedbackIsError = true
        }
    }

    private func copyMarkdownReport() {
        guard let report = inspectionReport else { return }
        let effectiveResult = scrubResult ?? sourceData.flatMap {
            PdfPrivacyEngine.scrub(data: $0, filename: item.filename, options: scrubOptions, isDemoSample: report.isDemoSample)
        }
        let markdown = PdfPrivacyEngine.exportMarkdownReport(before: effectiveResult?.before ?? report, after: effectiveResult?.after ?? report, localeCode: localeCode)
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(markdown, forType: .string)
        feedbackMessage = l("pdf_privacy.feedback.copied_report"); feedbackIsError = false
    }

    private func l(_ key: String) -> String { PdfPrivacyL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: PdfPrivacyL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }
}
