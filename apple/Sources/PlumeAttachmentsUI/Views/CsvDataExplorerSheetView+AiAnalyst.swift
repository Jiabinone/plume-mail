import AppKit
import PlumeAppCore
import PlumeAttachmentsKit
import PlumeClient
import PlumeModels
import SwiftUI

extension CsvDataExplorerSheetView {
    // MARK: - Tab 4: AI Data Analyst & Bilingual Studio

    func aiAnalystTab(_ report: CsvExplorationReport) -> some View {
        let fingerprint = CsvAiAnalystEngine.datasetFingerprint(report: report)
        return Group {
            if !canRunAi {
                aiDisabledView
            } else {
                VStack(spacing: 0) {
                    aiControlsBar(report)
                    Divider().overlay(palette.borderSubtle)
                    ScrollView {
                        VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                            executiveBriefCard(report)
                            bilingualSchemaCard(report)
                            askCsvQaCard(report)
                        }.padding(PlumeMetrics.space4)
                    }.background(palette.canvasDetail)
                }
            }
        }
        .task(id: "\(item.id)-\(fingerprint)-\(aiLanguage.rawValue)") {
            await bootstrapAiAnalyst(report: report)
        }
    }

    // MARK: - Controls Bar

    private func aiControlsBar(_ report: CsvExplorationReport) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            if isAiLive {
                AttachmentAiStudioThemeHelpers.statusPill(aiL("csv_ai.badge.live"), fg: palette.accentAi, bg: palette.accentAiSoft)
            } else if isDemoActive {
                AttachmentAiStudioThemeHelpers.statusPill(aiL("csv_ai.badge.demo"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            }
            if aiBriefFromCache || headersFromCache {
                AttachmentAiStudioThemeHelpers.statusPill(aiL("csv_ai.badge.cached"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
            }

            Picker("", selection: $aiLanguage) {
                ForEach(CsvAiLanguageOption.allCases) { Text($0.nativeTitle).tag($0) }
            }
            .labelsHidden().frame(width: 112).help(aiL("csv_ai.controls.language"))

            Spacer(minLength: PlumeMetrics.space2)

            Toggle(isOn: $showBilingualHeaders) {
                Text(aiL("csv_ai.controls.bilingual_headers")).plumeFont(PlumeTypography.timestamp).fontWeight(.medium).foregroundStyle(palette.inkPrimary)
            }
            .toggleStyle(.checkbox).disabled(headerTranslations.isEmpty)

            AttachmentAiStudioThemeHelpers.secondaryActionButton(
                icon: "character.book.closed",
                title: headerTranslations.isEmpty ? aiL("csv_ai.controls.translate_headers") : aiL("csv_ai.controls.retranslate_headers"),
                palette: palette
            ) { Task { await runHeaderTranslation(report: report, forceRefresh: true, autoGenerateLive: true) } }
            .disabled(isTranslatingHeaders)

            if let aiBrief {
                AttachmentAiStudioThemeHelpers.secondaryActionButton(icon: "doc.on.doc", title: aiL("csv_ai.controls.copy_brief"), palette: palette) {
                    copyAiBriefMarkdown(report: report, brief: aiBrief)
                }
            }

            AttachmentAiStudioThemeHelpers.primaryActionButton(
                icon: aiBrief == nil ? "sparkles" : "arrow.clockwise",
                title: aiBrief == nil ? aiL("csv_ai.controls.analyze") : aiL("csv_ai.controls.reanalyze"),
                palette: palette, disabled: isLoadingAiBrief
            ) { Task { await runDatasetAnalysis(report: report, forceRefresh: true, autoGenerateLive: true) } }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 9).background(palette.canvasList)
    }

    // MARK: - Executive Insight & Anomaly Scan Card

    private func executiveBriefCard(_ report: CsvExplorationReport) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles.rectangle.stack").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accentAi)
                Text(aiL("csv_ai.brief.title")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Spacer()
            }

            if isLoadingAiBrief {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(aiL("csv_ai.brief.loading")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }.padding(.vertical, 12)
            } else if let aiBriefError {
                inlineErrorRow(aiBriefError) { Task { await runDatasetAnalysis(report: report, forceRefresh: true, autoGenerateLive: true) } }
            } else if let brief = aiBrief {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(aiL("csv_ai.brief.summary")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                        Text(brief.summary).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                    }
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))

                    if !brief.insights.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(aiL("csv_ai.brief.insights")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                                ForEach(brief.insights) { insightCard($0) }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text(aiL("csv_ai.brief.anomalies")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                        if brief.anomalies.isEmpty {
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.circle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentSuccess)
                                Text(aiL("csv_ai.brief.no_anomalies")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                            }
                        } else {
                            VStack(spacing: 6) { ForEach(brief.anomalies) { anomalyRow($0, report: report) } }
                        }
                    }

                    if !brief.nextActions.isEmpty {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(aiL("csv_ai.brief.next_actions")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                            ForEach(Array(brief.nextActions.enumerated()), id: \.offset) { idx, action in
                                HStack(alignment: .top, spacing: 7) {
                                    Text("\(idx + 1)").font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundStyle(palette.accentPrimary).frame(width: 17, height: 17)
                                        .background(Circle().fill(palette.accentPrimarySoft))
                                    Text(action).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                                }
                            }
                        }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text(aiL("csv_ai.brief.empty_title")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Text(aiL("csv_ai.brief.empty_subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }.padding(.vertical, 6)
            }
        }
        .padding(PlumeMetrics.space3 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func insightCard(_ insight: CsvAiInsightItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(insight.title).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary).lineLimit(1)
                Spacer(minLength: 4)
                Text(insight.metric).font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(palette.accentAi).padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Capsule().fill(palette.accentAiSoft))
            }
            Text(insight.detail).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(9).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func anomalyRow(_ anomaly: CsvAiAnomalyFinding, report: CsvExplorationReport) -> some View {
        let (fg, bg) = anomalyColors(anomaly.severity)
        return HStack(alignment: .top, spacing: 8) {
            tagBadge(aiL("csv_ai.severity.\(anomaly.severity.rawValue)"), fg: fg, bg: bg)
            VStack(alignment: .leading, spacing: 2) {
                Text(anomaly.title).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(anomaly.detail).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).textSelection(.enabled)
            }
            Spacer(minLength: 6)
            if let rowIdx = anomaly.rowIndex, rowIdx >= 0, rowIdx < report.rowCount {
                rowJumpChip(rowIndex: rowIdx, report: report)
            }
        }
        .padding(8).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(fg.opacity(0.25), lineWidth: 1))
    }

    // MARK: - Bilingual Schema Translation Card

    private func bilingualSchemaCard(_ report: CsvExplorationReport) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: 8) {
                Image(systemName: "character.book.closed").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accentAi)
                Text(aiL("csv_ai.headers.title")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Spacer()
                if !headerTranslations.isEmpty {
                    Text(aiLf("csv_ai.headers.subtitle", Int64(headerTranslations.count)))
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                }
            }

            if isTranslatingHeaders {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(aiLf("csv_ai.headers.loading", Int64(report.columnCount))).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }.padding(.vertical, 8)
            } else if let headersError {
                inlineErrorRow(headersError) { Task { await runHeaderTranslation(report: report, forceRefresh: true, autoGenerateLive: true) } }
            } else if headerTranslations.isEmpty {
                Text(aiL("csv_ai.headers.empty")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            } else {
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Text(aiL("csv_ai.headers.col_index")).frame(width: 26, alignment: .trailing)
                        Text(aiL("csv_ai.headers.col_original")).frame(maxWidth: .infinity, alignment: .leading)
                        Text(aiL("csv_ai.headers.col_type")).frame(width: 84, alignment: .leading)
                        Text(aiL("csv_ai.headers.col_translated")).frame(maxWidth: .infinity, alignment: .leading)
                        Text(aiL("csv_ai.headers.col_sample")).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                    .padding(.horizontal, 8).padding(.vertical, 6).background(palette.surfaceSubtle)

                    Divider().overlay(palette.borderSubtle)

                    ForEach(headerTranslations) { item in
                        let sample = report.columnProfiles[safe: item.columnIndex]?.sampleValues.first ?? "—"
                        HStack(spacing: 8) {
                            Text("\(item.columnIndex + 1)").font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(palette.inkTertiary).frame(width: 26, alignment: .trailing)
                            Text(item.originalHeader).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                                .foregroundStyle(palette.inkPrimary).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                            HStack(spacing: 4) {
                                Image(systemName: item.inferredType.systemImage).font(.system(size: 9.5))
                                Text(l("csv_explorer.type.\(item.inferredType.rawValue)")).lineLimit(1)
                            }.font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.inkSecondary).frame(width: 84, alignment: .leading)
                            Text(item.translatedHeader).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                                .foregroundStyle(palette.accentAi).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                            Text(sample).font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(palette.inkTertiary).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        }.padding(.horizontal, 8).padding(.vertical, 5.5)
                        Divider().overlay(palette.borderSubtle.opacity(0.6))
                    }
                }
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                .clipShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
            }
        }
        .padding(PlumeMetrics.space3 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Natural-Language Data Q&A Card

    private func askCsvQaCard(_ report: CsvExplorationReport) -> some View {
        let prompts = CsvAiAnalystEngine.suggestedQuestions(report: report, localeCode: localeCode)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(spacing: 8) {
                Image(systemName: "bubble.left.and.text.bubble.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accentAi)
                VStack(alignment: .leading, spacing: 1) {
                    Text(aiL("csv_ai.qa.title")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Text(aiL("csv_ai.qa.subtitle")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                }
                Spacer()
                if !aiQaTurns.isEmpty {
                    Button(aiL("csv_ai.qa.clear")) { aiQaTurns.removeAll(); aiAskError = nil }
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).buttonStyle(.plain)
                }
            }

            AttachmentFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(prompts, id: \.self) { prompt in
                    Button { Task { await submitCsvQuestion(prompt, report: report) } } label: {
                        Text(prompt).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkPrimary)
                            .padding(.horizontal, 9).padding(.vertical, 4.5)
                            .background(Capsule().fill(palette.canvasDetail))
                            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().disabled(isAskingAi)
                }
            }

            if aiQaTurns.isEmpty && !isAskingAi {
                Text(aiL("csv_ai.qa.empty")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).padding(.vertical, 4)
            } else {
                VStack(spacing: PlumeMetrics.space2 + 2) {
                    ForEach(aiQaTurns) { qaTurnCard($0, report: report) }
                    if isAskingAi {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text(aiL("csv_ai.qa.thinking")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 4)
                    }
                }
            }

            if let askError = aiAskError {
                inlineErrorRow(askError) { aiAskError = nil }
            }

            HStack(spacing: PlumeMetrics.space2) {
                TextField(aiL("csv_ai.qa.placeholder"), text: $aiQuestionInput)
                    .textFieldStyle(.plain).plumeFont(PlumeTypography.caption)
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.canvasDetail))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    .onSubmit { let q = aiQuestionInput; Task { await submitCsvQuestion(q, report: report) } }
                    .disabled(isAskingAi)

                AttachmentAiStudioThemeHelpers.primaryActionButton(
                    icon: "paperplane.fill", title: aiL("csv_ai.qa.send"), palette: palette,
                    disabled: isAskingAi || aiQuestionInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ) { let q = aiQuestionInput; Task { await submitCsvQuestion(q, report: report) } }
            }
        }
        .padding(PlumeMetrics.space3 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func qaTurnCard(_ turn: CsvAiQaTurn, report: CsvExplorationReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Spacer(minLength: 72)
                Text(turn.question).plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.accentPrimary))
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.accentAi)
                    Text(aiL("csv_ai.qa.title")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentAi)
                    Spacer()
                    Button {
                        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(turn.answer, forType: .string)
                        let msg = aiL("csv_ai.toast.answer_copied")
                        feedbackMessage = msg; feedbackIsError = false; store.showActionToast(msg)
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "doc.on.doc").font(.system(size: 10))
                            Text(aiL("csv_ai.qa.copy_answer")).plumeFont(PlumeTypography.timestamp)
                        }.foregroundStyle(palette.inkSecondary)
                    }.buttonStyle(.plain)
                }

                Text(turn.answer).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).textSelection(.enabled)

                if let note = turn.calculationNote, !note.isEmpty {
                    Text("\(aiL("csv_ai.qa.calc_note")): \(note)").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                }

                if !turn.citedRows.isEmpty {
                    HStack(spacing: 6) {
                        Text(aiL("csv_ai.qa.cited_rows")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                        ForEach(turn.citedRows.filter { $0 >= 0 && $0 < report.rowCount }, id: \.self) { rowJumpChip(rowIndex: $0, report: report) }
                    }
                }
            }
            .padding(10).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.canvasDetail))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    // MARK: - Shared UI Bits

    private var aiDisabledView: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "sparkles").font(.system(size: 30)).foregroundStyle(palette.accentAi)
            Text(aiL("csv_ai.disabled.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(aiL("csv_ai.disabled.body")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center).frame(maxWidth: 460)
            AttachmentAiStudioThemeHelpers.primaryActionButton(icon: "gearshape", title: aiL("csv_ai.disabled.open_settings"), palette: palette) {
                store.selectedSettingsTab = .ai; dismiss(); openSettings()
            }
            Spacer()
        }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(PlumeMetrics.space5)
    }

    private func rowJumpChip(rowIndex: Int, report: CsvExplorationReport) -> some View {
        Button { jumpToGridRow(rowIndex, report: report) } label: {
            HStack(spacing: 3) {
                Image(systemName: "arrow.turn.down.right").font(.system(size: 9.5, weight: .semibold))
                Text(aiLf("csv_ai.brief.jump_row", Int64(rowIndex + 1))).font(.system(size: 10.5, weight: .semibold, design: .monospaced))
            }
            .foregroundStyle(palette.accentPrimary).padding(.horizontal, 7).padding(.vertical, 3)
            .background(Capsule().fill(palette.accentPrimarySoft))
        }.buttonStyle(.plain)
    }

    private func inlineErrorRow(_ message: String, retry: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentDanger)
            Text(message).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger).lineLimit(2)
            Spacer()
            Button(aiL("csv_ai.action.retry"), action: retry).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                .foregroundStyle(palette.accentPrimary).buttonStyle(.plain)
        }.padding(8).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private func anomalyColors(_ severity: CsvAiAnomalySeverity) -> (Color, Color) {
        switch severity {
        case .info: (palette.accentPrimary, palette.accentPrimarySoft)
        case .caution: (palette.accentWarning, palette.accentWarningSoft)
        case .high: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func jumpToGridRow(_ rowIndex: Int, report: CsvExplorationReport) {
        guard rowIndex >= 0, rowIndex < report.rowCount else { return }
        searchQuery = ""
        if hiddenColumns.count >= report.columnCount { hiddenColumns.removeAll() }
        highlightedRowIndex = rowIndex; scrollTargetRowIndex = rowIndex; activeTab = .dataGrid
    }

    // MARK: - AI Orchestration & SQLite Caching

    private func bootstrapAiAnalyst(report: CsvExplorationReport) async {
        guard canRunAi else { return }
        await runDatasetAnalysis(report: report, forceRefresh: false, autoGenerateLive: false)
        await runHeaderTranslation(report: report, forceRefresh: false, autoGenerateLive: false)
    }

    private func runDatasetAnalysis(report: CsvExplorationReport, forceRefresh: Bool, autoGenerateLive: Bool) async {
        aiBriefError = nil
        let lang = aiLanguage.rawValue
        let key = CsvAiAnalystEngine.briefCacheKey(
            itemId: item.id, language: lang, fingerprint: CsvAiAnalystEngine.datasetFingerprint(report: report)
        )
        if !forceRefresh,
           let json = try? await store.client.getTranslationCache(key: key),
           let cached = CsvAiAnalystEngine.decodeBriefCache(json),
           !(cached.isDemoFallback && isAiLive) {
            aiBrief = cached; aiBriefFromCache = true; return
        }
        guard !isAiLive || autoGenerateLive else { aiBrief = nil; aiBriefFromCache = false; return }

        isLoadingAiBrief = true
        defer { isLoadingAiBrief = false }

        if isAiLive {
            do {
                let instruction = CsvAiAnalystEngine.buildExecutiveBriefInstruction(report: report, outputLanguage: lang)
                let result = try await store.client.aiDraftReply(messageId: item.messageId, instruction: instruction, outputLanguage: lang)
                let parsed = CsvAiAnalystEngine.parseBriefResponse(result.body, outputLanguage: lang, report: report)
                aiBrief = parsed; aiBriefFromCache = false
                if let encoded = CsvAiAnalystEngine.encodeBriefCache(parsed) {
                    try? await store.client.setTranslationCache(key: key, contentJson: encoded)
                }
            } catch { aiBriefError = aiLf("csv_ai.error.generic", error.localizedDescription) }
        } else if isDemoActive {
            let demo = CsvAiAnalystEngine.demoBrief(report: report, outputLanguage: lang)
            aiBrief = demo; aiBriefFromCache = false
            if let encoded = CsvAiAnalystEngine.encodeBriefCache(demo) {
                try? await store.client.setTranslationCache(key: key, contentJson: encoded)
            }
        }
    }

    private func runHeaderTranslation(report: CsvExplorationReport, forceRefresh: Bool, autoGenerateLive: Bool) async {
        headersError = nil
        let lang = aiLanguage.rawValue
        let key = CsvAiAnalystEngine.headersCacheKey(
            itemId: item.id, language: lang, fingerprint: CsvAiAnalystEngine.datasetFingerprint(report: report)
        )
        if !forceRefresh,
           let json = try? await store.client.getTranslationCache(key: key),
           let cached = CsvAiAnalystEngine.decodeHeadersCache(json),
           !(cached.isDemoFallback && isAiLive) {
            headerTranslations = cached.translations; headersFromCache = true; return
        }
        guard !isAiLive || autoGenerateLive else { headerTranslations = []; headersFromCache = false; return }

        isTranslatingHeaders = true
        defer { isTranslatingHeaders = false }

        if isAiLive {
            do {
                let batches = CsvAiAnalystEngine.buildHeaderSegmentationBatches(headers: report.headers)
                var batchResults: [(startIndex: Int, count: Int, translatedBody: String)] = []
                batchResults.reserveCapacity(batches.count)
                for batch in batches {
                    try Task.checkCancellation()
                    let result = try await store.client.aiTranslateText(
                        subject: report.filename,
                        body: batch.body,
                        targetLanguage: lang
                    )
                    batchResults.append((
                        startIndex: batch.startIndex,
                        count: batch.count,
                        translatedBody: result.translatedBody
                    ))
                }
                try Task.checkCancellation()
                let parsed = CsvAiAnalystEngine.mergeBatchedHeaderTranslations(batchResults, report: report)
                headerTranslations = parsed; headersFromCache = false; showBilingualHeaders = true
                let payload = CsvAiHeaderTranslationCachePayload(language: lang, translations: parsed, isDemoFallback: false)
                if let encoded = CsvAiAnalystEngine.encodeHeadersCache(payload) {
                    try? await store.client.setTranslationCache(key: key, contentJson: encoded)
                }
                feedbackMessage = aiLf("csv_ai.toast.headers_translated", Int64(parsed.count)); feedbackIsError = false
            } catch is CancellationError {
                return
            } catch { headersError = aiLf("csv_ai.error.generic", error.localizedDescription) }
        } else if isDemoActive {
            let parsed = CsvAiAnalystEngine.demoHeaderTranslations(report: report, outputLanguage: lang)
            headerTranslations = parsed; headersFromCache = false; showBilingualHeaders = true
            let payload = CsvAiHeaderTranslationCachePayload(language: lang, translations: parsed, isDemoFallback: true)
            if let encoded = CsvAiAnalystEngine.encodeHeadersCache(payload) {
                try? await store.client.setTranslationCache(key: key, contentJson: encoded)
            }
        }
    }

    private func submitCsvQuestion(_ rawQuestion: String, report: CsvExplorationReport) async {
        let trimmed = rawQuestion.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isAskingAi else { return }
        aiAskError = nil; aiQuestionInput = ""; isAskingAi = true
        defer { isAskingAi = false }

        let lang = aiLanguage.rawValue
        if isAiLive {
            do {
                let instruction = CsvAiAnalystEngine.buildAskInstruction(
                    report: report, question: trimmed, history: aiQaTurns, outputLanguage: lang
                )
                let result = try await store.client.aiDraftReply(messageId: item.messageId, instruction: instruction, outputLanguage: lang)
                aiQaTurns.append(CsvAiAnalystEngine.parseAskResponse(result.body, question: trimmed, maxRowCount: report.rowCount))
            } catch { aiAskError = aiLf("csv_ai.error.generic", error.localizedDescription) }
        } else if isDemoActive {
            aiQaTurns.append(CsvAiAnalystEngine.demoAskAnswer(report: report, question: trimmed, outputLanguage: lang))
        }
    }

    private func copyAiBriefMarkdown(report: CsvExplorationReport, brief: CsvAiBriefReport) {
        let md = CsvAiAnalystEngine.formatBilingualBriefMarkdown(
            report: report, brief: brief, headerTranslations: headerTranslations, localeCode: localeCode
        )
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(md, forType: .string)
        let msg = aiL("csv_ai.toast.brief_copied")
        feedbackMessage = msg; feedbackIsError = false; store.showActionToast(msg)
    }

    private func aiL(_ key: String) -> String { CsvAiAnalystL10n.string(key, localeCode: localeCode) }
    private func aiLf(_ key: String, _ args: CVarArg...) -> String {
        String(format: aiL(key), locale: Locale(identifier: localeCode), arguments: args)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
