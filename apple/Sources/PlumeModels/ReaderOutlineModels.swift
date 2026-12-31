import Foundation

/// A single extracted section heading inside an email body.
public struct ReaderOutlineHeading: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let anchorId: String
    public let level: Int
    public let title: String

    public init(id: String? = nil, anchorId: String, level: Int, title: String) {
        self.id = id ?? anchorId
        self.anchorId = anchorId
        self.level = min(max(level, 1), 4)
        self.title = title
    }
}

/// Origin format from which the reader outline was extracted.
public enum ReaderOutlineSourceKind: String, Equatable, Sendable {
    case html
    case plainText
}

/// Reading-time estimate and structural outline summary for an email message.
public struct ReaderOutlineSummary: Equatable, Sendable {
    public let estimatedMinutes: Int
    public let wordCount: Int
    public let cjkCharCount: Int
    public let headings: [ReaderOutlineHeading]
    public let shouldDisplay: Bool
    public let sourceKind: ReaderOutlineSourceKind

    public var shouldDisplayBanner: Bool { shouldDisplay }

    public var hasNavigableAnchors: Bool {
        sourceKind == .html && !headings.isEmpty
    }

    public init(
        estimatedMinutes: Int,
        wordCount: Int,
        cjkCharCount: Int,
        headings: [ReaderOutlineHeading],
        shouldDisplay: Bool,
        sourceKind: ReaderOutlineSourceKind = .html
    ) {
        self.estimatedMinutes = estimatedMinutes
        self.wordCount = wordCount
        self.cjkCharCount = cjkCharCount
        self.headings = headings
        self.shouldDisplay = shouldDisplay
        self.sourceKind = sourceKind
    }
}

/// Pure-Swift, zero-dependency extractor for mixed EN/CJK reading time,
/// HTML/plain-text section outlines, and idempotent HTML outline anchor injection.
public enum ReaderOutlineExtractor {
    public static let maxHeadings: Int = 40
    public static let maxHeadingTitleLength: Int = 120
    public static let minEquivalentWordsForBanner: Double = 120.0
    public static let minHeadingsForBanner: Int = 2
    public static let latinWordsPerMinute: Double = 220.0
    public static let cjkCharsPerMinute: Double = 400.0
    public static let anchorPrefix: String = "plume-outline-"

    private struct ScannedHtmlHeading {
        let level: Int
        let title: String
        let openTagRange: Range<String.Index>
        let openTag: String
    }

    private static let ignoredBlockRegex = try! NSRegularExpression(
        pattern: #"<!--[\s\S]*?-->|<style\b[^>]*>[\s\S]*?</style>|<script\b[^>]*>[\s\S]*?</script>|<noscript\b[^>]*>[\s\S]*?</noscript>"#,
        options: [.caseInsensitive]
    )

    private static let htmlHeadingRegex = try! NSRegularExpression(
        pattern: #"<h([1-4])(\s[^>]*)?>([\s\S]*?)</h\1\s*>"#,
        options: [.caseInsensitive]
    )

    private static let existingOutlineAttrRegex = try! NSRegularExpression(
        pattern: #"\bdata-plume-outline\s*="#,
        options: [.caseInsensitive]
    )

    private static let blockSeparatorRegex = try! NSRegularExpression(
        pattern: #"</(?:p|div|li|h[1-6]|tr|blockquote|section|article|header|footer|td|th)\s*>|<br\s*/?>"#,
        options: [.caseInsensitive]
    )

    private static let htmlTagRegex = try! NSRegularExpression(
        pattern: #"<[^>]+>"#,
        options: []
    )

    private static let whitespaceCollapseRegex = try! NSRegularExpression(
        pattern: #"\s+"#,
        options: []
    )

    private static let markdownHeadingRegex = try! NSRegularExpression(
        pattern: #"^\s{0,3}(#{1,4})\s+(.+?)\s*#*$"#,
        options: []
    )

    private static let multiLevelNumberedHeadingRegex = try! NSRegularExpression(
        pattern: #"^\s*\d+\.\d+(?:\.\d+)*\.?\s+\S+.*$"#,
        options: []
    )

    private static let namedSectionHeadingRegex = try! NSRegularExpression(
        pattern: #"^\s*(?:(?:Section|Part|Chapter)\s+\d+[:.\-\s]\s*\S+|第[一二三四五六七八九十百0-9]+[章节部分][：:\s]+\S+|[一二三四五六七八九十]+[、.]\s*\S+).*$"#,
        options: [.caseInsensitive]
    )

    private static let numericEntityRegex = try! NSRegularExpression(
        pattern: #"&#(?:x([0-9a-fA-F]+)|([0-9]+));"#,
        options: []
    )

    private static let namedEntities: [String: String] = [
        "&amp;": "&",
        "&lt;": "<",
        "&gt;": ">",
        "&quot;": "\"",
        "&#39;": "'",
        "&apos;": "'",
        "&nbsp;": " ",
        "&mdash;": "—",
        "&ndash;": "–",
        "&hellip;": "…",
        "&lsquo;": "‘",
        "&rsquo;": "’",
        "&ldquo;": "“",
        "&rdquo;": "”",
        "&middot;": "·",
        "&copy;": "©",
        "&reg;": "®",
        "&trade;": "™",
    ]

    /// Extracts reading-time statistics and outline headings from an email's HTML or plain-text body.
    public static func analyze(sanitizedHtml: String?, bodyText: String) -> ReaderOutlineSummary {
        let htmlCandidate = sanitizedHtml?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let extractedHtmlText = htmlCandidate.isEmpty ? "" : extractVisibleText(fromHtml: htmlCandidate)
        let useHtml = !extractedHtmlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        let effectiveText = useHtml ? extractedHtmlText : bodyText
        let counts = countWordsAndCjkChars(in: effectiveText)
        let equivalentWords = Double(counts.wordCount) + Double(counts.cjkCharCount) * (latinWordsPerMinute / cjkCharsPerMinute)
        let rawMinutes = equivalentWords / latinWordsPerMinute
        let estimatedMinutes = max(1, Int(rawMinutes.rounded()))

        let headings: [ReaderOutlineHeading]
        let sourceKind: ReaderOutlineSourceKind
        if useHtml {
            sourceKind = .html
            headings = scanHtmlHeadings(in: htmlCandidate).enumerated().map { idx, item in
                ReaderOutlineHeading(
                    anchorId: "\(anchorPrefix)\(idx)",
                    level: item.level,
                    title: item.title
                )
            }
        } else {
            sourceKind = .plainText
            headings = extractPlainTextHeadings(from: bodyText)
        }

        let shouldDisplay = equivalentWords >= minEquivalentWordsForBanner || headings.count >= minHeadingsForBanner

        return ReaderOutlineSummary(
            estimatedMinutes: estimatedMinutes,
            wordCount: counts.wordCount,
            cjkCharCount: counts.cjkCharCount,
            headings: headings,
            shouldDisplay: shouldDisplay,
            sourceKind: sourceKind
        )
    }

    /// Idempotently injects `data-plume-outline="plume-outline-N"` onto the first 40 valid `<h1>`–`<h4>` opening tags.
    public static func injectOutlineAnchors(into html: String) -> String {
        guard !html.isEmpty else { return html }
        let scanned = scanHtmlHeadings(in: html)
        guard !scanned.isEmpty else { return html }

        var result = html
        // Apply from back to front so earlier String.Index ranges remain valid.
        for (idx, item) in scanned.enumerated().reversed() {
            let tagRange = NSRange(item.openTag.startIndex..<item.openTag.endIndex, in: item.openTag)
            if existingOutlineAttrRegex.firstMatch(in: item.openTag, options: [], range: tagRange) != nil {
                continue
            }
            guard let closeBracketIdx = item.openTag.lastIndex(of: ">") else { continue }
            let insertionPointInHtml = result.index(
                item.openTagRange.lowerBound,
                offsetBy: item.openTag.distance(from: item.openTag.startIndex, to: closeBracketIdx)
            )
            let attr = " data-plume-outline=\"\(anchorPrefix)\(idx)\""
            result.insert(contentsOf: attr, at: insertionPointInHtml)
        }
        return result
    }

    /// Validates an outline anchor ID (`^plume-outline-[0-9]+$`) and returns its numeric index if valid.
    public static func anchorIndex(from anchorId: String) -> Int? {
        guard anchorId.hasPrefix(anchorPrefix) else { return nil }
        let suffix = anchorId.dropFirst(anchorPrefix.count)
        guard !suffix.isEmpty, suffix.allSatisfy({ $0.isASCII && $0.isNumber }) else {
            return nil
        }
        return Int(suffix)
    }

    /// Returns `true` iff `anchorId` strictly matches `^plume-outline-[0-9]+$`.
    public static func isValidAnchorId(_ anchorId: String) -> Bool {
        anchorIndex(from: anchorId) != nil
    }

    // MARK: - Word & CJK Counting

    /// Counts Latin/numeric words and CJK characters in a single pass.
    public static func countWordsAndCjkChars(in text: String) -> (wordCount: Int, cjkCharCount: Int) {
        var wordCount = 0
        var cjkCharCount = 0
        var inLatinWord = false
        var pendingConnector = false

        for scalar in text.unicodeScalars {
            if isCjkScalar(scalar) {
                if inLatinWord {
                    wordCount += 1
                    inLatinWord = false
                    pendingConnector = false
                }
                cjkCharCount += 1
            } else if isLatinOrDigitWordScalar(scalar) {
                inLatinWord = true
                pendingConnector = false
            } else if inLatinWord && !pendingConnector && isWordConnector(scalar) {
                pendingConnector = true
            } else {
                if inLatinWord {
                    wordCount += 1
                    inLatinWord = false
                    pendingConnector = false
                }
            }
        }

        if inLatinWord {
            wordCount += 1
        }
        return (wordCount, cjkCharCount)
    }

    private static func isCjkScalar(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x4E00...0x9FFF,     // CJK Unified Ideographs
             0x3400...0x4DBF,     // CJK Extension A
             0xF900...0xFAFF,     // CJK Compatibility Ideographs
             0x3040...0x30FF,     // Hiragana & Katakana
             0xAC00...0xD7AF,     // Hangul Syllables
             0x20000...0x2CEAF:   // CJK Extension B-E
            return true
        default:
            return false
        }
    }

    private static func isLatinOrDigitWordScalar(_ scalar: Unicode.Scalar) -> Bool {
        guard !CharacterSet.whitespacesAndNewlines.contains(scalar) else { return false }
        return CharacterSet.letters.contains(scalar) || CharacterSet.decimalDigits.contains(scalar)
    }

    private static func isWordConnector(_ scalar: Unicode.Scalar) -> Bool {
        scalar == "'" || scalar == "’" || scalar == "-"
    }

    // MARK: - HTML Text & Heading Extraction

    private static func extractVisibleText(fromHtml html: String) -> String {
        let fullRange = NSRange(html.startIndex..<html.endIndex, in: html)
        let withoutIgnored = ignoredBlockRegex.stringByReplacingMatches(in: html, options: [], range: fullRange, withTemplate: " ")
        let sepRange = NSRange(withoutIgnored.startIndex..<withoutIgnored.endIndex, in: withoutIgnored)
        let withSpaces = blockSeparatorRegex.stringByReplacingMatches(in: withoutIgnored, options: [], range: sepRange, withTemplate: " ")
        let tagRange = NSRange(withSpaces.startIndex..<withSpaces.endIndex, in: withSpaces)
        let stripped = htmlTagRegex.stringByReplacingMatches(in: withSpaces, options: [], range: tagRange, withTemplate: "")
        let decoded = decodeHtmlEntities(stripped)
        return collapseWhitespace(decoded)
    }

    private static func scanHtmlHeadings(in html: String) -> [ScannedHtmlHeading] {
        let fullRange = NSRange(html.startIndex..<html.endIndex, in: html)
        let ignoredRanges = ignoredBlockRegex.matches(in: html, options: [], range: fullRange).map(\.range)
        let matches = htmlHeadingRegex.matches(in: html, options: [], range: fullRange)

        var scanned: [ScannedHtmlHeading] = []
        var lastTitleLowercased: String? = nil

        for match in matches {
            if scanned.count >= maxHeadings { break }
            let matchLoc = match.range.location
            if ignoredRanges.contains(where: { NSLocationInRange(matchLoc, $0) }) {
                continue
            }

            guard let levelRange = Range(match.range(at: 1), in: html),
                  let level = Int(html[levelRange]),
                  let innerRange = Range(match.range(at: 3), in: html),
                  let fullMatchRange = Range(match.range, in: html) else {
                continue
            }

            // Opening tag runs from start of match up to the closing '>' before innerRange.
            let openTagEnd = findOpenTagEnd(in: html, from: fullMatchRange.lowerBound, limit: innerRange.lowerBound)
            let openTagRange = fullMatchRange.lowerBound..<openTagEnd
            let openTag = String(html[openTagRange])

            let rawInner = String(html[innerRange])
            let normalized = normalizeHeadingTitle(extractVisibleText(fromHtml: rawInner))
            guard let title = normalized else { continue }

            let lowered = title.lowercased()
            if lowered == lastTitleLowercased { continue }
            lastTitleLowercased = lowered

            scanned.append(ScannedHtmlHeading(
                level: level,
                title: title,
                openTagRange: openTagRange,
                openTag: openTag
            ))
        }

        return scanned
    }

    private static func findOpenTagEnd(in html: String, from start: String.Index, limit: String.Index) -> String.Index {
        if let gt = html[start..<limit].lastIndex(of: ">") {
            return html.index(after: gt)
        }
        return limit
    }

    // MARK: - Plain-Text Outline Extraction

    private static func extractPlainTextHeadings(from bodyText: String) -> [ReaderOutlineHeading] {
        let lines = bodyText.components(separatedBy: .newlines)
        var headings: [ReaderOutlineHeading] = []
        var lastTitleLowercased: String? = nil
        var inCodeFence = false

        for idx in lines.indices {
            if headings.count >= maxHeadings { break }
            let trimmed = lines[idx].trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                inCodeFence.toggle()
                continue
            }
            if inCodeFence || trimmed.isEmpty { continue }

            var candidate: (level: Int, rawTitle: String)? = nil
            let nsLine = trimmed as NSString
            let fullRange = NSRange(location: 0, length: nsLine.length)

            if let mdMatch = markdownHeadingRegex.firstMatch(in: trimmed, options: [], range: fullRange),
               let hashesRange = Range(mdMatch.range(at: 1), in: trimmed),
               let titleRange = Range(mdMatch.range(at: 2), in: trimmed) {
                candidate = (trimmed[hashesRange].count, String(trimmed[titleRange]))
            } else if isStandaloneAllCapsHeading(trimmed, previousLine: idx > 0 ? lines[idx - 1] : "", nextLine: idx + 1 < lines.count ? lines[idx + 1] : "") {
                candidate = (2, trimmed)
            } else if trimmed.count <= 80,
                      !trimmed.hasSuffix("."),
                      !trimmed.hasSuffix("。"),
                      (multiLevelNumberedHeadingRegex.firstMatch(in: trimmed, options: [], range: fullRange) != nil
                        || namedSectionHeadingRegex.firstMatch(in: trimmed, options: [], range: fullRange) != nil) {
                let level = trimmed.contains(".") && trimmed.prefix(while: { $0.isNumber || $0 == "." }).filter({ $0 == "." }).count >= 2 ? 3 : 2
                candidate = (level, trimmed)
            }

            guard let found = candidate, let title = normalizeHeadingTitle(found.rawTitle) else { continue }
            let lowered = title.lowercased()
            if lowered == lastTitleLowercased { continue }
            lastTitleLowercased = lowered

            let anchorIdx = headings.count
            headings.append(ReaderOutlineHeading(
                anchorId: "\(anchorPrefix)\(anchorIdx)",
                level: found.level,
                title: title
            ))
        }

        return headings
    }

    private static func isStandaloneAllCapsHeading(_ line: String, previousLine: String, nextLine: String) -> Bool {
        guard line.count >= 4, line.count <= 60 else { return false }
        let prevBlank = previousLine.trimmingCharacters(in: .whitespaces).isEmpty
        let nextBlank = nextLine.trimmingCharacters(in: .whitespaces).isEmpty
        guard prevBlank || nextBlank else { return false }
        if line.contains("://") || line.contains("@") { return false }
        if line.hasSuffix(".") || line.hasSuffix(",") || line.hasSuffix("?") { return false }

        var uppercaseCount = 0
        for scalar in line.unicodeScalars {
            if CharacterSet.lowercaseLetters.contains(scalar) {
                return false
            }
            if CharacterSet.uppercaseLetters.contains(scalar) {
                uppercaseCount += 1
            }
        }
        return uppercaseCount >= 2
    }

    // MARK: - Normalization & Entity Decoding

    private static func normalizeHeadingTitle(_ raw: String) -> String? {
        let collapsed = collapseWhitespace(raw)
        guard !collapsed.isEmpty else { return nil }

        var letterCount = 0
        var digitCount = 0
        for scalar in collapsed.unicodeScalars {
            if CharacterSet.letters.contains(scalar) {
                letterCount += 1
            } else if CharacterSet.decimalDigits.contains(scalar) {
                digitCount += 1
            }
        }
        guard letterCount > 0 || digitCount >= 2 else { return nil }

        if collapsed.count > maxHeadingTitleLength {
            let prefix = collapsed.prefix(maxHeadingTitleLength - 1).trimmingCharacters(in: .whitespaces)
            return "\(prefix)…"
        }
        return collapsed
    }

    private static func collapseWhitespace(_ text: String) -> String {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return whitespaceCollapseRegex
            .stringByReplacingMatches(in: text, options: [], range: range, withTemplate: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func decodeHtmlEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var result = text
        for (entity, replacement) in namedEntities where result.contains(entity) {
            result = result.replacingOccurrences(of: entity, with: replacement)
        }
        let nsRange = NSRange(result.startIndex..<result.endIndex, in: result)
        let matches = numericEntityRegex.matches(in: result, options: [], range: nsRange)
        for match in matches.reversed() {
            guard let fullRange = Range(match.range, in: result) else { continue }
            var scalarValue: UInt32? = nil
            if let hexRange = Range(match.range(at: 1), in: result) {
                scalarValue = UInt32(result[hexRange], radix: 16)
            } else if let decRange = Range(match.range(at: 2), in: result) {
                scalarValue = UInt32(result[decRange], radix: 10)
            }
            if let value = scalarValue, let scalar = Unicode.Scalar(value) {
                result.replaceSubrange(fullRange, with: String(scalar))
            }
        }
        return result
    }
}

/// Curated `--demo` long-article HTML bodies so demo mode showcases the reader outline
/// and working section-anchor navigation without mutating real emails or backend fixtures.
public enum ReaderOutlineDemoData {
    public static func demoHtmlBody(for messageId: String, localeCode: String) -> String? {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        switch messageId {
        case "work:INBOX:201":
            return isZh ? designReviewZhHtml : designReviewEnHtml
        case "gmail:INBOX:102":
            return newsletterEnHtml
        default:
            return nil
        }
    }

    private static let designReviewZhHtml = """
    <div style="font-family:-apple-system,'PingFang SC',sans-serif;line-height:1.72">
      <p>Hi Jiabin，</p>
      <p>我把本周 macOS 原生客户端的视觉与交互走查清单整理成结构化评审稿，三栏毛玻璃和验证码胶囊的质感已经非常克制，整体阅读节奏很舒服。</p>
      <h2>1. 视觉层级与阅读节奏</h2>
      <h3>1.1 三栏毛玻璃与暗色对比度</h3>
      <p>在浅色纸感与深色 Atelier 主题下，列表区、正文栏与顶部工具栏的层次非常清晰。建议正文阅读宽度默认保持舒适栏宽，同时在超长技术周报与评审邮件中提供轻量阅读时长与大纲入口，帮助用户先建立全局心智模型。</p>
      <h3>1.2 字体微排印与等宽数字</h3>
      <p>列表时间戳、验证码胶囊及阅读时长统计均已对齐等宽数字，切换中英文界面时不会产生横向跳动或布局挤压。</p>
      <h2>2. 需要拍板的交互细节</h2>
      <h3>2.1 撤销发送默认窗口</h3>
      <p>附件是更新后的图标规范与快捷键对照表，目前撤销发送默认窗口建议保持 <strong>5 秒</strong>（可在偏好设置调成 10 秒 / 20 秒），兼顾安全感与发送吞吐效率。</p>
      <h3>2.2 远程追踪像素拦截与信任发件人</h3>
      <p>远程追踪像素默认在 WebKit 沙箱层物理阻断后，是否同时在邮件顶部提供「<strong>始终信任此发件人</strong>」一键按钮，需要你结合隐私仪表盘流程最终确认。</p>
      <h2>3. 附件清单与发版排期</h2>
      <p>本轮随信附上 <code>Plume-HIG-Checklist.txt</code> 与 <code>Shortcuts-Reference.md</code> 两份基线文档。方便的话今天下午 4 点前回复确认一下，我们即可锁定 RC 候选版本并进入全量回归测试。</p>
      <p style="opacity:0.75">Best,<br/>知遥</p>
    </div>
    """

    private static let designReviewEnHtml = """
    <div style="font-family:-apple-system,sans-serif;line-height:1.72">
      <p>Hi Jiabin,</p>
      <p>I compiled the final macOS native client visual and interaction review into a structured walkthrough. The three-column vibrancy and verification pill feel remarkably restrained, and the overall reading cadence is calm and focused.</p>
      <h2>1. Visual Hierarchy &amp; Reading Rhythm</h2>
      <h3>1.1 Three-Column Vibrancy &amp; Dark Mode Contrast</h3>
      <p>Across both light paper and dark Atelier surfaces, the separation between the sidebar, message list, and reading canvas holds up cleanly. Adding a lightweight reading-time estimate and section outline directly below the header helps readers orient quickly inside long newsletters and architecture RFCs.</p>
      <h3>1.2 Micro-Typography &amp; Tabular Figures</h3>
      <p>Timestamps, OTP capsules, and reading-time counters now use monospaced digits so live updates never cause horizontal jitter across English and Simplified Chinese locales.</p>
      <h2>2. Decisions Needed Before RC</h2>
      <h3>2.1 Default Undo-Send Window</h3>
      <p>Attached are the updated icon specs and shortcut reference. We recommend keeping the default undo-send window at <strong>5 seconds</strong> (configurable to 10s or 20s in Settings) to balance safety with rapid triage throughput.</p>
      <h3>2.2 Tracking Pixel Blocking &amp; Trusted Senders</h3>
      <p>With remote tracking pixels blocked at the WebKit content-rule layer by default, please confirm whether we should keep the one-click <strong>Always Trust Sender</strong> action inside the privacy banner.</p>
      <h2>3. Attachments &amp; Release Schedule</h2>
      <p>Please review <code>Plume-HIG-Checklist.txt</code> and <code>Shortcuts-Reference.md</code> and confirm by 4:00 PM today so we can lock the release candidate.</p>
      <p style="opacity:0.75">Best,<br/>Zhiyao</p>
    </div>
    """

    private static let newsletterEnHtml = """
    <div style="font-family:-apple-system,sans-serif;max-width:600px;line-height:1.68">
      <h1>Interface Craft #148</h1>
      <p>This week we explore why critically damped springs, optical typography sizing, and zero-latency direct manipulation define great desktop software.</p>
      <h2>1. Kill Input Latency Before Polishing Motion</h2>
      <p>Users perceive software as fast not because animations are short, but because every pointer-down and keystroke updates state on the very next frame. Decouple network I/O from local SQLite reads so triage actions never stall behind remote round-trips.</p>
      <h2>2. Encode Spatial Hierarchy with Translucency</h2>
      <h3>2.1 Calibrating Light &amp; Dark Vibrancy</h3>
      <p>Use subtle translucent materials to separate navigation chrome from primary reading surfaces, rather than decorating every card with heavy drop shadows. Hairline specular borders keep dark mode surfaces crisp without visual noise.</p>
      <h2>3. Privacy-First Email Rendering</h2>
      <p>Block remote tracking pixels at the WebKit rule-list layer and keep content JavaScript disabled by default, while still enabling clean host-driven navigation for long-form reading outlines.</p>
    </div>
    """
}
