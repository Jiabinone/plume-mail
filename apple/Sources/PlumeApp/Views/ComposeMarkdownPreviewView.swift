import AppKit
import PlumeModels
import SwiftUI
import WebKit

struct ComposeMarkdownPreviewView: View {
    let markdown: String
    let localeCode: String

    @Environment(\.plumePalette) private var palette

    private var isBodyEmpty: Bool {
        markdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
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
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.vertical, 6)
            .background(palette.canvasList.opacity(palette.isDark ? 0.55 : 0.65))
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)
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
                SandboxedMarkdownWebView(markdown: markdown, isDark: palette.isDark)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(palette.canvasDetail)
            }
        }
        .background(palette.canvasDetail)
    }
}

private struct SandboxedMarkdownWebView: NSViewRepresentable {
    let markdown: String
    let isDark: Bool

    private static let blockRemoteRuleJSON = """
    [{
        "trigger": { "url-filter": "^https?://.*" },
        "action": { "type": "block" }
    }]
    """

    @MainActor
    private static var cachedBlockRemoteRuleList: WKContentRuleList? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        config.websiteDataStore = .nonPersistent()

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.setValue(false, forKey: "drawsBackground")

        context.coordinator.lastMarkdown = markdown
        context.coordinator.lastIsDark = isDark
        loadContentAfterApplyingRules(into: webView, coordinator: context.coordinator)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        let markdownChanged = context.coordinator.lastMarkdown != markdown
        let themeChanged = context.coordinator.lastIsDark != isDark
        guard markdownChanged || themeChanged else { return }

        context.coordinator.lastMarkdown = markdown
        context.coordinator.lastIsDark = isDark

        if themeChanged || Self.cachedBlockRemoteRuleList == nil {
            context.coordinator.debounceTask?.cancel()
            context.coordinator.debounceTask = nil
            loadContentAfterApplyingRules(into: webView, coordinator: context.coordinator)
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
        coordinator.loadGeneration += 1
        nsView.navigationDelegate = nil
    }

    @MainActor
    private func loadContentAfterApplyingRules(into webView: WKWebView, coordinator: Coordinator) {
        coordinator.loadGeneration += 1
        let generation = coordinator.loadGeneration
        let html = MarkdownEmailRenderer.renderPreviewHTML(markdown: markdown, isDark: isDark)

        applyRemoteBlockingRules(to: webView) {
            guard coordinator.loadGeneration == generation else { return }
            webView.loadHTMLString(html, baseURL: nil)
        }
    }

    @MainActor
    private func applyRemoteBlockingRules(to webView: WKWebView, completion: @escaping @MainActor () -> Void) {
        let controller = webView.configuration.userContentController
        controller.removeAllContentRuleLists()
        if let cached = Self.cachedBlockRemoteRuleList {
            controller.add(cached)
            completion()
            return
        }
        WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "plume.compose.preview.block.remote",
            encodedContentRuleList: Self.blockRemoteRuleJSON
        ) { list, _ in
            Task { @MainActor in
                if let list {
                    Self.cachedBlockRemoteRuleList = list
                    controller.add(list)
                }
                completion()
            }
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var lastMarkdown: String = ""
        var lastIsDark: Bool = false
        var loadGeneration: Int = 0
        var debounceTask: Task<Void, Never>? = nil

        deinit {
            debounceTask?.cancel()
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
