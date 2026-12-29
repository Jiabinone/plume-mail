import AppKit
import PlumeModels
import SwiftUI
import WebKit

/// Sandboxed WKWebView for rendering sanitized email HTML with hardware-enforced remote content blocking.
struct EmailWebView: NSViewRepresentable {
    let html: String
    let allowRemote: Bool
    var forceLightPaper: Bool = false

    private static let blockRemoteRuleJSON = """
    [{
        "trigger": { "url-filter": "^https?://.*" },
        "action": { "type": "block" }
    }]
    """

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

        let isDark = context.environment.colorScheme == .dark
        context.coordinator.lastHTML = html
        context.coordinator.lastAllowRemote = allowRemote
        context.coordinator.lastForceLightPaper = forceLightPaper
        context.coordinator.lastIsDark = isDark
        applyContentRules(to: webView, allowRemote: allowRemote)
        webView.appearance = (isDark && forceLightPaper) ? NSAppearance(named: .aqua) : nil
        loadWrappedHTML(into: webView, isDark: isDark)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        let isDark = context.environment.colorScheme == .dark
        let contentChanged = context.coordinator.lastHTML != html
            || context.coordinator.lastAllowRemote != allowRemote
        let appearanceChanged = context.coordinator.lastForceLightPaper != forceLightPaper
            || context.coordinator.lastIsDark != isDark

        if contentChanged || appearanceChanged {
            let allowRemoteChanged = context.coordinator.lastAllowRemote != allowRemote
            context.coordinator.lastHTML = html
            context.coordinator.lastAllowRemote = allowRemote
            context.coordinator.lastForceLightPaper = forceLightPaper
            context.coordinator.lastIsDark = isDark
            if allowRemoteChanged {
                applyContentRules(to: webView, allowRemote: allowRemote)
            }
            webView.appearance = (isDark && forceLightPaper) ? NSAppearance(named: .aqua) : nil
            loadWrappedHTML(into: webView, isDark: isDark)
        }
    }

    private func applyContentRules(to webView: WKWebView, allowRemote: Bool) {
        let controller = webView.configuration.userContentController
        controller.removeAllContentRuleLists()
        guard !allowRemote else { return }
        WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "plume.block.remote",
            encodedContentRuleList: Self.blockRemoteRuleJSON
        ) { list, _ in
            if let list {
                controller.add(list)
            }
        }
    }

    private func loadWrappedHTML(into webView: WKWebView, isDark: Bool) {
        let blockedImageCSS = allowRemote
            ? ""
            : "img[data-plume-blocked-src] { display: none !important; }"
        let useLightPaperFrame = isDark && forceLightPaper
        let renderDark = isDark && !forceLightPaper

        let colorSchemeValue = renderDark ? "dark" : "light"
        let textColor = renderDark ? "#F2F3F7" : "#1D1D1F"
        let secondaryTextColor = renderDark ? "#A1A6B5" : "#525560"
        let linkColor = renderDark ? "#6B8AFF" : "#3B5BDB"
        let quoteBorder = renderDark ? "rgba(107, 138, 255, 0.42)" : "rgba(59, 91, 219, 0.34)"
        let quoteBg = renderDark ? "rgba(255, 255, 255, 0.045)" : "rgba(22, 23, 28, 0.032)"
        let codeBg = renderDark ? "rgba(255, 255, 255, 0.08)" : "rgba(22, 23, 28, 0.055)"
        let codeBorder = renderDark ? "rgba(255, 255, 255, 0.11)" : "rgba(22, 23, 28, 0.09)"
        let hrColor = renderDark ? "rgba(255, 255, 255, 0.12)" : "rgba(22, 23, 28, 0.10)"
        let biBorder = renderDark ? "rgba(107, 138, 255, 0.72)" : "rgba(59, 91, 219, 0.68)"
        let biBg = renderDark ? "rgba(107, 138, 255, 0.11)" : "rgba(59, 91, 219, 0.065)"

        let outerBodyPadding = useLightPaperFrame ? "16px 24px 28px 24px" : "18px 26px 34px 26px"
        let effectiveHTML = renderDark ? EmailDarkModeAdapter.adaptHTMLForDarkMode(html) : html
        let bodyContent = useLightPaperFrame
            ? "<div class=\"plume-paper-frame\">\(effectiveHTML)</div>"
            : effectiveHTML

        let paperFrameCSS = useLightPaperFrame ? """
          .plume-paper-frame {
            background: #FAF9F7;
            color: #1D1D1F;
            border-radius: 12px;
            padding: 22px 26px 26px 26px;
            border: 1px solid rgba(255, 255, 255, 0.14);
            box-shadow: 0 6px 22px rgba(0, 0, 0, 0.32);
          }
        """ : ""

        let wrapped = """
        <!doctype html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
          :root { color-scheme: \(colorSchemeValue); }
          html {
            background: transparent;
          }
          body {
            font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", "Hiragino Sans GB", sans-serif;
            font-size: 14px;
            line-height: 1.65;
            margin: 0;
            padding: \(outerBodyPadding);
            color: \(textColor);
            background: transparent;
            word-wrap: break-word;
            overflow-wrap: break-word;
            -webkit-font-smoothing: antialiased;
          }
          \(paperFrameCSS)
          a {
            color: \(linkColor);
            text-decoration-thickness: 1px;
            text-underline-offset: 2px;
          }
          a:hover {
            opacity: 0.85;
          }
          p {
            margin: 0 0 0.85em 0;
          }
          h1, h2, h3, h4 {
            line-height: 1.3;
            letter-spacing: -0.015em;
          }
          img {
            max-width: 100%;
            height: auto;
            border-radius: 8px;
          }
          table {
            max-width: 100%;
          }
          hr {
            border: none;
            border-top: 1px solid \(hrColor);
            margin: 18px 0;
          }
          \(blockedImageCSS)
          blockquote {
            border-left: 3px solid \(quoteBorder);
            background: \(quoteBg);
            border-radius: 0 8px 8px 0;
            margin: 14px 0;
            padding: 10px 14px;
            color: \(secondaryTextColor);
          }
          blockquote > p:last-child {
            margin-bottom: 0;
          }
          code {
            font-family: ui-monospace, "SF Mono", Menlo, monospace;
            font-size: 12.5px;
            background: \(codeBg);
            border: 1px solid \(codeBorder);
            border-radius: 5px;
            padding: 1.5px 5px;
          }
          pre {
            font-family: ui-monospace, "SF Mono", Menlo, monospace;
            font-size: 12.5px;
            line-height: 1.55;
            background: \(codeBg);
            border: 1px solid \(codeBorder);
            border-radius: 8px;
            padding: 12px 14px;
            overflow-x: auto;
            margin: 14px 0;
          }
          pre code {
            background: transparent;
            border: none;
            padding: 0;
            border-radius: 0;
          }
          .plume-bi-tr-wrap {
            display: block;
            margin-top: 6px;
            margin-bottom: 4px;
          }
          .plume-bi-tr-block {
            display: inline-block;
            text-align: start;
            padding: 5px 11px;
            border-left: 2.5px solid \(biBorder);
            background: \(biBg);
            border-radius: 0 6px 6px 0;
            font-size: 0.94em;
            font-weight: 400;
            line-height: 1.55;
            color: inherit;
          }
          .plume-bi-tr-inline {
            opacity: 0.86;
            font-weight: 400;
            font-size: 0.92em;
            color: inherit;
          }
        </style>
        </head>
        <body>\(bodyContent)</body>
        </html>
        """
        webView.loadHTMLString(wrapped, baseURL: nil)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var lastHTML: String = ""
        var lastAllowRemote: Bool = false
        var lastForceLightPaper: Bool = false
        var lastIsDark: Bool = false

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
        ) {
            if navigationAction.navigationType == .linkActivated,
               let url = navigationAction.request.url,
               let scheme = url.scheme?.lowercased(),
               ["http", "https", "mailto"].contains(scheme) {
                NSWorkspace.shared.open(url)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }
    }
}
