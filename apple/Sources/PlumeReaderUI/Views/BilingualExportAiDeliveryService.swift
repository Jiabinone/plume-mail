import AppKit
import Foundation
import PlumeModels
import PlumeReaderKit
import UniformTypeIdentifiers
import WebKit

/// Errors thrown during bilingual dossier PDF rendering, printing, or file export.
package enum BilingualExportDeliveryError: LocalizedError, Sendable {
    case navigationFailed(String)
    case navigationTimedOut
    case pdfGenerationFailed(String)
    case writeFailed(String)

    package var errorDescription: String? {
        switch self {
        case .navigationFailed(let detail):
            return "Failed to render bilingual document: \(detail)"
        case .navigationTimedOut:
            return "Timed out while rendering bilingual document."
        case .pdfGenerationFailed(let detail):
            return "Failed to generate bilingual PDF: \(detail)"
        case .writeFailed(let detail):
            return "Failed to write bilingual export file: \(detail)"
        }
    }
}

/// Privacy-safe native macOS delivery service for the Bilingual Parallel Print & Dossier Studio.
/// Uses an offscreen `WKWebView` with `WKContentRuleList` blocking remote HTTP(S) fetches by default.
@MainActor
package enum BilingualExportAiDeliveryService {

    private final class RetainedWebJob {
        let webView: WKWebView
        let coordinator: NavigationCoordinator

        init(webView: WKWebView, coordinator: NavigationCoordinator) {
            self.webView = webView
            self.coordinator = coordinator
        }
    }

    private static let blockRemoteRuleJSON = """
    [{
        "trigger": { "url-filter": "^https?://.*" },
        "action": { "type": "block" }
    }]
    """

    private static var cachedBlockRemoteRuleList: WKContentRuleList? = nil
    private static var activeJobs: [UUID: RetainedWebJob] = [:]

    @MainActor
    private final class NavigationCoordinator: NSObject, WKNavigationDelegate {
        private let allowRemote: Bool
        private var continuation: CheckedContinuation<Void, Error>?
        private var timeoutTask: Task<Void, Never>?

        init(allowRemote: Bool) {
            self.allowRemote = allowRemote
        }

        func waitForLoad(
            webView: WKWebView,
            html: String,
            timeoutSeconds: TimeInterval = 12
        ) async throws {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
                self.continuation = cont
                self.timeoutTask = Task { @MainActor [weak self] in
                    let ns = UInt64(max(1.0, timeoutSeconds) * 1_000_000_000)
                    try? await Task.sleep(nanoseconds: ns)
                    guard !Task.isCancelled else { return }
                    self?.finish(with: .failure(BilingualExportDeliveryError.navigationTimedOut))
                }
                webView.loadHTMLString(html, baseURL: nil)
            }
        }

        private func finish(with result: Result<Void, Error>) {
            timeoutTask?.cancel()
            timeoutTask = nil
            guard let cont = continuation else { return }
            continuation = nil
            cont.resume(with: result)
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
        ) {
            guard !allowRemote else {
                decisionHandler(.allow)
                return
            }
            let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? true
            let scheme = navigationAction.request.url?.scheme?.lowercased()
            if isMainFrame && (scheme == nil || scheme == "about") {
                decisionHandler(.allow)
            } else {
                decisionHandler(.cancel)
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            finish(with: .success(()))
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
            finish(with: .failure(BilingualExportDeliveryError.navigationFailed(error.localizedDescription)))
        }

        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation!,
            withError error: any Error
        ) {
            finish(with: .failure(BilingualExportDeliveryError.navigationFailed(error.localizedDescription)))
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            finish(with: .failure(BilingualExportDeliveryError.navigationFailed("Web content process terminated.")))
        }
    }

    // MARK: - Public Print, Save & Clipboard API

    package static func printDocument(
        _ document: BilingualExportDocument,
        options: BilingualExportOptions,
        detail: MessageDetail,
        labels: [String] = [],
        localeCode: String
    ) async throws {
        let html = BilingualExportAiEngine.renderHTML(
            document: document,
            options: options,
            detail: detail,
            labels: labels,
            localeCode: localeCode
        )

        let (jobId, job) = await makeRetainedWebJob(allowRemote: false)
        defer { activeJobs.removeValue(forKey: jobId) }

        try await job.coordinator.waitForLoad(webView: job.webView, html: html)

        let printInfo = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        printInfo.topMargin = 36
        printInfo.bottomMargin = 36
        printInfo.leftMargin = 36
        printInfo.rightMargin = 36
        printInfo.isHorizontallyCentered = true
        printInfo.isVerticallyCentered = false
        printInfo.horizontalPagination = .fit
        printInfo.verticalPagination = .automatic

        let operation = job.webView.printOperation(with: printInfo)
        operation.showsPrintPanel = true
        operation.showsProgressPanel = true
        operation.jobTitle = suggestedFilename(subject: document.originalSubject, ext: "pdf")
        _ = operation.run()
    }

    package static func exportPDF(
        _ document: BilingualExportDocument,
        options: BilingualExportOptions,
        detail: MessageDetail,
        labels: [String] = [],
        localeCode: String
    ) async throws -> URL? {
        let suggestedName = suggestedFilename(subject: document.originalSubject, ext: "pdf")
        guard let url = await presentSavePanel(
            suggestedFilename: suggestedName,
            allowedContentTypes: [.pdf]
        ) else {
            return nil
        }

        let html = BilingualExportAiEngine.renderHTML(
            document: document,
            options: options,
            detail: detail,
            labels: labels,
            localeCode: localeCode
        )

        let (jobId, job) = await makeRetainedWebJob(allowRemote: false)
        defer { activeJobs.removeValue(forKey: jobId) }

        try await job.coordinator.waitForLoad(webView: job.webView, html: html)

        let pdfData: Data
        do {
            pdfData = try await job.webView.pdf(configuration: WKPDFConfiguration())
        } catch {
            throw BilingualExportDeliveryError.pdfGenerationFailed(error.localizedDescription)
        }

        try writeAtomically(pdfData, to: url)
        return url
    }

    package static func exportHTML(
        _ document: BilingualExportDocument,
        options: BilingualExportOptions,
        detail: MessageDetail,
        labels: [String] = [],
        localeCode: String
    ) async throws -> URL? {
        let suggestedName = suggestedFilename(subject: document.originalSubject, ext: "html")
        guard let url = await presentSavePanel(
            suggestedFilename: suggestedName,
            allowedContentTypes: [.html]
        ) else {
            return nil
        }

        let html = BilingualExportAiEngine.renderHTML(
            document: document,
            options: options,
            detail: detail,
            labels: labels,
            localeCode: localeCode
        )
        try writeAtomically(Data(html.utf8), to: url)
        return url
    }

    package static func exportMarkdown(
        _ document: BilingualExportDocument,
        options: BilingualExportOptions,
        detail: MessageDetail,
        labels: [String] = [],
        localeCode: String
    ) async throws -> URL? {
        let suggestedName = suggestedFilename(subject: document.originalSubject, ext: "md")
        let mdType = UTType(filenameExtension: "md") ?? .plainText
        guard let url = await presentSavePanel(
            suggestedFilename: suggestedName,
            allowedContentTypes: [mdType, .plainText]
        ) else {
            return nil
        }

        let markdown = BilingualExportAiEngine.renderMarkdown(
            document: document,
            options: options,
            detail: detail,
            labels: labels,
            localeCode: localeCode
        )
        try writeAtomically(Data(markdown.utf8), to: url)
        return url
    }

    package static func copyMarkdown(
        _ document: BilingualExportDocument,
        options: BilingualExportOptions,
        detail: MessageDetail,
        labels: [String] = [],
        localeCode: String
    ) {
        let markdown = BilingualExportAiEngine.renderMarkdown(
            document: document,
            options: options,
            detail: detail,
            labels: labels,
            localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)
    }

    // MARK: - Private Helpers

    private static func suggestedFilename(subject: String, ext: String) -> String {
        let base = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let stem = base.isEmpty ? "bilingual-dossier" : "\(base)-bilingual"
        return MessageExportHelper.sanitizeFilename(subject: stem, extension: ext)
    }

    private static func makeRetainedWebJob(allowRemote: Bool) async -> (UUID, RetainedWebJob) {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        config.websiteDataStore = .nonPersistent()

        if !allowRemote {
            await applyBlockRemoteRuleList(to: config.userContentController)
        }

        let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 612, height: 792), configuration: config)
        webView.appearance = NSAppearance(named: .aqua)

        let coordinator = NavigationCoordinator(allowRemote: allowRemote)
        webView.navigationDelegate = coordinator

        let job = RetainedWebJob(webView: webView, coordinator: coordinator)
        let jobId = UUID()
        activeJobs[jobId] = job
        return (jobId, job)
    }

    private static func applyBlockRemoteRuleList(to controller: WKUserContentController) async {
        controller.removeAllContentRuleLists()
        if let cached = cachedBlockRemoteRuleList {
            controller.add(cached)
            return
        }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            WKContentRuleListStore.default().compileContentRuleList(
                forIdentifier: "plume.bilingual_export.block_remote",
                encodedContentRuleList: blockRemoteRuleJSON
            ) { list, _ in
                Task { @MainActor in
                    if let list {
                        Self.cachedBlockRemoteRuleList = list
                        controller.add(list)
                    }
                    continuation.resume()
                }
            }
        }
    }

    private static func presentSavePanel(
        suggestedFilename: String,
        allowedContentTypes: [UTType]
    ) async -> URL? {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = suggestedFilename
        panel.allowedContentTypes = allowedContentTypes
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false

        let response: NSApplication.ModalResponse
        if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            response = await panel.beginSheetModal(for: window)
        } else {
            response = await panel.begin()
        }
        guard response == .OK else { return nil }
        return panel.url
    }

    private static func writeAtomically(_ data: Data, to url: URL) throws {
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            throw BilingualExportDeliveryError.writeFailed(error.localizedDescription)
        }
    }
}
