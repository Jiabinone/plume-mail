import AppKit
import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import SwiftUI
import WebKit

/// Expanded body container for a Subscription Feed card.
/// Shows a compact `Clean Text | Rich HTML` segmented toggle when sanitized HTML is available.
struct SubscriptionFeedExpandedBodyView: View {
    let item: SubscriptionFeedItem
    @Bindable var controller: SubscriptionFeedController
    let localeCode: String

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var modePillNamespace
    @State private var webViewHeight: CGFloat = 240

    private var isLoadingBody: Bool {
        controller.loadingBodyIds.contains(item.id)
    }

    private var richHtml: String? {
        controller.expandedHtmlById[item.id]
    }

    private var activeMode: SubscriptionFeedBodyMode {
        richHtml != nil ? controller.bodyMode(for: item.id) : .cleanText
    }

    var body: some View {
        if isLoadingBody && controller.expandedBodyById[item.id] == nil {
            HStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.small)
                Text(SubscriptionFeedL10n.string("subs_feed.card.loading_body", localeCode: localeCode))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
            }
            .padding(.vertical, PlumeMetrics.space2)
        } else {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if richHtml != nil {
                    bodyModeSwitcher
                }

                if activeMode == .richHtml, let richHtml {
                    SubscriptionFeedInlineWebView(
                        html: richHtml,
                        measuredHeight: $webViewHeight
                    )
                    .frame(height: webViewHeight)
                    .frame(maxWidth: .infinity)
                    .clipShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd))
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
                } else {
                    Text(controller.expandedBodyById[item.id] ?? item.excerpt)
                        .font(.system(size: 13.5, weight: .regular, design: .default))
                        .lineSpacing(5)
                        .foregroundStyle(palette.inkPrimary.opacity(0.92))
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }
        }
    }

    private var bodyModeSwitcher: some View {
        HStack(spacing: 2) {
            ForEach(SubscriptionFeedBodyMode.allCases) { mode in
                let isSelected = activeMode == mode
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        controller.setBodyMode(mode, for: item.id)
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: mode == .cleanText ? "doc.plaintext" : "doc.richtext")
                            .font(.system(size: 10, weight: .semibold))
                        Text(mode.localizedTitle(localeCode: localeCode))
                            .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                            .lineLimit(1)
                    }
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(palette.surfaceCardElevated)
                                .overlay(
                                    Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75)
                                )
                                .matchedGeometryEffect(id: "subsFeedBodyModePill", in: modePillNamespace)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(2.5)
        .background(Capsule().fill(palette.surfaceSubtle))
        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
        .accessibilityLabel(
            SubscriptionFeedL10n.string("subs_feed.body_mode.picker_a11y", localeCode: localeCode)
        )
        .animation(
            PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
            value: activeMode
        )
    }
}

/// Inline privacy-first WKWebView for newsletter HTML rendering inside a feed card.
/// Blocks remote images by default, adapts to Plume light/dark mode, opens links externally,
/// and dynamically sizes its frame height between `120...960pt`.
struct SubscriptionFeedInlineWebView: NSViewRepresentable {
    let html: String
    @Binding var measuredHeight: CGFloat

    private static let minHeight: CGFloat = 120
    private static let maxHeight: CGFloat = 960

    private static let blockRemoteRuleJSON = """
    [{
        "trigger": { "url-filter": "^https?://.*" },
        "action": { "type": "block" }
    }]
    """

    @MainActor
    private static var cachedBlockRemoteRuleList: WKContentRuleList? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(measuredHeight: $measuredHeight)
    }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        config.websiteDataStore = .nonPersistent()

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.setValue(false, forKey: "drawsBackground")

        let isDark = context.environment.colorScheme == .dark
        context.coordinator.lastHTML = html
        context.coordinator.lastIsDark = isDark
        loadAfterApplyingRules(into: webView, coordinator: context.coordinator, isDark: isDark)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.measuredHeight = $measuredHeight
        let isDark = context.environment.colorScheme == .dark
        let needsReload = context.coordinator.lastHTML != html || context.coordinator.lastIsDark != isDark

        if needsReload {
            context.coordinator.lastHTML = html
            context.coordinator.lastIsDark = isDark
            if Self.cachedBlockRemoteRuleList == nil {
                loadAfterApplyingRules(into: webView, coordinator: context.coordinator, isDark: isDark)
            } else {
                context.coordinator.loadGeneration += 1
                webView.loadHTMLString(buildWrappedHTML(isDark: isDark), baseURL: nil)
            }
        } else if webView.bounds.width > 0,
                  abs(webView.bounds.width - context.coordinator.lastMeasuredWidth) > 8 {
            context.coordinator.measureContentHeight(in: webView)
        }
    }

    static func dismantleNSView(_ nsView: WKWebView, coordinator: Coordinator) {
        coordinator.loadGeneration += 1
        nsView.navigationDelegate = nil
    }

    @MainActor
    private func loadAfterApplyingRules(
        into webView: WKWebView,
        coordinator: Coordinator,
        isDark: Bool
    ) {
        coordinator.loadGeneration += 1
        let generation = coordinator.loadGeneration
        let wrapped = buildWrappedHTML(isDark: isDark)
        let controller = webView.configuration.userContentController
        controller.removeAllContentRuleLists()

        if let cached = Self.cachedBlockRemoteRuleList {
            controller.add(cached)
            webView.loadHTMLString(wrapped, baseURL: nil)
            return
        }

        WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "plume.subsfeed.block.remote",
            encodedContentRuleList: Self.blockRemoteRuleJSON
        ) { list, _ in
            Task { @MainActor in
                if let list {
                    Self.cachedBlockRemoteRuleList = list
                    controller.add(list)
                }
                guard coordinator.loadGeneration == generation else { return }
                webView.loadHTMLString(wrapped, baseURL: nil)
            }
        }
    }

    private func buildWrappedHTML(isDark: Bool) -> String {
        let colorSchemeValue = isDark ? "dark" : "light"
        let textColor = isDark ? "#F2F3F7" : "#1D1D1F"
        let secondaryColor = isDark ? "#A1A6B5" : "#525560"
        let linkColor = isDark ? "#6B8AFF" : "#3B5BDB"
        let quoteBorder = isDark ? "rgba(107, 138, 255, 0.42)" : "rgba(59, 91, 219, 0.34)"
        let quoteBg = isDark ? "rgba(255, 255, 255, 0.045)" : "rgba(22, 23, 28, 0.032)"
        let codeBg = isDark ? "rgba(255, 255, 255, 0.08)" : "rgba(22, 23, 28, 0.055)"
        let codeBorder = isDark ? "rgba(255, 255, 255, 0.11)" : "rgba(22, 23, 28, 0.09)"
        let hrColor = isDark ? "rgba(255, 255, 255, 0.12)" : "rgba(22, 23, 28, 0.10)"
        let effectiveHTML = isDark ? EmailDarkModeAdapter.adaptHTMLForDarkMode(html) : html

        return """
        <!doctype html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
          :root { color-scheme: \(colorSchemeValue); }
          html, body {
            background: transparent;
            margin: 0;
          }
          body {
            font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", "Hiragino Sans GB", sans-serif;
            font-size: 13.5px;
            line-height: 1.62;
            padding: 12px 14px 14px 14px;
            color: \(textColor);
            word-wrap: break-word;
            overflow-wrap: break-word;
            -webkit-font-smoothing: antialiased;
          }
          a {
            color: \(linkColor);
            text-decoration-thickness: 1px;
            text-underline-offset: 2px;
          }
          p { margin: 0 0 0.8em 0; }
          h1, h2, h3, h4 {
            line-height: 1.3;
            letter-spacing: -0.015em;
            margin-top: 0.4em;
            margin-bottom: 0.55em;
          }
          img {
            max-width: 100%;
            height: auto;
            border-radius: 8px;
          }
          img[data-plume-blocked-src],
          img[src^="http://"],
          img[src^="https://"] {
            display: none !important;
          }
          table { max-width: 100%; }
          hr {
            border: none;
            border-top: 1px solid \(hrColor);
            margin: 14px 0;
          }
          blockquote {
            border-left: 3px solid \(quoteBorder);
            background: \(quoteBg);
            border-radius: 0 8px 8px 0;
            margin: 12px 0;
            padding: 8px 12px;
            color: \(secondaryColor);
          }
          code {
            font-family: ui-monospace, "SF Mono", Menlo, monospace;
            font-size: 12px;
            background: \(codeBg);
            border: 1px solid \(codeBorder);
            border-radius: 5px;
            padding: 1px 4px;
          }
          pre {
            font-family: ui-monospace, "SF Mono", Menlo, monospace;
            font-size: 12px;
            line-height: 1.5;
            background: \(codeBg);
            border: 1px solid \(codeBorder);
            border-radius: 8px;
            padding: 10px 12px;
            overflow-x: auto;
            margin: 12px 0;
          }
          pre code {
            background: transparent;
            border: none;
            padding: 0;
          }
        </style>
        </head>
        <body>\(effectiveHTML)</body>
        </html>
        """
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var measuredHeight: Binding<CGFloat>
        var lastHTML: String = ""
        var lastIsDark: Bool = false
        var lastMeasuredWidth: CGFloat = 0
        var loadGeneration: Int = 0

        init(measuredHeight: Binding<CGFloat>) {
            self.measuredHeight = measuredHeight
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            measureContentHeight(in: webView)
        }

        @MainActor
        func measureContentHeight(in webView: WKWebView) {
            let generation = loadGeneration
            lastMeasuredWidth = webView.bounds.width
            let script = """
            (function() {
              var bodyH = document.body ? document.body.scrollHeight : 0;
              var docH = document.documentElement ? document.documentElement.scrollHeight : 0;
              return Math.max(bodyH, docH);
            })();
            """
            webView.evaluateJavaScript(script, in: nil, in: .defaultClient) { [weak self] result in
                guard let self, self.loadGeneration == generation else { return }
                guard case .success(let value) = result else { return }
                let rawHeight: CGFloat? = if let num = value as? NSNumber {
                    CGFloat(num.doubleValue)
                } else if let dbl = value as? Double {
                    CGFloat(dbl)
                } else {
                    nil
                }
                guard let rawHeight, rawHeight.isFinite, rawHeight > 0 else { return }
                let clamped = min(
                    SubscriptionFeedInlineWebView.maxHeight,
                    max(SubscriptionFeedInlineWebView.minHeight, ceil(rawHeight))
                )
                if abs(self.measuredHeight.wrappedValue - clamped) > 1 {
                    self.measuredHeight.wrappedValue = clamped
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
