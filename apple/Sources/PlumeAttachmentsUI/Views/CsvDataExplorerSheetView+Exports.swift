import AppKit
import PlumeAppCore
import PlumeAttachmentsKit
import PlumeModels
import SwiftUI
import UniformTypeIdentifiers

extension CsvDataExplorerSheetView {
    var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button { exportDelimitedOrJson(.safeCsv) } label: {
                HStack(spacing: 5) {
                    Image(systemName: "shield.checkered").font(.system(size: 11.5, weight: .semibold))
                    Text(l("csv_explorer.action.export_safe_csv")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                }
                .foregroundStyle(palette.inkOnAccent).padding(.horizontal, PlumeMetrics.space3 + 2).padding(.vertical, 6.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimary))
            }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().disabled(report == nil)

            ForEach([(CsvExportFormat.tsv, "csv_explorer.action.export_tsv"),
                     (.json, "csv_explorer.action.export_json")], id: \.0) { fmt, key in
                Button { exportDelimitedOrJson(fmt) } label: {
                    Text(l(key)).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary).padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 6.5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().disabled(report == nil)
            }

            Button { copyMarkdownTable() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "doc.on.doc").font(.system(size: 11, weight: .semibold))
                    Text(l("csv_explorer.action.copy_markdown")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                }
                .foregroundStyle(palette.inkPrimary).padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 6.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().disabled(report == nil)

            Spacer()

            Button { dismiss() } label: {
                Text(l("csv_explorer.action.close")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary).padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 6.5)
            }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3).background(palette.canvasDetail)
    }

    func exportDelimitedOrJson(_ format: CsvExportFormat) {
        guard let report else { return }
        let exportRows = filteredAndSortedRows.map(\.cells)
        let baseName = (report.filename as NSString).deletingPathExtension
        let safeBase = baseName.isEmpty ? "table" : baseName
        let panel = NSSavePanel(); panel.canCreateDirectories = true

        let content: String
        switch format {
        case .safeCsv:
            panel.title = l("csv_explorer.save_panel.safe_csv"); panel.nameFieldStringValue = "\(safeBase)-safe.csv"
            panel.allowedContentTypes = [.commaSeparatedText]; content = CsvDataExplorerEngine.exportSafeCsv(report: report, rows: exportRows)
        case .tsv:
            panel.title = l("csv_explorer.save_panel.tsv"); panel.nameFieldStringValue = "\(safeBase).tsv"
            panel.allowedContentTypes = [.tabSeparatedText]; content = CsvDataExplorerEngine.exportTsv(report: report, rows: exportRows)
        case .json:
            panel.title = l("csv_explorer.save_panel.json"); panel.nameFieldStringValue = "\(safeBase).json"
            panel.allowedContentTypes = [.json]; content = CsvDataExplorerEngine.exportJson(report: report, rows: exportRows)
        case .markdown: return
        }

        guard panel.runModal() == .OK, let destURL = panel.url else { return }
        do {
            try Data(content.utf8).write(to: destURL, options: .atomic)
            feedbackMessage = lf("csv_explorer.feedback.exported", Int64(exportRows.count), destURL.lastPathComponent); feedbackIsError = false
        } catch {
            feedbackMessage = lf("csv_explorer.feedback.save_failed", error.localizedDescription); feedbackIsError = true
        }
    }

    func copyMarkdownTable() {
        guard let report else { return }
        let exportRows = filteredAndSortedRows.map(\.cells)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(CsvDataExplorerEngine.exportMarkdownTable(report: report, rows: exportRows), forType: .string)
        feedbackMessage = lf("csv_explorer.feedback.copied_markdown", Int64(min(exportRows.count, 100))); feedbackIsError = false
    }

    var loadingState: some View {
        VStack(spacing: PlumeMetrics.space3) {
            Spacer(); ProgressView().controlSize(.regular)
            Text(l("csv_explorer.loading")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary); Spacer()
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    func errorState(_ message: String) -> some View {
        VStack(spacing: PlumeMetrics.space3) {
            Spacer(); Image(systemName: "exclamationmark.triangle").font(.system(size: 28, weight: .medium)).foregroundStyle(palette.accentWarning)
            Text(message).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center).frame(maxWidth: 420); Spacer()
        }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(PlumeMetrics.space5)
    }

    func emptyPlaceholder(icon: String, text: String) -> some View {
        VStack(spacing: PlumeMetrics.space2) {
            Spacer(); Image(systemName: icon).font(.system(size: 22)).foregroundStyle(palette.inkTertiary)
            Text(text).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center); Spacer()
        }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(PlumeMetrics.space4)
    }

    func feedbackBar(_ message: String, isError: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 11.5)).foregroundStyle(isError ? palette.accentDanger : palette.accentSuccess)
            Text(message).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).lineLimit(1); Spacer()
            Button { feedbackMessage = nil } label: {
                Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            }.buttonStyle(.plain)
        }.padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 6)
        .background(isError ? palette.accentDangerSoft : palette.accentSuccessSoft)
    }
}
