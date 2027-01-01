import Foundation
import PlumeModels

// MARK: - Sieve Import Preview Models

/// Conversion fidelity level for a single parsed Sieve rule block.
public enum SieveImportFidelity: String, Codable, Sendable, Equatable, Hashable {
    case exact
    case partial
    case skipped
}

/// Candidate rule extracted from a Sieve script with conversion diagnostics.
public struct SieveParsedRuleCandidate: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let index: Int
    public let sourceTitle: String
    public let rule: MailRule?
    public let fidelity: SieveImportFidelity
    public let isDuplicate: Bool
    public let diagnostics: [SieveDiagnostic]
    public let rawSnippet: String

    public init(
        id: UUID = UUID(),
        index: Int,
        sourceTitle: String,
        rule: MailRule?,
        fidelity: SieveImportFidelity,
        isDuplicate: Bool,
        diagnostics: [SieveDiagnostic],
        rawSnippet: String
    ) {
        self.id = id
        self.index = index
        self.sourceTitle = sourceTitle
        self.rule = rule
        self.fidelity = fidelity
        self.isDuplicate = isDuplicate
        self.diagnostics = diagnostics
        self.rawSnippet = rawSnippet
    }
}

/// Full parsed preview of an imported RFC 5228 Sieve script.
public struct SieveImportPreview: Sendable, Equatable {
    public let declaredCapabilities: [String]
    public let candidates: [SieveParsedRuleCandidate]
    public let diagnostics: [SieveDiagnostic]

    public init(declaredCapabilities: [String], candidates: [SieveParsedRuleCandidate], diagnostics: [SieveDiagnostic]) {
        self.declaredCapabilities = declaredCapabilities
        self.candidates = candidates
        self.diagnostics = diagnostics
    }

    public var importableCandidates: [SieveParsedRuleCandidate] { candidates.filter { $0.rule != nil && !$0.isDuplicate } }
    public var importableCount: Int { importableCandidates.count }
    public var exactCount: Int { candidates.filter { $0.fidelity == .exact && !$0.isDuplicate }.count }
    public var partialCount: Int { candidates.filter { $0.fidelity == .partial && !$0.isDuplicate }.count }
    public var duplicateCount: Int { candidates.filter(\.isDuplicate).count }
    public var skippedCount: Int { candidates.filter { $0.fidelity == .skipped }.count }
}

// MARK: - Bounded RFC 5228 Lexer & Parser

/// Safe, bounded, non-backtracking RFC 5228 Sieve parser and Plume importer.
public enum SieveRulesParser: Sendable {
    private static let maxScriptBytes = 512 * 1024
    private static let maxTokens = 16_384
    private static let maxNestingDepth = 16

    public static func parse(
        _ script: String,
        existingRules: [MailRule] = [],
        localeCode: String = "en"
    ) -> SieveImportPreview {
        if script.utf8.count > maxScriptBytes {
            return SieveImportPreview(
                declaredCapabilities: [],
                candidates: [],
                diagnostics: [SieveDiagnostic(severity: .error, message: SieveRulesL10n.string("sieve.diag.script_too_large", localeCode: localeCode))]
            )
        }
        let lexed = tokenize(script, localeCode: localeCode)
        var parser = ParserState(tokens: lexed.tokens, existingRules: existingRules, localeCode: localeCode, topDiagnostics: lexed.diagnostics)
        return parser.parseScript()
    }

    // MARK: - Lexer

    private enum Token: Equatable {
        case identifier(String), tag(String), string(String), number(String)
        case lParen, rParen, lBracket, rBracket, lBrace, rBrace, comma, semicolon
        case comment(String), blankLine
    }

    private static func tokenize(_ input: String, localeCode: String) -> (tokens: [Token], diagnostics: [SieveDiagnostic]) {
        let scalars = Array(input.unicodeScalars)
        let count = scalars.count
        var idx = 0
        var tokens: [Token] = []
        var diagnostics: [SieveDiagnostic] = []
        var consecutiveNewlines = 0

        func emit(_ token: Token) -> Bool {
            if tokens.count >= maxTokens {
                diagnostics.append(SieveDiagnostic(severity: .error, message: SieveRulesL10n.string("sieve.diag.token_limit_exceeded", localeCode: localeCode)))
                return false
            }
            tokens.append(token)
            return true
        }

        while idx < count {
            let s = scalars[idx]
            if s == " " || s == "\t" || s == "\r" { idx += 1; continue }
            if s == "\n" {
                consecutiveNewlines += 1
                if consecutiveNewlines >= 2, tokens.last != .blankLine {
                    if !emit(.blankLine) { break }
                }
                idx += 1
                continue
            }
            consecutiveNewlines = 0

            if s == "#" {
                idx += 1
                var text = ""
                while idx < count, scalars[idx] != "\n" && scalars[idx] != "\r" {
                    text.unicodeScalars.append(scalars[idx]); idx += 1
                }
                if !emit(.comment(text)) { break }
                continue
            }

            if s == "/", idx + 1 < count, scalars[idx + 1] == "*" {
                idx += 2
                var text = ""
                var closed = false
                while idx < count {
                    if scalars[idx] == "*", idx + 1 < count, scalars[idx + 1] == "/" { idx += 2; closed = true; break }
                    text.unicodeScalars.append(scalars[idx]); idx += 1
                }
                if !closed {
                    diagnostics.append(SieveDiagnostic(severity: .warning, message: SieveRulesL10n.string("sieve.diag.unterminated_string", localeCode: localeCode)))
                }
                if !emit(.comment(text)) { break }
                continue
            }

            if s == "\"" {
                idx += 1
                var value = ""
                var closed = false
                while idx < count {
                    let cur = scalars[idx]
                    if cur == "\\" {
                        idx += 1
                        if idx < count { value.unicodeScalars.append(scalars[idx]); idx += 1 }
                    } else if cur == "\"" {
                        idx += 1; closed = true; break
                    } else {
                        value.unicodeScalars.append(cur); idx += 1
                    }
                }
                if !closed {
                    diagnostics.append(SieveDiagnostic(severity: .warning, message: SieveRulesL10n.string("sieve.diag.unterminated_string", localeCode: localeCode)))
                }
                if !emit(.string(value)) { break }
                continue
            }

            let punctuation: [UnicodeScalar: Token] = [
                "(": .lParen, ")": .rParen, "[": .lBracket, "]": .rBracket,
                "{": .lBrace, "}": .rBrace, ",": .comma, ";": .semicolon,
            ]
            if let tok = punctuation[s] {
                idx += 1
                if !emit(tok) { break }
                continue
            }

            if s == ":" {
                idx += 1
                var tagName = ""
                while idx < count, isIdentContinue(scalars[idx]) { tagName.unicodeScalars.append(scalars[idx]); idx += 1 }
                if !emit(.tag(tagName.lowercased())) { break }
                continue
            }

            if isAsciiDigit(s) {
                var num = ""
                while idx < count, isIdentContinue(scalars[idx]) { num.unicodeScalars.append(scalars[idx]); idx += 1 }
                if !emit(.number(num)) { break }
                continue
            }

            if isIdentStart(s) {
                var ident = ""
                while idx < count, isIdentContinue(scalars[idx]) { ident.unicodeScalars.append(scalars[idx]); idx += 1 }
                let lower = ident.lowercased()
                if lower == "text", idx < count, scalars[idx] == ":" {
                    idx += 1
                    while idx < count, scalars[idx] != "\n" { idx += 1 }
                    if idx < count, scalars[idx] == "\n" { idx += 1 }
                    var bodyLines: [String] = []
                    while idx < count {
                        var line = ""
                        while idx < count, scalars[idx] != "\n" && scalars[idx] != "\r" { line.unicodeScalars.append(scalars[idx]); idx += 1 }
                        if idx < count, scalars[idx] == "\r" { idx += 1 }
                        if idx < count, scalars[idx] == "\n" { idx += 1 }
                        if line == "." { break }
                        if line.hasPrefix("..") { line.removeFirst() }
                        bodyLines.append(line)
                    }
                    if !emit(.string(bodyLines.joined(separator: "\n"))) { break }
                    continue
                }
                if !emit(.identifier(lower)) { break }
                continue
            }
            idx += 1
        }
        return (tokens, diagnostics)
    }

    private static func isAsciiDigit(_ s: UnicodeScalar) -> Bool { s.value >= 48 && s.value <= 57 }
    private static func isIdentStart(_ s: UnicodeScalar) -> Bool {
        (s.value >= 65 && s.value <= 90) || (s.value >= 97 && s.value <= 122) || s == "_"
    }
    private static func isIdentContinue(_ s: UnicodeScalar) -> Bool { isIdentStart(s) || isAsciiDigit(s) || s == "-" }

    // MARK: - Parser State

    private struct ParsedTestOutcome {
        var conditions: [RuleCondition] = []
        var matchMode: RuleMatchMode? = nil
        var diagnostics: [SieveDiagnostic] = []
        var hadUnsupportedClause: Bool = false
        var hadNestedCombinator: Bool = false
    }

    private struct ParsedActionsOutcome {
        var actions: [RuleAction] = []
        var stopProcessing: Bool = false
        var diagnostics: [SieveDiagnostic] = []
        var hadUnsupportedAction: Bool = false
    }

    private struct ParserState {
        let tokens: [Token]
        let localeCode: String
        var cursor: Int = 0
        var seenSignatures: Set<MailRuleSignature>
        var declaredCapabilities: [String] = []
        var candidates: [SieveParsedRuleCandidate] = []
        var topDiagnostics: [SieveDiagnostic]
        var pendingComments: [String] = []

        init(tokens: [Token], existingRules: [MailRule], localeCode: String, topDiagnostics: [SieveDiagnostic]) {
            self.tokens = tokens
            self.localeCode = localeCode
            self.seenSignatures = Set(existingRules.map(MailRuleSignature.init(rule:)))
            self.topDiagnostics = topDiagnostics
        }

        private mutating func consumeTriviaAndCollectComments() {
            while cursor < tokens.count {
                switch tokens[cursor] {
                case .comment(let text):
                    let cleaned = cleanComment(text)
                    if !cleaned.isEmpty { pendingComments.append(cleaned) }
                    cursor += 1
                case .blankLine:
                    pendingComments.removeAll(keepingCapacity: true)
                    cursor += 1
                default:
                    return
                }
            }
        }

        mutating func parseScript() -> SieveImportPreview {
            while cursor < tokens.count {
                consumeTriviaAndCollectComments()
                guard cursor < tokens.count else { break }
                guard case .identifier(let kw) = tokens[cursor] else { cursor += 1; continue }

                switch kw {
                case "require":
                    cursor += 1
                    pendingComments.removeAll(keepingCapacity: true)
                    for cap in parseStringOrList() where !declaredCapabilities.contains(cap) {
                        declaredCapabilities.append(cap)
                    }
                    consumeOptionalSemicolon()
                case "if":
                    cursor += 1
                    parseIfChain()
                default:
                    pendingComments.removeAll(keepingCapacity: true)
                    skipStatement()
                }
            }
            return SieveImportPreview(declaredCapabilities: declaredCapabilities, candidates: candidates, diagnostics: topDiagnostics)
        }

        private mutating func parseIfChain() {
            var isFirstBranch = true
            while true {
                let title = consumeBranchTitle(index: candidates.count + 1)
                let startPos = cursor
                let testOutcome = parseTest(depth: 0)
                let actionsOutcome = parseBlock()
                let snippet = buildSnippet(from: startPos, to: cursor)
                finalizeCandidate(title: title, testOutcome: testOutcome, actionsOutcome: actionsOutcome, snippet: snippet)

                consumeTriviaAndCollectComments()
                guard cursor < tokens.count, case .identifier(let nextKw) = tokens[cursor] else { break }
                if nextKw == "elsif" { cursor += 1; isFirstBranch = false; continue }
                if nextKw == "else" {
                    cursor += 1
                    _ = parseBlock()
                    let elseMsg = SieveRulesL10n.string("sieve.diag.else_ignored", localeCode: localeCode)
                    if let lastIdx = candidates.indices.last {
                        let prev = candidates[lastIdx]
                        var diags = prev.diagnostics
                        diags.append(SieveDiagnostic(severity: .warning, ruleName: prev.sourceTitle, message: elseMsg))
                        candidates[lastIdx] = SieveParsedRuleCandidate(
                            id: prev.id, index: prev.index, sourceTitle: prev.sourceTitle, rule: prev.rule,
                            fidelity: prev.rule == nil ? .skipped : .partial, isDuplicate: prev.isDuplicate,
                            diagnostics: diags, rawSnippet: prev.rawSnippet
                        )
                    } else if isFirstBranch {
                        topDiagnostics.append(SieveDiagnostic(severity: .warning, message: elseMsg))
                    }
                    break
                }
                break
            }
        }

        private mutating func consumeBranchTitle(index: Int) -> String {
            let joined = pendingComments.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            pendingComments.removeAll(keepingCapacity: true)
            if !joined.isEmpty { return String(joined.prefix(120)) }
            return SieveRulesL10n.formatted("sieve.diag.default_rule_name", localeCode: localeCode, Int64(index))
        }

        private mutating func parseTest(depth: Int) -> ParsedTestOutcome {
            var outcome = ParsedTestOutcome()
            guard depth <= maxNestingDepth else {
                outcome.hadUnsupportedClause = true
                let msg = SieveRulesL10n.formatted("sieve.diag.nesting_too_deep", localeCode: localeCode, Int64(maxNestingDepth))
                outcome.diagnostics.append(SieveDiagnostic(severity: .error, message: msg))
                topDiagnostics.append(SieveDiagnostic(severity: .error, message: msg))
                skipTestClause()
                return outcome
            }

            consumeTriviaAndCollectComments()
            guard cursor < tokens.count, case .identifier(let testName) = tokens[cursor] else {
                skipTestClause()
                return outcome
            }
            cursor += 1

            switch testName {
            case "allof", "anyof":
                let groupMode: RuleMatchMode = testName == "allof" ? .all : .any
                outcome.matchMode = groupMode
                consumeTriviaAndCollectComments()
                guard cursor < tokens.count, tokens[cursor] == .lParen else { skipTestClause(); return outcome }
                cursor += 1
                while cursor < tokens.count {
                    consumeTriviaAndCollectComments()
                    if cursor < tokens.count, tokens[cursor] == .rParen { cursor += 1; break }
                    let child = parseTest(depth: depth + 1)
                    outcome.diagnostics.append(contentsOf: child.diagnostics)
                    if child.hadUnsupportedClause { outcome.hadUnsupportedClause = true }
                    if child.hadNestedCombinator { outcome.hadNestedCombinator = true }
                    if let childMode = child.matchMode, childMode != groupMode, child.conditions.count > 1, !outcome.hadNestedCombinator {
                        outcome.hadNestedCombinator = true
                        outcome.diagnostics.append(SieveDiagnostic(severity: .warning, message: SieveRulesL10n.string("sieve.diag.mixed_boolean_flattened", localeCode: localeCode)))
                    }
                    outcome.conditions.append(contentsOf: child.conditions)
                    consumeTriviaAndCollectComments()
                    if cursor < tokens.count, tokens[cursor] == .comma { cursor += 1; continue }
                    if cursor < tokens.count, tokens[cursor] == .rParen { cursor += 1; break }
                    if cursor < tokens.count, tokens[cursor] == .lBrace { break }
                    cursor += 1
                }
                return outcome

            case "not":
                let inner = parseTest(depth: depth + 1)
                outcome.diagnostics.append(contentsOf: inner.diagnostics)
                if inner.hadUnsupportedClause { outcome.hadUnsupportedClause = true }
                if inner.hadNestedCombinator { outcome.hadNestedCombinator = true }
                if inner.conditions.count == 1, let single = inner.conditions.first {
                    if let negated = negateCondition(single) {
                        outcome.conditions.append(negated)
                    } else {
                        outcome.hadUnsupportedClause = true
                        outcome.diagnostics.append(SieveDiagnostic(severity: .warning, message: SieveRulesL10n.formatted("sieve.diag.unsupported_negation", localeCode: localeCode, single.field.rawValue)))
                    }
                } else if !inner.conditions.isEmpty {
                    outcome.hadUnsupportedClause = true
                    outcome.diagnostics.append(SieveDiagnostic(severity: .warning, message: SieveRulesL10n.formatted("sieve.diag.unsupported_negation", localeCode: localeCode, "group")))
                }
                return outcome

            case "address", "header":
                return parseHeaderOrAddressTest(isAddress: testName == "address")

            case "exists":
                _ = consumeTags()
                for hdr in parseStringOrList() {
                    if hdr.lowercased() == "list-unsubscribe" {
                        outcome.conditions.append(RuleCondition(field: .hasUnsubscribe, op: .isOp, value: "true"))
                    } else {
                        outcome.hadUnsupportedClause = true
                        outcome.diagnostics.append(SieveDiagnostic(severity: .warning, message: SieveRulesL10n.formatted("sieve.diag.unsupported_header", localeCode: localeCode, hdr)))
                    }
                }
                return outcome

            default:
                skipTestClause()
                outcome.hadUnsupportedClause = true
                outcome.diagnostics.append(SieveDiagnostic(severity: .warning, message: SieveRulesL10n.formatted("sieve.diag.unsupported_test", localeCode: localeCode, testName)))
                return outcome
            }
        }

        private mutating func parseHeaderOrAddressTest(isAddress: Bool) -> ParsedTestOutcome {
            var outcome = ParsedTestOutcome()
            let tags = consumeTags()
            let headerNames = parseStringOrList()
            let keys = parseStringOrList()

            if tags.contains("regex") || tags.contains("count") || tags.contains("value") {
                outcome.hadUnsupportedClause = true
                outcome.diagnostics.append(SieveDiagnostic(severity: .warning, message: SieveRulesL10n.formatted("sieve.diag.unsupported_test", localeCode: localeCode, isAddress ? "address" : "header")))
                return outcome
            }

            let opMode = tags.contains("contains") ? "contains" : (tags.contains("matches") ? "matches" : "is")
            let hasDomainTag = isAddress && tags.contains("domain")

            let primaryHeader = headerNames.first?.lowercased() ?? ""
            let mappedField: RuleConditionField?
            if !headerNames.isEmpty && headerNames.allSatisfy({ $0.lowercased() == "to" || $0.lowercased() == "cc" }) {
                mappedField = .to
            } else {
                switch primaryHeader {
                case "from": mappedField = hasDomainTag ? .fromDomain : .from
                case "to", "cc": mappedField = .to
                case "subject": mappedField = .subject
                case "list-unsubscribe": mappedField = .hasUnsubscribe
                case "content-type": mappedField = .hasAttachment
                default: mappedField = nil
                }
            }

            guard let field = mappedField else {
                outcome.hadUnsupportedClause = true
                outcome.diagnostics.append(SieveDiagnostic(severity: .warning, message: SieveRulesL10n.formatted("sieve.diag.unsupported_header", localeCode: localeCode, headerNames.joined(separator: ", "))))
                return outcome
            }

            if field == .hasUnsubscribe {
                outcome.conditions.append(RuleCondition(field: .hasUnsubscribe, op: .isOp, value: "true"))
                return outcome
            }
            if field == .hasAttachment {
                outcome.hadUnsupportedClause = true
                if keys.contains(where: { $0.lowercased().contains("multipart/mixed") }) {
                    outcome.conditions.append(RuleCondition(field: .hasAttachment, op: .isOp, value: "true"))
                    outcome.diagnostics.append(SieveDiagnostic(severity: .warning, message: SieveRulesL10n.string("sieve.diag.cond_has_attachment_approx", localeCode: localeCode)))
                } else {
                    outcome.diagnostics.append(SieveDiagnostic(severity: .warning, message: SieveRulesL10n.formatted("sieve.diag.unsupported_header", localeCode: localeCode, "Content-Type")))
                }
                return outcome
            }

            if keys.count > 1 { outcome.matchMode = .any }
            for key in keys {
                switch opMode {
                case "is": outcome.conditions.append(RuleCondition(field: field, op: .equals, value: key))
                case "contains": outcome.conditions.append(RuleCondition(field: field, op: .contains, value: key))
                case "matches":
                    if let suffix = unescapeEndsWithGlob(key) {
                        outcome.conditions.append(RuleCondition(field: field, op: .endsWith, value: suffix))
                    } else {
                        outcome.hadUnsupportedClause = true
                        outcome.diagnostics.append(SieveDiagnostic(severity: .warning, message: SieveRulesL10n.formatted("sieve.diag.unsupported_matches", localeCode: localeCode, key)))
                    }
                default: break
                }
            }
            return outcome
        }

        private mutating func parseBlock() -> ParsedActionsOutcome {
            var outcome = ParsedActionsOutcome()
            consumeTriviaAndCollectComments()
            guard cursor < tokens.count, tokens[cursor] == .lBrace else { skipToBlockEndOrSemicolon(); return outcome }
            cursor += 1

            while cursor < tokens.count {
                consumeTriviaAndCollectComments()
                guard cursor < tokens.count else { break }
                if tokens[cursor] == .rBrace { cursor += 1; break }
                guard case .identifier(let actionName) = tokens[cursor] else { cursor += 1; continue }
                cursor += 1

                switch actionName {
                case "fileinto":
                    _ = consumeTags()
                    let targets = parseStringOrList()
                    consumeOptionalSemicolon()
                    if let folder = targets.first, !folder.isEmpty {
                        outcome.actions.append(folder.lowercased() == "archive" ? RuleAction(kind: .archive) : RuleAction(kind: .moveToFolder, value: folder))
                    }
                case "addflag", "setflag":
                    _ = consumeTags()
                    let items = parseStringOrList()
                    consumeOptionalSemicolon()
                    for flag in items {
                        switch flag.lowercased() {
                        case "\\seen": outcome.actions.append(RuleAction(kind: .markRead))
                        case "\\flagged": outcome.actions.append(RuleAction(kind: .star))
                        default:
                            outcome.hadUnsupportedAction = true
                            outcome.diagnostics.append(SieveDiagnostic(severity: .warning, message: SieveRulesL10n.formatted("sieve.diag.unsupported_flag", localeCode: localeCode, flag)))
                        }
                    }
                case "keep":
                    _ = consumeTags()
                    consumeOptionalSemicolon()
                case "stop":
                    consumeOptionalSemicolon()
                    outcome.stopProcessing = true
                default:
                    skipStatement()
                    outcome.hadUnsupportedAction = true
                    outcome.diagnostics.append(SieveDiagnostic(severity: .warning, message: SieveRulesL10n.formatted("sieve.diag.unsupported_action", localeCode: localeCode, actionName)))
                }
            }
            return outcome
        }

        private mutating func finalizeCandidate(
            title: String,
            testOutcome: ParsedTestOutcome,
            actionsOutcome: ParsedActionsOutcome,
            snippet: String
        ) {
            let idx = candidates.count
            var diagnostics = (testOutcome.diagnostics + actionsOutcome.diagnostics).map {
                SieveDiagnostic(severity: $0.severity, ruleName: title, message: $0.message)
            }

            if testOutcome.conditions.isEmpty {
                diagnostics.append(SieveDiagnostic(severity: .warning, ruleName: title, message: SieveRulesL10n.string("sieve.diag.skipped_no_valid_conditions", localeCode: localeCode)))
                candidates.append(SieveParsedRuleCandidate(index: idx, sourceTitle: title, rule: nil, fidelity: .skipped, isDuplicate: false, diagnostics: diagnostics, rawSnippet: snippet))
                return
            }
            if actionsOutcome.actions.isEmpty && !actionsOutcome.stopProcessing {
                diagnostics.append(SieveDiagnostic(severity: .warning, ruleName: title, message: SieveRulesL10n.string("sieve.diag.skipped_no_valid_actions", localeCode: localeCode)))
                candidates.append(SieveParsedRuleCandidate(index: idx, sourceTitle: title, rule: nil, fidelity: .skipped, isDuplicate: false, diagnostics: diagnostics, rawSnippet: snippet))
                return
            }

            let rawRule = MailRule(
                id: "", name: title, enabled: true, accountId: nil,
                matchMode: testOutcome.matchMode ?? .all,
                conditions: testOutcome.conditions, actions: actionsOutcome.actions,
                stopProcessing: actionsOutcome.stopProcessing, priority: (idx + 1) * 10
            )
            let normalized = MailRuleHelper.normalizedForEditor(rawRule)

            if let validationError = MailRuleHelper.clientValidationError(for: normalized, localeCode: localeCode) {
                diagnostics.append(SieveDiagnostic(severity: .warning, ruleName: title, message: SieveRulesL10n.formatted("sieve.diag.skipped_validation", localeCode: localeCode, validationError)))
                candidates.append(SieveParsedRuleCandidate(index: idx, sourceTitle: title, rule: nil, fidelity: .skipped, isDuplicate: false, diagnostics: diagnostics, rawSnippet: snippet))
                return
            }

            let isDuplicate = !seenSignatures.insert(MailRuleSignature(rule: normalized)).inserted
            let hasWarnings = testOutcome.hadUnsupportedClause || testOutcome.hadNestedCombinator || actionsOutcome.hadUnsupportedAction
                || diagnostics.contains(where: { $0.severity == .warning || $0.severity == .error })
            candidates.append(
                SieveParsedRuleCandidate(
                    index: idx, sourceTitle: title, rule: normalized,
                    fidelity: hasWarnings ? .partial : .exact, isDuplicate: isDuplicate,
                    diagnostics: diagnostics, rawSnippet: snippet
                )
            )
        }

        // MARK: - Low-Level Token Helpers

        private mutating func consumeTags() -> Set<String> {
            var tags: Set<String> = []
            while true {
                consumeTriviaAndCollectComments()
                guard cursor < tokens.count, case .tag(let tagName) = tokens[cursor] else { break }
                tags.insert(tagName)
                cursor += 1
                if tagName == "comparator" || tagName == "count" || tagName == "value" {
                    consumeTriviaAndCollectComments()
                    if cursor < tokens.count, case .string = tokens[cursor] { cursor += 1 }
                } else if tagName == "over" || tagName == "under" {
                    consumeTriviaAndCollectComments()
                    if cursor < tokens.count, case .number = tokens[cursor] { cursor += 1 }
                }
            }
            return tags
        }

        private mutating func parseStringOrList() -> [String] {
            consumeTriviaAndCollectComments()
            guard cursor < tokens.count else { return [] }
            if case .string(let single) = tokens[cursor] { cursor += 1; return [single] }
            if tokens[cursor] == .lBracket {
                cursor += 1
                var result: [String] = []
                while cursor < tokens.count {
                    consumeTriviaAndCollectComments()
                    guard cursor < tokens.count else { break }
                    if tokens[cursor] == .rBracket { cursor += 1; break }
                    if case .string(let item) = tokens[cursor] { result.append(item); cursor += 1 } else { cursor += 1 }
                }
                return result
            }
            return []
        }

        private mutating func consumeOptionalSemicolon() {
            consumeTriviaAndCollectComments()
            if cursor < tokens.count, tokens[cursor] == .semicolon { cursor += 1 }
        }

        private mutating func skipTestClause() {
            var parenDepth = 0, bracketDepth = 0
            while cursor < tokens.count {
                switch tokens[cursor] {
                case .lParen: parenDepth += 1; cursor += 1
                case .rParen:
                    if parenDepth == 0 { return }
                    parenDepth -= 1; cursor += 1
                    if parenDepth == 0 && bracketDepth == 0 { return }
                case .lBracket: bracketDepth += 1; cursor += 1
                case .rBracket: if bracketDepth > 0 { bracketDepth -= 1 }; cursor += 1
                case .comma, .lBrace, .semicolon:
                    if parenDepth == 0 && bracketDepth == 0 { return }
                    cursor += 1
                default: cursor += 1
                }
            }
        }

        private mutating func skipStatement() {
            var parenDepth = 0, braceDepth = 0
            while cursor < tokens.count {
                switch tokens[cursor] {
                case .lParen: parenDepth += 1; cursor += 1
                case .rParen: if parenDepth > 0 { parenDepth -= 1 }; cursor += 1
                case .lBrace: braceDepth += 1; cursor += 1
                case .rBrace:
                    if braceDepth == 0 { return }
                    braceDepth -= 1; cursor += 1
                    if braceDepth == 0 { return }
                case .semicolon:
                    cursor += 1
                    if parenDepth == 0 && braceDepth == 0 { return }
                default: cursor += 1
                }
            }
        }

        private mutating func skipToBlockEndOrSemicolon() {
            while cursor < tokens.count {
                if tokens[cursor] == .semicolon || tokens[cursor] == .rBrace { cursor += 1; return }
                cursor += 1
            }
        }

        private func negateCondition(_ cond: RuleCondition) -> RuleCondition? {
            switch cond.field {
            case .hasUnsubscribe:
                return RuleCondition(field: .hasUnsubscribe, op: .isOp, value: cond.value.lowercased() == "true" ? "false" : "true")
            case .hasAttachment:
                return RuleCondition(field: .hasAttachment, op: .isOp, value: cond.value.lowercased() == "true" ? "false" : "true")
            case .from, .fromDomain, .to, .subject:
                guard cond.op == .contains else { return nil }
                return RuleCondition(field: cond.field, op: .notContains, value: cond.value)
            default:
                return nil
            }
        }

        private func unescapeEndsWithGlob(_ pattern: String) -> String? {
            guard pattern.hasPrefix("*") else { return nil }
            let tail = pattern.dropFirst()
            guard !tail.isEmpty else { return nil }
            var out = ""
            var escaped = false
            for ch in tail {
                if escaped { out.append(ch); escaped = false }
                else if ch == "\\" { escaped = true }
                else if ch == "*" || ch == "?" { return nil }
                else { out.append(ch) }
            }
            return escaped ? nil : out
        }

        private func cleanComment(_ raw: String) -> String {
            raw.components(separatedBy: .newlines).map { line in
                var s = line.trimmingCharacters(in: .whitespaces)
                while s.hasPrefix("*") || s.hasPrefix("#") {
                    s.removeFirst()
                    s = s.trimmingCharacters(in: .whitespaces)
                }
                return s
            }.filter { !$0.isEmpty }.joined(separator: " ")
        }

        private func buildSnippet(from start: Int, to end: Int) -> String {
            let lo = max(0, start), hi = min(tokens.count, end)
            var parts: [String] = []
            for i in lo..<hi {
                switch tokens[i] {
                case .identifier(let v), .number(let v): parts.append(v)
                case .tag(let v): parts.append(":\(v)")
                case .string(let v): parts.append("\"\(v)\"")
                case .lParen: parts.append("(")
                case .rParen: parts.append(")")
                case .lBracket: parts.append("[")
                case .rBracket: parts.append("]")
                case .lBrace: parts.append("{")
                case .rBrace: parts.append("}")
                case .comma: parts.append(",")
                case .semicolon: parts.append(";")
                case .comment, .blankLine: break
                }
                if parts.count >= 28 { break }
            }
            return String(parts.joined(separator: " ").prefix(140))
        }
    }
}
