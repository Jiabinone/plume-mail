import AppKit
import Foundation
import PlumeModels
import PlumeReaderKit
import UniformTypeIdentifiers
import WebKit

/// Errors thrown by `MessageExportService` during PDF rendering or file export.
public enum MessageExportError: LocalizedError, Sendable {
    case navigationFailed(String)
    case navigationTimedOut
    case pdfGenerationFailed(String)
    case writeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .navigationFailed(let detail):
            return "Failed to render printable document: \(detail)"
        case .navigationTimedOut:
            return "Timed out while rendering printable document."
        case .pdfGenerationFailed(let detail):
            return "Failed to generate PDF: \(detail)"
        case .writeFailed(let detail):
            return "Failed to write exported file: \(detail)"
        }
    }
}

/// Coordinates native macOS printing (`NSPrintOperation`) and multi-format message exports
/// (PDF via offscreen `WKWebView`, Markdown, and RFC 5322 `.eml`) using `NSSavePanel`.
@MainActor
public enum MessageExportService {

    // MARK: - Active WebView Retention

    /// Retains offscreen `WKWebView` instances and their navigation coordinators until
    /// PDF generation or printing completes, preventing premature ARC deallocation.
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

    /// Navigation delegate that bridges `WKWebView.loadHTMLString(_:baseURL:)` into
    /// Swift concurrency with a resume-once guard and safety timeout.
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
                    self?.finish(with: .failure(MessageExportError.navigationTimedOut))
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
            finish(with: .failure(MessageExportError.navigationFailed(error.localizedDescription)))
        }

        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation!,
            withError error: any Error
        ) {
            finish(with: .failure(MessageExportError.navigationFailed(error.localizedDescription)))
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            finish(with: .failure(MessageExportError.navigationFailed("Web content process terminated.")))
        }
    }

    // MARK: - Public Export & Print API

    /// Prompts the user for a destination via `NSSavePanel` and writes the message as Markdown.
    /// Returns the saved file `URL`, or `nil` if the user cancelled the save panel.
    public static func exportMarkdown(
        detail: MessageDetail,
        labels: [String] = [],
        threadMessages: [MessageSummary] = [],
        includeThread: Bool = false
    ) async throws -> URL? {
        let suggestedName = MessageExportHelper.sanitizeFilename(
            subject: detail.summary.subject,
            extension: MessageExportFormat.markdown.fileExtension
        )
        let markdownType = UTType(filenameExtension: "md") ?? .plainText
        guard let url = await presentSavePanel(
            suggestedFilename: suggestedName,
            allowedContentTypes: [markdownType, .plainText]
        ) else {
            return nil
        }

        let content = MessageExportHelper.renderMarkdown(
            detail: detail,
            labels: labels,
            threadMessages: threadMessages,
            includeThread: includeThread
        )
        try writeAtomically(Data(content.utf8), to: url)
        return url
    }

    /// Prompts the user for a destination via `NSSavePanel` and writes the message as an
    /// RFC 5322 `.eml` file. Returns the saved file `URL`, or `nil` if the user cancelled.
    public static func exportEML(detail: MessageDetail) async throws -> URL? {
        let suggestedName = MessageExportHelper.sanitizeFilename(
            subject: detail.summary.subject,
            extension: MessageExportFormat.eml.fileExtension
        )
        let emlType = UTType(filenameExtension: "eml") ?? .emailMessage
        guard let url = await presentSavePanel(
            suggestedFilename: suggestedName,
            allowedContentTypes: [emlType]
        ) else {
            return nil
        }

        let content = MessageExportHelper.renderEML(detail: detail)
        try writeAtomically(Data(content.utf8), to: url)
        return url
    }

    /// Prompts the user for a destination via `NSSavePanel`, renders the message into an
    /// offscreen light-paper `WKWebView`, generates a PDF via `WKWebView.pdf(configuration:)`,
    /// and writes it atomically to disk. Returns the saved `URL`, or `nil` if cancelled.
    public static func exportPDF(
        detail: MessageDetail,
        labels: [String] = [],
        localeCode: String = "en"
    ) async throws -> URL? {
        let suggestedName = MessageExportHelper.sanitizeFilename(
            subject: detail.summary.subject,
            extension: MessageExportFormat.pdf.fileExtension
        )
        guard let url = await presentSavePanel(
            suggestedFilename: suggestedName,
            allowedContentTypes: [.pdf]
        ) else {
            return nil
        }

        let allowRemote = detail.remoteAllowed
        let html = MessageExportHelper.renderPrintableHTML(
            detail: detail,
            labels: labels,
            localeCode: localeCode,
            allowRemote: allowRemote
        )

        let (jobId, job) = await makeRetainedWebJob(allowRemote: allowRemote)
        defer { activeJobs.removeValue(forKey: jobId) }

        try await job.coordinator.waitForLoad(webView: job.webView, html: html)

        let pdfConfig = WKPDFConfiguration()
        let pdfData: Data
        do {
            pdfData = try await job.webView.pdf(configuration: pdfConfig)
        } catch {
            throw MessageExportError.pdfGenerationFailed(error.localizedDescription)
        }

        try writeAtomically(pdfData, to: url)
        return url
    }

    /// Renders the message into an offscreen light-paper `WKWebView` and presents the native
    /// macOS print dialog (`NSPrintOperation`).
    public static func printMessage(
        detail: MessageDetail,
        labels: [String] = [],
        localeCode: String = "en"
    ) async throws {
        let allowRemote = detail.remoteAllowed
        let html = MessageExportHelper.renderPrintableHTML(
            detail: detail,
            labels: labels,
            localeCode: localeCode,
            allowRemote: allowRemote
        )

        let (jobId, job) = await makeRetainedWebJob(allowRemote: allowRemote)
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
        operation.jobTitle = MessageExportHelper.sanitizeFilename(
            subject: detail.summary.subject,
            extension: MessageExportFormat.pdf.fileExtension
        )
        _ = operation.run()
    }

    // MARK: - Private Helpers

    private static func makeRetainedWebJob(allowRemote: Bool) async -> (UUID, RetainedWebJob) {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        config.websiteDataStore = .nonPersistent()

        if !allowRemote {
            await applyBlockRemoteRuleList(to: config.userContentController)
        }

        // Standard US Letter width (612 pt) ensures crisp pagination and layout metrics.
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
                forIdentifier: "plume.block.remote",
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
            throw MessageExportError.writeFailed(error.localizedDescription)
        }
    }
}
