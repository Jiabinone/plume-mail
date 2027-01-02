import Foundation
import PlumeReaderKit
import WebKit

extension EmailWebView {
    static let glossaryHitMessageHandlerName = "plumeGlossaryHit"

    /// Stable signature of active highlight descriptors used to skip redundant DOM passes.
    static func descriptorsSignature(_ descriptors: [InlineGlossaryDescriptor]) -> String {
        guard !descriptors.isEmpty else { return "" }
        return descriptors.map {
            "\($0.glossaryId)|\($0.status.rawValue)|\($0.highlightToken)|\($0.caseSensitive ? 1 : 0)|\($0.expectedTarget)"
        }.joined(separator: "\n")
    }

    /// Atelier-styled CSS rules for inline glossary marks across Light, Dark, and Forced Light Paper modes.
    static func glossaryHighlightCSS(renderDark: Bool) -> String {
        let matchedBorder = renderDark ? "rgba(52, 211, 153, 0.88)" : "rgba(22, 163, 74, 0.82)"
        let matchedBg = renderDark ? "rgba(52, 211, 153, 0.14)" : "rgba(22, 163, 74, 0.095)"
        let matchedHover = renderDark ? "rgba(52, 211, 153, 0.24)" : "rgba(22, 163, 74, 0.17)"

        let preservedBorder = renderDark ? "rgba(107, 138, 255, 0.88)" : "rgba(59, 91, 219, 0.80)"
        let preservedBg = renderDark ? "rgba(107, 138, 255, 0.15)" : "rgba(59, 91, 219, 0.085)"
        let preservedHover = renderDark ? "rgba(107, 138, 255, 0.25)" : "rgba(59, 91, 219, 0.16)"

        let driftBorder = renderDark ? "rgba(251, 146, 60, 0.94)" : "rgba(217, 119, 6, 0.90)"
        let driftBg = renderDark ? "rgba(251, 146, 60, 0.18)" : "rgba(217, 119, 6, 0.125)"
        let driftHover = renderDark ? "rgba(251, 146, 60, 0.28)" : "rgba(217, 119, 6, 0.22)"

        let pulseRing = renderDark ? "rgba(167, 139, 250, 0.85)" : "rgba(108, 76, 230, 0.72)"
        let pulseGlow = renderDark ? "rgba(167, 139, 250, 0.28)" : "rgba(108, 76, 230, 0.18)"

        return """
          mark.plume-glossary-hit {
            color: inherit;
            background: transparent;
            border-radius: 3px;
            padding: 0 2px;
            margin: 0 -1px;
            cursor: pointer;
            text-decoration: none;
            transition: background-color 0.16s ease, box-shadow 0.2s ease;
          }
          mark.plume-glossary-matchedTarget {
            background-color: \(matchedBg);
            border-bottom: 1.5px dashed \(matchedBorder);
          }
          mark.plume-glossary-matchedTarget:hover {
            background-color: \(matchedHover);
          }
          mark.plume-glossary-preservedOriginal {
            background-color: \(preservedBg);
            border-bottom: 1.5px dashed \(preservedBorder);
          }
          mark.plume-glossary-preservedOriginal:hover {
            background-color: \(preservedHover);
          }
          mark.plume-glossary-drift {
            background-color: \(driftBg);
            border-bottom: 1.5px dashed \(driftBorder);
          }
          mark.plume-glossary-drift:hover {
            background-color: \(driftHover);
          }
          mark.plume-glossary-hit-pulse {
            box-shadow: 0 0 0 2px \(pulseRing), 0 0 0 5px \(pulseGlow);
          }
          @media (prefers-reduced-motion: reduce) {
            mark.plume-glossary-hit {
              transition: none;
            }
          }
        """
    }

    /// Parses a click payload received from the `"plumeGlossaryHit"` WKScriptMessageHandler.
    static func parseGlossaryClickEvent(from body: [String: Any]) -> InlineGlossaryClickEvent? {
        guard let glossaryId = body["glossaryId"] as? String,
              !glossaryId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        let matchedText = ((body["matchedText"] as? String) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let excerpt = ((body["paragraphExcerpt"] as? String) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let anchorX = (body["anchorX"] as? Double) ?? 0.5
        let anchorY = (body["anchorY"] as? Double) ?? 0.3
        return InlineGlossaryClickEvent(
            glossaryId: glossaryId,
            matchedText: matchedText,
            paragraphExcerpt: excerpt,
            anchorX: anchorX,
            anchorY: anchorY
        )
    }

    @MainActor
    func syncGlossaryStateInUpdate(
        webView: WKWebView,
        coordinator: Coordinator,
        reloadingPage: Bool,
        reduceMotion: Bool
    ) {
        coordinator.glossaryHighlights = glossaryHighlights
        coordinator.onSelectGlossaryHit = onSelectGlossaryHit
        if reloadingPage {
            coordinator.glossaryFocusTask?.cancel()
            if let focusTarget = focusGlossaryTarget, coordinator.lastFocusGlossaryNonce != focusTarget.nonce {
                coordinator.pendingFocusGlossaryTarget = focusTarget
                coordinator.pendingFocusReduceMotion = reduceMotion
            } else if focusGlossaryTarget == nil {
                coordinator.pendingFocusGlossaryTarget = nil
            }
        } else {
            let signature = Self.descriptorsSignature(glossaryHighlights)
            if coordinator.lastGlossarySignature != signature {
                coordinator.lastGlossarySignature = signature
                Self.applyGlossaryHighlightsIfNeeded(descriptors: glossaryHighlights, in: webView)
            }
            if let focusTarget = focusGlossaryTarget, coordinator.lastFocusGlossaryNonce != focusTarget.nonce {
                coordinator.pendingFocusGlossaryTarget = nil
                coordinator.lastFocusGlossaryNonce = focusTarget.nonce
                Self.focusGlossaryHighlight(
                    target: focusTarget,
                    in: webView,
                    coordinator: coordinator,
                    reduceMotion: reduceMotion
                )
            }
        }
    }

    @MainActor
    static func handleGlossaryScriptMessage(_ message: WKScriptMessage, coordinator: Coordinator) -> Bool {
        guard message.name == glossaryHitMessageHandlerName else { return false }
        if let body = message.body as? [String: Any],
           let event = parseGlossaryClickEvent(from: body) {
            coordinator.onSelectGlossaryHit?(event)
        }
        return true
    }

    /// Safely wraps glossary matches in `WKContentWorld.defaultClient` via a read-only `TreeWalker`
    /// while untrusted email content JavaScript remains strictly disabled (`allowsContentJavaScript = false`).
    @MainActor
    static func applyGlossaryHighlightsIfNeeded(
        descriptors: [InlineGlossaryDescriptor],
        in webView: WKWebView
    ) {
        let payload: [[String: Any]] = descriptors.compactMap { item in
            let token = item.highlightToken.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !token.isEmpty else { return nil }
            let tooltip = item.preserveOriginal
                ? "\(item.sourceTerm) · Keep Original"
                : "\(item.sourceTerm) → \(item.expectedTarget)"
            return [
                "glossaryId": item.glossaryId,
                "token": token,
                "status": item.status.cssClassSuffix,
                "caseSensitive": item.caseSensitive,
                "tooltip": tooltip,
            ]
        }

        guard let jsonData = try? JSONSerialization.data(withJSONObject: payload),
              let jsonLiteral = String(data: jsonData, encoding: .utf8) else {
            return
        }

        let script = """
        (function() {
          if (!document.body) { return 0; }

          function unwrapExistingMarks() {
            var marks = document.querySelectorAll('mark.plume-glossary-hit');
            for (var i = 0; i < marks.length; i++) {
              var el = marks[i];
              var parent = el.parentNode;
              if (!parent) { continue; }
              while (el.firstChild) {
                parent.insertBefore(el.firstChild, el);
              }
              parent.removeChild(el);
              parent.normalize();
            }
          }

          function clamp01(v) {
            if (!isFinite(v)) { return 0.5; }
            return Math.max(0, Math.min(1, v));
          }

          function isAsciiWordChar(ch) {
            if (!ch) { return false; }
            var code = ch.charCodeAt(0);
            return (code >= 48 && code <= 57)
              || (code >= 65 && code <= 90)
              || (code >= 97 && code <= 122);
          }

          function findParagraphExcerpt(node) {
            var cur = node && node.nodeType === 1 ? node : (node ? node.parentElement : null);
            var blocks = {
              P:1, DIV:1, LI:1, BLOCKQUOTE:1, TD:1, TH:1, SECTION:1, ARTICLE:1,
              H1:1, H2:1, H3:1, H4:1, H5:1, H6:1
            };
            while (cur && cur !== document.body) {
              if (blocks[cur.tagName] && !cur.classList.contains('plume-paper-frame') && !cur.classList.contains('plume-width-frame')) {
                var txt = (cur.innerText || cur.textContent || '').replace(/\\s+/g, ' ').trim();
                if (txt.length > 0 && txt.length < 2400) {
                  return txt.slice(0, 420);
                }
              }
              cur = cur.parentElement;
            }
            return ((node && node.textContent) ? node.textContent : '').replace(/\\s+/g, ' ').trim().slice(0, 420);
          }

          function installClickBridgeOnce() {
            if (window.__plumeGlossaryClickInstalled) { return; }
            window.__plumeGlossaryClickInstalled = true;
            document.body.addEventListener('click', function(ev) {
              var target = ev.target && ev.target.closest ? ev.target.closest('mark.plume-glossary-hit') : null;
              if (!target) { return; }
              var gid = target.getAttribute('data-glossary-id') || '';
              if (!gid) { return; }
              var rect = target.getBoundingClientRect();
              var vw = Math.max(window.innerWidth || 1, 1);
              var vh = Math.max(window.innerHeight || 1, 1);
              var anchorX = rect ? clamp01((rect.left + rect.width * 0.5) / vw) : 0.5;
              var anchorY = rect ? clamp01(rect.bottom / vh) : 0.3;
              var matchedText = (target.textContent || '').replace(/\\s+/g, ' ').trim();
              var excerpt = findParagraphExcerpt(target);
              if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.\(Self.glossaryHitMessageHandlerName)) {
                window.webkit.messageHandlers.\(Self.glossaryHitMessageHandlerName).postMessage({
                  glossaryId: gid,
                  matchedText: matchedText,
                  paragraphExcerpt: excerpt,
                  anchorX: anchorX,
                  anchorY: anchorY
                });
              }
            }, false);
          }

          unwrapExistingMarks();
          var descriptors = \(jsonLiteral);
          if (!descriptors || descriptors.length === 0) { return 0; }
          installClickBridgeOnce();

          var skipTags = {
            SCRIPT:1, STYLE:1, NOSCRIPT:1, CODE:1, PRE:1,
            TEXTAREA:1, INPUT:1, SELECT:1, OPTION:1, A:1, BUTTON:1
          };

          function hasForbiddenAncestor(el) {
            var cur = el;
            while (cur && cur !== document.body) {
              if (skipTags[cur.tagName]) { return true; }
              if (cur.tagName === 'MARK' && cur.classList && cur.classList.contains('plume-glossary-hit')) {
                return true;
              }
              cur = cur.parentElement;
            }
            return false;
          }

          var walker = document.createTreeWalker(
            document.body,
            NodeFilter.SHOW_TEXT,
            {
              acceptNode: function(node) {
                if (!node || !node.parentElement) { return NodeFilter.FILTER_REJECT; }
                if (!node.nodeValue || !node.nodeValue.trim()) { return NodeFilter.FILTER_SKIP; }
                if (hasForbiddenAncestor(node.parentElement)) { return NodeFilter.FILTER_REJECT; }
                return NodeFilter.FILTER_ACCEPT;
              }
            }
          );

          var textNodes = [];
          var current = walker.nextNode();
          while (current) {
            textNodes.push(current);
            current = walker.nextNode();
          }

          function findNextMatch(text, lowerText, fromIdx) {
            var best = null;
            for (var d = 0; d < descriptors.length; d++) {
              var desc = descriptors[d];
              var token = desc.token;
              if (!token) { continue; }
              var haystack = desc.caseSensitive ? text : lowerText;
              var needle = desc.caseSensitive ? token : token.toLowerCase();
              var leadBoundary = isAsciiWordChar(token.charAt(0));
              var trailBoundary = isAsciiWordChar(token.charAt(token.length - 1));
              var searchPos = fromIdx;
              while (searchPos < haystack.length) {
                var idx = haystack.indexOf(needle, searchPos);
                if (idx < 0) { break; }
                var end = idx + token.length;
                var leadOk = !leadBoundary || idx === 0 || !isAsciiWordChar(text.charAt(idx - 1));
                var trailOk = !trailBoundary || end >= text.length || !isAsciiWordChar(text.charAt(end));
                if (leadOk && trailOk) {
                  if (!best || idx < best.start || (idx === best.start && token.length > best.length)) {
                    best = { start: idx, end: end, length: token.length, desc: desc };
                  }
                  break;
                }
                searchPos = idx + 1;
              }
            }
            return best;
          }

          var totalInserted = 0;
          var maxMarks = 250;

          for (var n = 0; n < textNodes.length && totalInserted < maxMarks; n++) {
            var textNode = textNodes[n];
            var raw = textNode.nodeValue || '';
            if (!raw.trim()) { continue; }
            var lower = raw.toLowerCase();
            var cursor = 0;
            var frag = null;

            while (cursor < raw.length && totalInserted < maxMarks) {
              var hit = findNextMatch(raw, lower, cursor);
              if (!hit) { break; }
              if (!frag) { frag = document.createDocumentFragment(); }
              if (hit.start > cursor) {
                frag.appendChild(document.createTextNode(raw.slice(cursor, hit.start)));
              }
              var mark = document.createElement('mark');
              mark.className = 'plume-glossary-hit plume-glossary-' + hit.desc.status;
              mark.setAttribute('data-glossary-id', hit.desc.glossaryId);
              mark.setAttribute('data-glossary-token', hit.desc.token);
              if (hit.desc.tooltip) {
                mark.setAttribute('title', hit.desc.tooltip);
              }
              mark.textContent = raw.slice(hit.start, hit.end);
              frag.appendChild(mark);
              totalInserted += 1;
              cursor = hit.end;
            }

            if (frag && textNode.parentNode) {
              if (cursor < raw.length) {
                frag.appendChild(document.createTextNode(raw.slice(cursor)));
              }
              textNode.parentNode.replaceChild(frag, textNode);
            }
          }

          return totalInserted;
        })();
        """

        webView.evaluateJavaScript(script, in: nil, in: .defaultClient) { _ in }
    }

    /// Scrolls smoothly to the requested glossary occurrence and pulses it transiently.
    @MainActor
    static func focusGlossaryHighlight(
        target: InlineGlossaryFocusTarget,
        in webView: WKWebView,
        coordinator: Coordinator,
        reduceMotion: Bool
    ) {
        guard let encodedId = try? JSONSerialization.data(withJSONObject: [target.glossaryId]),
              let idArrayLiteral = String(data: encodedId, encoding: .utf8) else {
            return
        }
        let behavior = reduceMotion ? "auto" : "smooth"
        let occurrenceIndex = max(0, target.occurrenceIndex)

        let script = """
        (function() {
          var targetId = (\(idArrayLiteral))[0];
          if (!targetId) { return false; }
          var pulsed = document.querySelectorAll('mark.plume-glossary-hit-pulse');
          for (var i = 0; i < pulsed.length; i++) {
            pulsed[i].classList.remove('plume-glossary-hit-pulse');
          }
          var all = document.querySelectorAll('mark.plume-glossary-hit');
          var matched = [];
          for (var j = 0; j < all.length; j++) {
            if (all[j].getAttribute('data-glossary-id') === targetId) {
              matched.push(all[j]);
            }
          }
          if (matched.length === 0) { return false; }
          var node = matched[\(occurrenceIndex) % matched.length];
          node.scrollIntoView({ behavior: '\(behavior)', block: 'center' });
          node.classList.add('plume-glossary-hit-pulse');
          return true;
        })();
        """

        coordinator.glossaryFocusTask?.cancel()
        let generation = coordinator.loadGeneration
        webView.evaluateJavaScript(script, in: nil, in: .defaultClient) { _ in
            coordinator.glossaryFocusTask?.cancel()
            coordinator.glossaryFocusTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(1600))
                guard !Task.isCancelled, coordinator.loadGeneration == generation else { return }
                let clearScript = """
                (function() {
                  var pulsed = document.querySelectorAll('mark.plume-glossary-hit-pulse');
                  for (var i = 0; i < pulsed.length; i++) {
                    pulsed[i].classList.remove('plume-glossary-hit-pulse');
                  }
                })();
                """
                webView.evaluateJavaScript(clearScript, in: nil, in: .defaultClient) { _ in }
            }
        }
    }
}
