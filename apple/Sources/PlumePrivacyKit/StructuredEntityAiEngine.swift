import Foundation
import PlumeModels

/// Deterministic + Live-AI hybrid engine powering Structured Entity Bilingual Decoding,
/// Fact-Guard anchor preservation, and 7-language concierge/handover drafting.
public enum StructuredEntityAiEngine: Sendable {
    // MARK: - Language Inference & Routing

    public static func inferSourceLanguage(
        subject: String,
        body: String,
        entity: StructuredEntity
    ) -> StructuredEntityAiLanguage {
        var sampleParts = [subject, body]
        switch entity {
        case .bill(let bill):
            sampleParts.append(bill.merchant)
            if let dateText = bill.dateText { sampleParts.append(dateText) }
        case .parcel(let parcel):
            if let eta = parcel.etaText { sampleParts.append(eta) }
        case .travel(let travel):
            sampleParts.append(travel.code)
            if let route = travel.route { sampleParts.append(route) }
            if let dep = travel.departureText { sampleParts.append(dep) }
        }
        let sample = sampleParts.joined(separator: " ")

        var kanaCount = 0
        var hangulCount = 0
        var hanziCount = 0
        for scalar in sample.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x30FF).contains(v) || (0x31F0...0x31FF).contains(v) {
                kanaCount += 1
            } else if (0xAC00...0xD7AF).contains(v) || (0x1100...0x11FF).contains(v) {
                hangulCount += 1
            } else if (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v) {
                hanziCount += 1
            }
        }
        if kanaCount >= 2 { return .ja }
        if hangulCount >= 2 { return .ko }
        if hanziCount >= 3 { return .zhHans }

        let lower = " \(sample.lowercased()) "
        let deScore = ["rechnung", "versand", "lieferung", "flug", "bestellung", "mwst", "betrag", "buchung", "ß", "ä", "ö", "ü"]
            .reduce(0) { $0 + (lower.contains($1) ? 1 : 0) }
        let frScore = ["facture", "colis", "livraison", "vol", "réservation", "montant", "tva", "merci", "billet"]
            .reduce(0) { $0 + (lower.contains($1) ? 1 : 0) }
        let esScore = ["factura", "envío", "entrega", "vuelo", "reserva", "importe", "iva", "gracias", "billete"]
            .reduce(0) { $0 + (lower.contains($1) ? 1 : 0) }
        if deScore >= 2 { return .de }
        if frScore >= 2 { return .fr }
        if esScore >= 2 { return .es }
        if case .bill(let bill) = entity, bill.currency?.uppercased() == "JPY", bill.merchant.lowercased().contains("tokyo") {
            return .ja
        }
        return .en
    }

    public static func recommendedConciergeLanguage(
        for entity: StructuredEntity,
        sourceLanguage: StructuredEntityAiLanguage,
        intent: StructuredEntityActionIntent,
        uiLocaleCode: String
    ) -> StructuredEntityAiLanguage {
        if intent.isInternalHandover {
            return StructuredEntityAiLanguage.default(forLocale: uiLocaleCode)
        }
        return sourceLanguage
    }

    // MARK: - Fact-Guard & Glossary

    public static func extractLockedFacts(from entity: StructuredEntity) -> [String] {
        var raw: [String] = []
        switch entity {
        case .bill(let bill):
            raw.append(bill.formattedAmount)
            if bill.copyableAmount != bill.formattedAmount { raw.append(bill.copyableAmount) }
            if let currency = bill.currency { raw.append(currency) }
            if let invoice = bill.invoiceNumber { raw.append(invoice) }
            if let date = bill.dateText { raw.append(date) }
        case .parcel(let parcel):
            raw.append(parcel.trackingNumber)
            if let eta = parcel.etaText { raw.append(eta) }
        case .travel(let travel):
            raw.append(travel.code)
            if let pnr = travel.pnr { raw.append(pnr) }
            if let route = travel.route { raw.append(route) }
            if let departure = travel.departureText { raw.append(departure) }
        }
        var seen: Set<String> = []
        return raw.compactMap { item in
            let trimmed = item.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed.lowercased()).inserted else { return nil }
            return trimmed
        }
    }

    public static func evaluateFactGuard(
        lockedFacts: [String],
        against texts: [String]
    ) -> StructuredEntityFactGuardReport {
        let joined = texts.joined(separator: "\n")
        let normalizedCorpus = normalizeForComparison(joined)
        let compactCorpus = compactAlphanumeric(joined)
        var missing: [String] = []
        let items = lockedFacts.map { fact in
            let normFact = normalizeForComparison(fact)
            let compactFact = compactAlphanumeric(fact)
            let matched = (!normFact.isEmpty && normalizedCorpus.contains(normFact))
                || (compactFact.count >= 3 && compactCorpus.contains(compactFact))
            if !matched { missing.append(fact) }
            return StructuredEntityFactGuardItem(fact: fact, preserved: matched)
        }
        return StructuredEntityFactGuardReport(lockedFacts: lockedFacts, missingFacts: missing, items: items)
    }

    public static func buildTranslationGlossary(for entity: StructuredEntity) -> [TranslationGlossaryParam] {
        var terms: [String] = []
        switch entity {
        case .bill(let bill):
            terms.append(contentsOf: [bill.merchant, bill.formattedAmount])
            if bill.copyableAmount != bill.formattedAmount { terms.append(bill.copyableAmount) }
            if let inv = bill.invoiceNumber { terms.append(inv) }
            if let cur = bill.currency { terms.append(cur) }
        case .parcel(let parcel):
            terms.append(parcel.trackingNumber)
        case .travel(let travel):
            terms.append(travel.code)
            if let pnr = travel.pnr { terms.append(pnr) }
            if let route = travel.route { terms.append(route) }
        }
        var seen: Set<String> = []
        return terms.compactMap { term in
            let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed.lowercased()).inserted else { return nil }
            return TranslationGlossaryParam(source: trimmed, target: trimmed, preserveOriginal: true, note: "Locked entity fact")
        }
    }

    // MARK: - Cache Keys & Serialization

    public static func cacheKey(entityId: String, targetLanguage: StructuredEntityAiLanguage, userLocaleCode: String) -> String {
        let locale = StructuredEntityAiL10n.resolvedLocaleCode(from: userLocaleCode)
        return "entity_ai.decode.v1|\(entityId)|\(targetLanguage.code)|\(locale)"
    }

    public static func draftCacheKey(
        entityId: String,
        intent: StructuredEntityActionIntent,
        targetLanguage: StructuredEntityAiLanguage,
        userLocaleCode: String
    ) -> String {
        let locale = StructuredEntityAiL10n.resolvedLocaleCode(from: userLocaleCode)
        return "entity_ai.draft.v1|\(entityId)|\(intent.rawValue)|\(targetLanguage.code)|\(locale)"
    }

    public static func encodeDecodeResult(_ result: StructuredEntityAiDecodeResult) -> String? {
        (try? JSONEncoder().encode(result)).flatMap { String(data: $0, encoding: .utf8) }
    }

    public static func decodeCachedResult(_ json: String) -> StructuredEntityAiDecodeResult? {
        json.data(using: .utf8).flatMap { try? JSONDecoder().decode(StructuredEntityAiDecodeResult.self, from: $0) }
    }

    public static func encodeDraftResult(_ draft: StructuredEntityAiDraftResult) -> String? {
        (try? JSONEncoder().encode(draft)).flatMap { String(data: $0, encoding: .utf8) }
    }

    public static func decodeCachedDraftResult(_ json: String) -> StructuredEntityAiDraftResult? {
        json.data(using: .utf8).flatMap { try? JSONDecoder().decode(StructuredEntityAiDraftResult.self, from: $0) }
    }

    // MARK: - Live AI Prompt & Parser

    public static func buildDecodePrompt(
        entity: StructuredEntity,
        subject: String,
        bodySnippet: String,
        sourceLanguage: StructuredEntityAiLanguage,
        targetLanguage: StructuredEntityAiLanguage
    ) -> (subject: String, body: String) {
        let locked = extractLockedFacts(from: entity).joined(separator: ", ")
        let snippet = String(bodySnippet.prefix(1200))
        let promptSubject = "Structured Entity Clause Decode (\(sourceLanguage.nativeName) -> \(targetLanguage.nativeName))"
        let promptBody = """
        SUMMARY: Provide a concise 1-2 sentence executive summary in \(targetLanguage.nativeName). Preserve these exact locked tokens verbatim: \(locked).
        CLAUSE_1: Explain any deadline, fee, customs requirement, VAT window, or check-in/baggage cutoff found in the email.
        NEXT_STEP: Give one actionable next step for the recipient.

        Email Subject: \(subject)
        Email Excerpt: \(snippet)
        """
        return (promptSubject, promptBody)
    }

    public static func parseAiDecodeResponse(
        translatedSubject: String,
        translatedBody: String,
        entity: StructuredEntity,
        sourceLanguage: StructuredEntityAiLanguage,
        targetLanguage: StructuredEntityAiLanguage,
        userLocaleCode: String,
        heuristicFallback: StructuredEntityAiDecodeResult,
        latencyMs: Int
    ) -> StructuredEntityAiDecodeResult {
        let lines = translatedBody
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var summaryLine: String?
        var clauseLine: String?
        var nextLine: String?
        for line in lines {
            let lower = line.lowercased()
            if summaryLine == nil, (lower.contains("summary") || line.contains("摘要") || line.contains("要約")) {
                summaryLine = stripLabelPrefix(line)
            } else if clauseLine == nil, (lower.contains("clause") || line.contains("条款") || line.contains("条項") || line.contains("截止")) {
                clauseLine = stripLabelPrefix(line)
            } else if nextLine == nil, (lower.contains("next") || line.contains("建议") || line.contains("下一步") || line.contains("次")) {
                nextLine = stripLabelPrefix(line)
            }
        }

        let resolvedSummary = (summaryLine?.isEmpty == false ? summaryLine : lines.first) ?? heuristicFallback.summaryPrimary
        var updatedCatches = heuristicFallback.catches
        if let clauseLine, !clauseLine.isEmpty, let first = updatedCatches.first {
            updatedCatches[0] = StructuredEntityCatchItem(
                id: first.id,
                severity: first.severity,
                titlePrimary: first.titlePrimary,
                titleSecondary: first.titleSecondary,
                detailPrimary: clauseLine,
                detailSecondary: first.detailSecondary,
                actionHintPrimary: first.actionHintPrimary,
                actionHintSecondary: first.actionHintSecondary
            )
        }
        var updatedNextPrimary = heuristicFallback.nextStepsPrimary
        if let nextLine, !nextLine.isEmpty { updatedNextPrimary[0] = nextLine }

        let lockedFacts = extractLockedFacts(from: entity)
        let corpus = [
            translatedSubject,
            resolvedSummary,
            heuristicFallback.fields.map { "\($0.translatedLabel): \($0.translatedValue)" }.joined(separator: "\n"),
            updatedCatches.map(\.detailPrimary).joined(separator: "\n"),
            updatedNextPrimary.joined(separator: "\n"),
        ]
        let factGuard = evaluateFactGuard(lockedFacts: lockedFacts, against: corpus)

        return StructuredEntityAiDecodeResult(
            entityId: entity.id,
            entityKind: entity.kind,
            sourceLanguage: sourceLanguage,
            targetLanguage: targetLanguage,
            riskLevel: heuristicFallback.riskLevel,
            summaryPrimary: resolvedSummary,
            summarySecondary: heuristicFallback.summarySecondary,
            fields: heuristicFallback.fields,
            catches: updatedCatches,
            nextStepsPrimary: updatedNextPrimary,
            nextStepsSecondary: heuristicFallback.nextStepsSecondary,
            factGuard: factGuard,
            isHeuristicFallback: false,
            isDemoFixture: heuristicFallback.isDemoFixture,
            sourceKind: .liveAi,
            cachedAtUnix: Int64(Date().timeIntervalSince1970),
            modelNote: "Responses AI · \(targetLanguage.flagBadge)",
            latencyMs: latencyMs
        )
    }

    // MARK: - Heuristic Bilingual Decode

    public static func buildHeuristicDecode(
        entity: StructuredEntity,
        subject: String,
        bodySnippet: String,
        targetLanguage: StructuredEntityAiLanguage,
        userLocaleCode: String,
        isDemo: Bool = false,
        sourceKind: StructuredEntityAiSourceKind? = nil
    ) -> StructuredEntityAiDecodeResult {
        let sourceLang = inferSourceLanguage(subject: subject, body: bodySnippet, entity: entity)
        let secondaryLang: StructuredEntityAiLanguage = (targetLanguage == .en) ? .zhHans : .en
        let fields = buildBilingualFields(for: entity, primaryLanguage: targetLanguage, secondaryLanguage: secondaryLang)
        let catches = buildCatches(for: entity, bodySnippet: bodySnippet, primaryLanguage: targetLanguage)
        let riskLevel: StructuredEntityRiskLevel = catches.contains(where: { $0.severity == .urgent })
            ? .urgent : (catches.isEmpty ? .clear : .attention)
        let (summaryPrimary, summarySecondary) = buildSummaryPair(for: entity, primaryLanguage: targetLanguage)
        let (nextPrimary, nextSecondary) = buildNextStepsPair(for: entity, primaryLanguage: targetLanguage)

        let lockedFacts = extractLockedFacts(from: entity)
        let texts = [summaryPrimary]
            + fields.map { "\($0.translatedLabel) \($0.translatedValue) \($0.originalValue)" }
            + catches.map { "\($0.titlePrimary) \($0.detailPrimary)" }
        let factGuard = evaluateFactGuard(lockedFacts: lockedFacts, against: texts)

        let resolvedSourceKind: StructuredEntityAiSourceKind = sourceKind ?? (isDemo ? .demoFixture : .heuristic)
        return StructuredEntityAiDecodeResult(
            entityId: entity.id,
            entityKind: entity.kind,
            sourceLanguage: sourceLang,
            targetLanguage: targetLanguage,
            riskLevel: riskLevel,
            summaryPrimary: summaryPrimary,
            summarySecondary: summarySecondary,
            fields: fields,
            catches: catches,
            nextStepsPrimary: nextPrimary,
            nextStepsSecondary: nextSecondary,
            factGuard: factGuard,
            isHeuristicFallback: true,
            isDemoFixture: isDemo,
            sourceKind: resolvedSourceKind,
            cachedAtUnix: Int64(Date().timeIntervalSince1970),
            modelNote: resolvedSourceKind == .demoFixture ? "Demo Fixture" : "Local Rule Engine",
            latencyMs: 0
        )
    }

    // MARK: - Concierge Action Drafting (7 Languages + Mother-Tongue Back-Translation)

    public static func buildHeuristicActionDraft(
        entity: StructuredEntity,
        intent: StructuredEntityActionIntent,
        targetLanguage: StructuredEntityAiLanguage,
        userLocaleCode: String,
        senderName: String = "",
        suggestedRecipient: String = "",
        userNote: String = "",
        isDemo: Bool = false
    ) -> StructuredEntityAiDraftResult {
        let motherTongue = StructuredEntityAiLanguage.default(forLocale: userLocaleCode)
        let trimmedName = senderName.trimmingCharacters(in: .whitespacesAndNewlines)
        let signoffName = trimmedName.isEmpty ? "Plume User" : trimmedName
        let trimmedNote = userNote.trimmingCharacters(in: .whitespacesAndNewlines)

        let targetCopy = renderDraftText(entity: entity, intent: intent, language: targetLanguage, signoffName: signoffName, userNote: trimmedNote)
        let backCopy = (targetLanguage == motherTongue)
            ? targetCopy
            : renderDraftText(entity: entity, intent: intent, language: motherTongue, signoffName: signoffName, userNote: trimmedNote)

        let factGuard = evaluateFactGuard(
            lockedFacts: extractLockedFacts(from: entity),
            against: [targetCopy.subject, targetCopy.body]
        )

        return StructuredEntityAiDraftResult(
            entityId: entity.id,
            intent: intent,
            targetLanguage: targetLanguage,
            motherTongueLanguage: motherTongue,
            suggestedRecipient: suggestedRecipient,
            subject: targetCopy.subject,
            body: targetCopy.body,
            backTranslatedSubject: backCopy.subject,
            backTranslatedBody: backCopy.body,
            factGuard: factGuard,
            isHeuristicFallback: true,
            isDemoFixture: isDemo,
            generatedAtUnix: Int64(Date().timeIntervalSince1970)
        )
    }

    public static func appendMissingFactsToDraft(
        body: String,
        missingFacts: [String],
        targetLanguage: StructuredEntityAiLanguage
    ) -> String {
        guard !missingFacts.isEmpty else { return body }
        let header = switch targetLanguage {
        case .zhHans: "关键参考编号与金额："
        case .ja: "参照番号・金額："
        case .ko: "참조 번호 및 금액:"
        case .fr: "Références clés :"
        case .de: "Wichtige Referenzdaten:"
        case .es: "Referencias clave:"
        case .en: "Key Reference Facts:"
        }
        let suffix = "\n\n\(header) \(missingFacts.joined(separator: " · "))"
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? suffix.trimmingCharacters(in: .newlines) : trimmed + suffix
    }

    // MARK: - Markdown Export

    public static func buildMarkdownExport(
        entity: StructuredEntity,
        decode: StructuredEntityAiDecodeResult,
        draft: StructuredEntityAiDraftResult? = nil,
        localeCode: String
    ) -> String {
        var lines = [
            "# \(StructuredEntityAiL10n.string("entity_ai.md.title", localeCode: localeCode))",
            "",
            "- **\(StructuredEntityAiL10n.string("entity_ai.md.source_to_target", localeCode: localeCode))**: \(decode.sourceLanguage.nativeName) -> \(decode.targetLanguage.nativeName)",
            "- **\(StructuredEntityAiL10n.string("entity_ai.md.risk", localeCode: localeCode))**: \(decode.riskLevel.localizedTitle(localeCode: localeCode))",
            "- **\(StructuredEntityAiL10n.string("entity_ai.md.fact_guard", localeCode: localeCode))**: \(decode.factGuard.matchedCount)/\(decode.factGuard.totalCount)",
            "",
            "## \(StructuredEntityAiL10n.string("entity_ai.md.summary", localeCode: localeCode))",
            decode.summaryPrimary,
        ]
        if !decode.summarySecondary.isEmpty && decode.summarySecondary != decode.summaryPrimary {
            lines.append("> \(decode.summarySecondary)")
        }
        lines.append(contentsOf: ["", "## \(StructuredEntityAiL10n.string("entity_ai.md.fields", localeCode: localeCode))"])
        for field in decode.fields {
            lines.append("- **\(field.translatedLabel)** (\(field.originalLabel)): `\(field.translatedValue)`")
        }
        if !decode.catches.isEmpty {
            lines.append(contentsOf: ["", "## \(StructuredEntityAiL10n.string("entity_ai.md.catches", localeCode: localeCode))"])
            for item in decode.catches {
                lines.append("- **\(item.titlePrimary)**: \(item.detailPrimary) -> *\(item.actionHintPrimary)*")
            }
        }
        if !decode.nextStepsPrimary.isEmpty {
            lines.append(contentsOf: ["", "## \(StructuredEntityAiL10n.string("entity_ai.md.next_steps", localeCode: localeCode))"])
            for step in decode.nextStepsPrimary { lines.append("1. \(step)") }
        }
        if let draft {
            lines.append(contentsOf: ["", "## \(StructuredEntityAiL10n.string("entity_ai.md.draft", localeCode: localeCode))", "**Subject**: \(draft.subject)", "", draft.body])
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Private Field & Clause Builders

    private static func buildBilingualFields(
        for entity: StructuredEntity,
        primaryLanguage: StructuredEntityAiLanguage,
        secondaryLanguage: StructuredEntityAiLanguage
    ) -> [StructuredEntityBilingualField] {
        let pZh = primaryLanguage == .zhHans
        let sZh = secondaryLanguage == .zhHans
        switch entity {
        case .bill(let bill):
            var rows = [
                StructuredEntityBilingualField(id: "merchant", originalLabel: "Merchant", originalValue: bill.merchant, translatedLabel: pZh ? "商户 / 开票方" : "Merchant", translatedValue: bill.merchant, secondaryValue: bill.merchant),
                StructuredEntityBilingualField(id: "amount", originalLabel: "Amount", originalValue: bill.formattedAmount, translatedLabel: pZh ? "应付/实付金额" : "Amount", translatedValue: bill.formattedAmount, secondaryValue: bill.currency.map { "\(bill.formattedAmount) (\($0))" } ?? bill.formattedAmount, isLockedFact: true, isMonospaced: true),
            ]
            if let inv = bill.invoiceNumber {
                rows.append(StructuredEntityBilingualField(id: "invoice", originalLabel: "Invoice #", originalValue: inv, translatedLabel: pZh ? "发票 / 账单编号" : "Invoice #", translatedValue: inv, secondaryValue: inv, isLockedFact: true, isMonospaced: true))
            }
            if let date = bill.dateText {
                rows.append(StructuredEntityBilingualField(id: "date", originalLabel: "Date", originalValue: date, translatedLabel: pZh ? "账单 / 到期日期" : "Billing Date", translatedValue: date, secondaryValue: date, isLockedFact: true, isMonospaced: true))
            }
            let statusEn = bill.status == .paid ? "Paid" : (bill.status == .due ? "Payment Due" : "Check Statement")
            let statusZh = bill.status == .paid ? "已支付" : (bill.status == .due ? "待支付（需跟进）" : "请核对账单")
            rows.append(StructuredEntityBilingualField(id: "status", originalLabel: "Status", originalValue: bill.status.rawValue, translatedLabel: pZh ? "支付状态" : "Status", translatedValue: pZh ? statusZh : statusEn, secondaryValue: sZh ? statusZh : statusEn))
            return rows

        case .parcel(let parcel):
            let cZh = StructuredEntityL10n.carrierName(parcel.carrier, localeCode: "zh-Hans")
            let cEn = StructuredEntityL10n.carrierName(parcel.carrier, localeCode: "en")
            let stZh = StructuredEntityL10n.parcelStatusLabel(parcel.status, localeCode: "zh-Hans")
            let stEn = StructuredEntityL10n.parcelStatusLabel(parcel.status, localeCode: "en")
            var rows = [
                StructuredEntityBilingualField(id: "carrier", originalLabel: "Carrier", originalValue: cEn, translatedLabel: pZh ? "承运商" : "Carrier", translatedValue: pZh ? cZh : cEn, secondaryValue: sZh ? cZh : cEn),
                StructuredEntityBilingualField(id: "tracking", originalLabel: "Tracking #", originalValue: parcel.trackingNumber, translatedLabel: pZh ? "运单号" : "Tracking #", translatedValue: parcel.trackingNumber, secondaryValue: parcel.trackingNumber, isLockedFact: true, isMonospaced: true),
                StructuredEntityBilingualField(id: "status", originalLabel: "Status", originalValue: stEn, translatedLabel: pZh ? "物流状态" : "Delivery Status", translatedValue: pZh ? stZh : stEn, secondaryValue: sZh ? stZh : stEn),
            ]
            if let eta = parcel.etaText {
                rows.append(StructuredEntityBilingualField(id: "eta", originalLabel: "Est. Delivery", originalValue: eta, translatedLabel: pZh ? "预计送达" : "Est. Delivery", translatedValue: eta, secondaryValue: eta, isLockedFact: true, isMonospaced: true))
            }
            return rows

        case .travel(let travel):
            let modeZh = StructuredEntityL10n.travelModeLabel(travel.mode, localeCode: "zh-Hans")
            let modeEn = StructuredEntityL10n.travelModeLabel(travel.mode, localeCode: "en")
            var rows = [
                StructuredEntityBilingualField(id: "mode_code", originalLabel: travel.mode == .flight ? "Flight" : "Train", originalValue: travel.code, translatedLabel: pZh ? modeZh : modeEn, translatedValue: travel.code, secondaryValue: travel.code, isLockedFact: true, isMonospaced: true),
            ]
            if let route = travel.route {
                rows.append(StructuredEntityBilingualField(id: "route", originalLabel: "Route", originalValue: route, translatedLabel: pZh ? "起止航线 / 路线" : "Route", translatedValue: route, secondaryValue: route, isLockedFact: true))
            }
            if let dep = travel.departureText {
                rows.append(StructuredEntityBilingualField(id: "departure", originalLabel: "Departure", originalValue: dep, translatedLabel: pZh ? "出发时间" : "Departure", translatedValue: dep, secondaryValue: dep, isLockedFact: true, isMonospaced: true))
            }
            if let pnr = travel.pnr {
                rows.append(StructuredEntityBilingualField(id: "pnr", originalLabel: "PNR", originalValue: pnr, translatedLabel: pZh ? "订座确认码 (PNR)" : "Booking Ref (PNR)", translatedValue: pnr, secondaryValue: pnr, isLockedFact: true, isMonospaced: true))
            }
            return rows
        }
    }

    private static func buildCatches(
        for entity: StructuredEntity,
        bodySnippet: String,
        primaryLanguage: StructuredEntityAiLanguage
    ) -> [StructuredEntityCatchItem] {
        let pZh = primaryLanguage == .zhHans
        let lower = bodySnippet.lowercased()
        switch entity {
        case .bill(let bill):
            var items: [StructuredEntityCatchItem] = []
            if bill.status == .due {
                let tz = "账单处于待支付状态，注意逾期滞纳金条款", te = "Payment due — verify settlement deadline & late fee"
                let dz = "商户 \(bill.merchant) 金额 \(bill.formattedAmount)（单号 \(bill.invoiceNumber ?? "-")）待结清，逾期可能产生滞纳金或服务暂停。"
                let de = "Invoice \(bill.invoiceNumber ?? "-") from \(bill.merchant) for \(bill.formattedAmount) is due; late settlement may incur fees."
                let az = "核对银行外币扣款限额并保留支付回执", ae = "Confirm FX card limit and retain payment receipt"
                items.append(StructuredEntityCatchItem(id: "bill-due", severity: .urgent, titlePrimary: pZh ? tz : te, titleSecondary: pZh ? te : tz, detailPrimary: pZh ? dz : de, detailSecondary: pZh ? de : dz, actionHintPrimary: pZh ? az : ae, actionHintSecondary: pZh ? ae : az))
            }
            let tz = "VAT / 报销税票申领窗口与抬头核查", te = "VAT / Tax invoice request window"
            let dz = "外币账单通常要求在账单周期结束后 14 天内补填公司税号与发票抬头，逾期可能无法重开合规税票。"
            let de = "Cross-border statements often restrict itemized VAT/tax invoice edits to 14 days after cycle close."
            let az = "使用行动工作室一键向商户补开税票", ae = "Use Action Studio to request an itemized tax receipt"
            items.append(StructuredEntityCatchItem(id: "bill-vat", severity: lower.contains("vat") || lower.contains("tax") || bill.currency != nil ? .attention : .clear, titlePrimary: pZh ? tz : te, titleSecondary: pZh ? te : tz, detailPrimary: pZh ? dz : de, detailSecondary: pZh ? de : dz, actionHintPrimary: pZh ? az : ae, actionHintSecondary: pZh ? ae : az))
            return items

        case .parcel(let parcel):
            let crossBorder = parcel.carrier == .dhl || parcel.carrier == .fedex || parcel.carrier == .ups || lower.contains("customs") || lower.contains("清关")
            let tz = crossBorder ? "跨境清关查验与滞留窗口提醒" : "派送签收与异常赔付时效"
            let te = crossBorder ? "Customs clearance & 72h hold window" : "Delivery signature & exception window"
            let dz = "运单 \(parcel.trackingNumber) 若触发清关补件或滞留超 72 小时可能产生仓储费或退回风险。"
            let de = "Tracking \(parcel.trackingNumber) may incur storage fees or return if customs paperwork stalls past 72h."
            let az = "如轨迹停滞，用行动工作室联系承运商核实清关单号", ae = "Contact carrier via Action Studio if tracking stalls"
            return [StructuredEntityCatchItem(id: "parcel-window", severity: parcel.status == .delivered ? .clear : (crossBorder ? .urgent : .attention), titlePrimary: pZh ? tz : te, titleSecondary: pZh ? te : tz, detailPrimary: pZh ? dz : de, detailSecondary: pZh ? de : dz, actionHintPrimary: pZh ? az : ae, actionHintSecondary: pZh ? ae : az)]

        case .travel(let travel):
            let isFlight = travel.mode == .flight
            let tz = isFlight ? "国际值机/行李托运截载窗口" : "列车检票与改签窗口提醒"
            let te = isFlight ? "Airport check-in & bag-drop cutoff" : "Station boarding & ticket change cutoff"
            let dz = isFlight
                ? "航班 \(travel.code)（\(travel.route ?? "-")）通常在起飞前 60 分钟关闭柜台托运，24 小时内变更将触发改签费。"
                : "车次 \(travel.code)（\(travel.route ?? "-")）发车前 10 分钟停止检票，发车前改签手续费按阶梯递增。"
            let de = isFlight
                ? "Flight \(travel.code) (\(travel.route ?? "-")) closes bag drop ~60 min prior; changes within 24h may incur fare penalties."
                : "Train \(travel.code) (\(travel.route ?? "-")) closes gates 10 min before departure; change fees escalate near departure."
            let az = "出发前 24 小时核对 PNR \(travel.pnr ?? "-") 与行李额度", ae = "Verify PNR \(travel.pnr ?? "-") and baggage allowance 24h ahead"
            return [StructuredEntityCatchItem(id: "travel-cutoff", severity: .attention, titlePrimary: pZh ? tz : te, titleSecondary: pZh ? te : tz, detailPrimary: pZh ? dz : de, detailSecondary: pZh ? de : dz, actionHintPrimary: pZh ? az : ae, actionHintSecondary: pZh ? ae : az)]
        }
    }

    private static func buildSummaryPair(for entity: StructuredEntity, primaryLanguage: StructuredEntityAiLanguage) -> (String, String) {
        let pZh = primaryLanguage == .zhHans
        switch entity {
        case .bill(let bill):
            let inv = bill.invoiceNumber.map { " · #\($0)" } ?? ""
            let zh = "来自 \(bill.merchant) 的账单\(inv)，金额 \(bill.formattedAmount)，状态为\(bill.status == .due ? "待支付" : "已归档")；请留意税票申领与结算时限。"
            let en = "Statement from \(bill.merchant)\(inv) for \(bill.formattedAmount) (\(bill.status == .due ? "due" : "settled")); verify tax receipt eligibility and deadline."
            return pZh ? (zh, en) : (en, zh)
        case .parcel(let parcel):
            let cZh = StructuredEntityL10n.carrierName(parcel.carrier, localeCode: "zh-Hans")
            let cEn = StructuredEntityL10n.carrierName(parcel.carrier, localeCode: "en")
            let eta = parcel.etaText ?? "-"
            let zh = "\(cZh) 运单 \(parcel.trackingNumber) 当前处于「\(StructuredEntityL10n.parcelStatusLabel(parcel.status, localeCode: "zh-Hans"))」，预计送达 \(eta)。"
            let en = "\(cEn) tracking \(parcel.trackingNumber) is \(StructuredEntityL10n.parcelStatusLabel(parcel.status, localeCode: "en")) with ETA \(eta)."
            return pZh ? (zh, en) : (en, zh)
        case .travel(let travel):
            let pnr = travel.pnr.map { " (PNR: \($0))" } ?? ""
            let zh = "行程 \(travel.code) \(travel.route ?? "")\(pnr) 预计于 \(travel.departureText ?? "-") 出发，请提前确认值机/检票截载与行李规则。"
            let en = "Itinerary \(travel.code) \(travel.route ?? "")\(pnr) departs at \(travel.departureText ?? "-"); confirm check-in cutoff and baggage allowance."
            return pZh ? (zh, en) : (en, zh)
        }
    }

    private static func buildNextStepsPair(for entity: StructuredEntity, primaryLanguage: StructuredEntityAiLanguage) -> ([String], [String]) {
        let pZh = primaryLanguage == .zhHans
        switch entity {
        case .bill(let bill):
            let zh = ["核对单号 \(bill.invoiceNumber ?? "-") 与金额 \(bill.formattedAmount) 后完成结算或提交报销。", "如需企业税票，点击「打开完整工作室」一键生成多语种补开申请。"]
            let en = ["Verify invoice \(bill.invoiceNumber ?? "-") and amount \(bill.formattedAmount) before posting.", "Use Action Studio to request an itemized VAT/tax receipt or clarify charges."]
            return pZh ? (zh, en) : (en, zh)
        case .parcel(let parcel):
            let zh = ["保留运单号 \(parcel.trackingNumber) 以便清关补件或前台代收核验。", "若清关停滞，使用行动工作室用对方语言发送催单查询。"]
            let en = ["Keep tracking \(parcel.trackingNumber) handy for customs or front-desk handoff.", "Use Action Studio to send a carrier inquiry if transit stalls."]
            return pZh ? (zh, en) : (en, zh)
        case .travel(let travel):
            let zh = ["核对预订码 \(travel.pnr ?? "-") 与出发时间 \(travel.departureText ?? "-")，设置值机提醒。", "使用行动工作室向航司/铁路确认行李额，或一键发送团队行程简报。"]
            let en = ["Confirm PNR \(travel.pnr ?? "-") and departure \(travel.departureText ?? "-") on your calendar.", "Use Action Studio to confirm baggage rules or send a team itinerary brief."]
            return pZh ? (zh, en) : (en, zh)
        }
    }

    // MARK: - 7-Language Concierge Templates

    private static func renderDraftText(
        entity: StructuredEntity,
        intent: StructuredEntityActionIntent,
        language: StructuredEntityAiLanguage,
        signoffName: String,
        userNote: String
    ) -> (subject: String, body: String) {
        let note = userNote.isEmpty ? "" : "\n\(userNote)"
        switch entity {
        case .bill(let bill):
            let inv = bill.invoiceNumber ?? "N/A", amt = bill.formattedAmount, date = bill.dateText ?? "N/A", cur = bill.currency ?? ""
            if intent == .expenseHandoverBrief {
                return language == .zhHans
                    ? ("财务报销交接：\(bill.merchant) · \(inv) · \(amt)", "您好，\n\n以下为外币/跨境账单核对摘要：\n- 商户：\(bill.merchant)\n- 单号：\(inv)\n- 金额：\(amt)\(cur.isEmpty ? "" : " (\(cur))")\n- 日期：\(date)\(note)\n\n\(signoffName)")
                    : ("Finance Handover: \(bill.merchant) · \(inv) · \(amt)", "Hi Finance Team,\n\nVerified billing summary for booking:\n- Merchant: \(bill.merchant)\n- Invoice #: \(inv)\n- Amount: \(amt)\(cur.isEmpty ? "" : " (\(cur))")\n- Date: \(date)\(note)\n\nBest regards,\n\(signoffName)")
            }
            return localizedBillDraft(lang: language, isClarify: intent == .disputeOrClarifyCharge, merchant: bill.merchant, inv: inv, amt: amt, cur: cur, date: date, signoff: signoffName, note: note)

        case .parcel(let parcel):
            let cEn = StructuredEntityL10n.carrierName(parcel.carrier, localeCode: "en")
            let cZh = StructuredEntityL10n.carrierName(parcel.carrier, localeCode: "zh-Hans")
            let eta = parcel.etaText ?? "TBD"
            if intent == .recipientHandoverBrief {
                return language == .zhHans
                    ? ("收件交接：\(cZh) 运单 \(parcel.trackingNumber)（预计 \(eta)）", "您好，\n\n有包裹即将送达，请留意代收：\n- 承运商：\(cZh)\n- 运单号：\(parcel.trackingNumber)\n- 预计送达：\(eta)\(note)\n\n\(signoffName)")
                    : ("Delivery Handoff: \(cEn) \(parcel.trackingNumber) (ETA \(eta))", "Hi Team,\n\nPlease watch for an incoming parcel:\n- Carrier: \(cEn)\n- Tracking #: \(parcel.trackingNumber)\n- Est. Delivery: \(eta)\(note)\n\nThanks,\n\(signoffName)")
            }
            return localizedParcelDraft(lang: language, isDelay: intent == .reportDelayOrMissing, carrier: cEn, tracking: parcel.trackingNumber, eta: eta, signoff: signoffName, note: note)

        case .travel(let travel):
            let pnr = travel.pnr ?? "N/A", route = travel.route ?? "-", dep = travel.departureText ?? "-"
            if intent == .itineraryTeamBrief {
                return language == .zhHans
                    ? ("行程同步：\(travel.code) \(route) · \(dep)", "各位好，\n\n同步出行安排：\n- 车次/航班：\(travel.code)\n- 路线：\(route)\n- 出发时间：\(dep)\n- PNR：\(pnr)\(note)\n\n\(signoffName)")
                    : ("Itinerary Brief: \(travel.code) \(route) · \(dep)", "Hi Team,\n\nConfirmed travel schedule:\n- Code: \(travel.code)\n- Route: \(route)\n- Departure: \(dep)\n- PNR: \(pnr)\(note)\n\nBest,\n\(signoffName)")
            }
            return localizedTravelDraft(lang: language, isReschedule: intent == .requestRescheduleOrRefund, code: travel.code, route: route, dep: dep, pnr: pnr, signoff: signoffName, note: note)
        }
    }

    private static func localizedBillDraft(
        lang: StructuredEntityAiLanguage,
        isClarify: Bool,
        merchant: String,
        inv: String,
        amt: String,
        cur: String,
        date: String,
        signoff: String,
        note: String
    ) -> (String, String) {
        let curSuffix = cur.isEmpty ? "" : " (\(cur))"
        switch lang {
        case .zhHans:
            return isClarify
                ? ("账单金额核对：\(inv)（\(amt)）", "您好 \(merchant) 团队：\n\n请协助核对日期 \(date) 账单 \(inv)（金额 \(amt)\(curSuffix)）的计费明细与结算截止日。\(note)\n\n谢谢！\n\(signoff)")
                : ("申请开具正式税务发票：\(merchant) \(inv)", "您好 \(merchant) 团队：\n\n请协助为账单 \(inv)（金额 \(amt)\(curSuffix)，日期 \(date)）开具含税号明细的正式发票（PDF）。\(note)\n\n感谢！\n\(signoff)")
        case .ja:
            return isClarify
                ? ("ご請求内容の確認：\(inv)（\(amt)）", "\(merchant) ご担当者様\n\n\(date) 付のご請求 \(inv)（金額：\(amt)\(curSuffix)）につきまして、内訳とお支払い期限をご確認いただけますでしょうか。\(note)\n\nよろしくお願いいたします。\n\(signoff)")
                : ("適格請求書（インボイス）発行のご依頼：\(inv)", "\(merchant) ご担当者様\n\n下記の請求につきまして、明細付き適格請求書（PDF）の発行をお願いいたします。\n・請求番号：\(inv)\n・金額：\(amt)\(curSuffix)\n・請求日：\(date)\(note)\n\n\(signoff)")
        case .ko:
            return isClarify
                ? ("청구 내역 확인 요청: \(inv) (\(amt))", "안녕하세요, \(merchant) 담당자님.\n\n\(date) 발행 청구서 \(inv) (\(amt)\(curSuffix))의 세부 내역과 납부 기한 확인을 부탁드립니다.\(note)\n\n감사합니다.\n\(signoff)")
                : ("세금계산서 발급 요청: \(inv)", "안녕하세요, \(merchant) 담당자님.\n\n청구서 \(inv) (금액: \(amt)\(curSuffix), 발행일: \(date))의 상세 세금계산서(PDF) 발급을 요청드립니다.\(note)\n\n감사합니다.\n\(signoff)")
        case .fr:
            return isClarify
                ? ("Vérification de facture — \(inv) (\(amt))", "Bonjour \(merchant),\n\nNous souhaitons vérifier le détail et l'échéance de la facture \(inv) du \(date) (\(amt)\(curSuffix)).\(note)\n\nCordialement,\n\(signoff)")
                : ("Demande de facture TVA — Réf. \(inv)", "Bonjour \(merchant),\n\nMerci de nous transmettre une facture TVA détaillée (PDF) pour \(inv) (\(amt)\(curSuffix), date : \(date)).\(note)\n\nCordialement,\n\(signoff)")
        case .de:
            return isClarify
                ? ("Klärung der Rechnung — \(inv) (\(amt))", "Sehr geehrtes \(merchant)-Team,\n\nbitte prüfen Sie Einzelposten und Fälligkeit für Rechnung \(inv) vom \(date) über \(amt)\(curSuffix).\(note)\n\nMit freundlichen Grüßen\n\(signoff)")
                : ("Anforderung MwSt.-Rechnung — \(inv)", "Sehr geehrtes \(merchant)-Team,\n\nbitte senden Sie uns eine detaillierte MwSt.-Rechnung (PDF) für \(inv) über \(amt)\(curSuffix) vom \(date).\(note)\n\nVielen Dank\n\(signoff)")
        case .es:
            return isClarify
                ? ("Consulta de factura — \(inv) (\(amt))", "Estimado equipo de \(merchant),\n\nSolicitamos aclaración sobre el desglose y vencimiento de la factura \(inv) (\(date)) por \(amt)\(curSuffix).\(note)\n\nGracias,\n\(signoff)")
                : ("Solicitud de factura fiscal — \(inv)", "Estimado equipo de \(merchant),\n\nSolicitamos factura fiscal detallada (PDF) para \(inv) por \(amt)\(curSuffix) con fecha \(date).\(note)\n\nSaludos,\n\(signoff)")
        case .en:
            return isClarify
                ? ("Billing Clarification — Invoice \(inv) (\(amt))", "Hello \(merchant) Billing Support,\n\nCould you clarify the line items and settlement deadline for Invoice \(inv) dated \(date) (\(amt)\(curSuffix))?\(note)\n\nBest regards,\n\(signoff)")
                : ("Itemized VAT / Tax Invoice Request — \(inv)", "Hello \(merchant) Billing Team,\n\nCould you please issue an itemized VAT/tax invoice (PDF) for Invoice \(inv) (\(amt)\(curSuffix), dated \(date))?\(note)\n\nThank you,\n\(signoff)")
        }
    }

    private static func localizedParcelDraft(
        lang: StructuredEntityAiLanguage,
        isDelay: Bool,
        carrier: String,
        tracking: String,
        eta: String,
        signoff: String,
        note: String
    ) -> (String, String) {
        switch lang {
        case .zhHans:
            return (isDelay ? "运单延误加急核查：\(carrier) \(tracking)" : "清关与派送查询：\(carrier) \(tracking)",
                    "您好 \(carrier) 客服：\n\n请核查运单 \(tracking)（预计送达：\(eta)）的最新清关及派送进展；如需补充资料请告知。\(note)\n\n谢谢！\n\(signoff)")
        case .ja:
            return (isDelay ? "配送遅延の調査依頼：\(carrier) \(tracking)" : "通関・配達状況の確認：\(carrier) \(tracking)",
                    "\(carrier) ご担当者様\n\n追跡番号 \(tracking)（予定：\(eta)）の通関・配達状況をご確認いただけますでしょうか。\(note)\n\nよろしくお願いいたします。\n\(signoff)")
        case .ko:
            return (isDelay ? "배송 지연 확인 요청: \(carrier) \(tracking)" : "통관 및 배송 문의: \(carrier) \(tracking)",
                    "안녕하세요, \(carrier) 고객센터.\n\n운송장 \(tracking) (예상: \(eta))의 통관 및 배송 현황을 확인 부탁드립니다.\(note)\n\n감사합니다.\n\(signoff)")
        case .fr:
            return (isDelay ? "Signalement de retard — \(tracking)" : "Suivi douane et livraison — \(tracking)",
                    "Bonjour \(carrier),\n\nPourriez-vous vérifier le statut douanier et de livraison du colis \(tracking) (prévu : \(eta)) ?\(note)\n\nCordialement,\n\(signoff)")
        case .de:
            return (isDelay ? "Sendungsprüfung Verzögerung — \(tracking)" : "Zoll- & Zustellanfrage — \(tracking)",
                    "Sehr geehrter \(carrier)-Service,\n\nbitte prüfen Sie den Zoll- und Zustellstatus für Sendung \(tracking) (geplant: \(eta)).\(note)\n\nVielen Dank\n\(signoff)")
        case .es:
            return (isDelay ? "Reclamación por retraso — \(tracking)" : "Consulta aduana y entrega — \(tracking)",
                    "Estimado equipo de \(carrier),\n\nSolicitamos el estado actualizado de aduana y entrega del envío \(tracking) (estimado: \(eta)).\(note)\n\nGracias,\n\(signoff)")
        case .en:
            return (isDelay ? "Delivery Delay Escalation — \(carrier) \(tracking)" : "Customs & Delivery Inquiry — \(carrier) \(tracking)",
                    "Hello \(carrier) Support,\n\nPlease check the customs clearance and delivery status for tracking # \(tracking) (ETA: \(eta)).\(note)\n\nBest regards,\n\(signoff)")
        }
    }

    private static func localizedTravelDraft(
        lang: StructuredEntityAiLanguage,
        isReschedule: Bool,
        code: String,
        route: String,
        dep: String,
        pnr: String,
        signoff: String,
        note: String
    ) -> (String, String) {
        switch lang {
        case .zhHans:
            return (isReschedule ? "改签/退改咨询：\(code) (\(route)) · PNR \(pnr)" : "值机与行李确认：\(code) (\(route)) · PNR \(pnr)",
                    "您好：\n\n请确认预订码 PNR \(pnr) 行程 \(code)（\(route)，出发 \(dep)）\(isReschedule ? "的改签与退改费规则" : "的截载时间与行李额度")。\(note)\n\n谢谢！\n\(signoff)")
        case .ja:
            return (isReschedule ? "予約変更・払戻確認：\(code) / PNR \(pnr)" : "チェックイン・手荷物確認：\(code) / PNR \(pnr)",
                    "ご担当者様\n\n予約番号 \(pnr)、\(code)（\(route)、出発：\(dep)）につきまして、\(isReschedule ? "変更・払戻条件" : "チェックイン締切と手荷物規定")をご案内ください。\(note)\n\n\(signoff)")
        case .ko:
            return (isReschedule ? "일정 변경/환불 문의: \(code) / PNR \(pnr)" : "체크인/수하물 확인: \(code) / PNR \(pnr)",
                    "안녕하세요.\n\n예약번호 \(pnr), \(code) (\(route), 출발 \(dep))의 \(isReschedule ? "변경 및 환불 수수료" : "체크인 마감 및 수하물 허용량") 확인 부탁드립니다.\(note)\n\n\(signoff)")
        case .fr:
            return (isReschedule ? "Modification / remboursement — \(code) (PNR \(pnr))" : "Enregistrement & bagages — \(code) (PNR \(pnr))",
                    "Bonjour,\n\nPour la réservation PNR \(pnr) (\(code), \(route), départ \(dep)), merci de confirmer \(isReschedule ? "les conditions d'échange/remboursement" : "l'heure limite et la franchise bagages").\(note)\n\nCordialement,\n\(signoff)")
        case .de:
            return (isReschedule ? "Umbuchung / Erstattung — \(code) (PNR \(pnr))" : "Check-in & Gepäck — \(code) (PNR \(pnr))",
                    "Sehr geehrtes Team,\n\nfür PNR \(pnr) auf \(code) (\(route), \(dep)) bitten wir um Bestätigung \(isReschedule ? "der Umbuchungs-/Erstattungsregeln" : "der Check-in-Zeit und Freigepäckmenge").\(note)\n\nMit freundlichen Grüßen\n\(signoff)")
        case .es:
            return (isReschedule ? "Cambio o reembolso — \(code) (PNR \(pnr))" : "Check-in y equipaje — \(code) (PNR \(pnr))",
                    "Estimado equipo,\n\nPara PNR \(pnr) en \(code) (\(route), salida \(dep)), agradecemos confirmar \(isReschedule ? "las condiciones de cambio o reembolso" : "el límite de check-in y equipaje").\(note)\n\nSaludos,\n\(signoff)")
        case .en:
            return (isReschedule ? "Reschedule / Fare Rules — \(code) (\(route)) · PNR \(pnr)" : "Check-in & Baggage — \(code) (\(route)) · PNR \(pnr)",
                    "Hello Reservations,\n\nRegarding PNR \(pnr) for \(code) (\(route), departing \(dep)), please confirm \(isReschedule ? "available reschedule options and change/refund fees" : "check-in cutoff and included baggage allowance").\(note)\n\nThank you,\n\(signoff)")
        }
    }

    // MARK: - String Normalization

    private static func stripLabelPrefix(_ line: String) -> String {
        if let idx = line.firstIndex(of: ":") ?? line.firstIndex(of: "：") {
            return String(line[line.index(after: idx)...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return line
    }

    private static func normalizeForComparison(_ text: String) -> String {
        text.lowercased().components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
    }

    private static func compactAlphanumeric(_ text: String) -> String {
        String(text.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) })
    }
}
