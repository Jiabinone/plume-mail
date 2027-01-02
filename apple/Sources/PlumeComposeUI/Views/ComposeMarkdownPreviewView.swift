import AppKit
import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI
import WebKit

package struct ComposeMarkdownPreviewView: View {
    package let markdown: String
    package let localeCode: String
    package let store: AppStore?
    package let onApplyMarkdown: ((String) -> Void)?

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var previewMode: ComposeMarkdownPreviewMode = .source
    @State var targetLanguage: TranslationTargetLanguage = .en
    @State var tone: ComposeMarkdownAiTone = .executive
    @State var aiResult: ComposeMarkdownAiResult? = nil
    @State var isTranslating: Bool = false
    @State var aiErrorMessage: String? = nil
    @State var showAiStudioSheet: Bool = false
    @State var initializedLanguage: Bool = false
    @State var lastTranslatedSource: String = ""
    @State var translationTask: Task<Void, Never>? = nil
    @State private var isWebViewReady: Bool = false

    private var isBodyEmpty: Bool {
        markdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var effectiveMarkdown: String {
        switch previewMode {
        case .source:
            return markdown
        case .translated:
            return aiResult?.translatedMarkdown ?? markdown
        case .interleavedBilingual:
            return aiResult?.interleavedMarkdown ?? markdown
        }
    }

    package init(
        markdown: String,
        localeCode: String,
        store: AppStore? = nil,
        onApplyMarkdown: ((String) -> Void)? = nil
    ) {
        self.markdown = markdown
        self.localeCode = localeCode
        self.store = store
        self.onApplyMarkdown = onApplyMarkdown
    }

    package var body: some View {
        VStack(spacing: 0) {
            previewHeaderBar

            if store != nil, !isBodyEmpty, (previewMode != .source || aiErrorMessage != nil) {
                aiMicroStatusStrip
            }

            if isBodyEmpty {
                VStack {
                    Spacer()
                    Text(ComposeMarkdownL10n.string("compose.markdown.preview.empty", localeCode: localeCode))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkTertiary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, PlumeMetrics.space5)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.canvasDetail)
            } else {
                ZStack(alignment: .topLeading) {
                    if !isWebViewReady {
                        InstantNativeMarkdownPreview(markdown: effectiveMarkdown)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .background(palette.canvasDetail)
                    }

                    SandboxedMarkdownWebView(
                        markdown: effectiveMarkdown,
                        isDark: palette.isDark,
                        onDidFinishLoad: {
                            if !isWebViewReady {
                                isWebViewReady = true
                            }
                        }
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(palette.canvasDetail)
                    .opacity(isWebViewReady ? 1 : 0)
                }
                .mask(
                    VStack(spacing: 0) {
                        Color.black
                        LinearGradient(
                            colors: [.black, .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 16)
                    }
                )
            }
        }
        .background(palette.canvasDetail)
        .onAppear {
            initializeLanguageIfNeeded()
        }
        .onDisappear {
            translationTask?.cancel()
            translationTask = nil
        }
        .onChange(of: markdown) { _, newValue in
            handleSourceMarkdownChanged(newValue)
        }
        .onChange(of: isBodyEmpty) { _, empty in
            if empty {
                isWebViewReady = false
            }
        }
        .onChange(of: palette.isDark) { _, _ in
            isWebViewReady = false
        }
        .sheet(isPresented: $showAiStudioSheet) {
            aiStudioSheetView
        }
    }

    private var previewHeaderBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 5) {
                Image(systemName: "eye")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                Text(ComposeMarkdownL10n.string("compose.markdown.preview.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if store != nil {
                aiHeaderControls
            } else {
                Label(
                    ComposeMarkdownL10n.string("compose.markdown.preview.sandbox_badge", localeCode: localeCode),
                    systemImage: "lock.shield.fill"
                )
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.accentOtp)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(palette.accentOtpSoft)
                .clipShape(Capsule())
                .fixedSize()
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 6)
        .background(palette.canvasList.opacity(palette.isDark ? 0.55 : 0.65))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)
        }
    }
}

/// Immediate pure-SwiftUI preview shown during WKWebView cold-start or background
/// window creation so the split preview pane never flashes blank.
private struct InstantNativeMarkdownPreview: View {
    let markdown: String

    @Environment(\.plumePalette) private var palette

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(ComposeMarkdownPreviewParser.parse(markdown)) { block in
                    blockView(block)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 40)
        }
    }

    @ViewBuilder
    private func blockView(_ block: ComposeMarkdownPreviewBlock) -> some View {
        switch block {
        case .heading(_, let level, let text):
            let size: CGFloat = level == 1 ? 19.5 : (level == 2 ? 16.5 : 14.5)
            inlineText(text)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(palette.inkPrimary)
        case .paragraph(_, let text):
            inlineText(text)
                .font(.system(size: 13.5))
                .lineSpacing(4)
                .foregroundStyle(palette.inkPrimary)
        case .listItem(_, let marker, let text):
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(marker)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                inlineText(text)
                    .font(.system(size: 13.5))
                    .lineSpacing(3.5)
                    .foregroundStyle(palette.inkPrimary)
            }
            .padding(.leading, 6)
        case .blockquote(_, let text):
            inlineText(text)
                .font(.system(size: 13.5))
                .lineSpacing(3.5)
                .foregroundStyle(palette.inkSecondary)
                .padding(.vertical, 7)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.surfaceSubtle)
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(palette.accentPrimary.opacity(palette.isDark ? 0.55 : 0.40))
                        .frame(width: 3)
                }
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        case .codeBlock(_, let language, let code):
            VStack(alignment: .leading, spacing: 6) {
                if let language, !language.isEmpty {
                    Text(language)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.inkTertiary)
                }
                Text(code)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.surfaceSubtle)
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(palette.borderSubtle, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        case .horizontalRule:
            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)
                .padding(.vertical, 4)
        }
    }

    private func inlineText(_ raw: String) -> Text {
        if let attributed = try? AttributedString(
            markdown: raw,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return Text(attributed)
        }
        return Text(raw)
    }
}

private struct SandboxedMarkdownWebView: NSViewRepresentable {
    let markdown: String
    let isDark: Bool
    let onDidFinishLoad: @MainActor () -> Void

    private static let blockRemoteRuleJSON = """
    [{
        "trigger": { "url-filter": "^https?://.*" },
        "action": { "type": "block" }
    }]
    """

    @MainActor
    private static var cachedBlockRemoteRuleList: WKContentRuleList? = nil

    @MainActor
    private static var isCompilingRuleList: Bool = false

    func makeCoordinator() -> Coordinator {
        Coordinator(onDidFinishLoad: onDidFinishLoad)
    }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        config.websiteDataStore = .nonPersistent()

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.setValue(false, forKey: "drawsBackground")

        context.coordinator.onDidFinishLoad = onDidFinishLoad
        context.coordinator.webView = webView
        context.coordinator.startObservingActivation()
        context.coordinator.lastMarkdown = markdown
        context.coordinator.lastIsDark = isDark
        loadHTMLImmediately(into: webView, coordinator: context.coordinator)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.onDidFinishLoad = onDidFinishLoad
        context.coordinator.webView = webView
        context.coordinator.notifyReadyIfVisibleAndActive()
        let markdownChanged = context.coordinator.lastMarkdown != markdown
        let themeChanged = context.coordinator.lastIsDark != isDark
        guard markdownChanged || themeChanged else { return }

        context.coordinator.lastMarkdown = markdown
        context.coordinator.lastIsDark = isDark

        if themeChanged {
            context.coordinator.debounceTask?.cancel()
            context.coordinator.debounceTask = nil
            loadHTMLImmediately(into: webView, coordinator: context.coordinator)
            return
        }

        // Debounce rapid keystrokes while keeping typing responsive
        context.coordinator.debounceTask?.cancel()
        let currentMarkdown = markdown
        let currentDark = isDark
        let coordinator = context.coordinator
        coordinator.debounceTask = Task { @MainActor [weak coordinator, weak webView] in
            try? await Task.sleep(nanoseconds: 90_000_000)
            guard !Task.isCancelled,
                  let coordinator,
                  let webView,
                  coordinator.lastMarkdown == currentMarkdown,
                  coordinator.lastIsDark == currentDark else {
                return
            }
            let html = MarkdownEmailRenderer.renderPreviewHTML(markdown: currentMarkdown, isDark: currentDark)
            webView.loadHTMLString(html, baseURL: nil)
        }
    }

    static func dismantleNSView(_ nsView: WKWebView, coordinator: Coordinator) {
        coordinator.debounceTask?.cancel()
        coordinator.debounceTask = nil
        coordinator.stopObservingActivation()
        coordinator.webView = nil
        nsView.navigationDelegate = nil
    }

    @MainActor
    private func loadHTMLImmediately(into webView: WKWebView, coordinator: Coordinator) {
        attachOrPrewarmRemoteBlockingRules(on: webView)
        let html = MarkdownEmailRenderer.renderPreviewHTML(markdown: markdown, isDark: isDark)
        webView.loadHTMLString(html, baseURL: nil)
    }

    @MainActor
    private func attachOrPrewarmRemoteBlockingRules(on webView: WKWebView) {
        let controller = webView.configuration.userContentController
        if let cached = Self.cachedBlockRemoteRuleList {
            controller.removeAllContentRuleLists()
            controller.add(cached)
            return
        }
        guard !Self.isCompilingRuleList else { return }
        Self.isCompilingRuleList = true
        WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "plume.compose.preview.block.remote",
            encodedContentRuleList: Self.blockRemoteRuleJSON
        ) { [weak webView] list, _ in
            Task { @MainActor in
                Self.isCompilingRuleList = false
                if let list {
                    Self.cachedBlockRemoteRuleList = list
                    if let webView {
                        webView.configuration.userContentController.removeAllContentRuleLists()
                        webView.configuration.userContentController.add(list)
                    }
                }
            }
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var onDidFinishLoad: @MainActor () -> Void
        var lastMarkdown: String = ""
        var lastIsDark: Bool = false
        var debounceTask: Task<Void, Never>? = nil
        weak var webView: WKWebView?
        private var hasFinishedNavigation: Bool = false
        private var hasReportedReady: Bool = false
        private var activationTask: Task<Void, Never>? = nil

        init(onDidFinishLoad: @escaping @MainActor () -> Void) {
            self.onDidFinishLoad = onDidFinishLoad
        }

        deinit {
            debounceTask?.cancel()
            activationTask?.cancel()
        }

        @MainActor
        func startObservingActivation() {
            guard activationTask == nil else { return }
            activationTask = Task { @MainActor [weak self] in
                for await _ in NotificationCenter.default.notifications(
                    named: NSApplication.didBecomeActiveNotification
                ) {
                    guard !Task.isCancelled, let self else { break }
                    if let webView = self.webView {
                        webView.setNeedsDisplay(webView.bounds)
                    }
                    self.notifyReadyIfVisibleAndActive()
                }
            }
        }

        @MainActor
        func stopObservingActivation() {
            activationTask?.cancel()
            activationTask = nil
        }

        @MainActor
        func notifyReadyIfVisibleAndActive() {
            guard hasFinishedNavigation,
                  !hasReportedReady,
                  NSApp.isActive,
                  let webView,
                  webView.bounds.width > 1,
                  webView.bounds.height > 1,
                  let window = webView.window,
                  window.isVisible,
                  window.occlusionState.contains(.visible) else {
                return
            }
            hasReportedReady = true
            onDidFinishLoad()
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.hasFinishedNavigation = true
                self.notifyReadyIfVisibleAndActive()
                if !self.hasReportedReady && NSApp.isActive {
                    try? await Task.sleep(nanoseconds: 60_000_000)
                    self.notifyReadyIfVisibleAndActive()
                }
            }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
        ) {
            let decision = EmailWebViewNavigationPolicy.decide(
                url: navigationAction.request.url,
                isLinkActivated: navigationAction.navigationType == .linkActivated,
                mismatchedLinks: []
            )
            switch decision {
            case .allowInWebView:
                decisionHandler(.allow)
            case .openExternal(let url):
                NSWorkspace.shared.open(url)
                decisionHandler(.cancel)
            case .interceptSuspicious, .cancel:
                decisionHandler(.cancel)
            }
        }
    }
}
