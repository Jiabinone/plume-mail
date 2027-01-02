import Foundation
import PlumeModels

/// Deterministic regional locale recommender, ambiguous date scanner, curated lexical/spelling
/// converter, Fact-Guard verifier, AI JSON prompt/parser, and selective adaptation applicator.
public enum ComposeRegionalLocalizerEngine: Sendable {

    // MARK: - Locale Detection & Recommendation

    /// Infers the recommended target regional locale from recipient domain TLDs and draft content.
    public static func detectRecommendedTargetLocale(
        toField: String,
        subject: String,
        body: String,
        appLocaleCode: String = "en"
    ) -> ComposeRegionalLocale {
        let _ = appLocaleCode
        let domain = extractPrimaryDomain(from: toField)
        let tldRules: [(String, ComposeRegionalLocale)] = [
            (".tw", .zhTW), (".hk", .zhHK), (".mo", .zhHK), (".cn", .zhCN),
            (".co.uk", .enGB), (".ac.uk", .enGB), (".gov.uk", .enGB), (".uk", .enGB),
            (".jp", .jaJP), (".ch", .deCH), (".de", .deDE), (".at", .deDE),
            (".mx", .esMX), (".es", .esES), (".ca", .frCA), (".fr", .frFR),
            (".us", .enUS),
        ]
        if let hit = tldRules.first(where: { domain.hasSuffix($0.0) }) {
            return hit.1
        }

        switch detectSourceLocale(subject: subject, body: body, targetLocale: nil) {
        case .zhCN: return .zhTW
        case .zhTW, .zhHK: return .zhCN
        case .enUS: return .enGB
        case .enGB: return .enUS
        case .deDE: return .deCH
        case .deCH: return .deDE
        case .esES: return .esMX
        case .esMX: return .esES
        case .frFR: return .frCA
        case .frCA: return .frFR
        case .jaJP: return .jaJP
        }
    }

    /// Detects the most likely source regional locale of the current draft.
    public static func detectSourceLocale(
        subject: String,
        body: String,
        targetLocale: ComposeRegionalLocale? = nil
    ) -> ComposeRegionalLocale {
        let sample = "\(subject)\n\(body)"
        let lower = sample.lowercased()

        if sample.unicodeScalars.contains(where: { (0x3040...0x30FF).contains($0.value) }) {
            return .jaJP
        }

        let hkMarkers = ["網絡", "軟件", "的士", "聯絡", "電郵", "hk$", "hkd"]
        let twMarkers = ["網路", "軟體", "專案", "資訊", "計程車", "nt$", "twd", "台灣"]
        let tradMarkers = ["體", "專案", "軟體", "資訊", "品質", "介面", "伺服器", "合約", "網絡", "軟件", "貴公司", "營業稅"]
        if hkMarkers.contains(where: { lower.contains($0) }) { return .zhHK }
        if twMarkers.contains(where: { lower.contains($0) }) { return .zhTW }
        if tradMarkers.filter({ sample.contains($0) }).count >= 2 {
            return targetLocale == .zhHK ? .zhHK : .zhTW
        }
        if sample.unicodeScalars.contains(where: { (0x4E00...0x9FFF).contains($0.value) }) {
            return .zhCN
        }

        if sample.contains("ß") || lower.contains("sehr geehrte") || lower.contains("mwst") || lower.contains("grüße") { return .deDE }
        if lower.contains("grüsse") || lower.contains("chf") || lower.contains("parkieren") { return .deCH }
        if lower.contains("courriel") || lower.contains("tps") || lower.contains("tvq") || lower.contains("fin de semaine") { return .frCA }
        if lower.contains("bonjour") || lower.contains("cordialement") || lower.contains("tva") { return .frFR }
        if lower.contains("computadora") || lower.contains("celular") || lower.contains("mxn") || lower.contains("ustedes") { return .esMX }
        if lower.contains("estimado") || lower.contains("ordenador") || lower.contains("vosotros") || lower.contains("saludos") { return .esES }

        let ukMarkers = ["colour", "favour", "authorise", "organise", "analyse", "cheque", "annual leave", "vat", "gbp", "postcode", "cancelled"]
        if ukMarkers.contains(where: { lower.contains($0) }) { return .enGB }
        return .enUS
    }

    private static func extractPrimaryDomain(from toField: String) -> String {
        guard let atIdx = toField.firstIndex(of: "@") else { return "" }
        let after = toField[toField.index(after: atIdx)...]
        return after.split(whereSeparator: { $0 == ">" || $0 == "," || $0.isWhitespace })
            .first.map(String.init)?.lowercased() ?? ""
    }

    // MARK: - Ambiguous Numeric Date Detector

    /// Finds ambiguous numeric dates such as `03/04/2027` or `04-05-27` where both components <= 12.
    public static func detectAmbiguousDates(
        in text: String,
        targetLocale: ComposeRegionalLocale,
        sourceLocale: ComposeRegionalLocale? = nil,
        uiLocale: String = "en"
    ) -> [AmbiguousDateAlert] {
        let pattern = #"(?<!\d)(\d{1,2})([/-])(\d{1,2})\2(\d{2,4})(?!\d)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return [] }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        let isZh = AppLanguage.from(code: uiLocale) == .zhHans

        var seen: Set<String> = []
        var alerts: [AmbiguousDateAlert] = []
        let resolvedSource = sourceLocale ?? detectSourceLocale(subject: "", body: text, targetLocale: targetLocale)

        for match in regex.matches(in: text, options: [], range: nsRange) {
            guard let fullRange = Range(match.range, in: text),
                  let r1 = Range(match.range(at: 1), in: text),
                  let r2 = Range(match.range(at: 3), in: text),
                  let rYear = Range(match.range(at: 4), in: text),
                  let first = Int(text[r1]),
                  let second = Int(text[r2]),
                  let rawYear = Int(text[rYear]) else { continue }

            guard first >= 1, first <= 12, second >= 1, second <= 12, first != second else { continue }
            let rawToken = String(text[fullRange])
            guard seen.insert(rawToken).inserted else { continue }

            let fullYear = rawYear < 100 ? (2000 + rawYear) : rawYear
            let usDesc = formatUnambiguousDate(month: first, day: second, year: fullYear, locale: .enUS)
            let intlDesc = formatUnambiguousDate(month: second, day: first, year: fullYear, locale: .enGB)

            let assumeUsSource = (resolvedSource == .enUS)
            let chosenMonth = assumeUsSource ? first : second
            let chosenDay = assumeUsSource ? second : first
            let rewritten = formatUnambiguousDate(month: chosenMonth, day: chosenDay, year: fullYear, locale: targetLocale)

            let rationale = isZh
                ? "数字日期「\(rawToken)」在美式 (月/日) 为 \(usDesc)，在英欧/国际 (日/月) 为 \(intlDesc)，建议改为无歧义写法「\(rewritten)」。"
                : "Numeric date '\(rawToken)' reads as \(usDesc) in US (MM/DD) vs \(intlDesc) in UK/EU (DD/MM). Use '\(rewritten)'."

            alerts.append(AmbiguousDateAlert(
                rawToken: rawToken,
                usInterpretation: usDesc,
                intlInterpretation: intlDesc,
                recommendedRewrite: rewritten,
                rationale: rationale
            ))
        }
        return alerts
    }

    public static func formatUnambiguousDate(
        month: Int,
        day: Int,
        year: Int,
        locale: ComposeRegionalLocale
    ) -> String {
        let enMonths = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
        let deMonths = ["Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember"]
        let esMonths = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]
        let frMonths = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"]
        let idx = max(0, min(11, month - 1))

        switch locale {
        case .zhCN, .zhTW, .zhHK, .jaJP: return "\(year)年\(month)月\(day)日"
        case .enUS: return "\(enMonths[idx]) \(day), \(year)"
        case .enGB: return "\(day) \(enMonths[idx]) \(year)"
        case .deDE, .deCH: return "\(day). \(deMonths[idx]) \(year)"
        case .esES, .esMX: return "\(day) de \(esMonths[idx]) de \(year)"
        case .frFR, .frCA: return "\(day) \(frMonths[idx]) \(year)"
        }
    }

    // MARK: - Curated Regional Transformation Rules

    private struct LexiconRule {
        let category: RegionalAdaptationCategory
        let from: String
        let to: String
        let reasonEn: String
        let reasonZh: String
        let wordBoundary: Bool
    }

    private static func pairRules(
        _ rows: [(RegionalAdaptationCategory, String, String, String, String, Bool)],
        reverse: Bool = false
    ) -> [LexiconRule] {
        rows.map { row in
            LexiconRule(
                category: row.0,
                from: reverse ? row.2 : row.1,
                to: reverse ? row.1 : row.2,
                reasonEn: row.3,
                reasonZh: row.4,
                wordBoundary: row.5
            )
        }
    }

    private static func curatedRules(from source: ComposeRegionalLocale, to target: ComposeRegionalLocale) -> [LexiconRule] {
        switch (source, target) {
        case (.zhCN, .zhTW), (.zhHK, .zhTW): return zhCNToHantRules(isHK: false)
        case (.zhCN, .zhHK): return zhCNToHantRules(isHK: true)
        case (.zhTW, .zhCN), (.zhHK, .zhCN): return zhHantToCNRules()
        case (.zhTW, .zhHK): return pairRules(twHkPairs, reverse: false)
        case (.zhHK, .zhTW): return pairRules(twHkPairs, reverse: true)
        case (.enUS, .enGB): return pairRules(enUsGbPairs, reverse: false)
        case (.enGB, .enUS): return pairRules(enUsGbPairs, reverse: true)
        case (.deDE, .deCH): return deDEToCHRules()
        case (.deCH, .deDE): return deCHToDERules()
        case (.esES, .esMX): return pairRules(esEsMxPairs, reverse: false)
        case (.esMX, .esES): return pairRules(esEsMxPairs, reverse: true)
        case (.frFR, .frCA): return pairRules(frFrCaPairs, reverse: false)
        case (.frCA, .frFR): return pairRules(frFrCaPairs, reverse: true)
        default:
            if target == .jaJP { return jaJPConventionRules() }
            if target == .deCH { return deDEToCHRules() }
            if target == .enGB { return pairRules(enUsGbPairs, reverse: false) }
            if target == .enUS { return pairRules(enUsGbPairs, reverse: true) }
            if target == .zhTW { return zhCNToHantRules(isHK: false) }
            if target == .zhHK { return zhCNToHantRules(isHK: true) }
            if target == .zhCN { return zhHantToCNRules() }
            return []
        }
    }

    private static let twHkPairs: [(RegionalAdaptationCategory, String, String, String, String, Bool)] = [
        (.vocabulary, "軟體", "軟件", "TW uses 軟體 whereas HK uses 軟件.", "台灣慣用「軟體」，香港慣用「軟件」。", false),
        (.vocabulary, "網路", "網絡", "TW uses 網路 whereas HK uses 網絡.", "台灣慣用「網路」，香港慣用「網絡」。", false),
        (.vocabulary, "計程車", "的士", "Regional term for taxi (TW 計程車 / HK 的士).", "地區交通詞彙（台灣「計程車」／香港「的士」）。", false),
        (.currencyTax, "營業稅", "利得稅", "Regional business tax term (TW 營業稅 / HK 利得稅).", "地區稅制術語（台灣「營業稅」／香港「利得稅」）。", false),
    ]

    private static func zhCNToHantRules(isHK: Bool) -> [LexiconRule] {
        let soft = isHK ? "軟件" : "軟體"
        let net = isHK ? "網絡" : "網路"
        let tax = isHK ? "利得稅" : "營業稅"
        return pairRules([
            (.vocabulary, "软件", soft, "Regional IT terminology adaptation.", "地區 IT 術語轉換（大陸「软件」→ 港台慣用「\(soft)」）。", false),
            (.vocabulary, "项目", "專案", "Use 專案 for business project in TW/HK.", "港台商務用語「项目」慣用「專案」。", false),
            (.vocabulary, "信息", "資訊", "Use 資訊 instead of 信息 in TW/HK.", "港台正式文書慣用「資訊」而非「信息」。", false),
            (.vocabulary, "质量", "品質", "Use 品質 in TW/HK business writing.", "港台商務書寫慣用「品質」對應「质量」。", false),
            (.vocabulary, "接口", "介面", "Technical term adaptation for API/interface.", "技術介面詞彙「接口」適配為「介面」。", false),
            (.vocabulary, "服务器", "伺服器", "Regional term for server.", "港台地區詞彙「服务器」慣用「伺服器」。", false),
            (.vocabulary, "优化", "最佳化", "Regional preference for optimize.", "港台技術與商務慣用「最佳化」。", false),
            (.vocabulary, "合同", "合約", "Use 合約 for commercial contract in TW/HK.", "港台商業契約慣用「合約」。", false),
            (.vocabulary, "网络", net, "Regional networking term.", "地區網路用語適配為「\(net)」。", false),
            (.vocabulary, "数据库", "資料庫", "Regional term for database.", "「数据库」適配為港台慣用「資料庫」。", false),
            (.vocabulary, "视频", "影片", "Regional term for video.", "「视频」適配為「影片」。", false),
            (.vocabulary, "账号", "帳號", "Traditional regional term for account.", "「账号」適配為「帳號」。", false),
            (.vocabulary, "支持", "支援", "Use 支援 for technical/customer support.", "技術或客戶服務場景慣用「支援」。", false),
            (.currencyTax, "增值税", tax, "Regional tax convention.", "地區稅制詞彙適配為「\(tax)」。", false),
            (.businessConvention, "贵司", "貴公司", "Formal company reference in TW/HK.", "港台商務信函慣用「貴公司」。", false),
            (.businessConvention, "顺颂商祺", "順頌商祺", "Traditional character honorific sign-off.", "轉換為繁體標準商務落款「順頌商祺」。", false),
        ])
    }

    private static func zhHantToCNRules() -> [LexiconRule] {
        pairRules([
            (.vocabulary, "軟體", "软件", "Mainland China IT term.", "中国大陆商务/技术惯用「软件」。", false),
            (.vocabulary, "軟件", "软件", "Simplified Chinese IT term.", "转换为简体标准「软件」。", false),
            (.vocabulary, "專案", "项目", "Mainland China business term for project.", "中国大陆商务惯用「项目」。", false),
            (.vocabulary, "資訊", "信息", "Mainland China term for information.", "中国大陆惯用「信息」。", false),
            (.vocabulary, "品質", "质量", "Mainland China term for quality.", "中国大陆商务及品控惯用「质量」。", false),
            (.vocabulary, "介面", "接口", "Mainland technical term for interface.", "中国大陆技术术语惯用「接口」。", false),
            (.vocabulary, "伺服器", "服务器", "Mainland term for server.", "中国大陆惯用「服务器」。", false),
            (.vocabulary, "最佳化", "优化", "Mainland term for optimization.", "中国大陆惯用「优化」。", false),
            (.vocabulary, "合約", "合同", "Mainland commercial term for contract.", "中国大陆法务与商务惯用「合同」。", false),
            (.vocabulary, "網路", "网络", "Mainland term for network.", "中国大陆惯用「网络」。", false),
            (.vocabulary, "網絡", "网络", "Simplified Chinese term for network.", "中国大陆惯用「网络」。", false),
            (.vocabulary, "資料庫", "数据库", "Mainland term for database.", "中国大陆惯用「数据库」。", false),
            (.currencyTax, "營業稅", "增值税", "Mainland tax convention.", "中国大陆对应「增值税」。", false),
            (.currencyTax, "利得稅", "增值税", "Mainland tax convention.", "中国大陆对应「增值税」。", false),
        ])
    }

    private static let enUsGbPairs: [(RegionalAdaptationCategory, String, String, String, String, Bool)] = [
        (.spelling, "authorize", "authorise", "US -ize vs UK -ise spelling.", "美式 -ize 与英式 -ise 拼写差异（authorize / authorise）。", true),
        (.spelling, "organize", "organise", "US -ize vs UK -ise spelling.", "美式 -ize 与英式 -ise 拼写差异（organize / organise）。", true),
        (.spelling, "finalize", "finalise", "US -ize vs UK -ise spelling.", "美式 -ize 与英式 -ise 拼写差异（finalize / finalise）。", true),
        (.spelling, "prioritize", "prioritise", "US -ize vs UK -ise spelling.", "美式 -ize 与英式 -ise 拼写差异（prioritize / prioritise）。", true),
        (.spelling, "optimize", "optimise", "US -ize vs UK -ise spelling.", "美式 -ize 与英式 -ise 拼写差异（optimize / optimise）。", true),
        (.spelling, "analyze", "analyse", "US -yze vs UK -yse spelling.", "美式 analyze 与英式 analyse 拼写差异。", true),
        (.spelling, "color", "colour", "US -or vs UK -our spelling.", "美式 -or 与英式 -our 拼写差异（color / colour）。", true),
        (.spelling, "favor", "favour", "US -or vs UK -our spelling.", "美式 -or 与英式 -our 拼写差异（favor / favour）。", true),
        (.spelling, "center", "centre", "US -er vs UK -re spelling.", "美式 -er 与英式 -re 拼写差异（center / centre）。", true),
        (.spelling, "canceled", "cancelled", "US single 'l' vs UK doubled 'll'.", "美式单写 l（canceled）与英式双写 ll（cancelled）。", true),
        (.spelling, "program", "programme", "UK uses 'programme' for initiatives/agendas.", "英式计划/议程常用 programme（软件代码保留 program）。", true),
        (.vocabulary, "vacation", "annual leave", "US 'vacation' vs UK 'annual leave'.", "美国职场常用 vacation，英国惯用 annual leave。", true),
        (.vocabulary, "check", "cheque", "US 'check' vs UK 'cheque' for payment.", "支票付款拼写差异（US check / UK cheque）。", true),
        (.vocabulary, "cell phone", "mobile phone", "US 'cell phone' vs UK 'mobile phone'.", "地区设备用词差异（cell phone / mobile phone）。", true),
        (.vocabulary, "zip code", "postcode", "US 'ZIP code' vs UK 'postcode'.", "邮政编码用词差异（ZIP code / postcode）。", true),
        (.currencyTax, "sales tax", "VAT", "US 'sales tax' vs UK 'VAT'.", "间接税制差异（美国 sales tax / 英国 VAT）。", true),
        (.units, "miles", "kilometres", "US imperial miles vs UK/EU metric kilometres.", "距离单位差异（英里 miles / 公里 kilometres）。", true),
    ]

    private static func deDEToCHRules() -> [LexiconRule] {
        pairRules([
            (.spelling, "Grüße", "Grüsse", "Swiss German omits 'ß' and uses 'ss'.", "瑞士德语不使用「ß」，统一改写为「ss」（Grüsse）。", false),
            (.spelling, "Straße", "Strasse", "Swiss orthography uses 'ss' instead of 'ß'.", "瑞士正字法用 ss 替代 ß（Strasse）。", false),
            (.spelling, "groß", "gross", "Swiss orthography replaces 'ß' with 'ss'.", "瑞士德语拼写「gross」。", false),
            (.spelling, "außerdem", "ausserdem", "Swiss orthography replaces 'ß' with 'ss'.", "瑞士德语拼写「ausserdem」。", false),
            (.spelling, "schließen", "schliessen", "Swiss orthography replaces 'ß' with 'ss'.", "瑞士德语拼写「schliessen」。", false),
            (.spelling, "Maßnahme", "Massnahme", "Swiss orthography replaces 'ß' with 'ss'.", "瑞士德语拼写「Massnahme」。", false),
            (.spelling, "weiß", "weiss", "Swiss orthography replaces 'ß' with 'ss'.", "瑞士德语拼写「weiss」。", false),
            (.spelling, "ß", "ss", "Swiss standard German never uses Eszett (ß).", "瑞士标准德语规范：将剩余「ß」全部替换为「ss」。", false),
        ])
    }

    private static func deCHToDERules() -> [LexiconRule] {
        pairRules([
            (.spelling, "Grüsse", "Grüße", "Germany/Austria orthography uses 'ß'.", "德国/奥地利德语在长元音后使用「ß」（Grüße）。", false),
            (.spelling, "Strasse", "Straße", "Germany/Austria spelling uses 'ß'.", "德国标准拼写「Straße」。", false),
            (.spelling, "ausserdem", "außerdem", "Germany/Austria spelling uses 'ß'.", "德国标准拼写「außerdem」。", false),
            (.spelling, "schliessen", "schließen", "Germany/Austria spelling uses 'ß'.", "德国标准拼写「schließen」。", false),
            (.vocabulary, "Parkieren", "Parken", "DE/AT prefers 'Parken' over Swiss 'Parkieren'.", "德国惯用「Parken」而非瑞士「Parkieren」。", true),
        ])
    }

    private static let esEsMxPairs: [(RegionalAdaptationCategory, String, String, String, String, Bool)] = [
        (.vocabulary, "ordenador", "computadora", "Spain 'ordenador' vs LATAM 'computadora'.", "西班牙（ordenador）与拉美/墨西哥（computadora）差异。", true),
        (.vocabulary, "móvil", "celular", "Spain 'móvil' vs LATAM 'celular'.", "西班牙（móvil）与拉美（celular）差异。", true),
        (.businessConvention, "vosotros", "ustedes", "Spain 'vosotros' vs LATAM 'ustedes'.", "复数称谓差异（西班牙 vosotros / 拉美 ustedes）。", true),
        (.vocabulary, "vale", "de acuerdo", "Spain colloquial 'vale' vs LATAM 'de acuerdo'.", "确认用语差异（vale / de acuerdo）。", true),
    ]

    private static let frFrCaPairs: [(RegionalAdaptationCategory, String, String, String, String, Bool)] = [
        (.vocabulary, "e-mail", "courriel", "France 'e-mail' vs Québec OQLF 'courriel'.", "法国（e-mail）与加拿大魁北克（courriel）规范差异。", true),
        (.vocabulary, "week-end", "fin de semaine", "France 'week-end' vs Québec 'fin de semaine'.", "法国（week-end）与魁北克（fin de semaine）差异。", true),
        (.currencyTax, "TVA", "TPS/TVQ", "France 'TVA' vs Québec 'TPS/TVQ'.", "税制差异（法国 TVA / 魁北克 TPS/TVQ）。", true),
    ]

    private static func jaJPConventionRules() -> [LexiconRule] {
        pairRules([
            (.currencyTax, "VAT", "消費税", "Japanese domestic invoicing uses 消費税.", "日本商务报价与发票惯用「消費税（税込／税抜）」。", true),
            (.businessConvention, "よろしく", "よろしくお願い申し上げます", "Formal Japanese closing convention.", "正式商务往来需使用敬语收尾「よろしくお願い申し上げます」。", false),
        ])
    }

    // MARK: - Deterministic Localizer & Offline / Demo Engine

    public static func buildDeterministicLocalize(
        subject: String,
        body: String,
        sourceLocale: ComposeRegionalLocale? = nil,
        targetLocale: ComposeRegionalLocale,
        glossaryTerms: [TranslationGlossaryEntry] = [],
        uiLocale: String = "en",
        isDemoFallback: Bool = true
    ) -> ComposeRegionalLocalizerReport {
        let isZh = AppLanguage.from(code: uiLocale) == .zhHans
        let resolvedSource = sourceLocale ?? detectSourceLocale(subject: subject, body: body, targetLocale: targetLocale)
        let lockedPreserveSet = Set(
            glossaryTerms
                .filter { $0.isEnabled && $0.effectivePreserveOriginal }
                .map { $0.source.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        )

        var outSubject = subject
        var outBody = body
        var adaptations: [RegionalAdaptationItem] = []

        let combined = "\(subject)\n\(body)"
        let dateAlerts = detectAmbiguousDates(in: combined, targetLocale: targetLocale, sourceLocale: resolvedSource, uiLocale: uiLocale)
        for alert in dateAlerts {
            outSubject = outSubject.replacingOccurrences(of: alert.rawToken, with: alert.recommendedRewrite)
            outBody = outBody.replacingOccurrences(of: alert.rawToken, with: alert.recommendedRewrite)
            adaptations.append(RegionalAdaptationItem(
                id: "date:\(alert.rawToken)",
                category: .dateTime,
                originalText: alert.rawToken,
                localizedText: alert.recommendedRewrite,
                explanation: alert.rationale,
                isEnabled: true
            ))
        }

        let rules = curatedRules(from: resolvedSource, to: targetLocale)
        for (idx, rule) in rules.enumerated() {
            if lockedPreserveSet.contains(rule.from.lowercased()) { continue }
            let foundInSubj = containsMatch(rule.from, in: outSubject, wordBoundary: rule.wordBoundary)
            let foundInBody = containsMatch(rule.from, in: outBody, wordBoundary: rule.wordBoundary)
            guard foundInSubj || foundInBody else { continue }

            outSubject = replaceMatch(rule.from, with: rule.to, in: outSubject, wordBoundary: rule.wordBoundary)
            outBody = replaceMatch(rule.from, with: rule.to, in: outBody, wordBoundary: rule.wordBoundary)

            adaptations.append(RegionalAdaptationItem(
                id: "rule:\(idx):\(rule.from)",
                category: rule.category,
                originalText: rule.from,
                localizedText: rule.to,
                explanation: isZh ? rule.reasonZh : rule.reasonEn,
                isEnabled: true
            ))
        }

        let factGuard = verifyFactGuard(sourceText: combined, localizedText: "\(outSubject)\n\(outBody)", glossaryTerms: glossaryTerms)
        let summaryNote: String = if adaptations.isEmpty {
            isZh
                ? "当前草稿未检测到需要替换的「\(resolvedSource.regionBadge) → \(targetLocale.regionBadge)」硬性词汇差异。"
                : "No hard regional lexical or date conflicts found for \(resolvedSource.regionBadge) → \(targetLocale.regionBadge)."
        } else {
            isZh
                ? "已识别 \(adaptations.count) 处地区适配项（\(resolvedSource.nativeDisplayName) → \(targetLocale.nativeDisplayName)）。"
                : "Detected \(adaptations.count) regional adaptation(s) (\(resolvedSource.nativeDisplayName) → \(targetLocale.nativeDisplayName))."
        }

        return ComposeRegionalLocalizerReport(
            sourceLocale: resolvedSource,
            targetLocale: targetLocale,
            localizedSubject: outSubject,
            localizedBody: outBody,
            summaryNote: summaryNote,
            adaptations: adaptations,
            ambiguousDateAlerts: dateAlerts,
            factGuard: factGuard,
            usedAi: false,
            isDemoFallback: isDemoFallback,
            usedLocalAi: false,
            endpointHost: isDemoFallback ? "Demo" : "Offline",
            modelName: nil,
            latencyMs: 35
        )
    }

    private static func containsMatch(_ needle: String, in text: String, wordBoundary: Bool) -> Bool {
        guard !needle.isEmpty, !text.isEmpty else { return false }
        if !wordBoundary { return text.contains(needle) }
        let escaped = NSRegularExpression.escapedPattern(for: needle)
        guard let regex = try? NSRegularExpression(pattern: "\\b\(escaped)\\b", options: [.caseInsensitive]) else {
            return text.localizedCaseInsensitiveContains(needle)
        }
        return regex.firstMatch(in: text, options: [], range: NSRange(text.startIndex..<text.endIndex, in: text)) != nil
    }

    private static func replaceMatch(_ needle: String, with replacement: String, in text: String, wordBoundary: Bool) -> String {
        guard !needle.isEmpty, !text.isEmpty else { return text }
        if !wordBoundary { return text.replacingOccurrences(of: needle, with: replacement) }
        let escaped = NSRegularExpression.escapedPattern(for: needle)
        guard let regex = try? NSRegularExpression(pattern: "\\b\(escaped)\\b", options: [.caseInsensitive]) else {
            return text.replacingOccurrences(of: needle, with: replacement)
        }
        let matches = regex.matches(in: text, options: [], range: NSRange(text.startIndex..<text.endIndex, in: text))
        guard !matches.isEmpty else { return text }
        var result = text
        for match in matches.reversed() {
            guard let range = Range(match.range, in: result) else { continue }
            let matchedSlice = String(result[range])
            result.replaceSubrange(range, with: preserveLeadingCase(from: matchedSlice, template: replacement))
        }
        return result
    }

    private static func preserveLeadingCase(from original: String, template: String) -> String {
        guard let firstOrig = original.first, let firstTpl = template.first else { return template }
        if original == original.uppercased() && original.count > 1 { return template.uppercased() }
        if firstOrig.isUppercase && firstTpl.isLowercase { return String(firstTpl).uppercased() + template.dropFirst() }
        return template
    }

    // MARK: - Selective Application

    /// Builds the final subject and body reflecting only adaptations with `isEnabled == true`.
    public static func composeSelectedOutput(
        originalSubject: String,
        originalBody: String,
        report: ComposeRegionalLocalizerReport
    ) -> (subject: String, body: String) {
        if report.adaptations.isEmpty || report.adaptations.allSatisfy(\.isEnabled) {
            return (report.localizedSubject, report.localizedBody)
        }
        var subj = originalSubject
        var body = originalBody
        for item in report.adaptations where item.isEnabled {
            let orig = item.originalText.trimmingCharacters(in: .whitespacesAndNewlines)
            let loc = item.localizedText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !orig.isEmpty, orig != loc else { continue }
            let isAsciiWord = orig.allSatisfy { $0.isASCII && ($0.isLetter || $0 == " ") }
            subj = replaceMatch(orig, with: loc, in: subj, wordBoundary: isAsciiWord)
            body = replaceMatch(orig, with: loc, in: body, wordBoundary: isAsciiWord)
        }
        return (subj, body)
    }

    // MARK: - Fact-Guard Verification

    /// Verifies that critical numbers, currency figures, URLs, emails, and locked glossary terms survive localization.
    public static func verifyFactGuard(
        sourceText: String,
        localizedText: String,
        glossaryTerms: [TranslationGlossaryEntry]
    ) -> RegionalFactGuardReport {
        let lowTarget = localizedText.lowercased()
        let compactTarget = lowTarget.replacingOccurrences(of: ",", with: "")
        var items: [RegionalFactGuardItem] = []
        var missing: [String] = []
        var seen: Set<String> = []

        func checkToken(_ token: String, kind: String) {
            let key = token.lowercased()
            guard !key.isEmpty, seen.insert(key).inserted else { return }
            let preserved = lowTarget.contains(key) || compactTarget.contains(key.replacingOccurrences(of: ",", with: ""))
            items.append(RegionalFactGuardItem(token: token, kind: kind, preserved: preserved))
            if !preserved { missing.append(token) }
        }

        let patterns: [(String, String)] = [
            (#"https?://[^\s<>()]+"#, "url_email"),
            (#"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#, "url_email"),
            (#"[$€£¥]\s?\d[\d,]*(?:\.\d+)?"#, "currency"),
            (#"\b\d+(?:\.\d+)?%"#, "number"),
            (#"(?<!\d)\d[\d,]*(?:\.\d+)?(?!\d)"#, "number"),
        ]
        let nsRange = NSRange(sourceText.startIndex..<sourceText.endIndex, in: sourceText)
        for (pattern, kind) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { continue }
            for match in regex.matches(in: sourceText, options: [], range: nsRange) {
                guard let range = Range(match.range, in: sourceText) else { continue }
                let token = String(sourceText[range]).trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?"))
                if kind == "number", token.hasPrefix("0"), token.count == 2, let intVal = Int(token) {
                    let key = token.lowercased()
                    guard seen.insert(key).inserted else { continue }
                    let ok = lowTarget.contains(key) || lowTarget.contains(String(intVal))
                    items.append(RegionalFactGuardItem(token: token, kind: kind, preserved: ok))
                    if !ok { missing.append(token) }
                } else {
                    checkToken(token, kind: kind)
                }
            }
        }

        for entry in glossaryTerms where entry.isEnabled {
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty, sourceText.localizedCaseInsensitiveContains(src) else { continue }
            let expected = entry.effectivePreserveOriginal ? src : entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            checkToken(expected, kind: "glossary")
        }

        return RegionalFactGuardReport(
            preservedCount: items.count - missing.count,
            totalCount: items.count,
            missingTokens: missing,
            items: items
        )
    }

    // MARK: - AI Prompt Builder & Tolerant JSON Parser

    public static func buildPrompt(
        subject: String,
        body: String,
        sourceLocale: ComposeRegionalLocale,
        targetLocale: ComposeRegionalLocale,
        glossaryTerms: [TranslationGlossaryEntry],
        ambiguousDates: [AmbiguousDateAlert],
        uiLocale: String
    ) -> (system: String, prompt: String) {
        let explainLang = AppLanguage.from(code: uiLocale) == .zhHans ? "Simplified Chinese (zh-Hans)" : "English"
        let glossaryLines = glossaryTerms.filter(\.isEnabled).prefix(20).map { entry -> String in
            let target = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            return (entry.effectivePreserveOriginal || target.isEmpty) ? "- Keep verbatim: \(entry.source)" : "- \(entry.source) => \(target)"
        }.joined(separator: "\n")

        let dateLines = ambiguousDates.map {
            "- \($0.rawToken) -> recommended: \($0.recommendedRewrite) (US: \($0.usInterpretation) vs Intl: \($0.intlInterpretation))"
        }.joined(separator: "\n")

        let system = """
        You are a senior cross-regional email localization specialist.
        Adapt the email from \(sourceLocale.nativeDisplayName) to \(targetLocale.nativeDisplayName) (\(targetLocale.rawValue)).
        Target conventions: Date: \(targetLocale.dateConventionHint); Currency/Tax: \(targetLocale.currencyTaxHint).
        Respond strictly with a single valid JSON object (no markdown fences, no extra prose).
        Write `summary_note` and each `reason` in \(explainLang).
        Preserve every number, monetary amount, percentage, URL, email, and locked glossary term verbatim.
        """

        let prompt = """
        Source Regional Locale: \(sourceLocale.rawValue)
        Target Regional Locale: \(targetLocale.rawValue)
        \(glossaryLines.isEmpty ? "" : "\nLocked Glossary Terms:\n\(glossaryLines)\n")
        \(dateLines.isEmpty ? "" : "\nAmbiguous Dates Detected:\n\(dateLines)\n")
        Original Subject: \(subject)
        Original Body (signature stripped):
        \"\"\"
        \(body)
        \"\"\"

        Return JSON with keys:
        - "localized_subject": string
        - "localized_body": string
        - "summary_note": string
        - "adaptations": array of objects with "category" (one of "vocabulary", "date_time", "currency_tax", "spelling", "business_convention", "units"), "original", "localized", "reason"
        - "date_disambiguations": array of objects with "raw", "rewritten", "reason"
        """
        return (system, prompt)
    }

    public static func parseResponse(
        _ raw: String,
        originalSubject: String,
        originalBody: String,
        sourceLocale: ComposeRegionalLocale,
        targetLocale: ComposeRegionalLocale,
        glossaryTerms: [TranslationGlossaryEntry],
        usedAi: Bool,
        usedLocalAi: Bool,
        endpointHost: String,
        modelName: String?,
        latencyMs: Int?,
        uiLocale: String = "en"
    ) -> ComposeRegionalLocalizerReport? {
        struct RawAdaptation: Decodable { let category, original, localized, reason: String? }
        struct RawDateDisambig: Decodable { let raw, rewritten, reason: String? }
        struct RawResponse: Decodable {
            let localized_subject, localized_body, summary_note: String?
            let adaptations: [RawAdaptation]?
            let date_disambiguations: [RawDateDisambig]?
        }

        guard let jsonStr = unwrapJson(from: raw),
              let data = jsonStr.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(RawResponse.self, from: data) else { return nil }

        let localizedSubject = nonEmpty(decoded.localized_subject, fallback: originalSubject)
        let localizedBody = nonEmpty(decoded.localized_body, fallback: originalBody)
        let baselineDates = detectAmbiguousDates(in: "\(originalSubject)\n\(originalBody)", targetLocale: targetLocale, sourceLocale: sourceLocale, uiLocale: uiLocale)

        var alertsByRaw: [String: AmbiguousDateAlert] = Dictionary(uniqueKeysWithValues: baselineDates.map { ($0.rawToken, $0) })
        for item in decoded.date_disambiguations ?? [] {
            let rawTok = (item.raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let rew = (item.rewritten ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawTok.isEmpty, !rew.isEmpty, let existing = alertsByRaw[rawTok] else { continue }
            alertsByRaw[rawTok] = AmbiguousDateAlert(
                rawToken: rawTok,
                usInterpretation: existing.usInterpretation,
                intlInterpretation: existing.intlInterpretation,
                recommendedRewrite: rew,
                rationale: nonEmpty(item.reason, fallback: existing.rationale)
            )
        }
        let orderedAlerts = baselineDates.compactMap { alertsByRaw[$0.rawToken] }

        var adaptations: [RegionalAdaptationItem] = []
        for (idx, item) in (decoded.adaptations ?? []).enumerated() {
            let orig = (item.original ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let loc = (item.localized ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !orig.isEmpty, !loc.isEmpty, orig != loc else { continue }
            adaptations.append(RegionalAdaptationItem(
                id: "ai:\(idx):\(orig)",
                category: RegionalAdaptationCategory.parse(item.category),
                originalText: orig,
                localizedText: loc,
                explanation: (item.reason ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                isEnabled: true
            ))
        }

        let factGuard = verifyFactGuard(
            sourceText: "\(originalSubject)\n\(originalBody)",
            localizedText: "\(localizedSubject)\n\(localizedBody)",
            glossaryTerms: glossaryTerms
        )

        return ComposeRegionalLocalizerReport(
            sourceLocale: sourceLocale,
            targetLocale: targetLocale,
            localizedSubject: localizedSubject,
            localizedBody: localizedBody,
            summaryNote: (decoded.summary_note ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            adaptations: adaptations,
            ambiguousDateAlerts: orderedAlerts,
            factGuard: factGuard,
            usedAi: usedAi,
            isDemoFallback: false,
            usedLocalAi: usedLocalAi,
            endpointHost: endpointHost,
            modelName: modelName,
            latencyMs: latencyMs
        )
    }

    private static func nonEmpty(_ value: String?, fallback: String) -> String {
        let trimmed = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : trimmed
    }

    private static func unwrapJson(from rawText: String) -> String? {
        var trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("```") {
            if let nl = trimmed.firstIndex(of: "\n") { trimmed = String(trimmed[trimmed.index(after: nl)...]) }
            if trimmed.hasSuffix("```") { trimmed = String(trimmed.dropLast(3)) }
            trimmed = trimmed.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        struct Wrapper: Decodable { let translated_body: String? }
        if let data = trimmed.data(using: .utf8),
           let wrapped = try? JSONDecoder().decode(Wrapper.self, from: data),
           let inner = wrapped.translated_body,
           let extracted = firstJsonObject(in: inner) {
            return extracted
        }
        return firstJsonObject(in: trimmed)
    }

    private static func firstJsonObject(in text: String) -> String? {
        guard let start = text.firstIndex(of: "{") else { return nil }
        var depth = 0, inString = false, escaped = false, idx = start
        while idx < text.endIndex {
            let ch = text[idx]
            if inString {
                if escaped { escaped = false }
                else if ch == "\\" { escaped = true }
                else if ch == "\"" { inString = false }
            } else {
                if ch == "\"" { inString = true }
                else if ch == "{" { depth += 1 }
                else if ch == "}" { depth -= 1; if depth == 0 { return String(text[start...idx]) } }
            }
            idx = text.index(after: idx)
        }
        return nil
    }

    // MARK: - Demo Sample Drafts

    public static func sampleDemoDraft(
        targetLocale: ComposeRegionalLocale,
        localeCode: String = "en"
    ) -> (to: String, subject: String, body: String) {
        let _ = localeCode
        switch targetLocale {
        case .zhTW, .zhHK:
            let to = targetLocale == .zhTW ? "林志遠 <lin@formosa-tech.tw>" : "陳志偉 <chan@harbour-ai.hk>"
            return (to, "关于云端软件项目质量优化与服务器接口联调（03/04/2027 交付）", "您好，\n\n附件为贵司软件项目的最新接口文档与数据库优化方案，总额 $48,500（不含增值税），请于 03/04/2027 前确认合约与账号权限。如有网络或视频测试问题，我们的技术支持团队会第一时间协助。")
        case .zhCN:
            return ("陈明远 <mingyuan@huaxin-cloud.cn>", "關於雲端軟體專案品質最佳化與伺服器介面聯調（03/04/2027 交付）", "您好，\n\n附件為貴公司軟體專案的最新介面文件與資料庫最佳化方案，總額 $48,500（不含營業稅），請於 03/04/2027 前確認合約。")
        case .enGB:
            return ("Eleanor Vance <e.vance@thamescapital.co.uk>", "Q2 Program Rollout & Color Spec (Deadline 03/04/2027)", "Dear Eleanor,\n\nWe will finalize the program schedule and authorize the $48,500 payment (excluding sales tax) by 03/04/2027. Please check the center color spec before your vacation, and confirm your zip code for the hardware dispatch (12 miles radius).")
        case .enUS:
            return ("Jordan Vance <j.vance@apexventures.com>", "Q2 Programme Rollout & Colour Spec (Deadline 04/03/2027)", "Dear Jordan,\n\nWe will finalise the programme schedule and authorise the $48,500 cheque (excluding VAT) by 04/03/2027. Please review the centre colour spec before your annual leave and confirm your postcode.")
        case .deCH:
            return ("Lukas Meier <l.meier@helvetia-labs.ch>", "Abschluss Q2-Vertrag bis 03/04/2027 ($48,500)", "Guten Tag Herr Meier,\n\nwir schließen die Maßnahme bis zum 03/04/2027 ab. Außerdem senden wir die Unterlagen an unsere Straße in Zürich.\n\nFreundliche Grüße")
        case .deDE:
            return ("Dr. Hans Müller <h.mueller@alpenwerk.de>", "Abschluss Q2-Vertrag bis 04/03/2027 ($48,500)", "Guten Tag Herr Müller,\n\nwir schliessen die Unterlagen bis zum 04/03/2027 ab. Ausserdem finden Sie die Strasse im Anhang. Parkieren ist vor Ort möglich.\n\nFreundliche Grüsse")
        case .esMX:
            return ("Sofía Hernández <sofia@norte-digital.mx>", "Entrega de proyecto y equipo (03/04/2027)", "Estimada Sofía,\n\nVale, enviaremos el ordenador y el móvil antes del 03/04/2027. Por favor avisen si vosotros necesitan otro ajuste ($48,500).")
        case .esES:
            return ("Carlos Mendoza <c.mendoza@iberia-sys.es>", "Entrega de proyecto y equipo (04/03/2027)", "Estimado Carlos,\n\nEnviaremos la computadora y el celular antes del 04/03/2027 ($48,500).")
        case .frCA:
            return ("Marc Bouchard <m.bouchard@saintlaurent.ca>", "Validation du contrat Q2 (03/04/2027)", "Bonjour Marc,\n\nMerci de confirmer votre e-mail avant la fin du week-end (03/04/2027). Le montant de $48,500 n'inclut pas la TVA.")
        case .frFR:
            return ("Claire Laurent <c.laurent@lumiere-group.fr>", "Validation du contrat Q2 (04/03/2027)", "Bonjour Claire,\n\nMerci de répondre à ce courriel avant la fin de semaine (04/03/2027). Le montant de 48,500 € exclut la TPS/TVQ.")
        case .jaJP:
            return ("Tanaka Kenji <k.tanaka@kuroda-tech.co.jp>", "Q2エンタープライズ契約更新のご案内（03/04/2027 締切）", "田中様\n\n年間利用料 $48,500（VAT別）の見積書をお送りします。03/04/2027 までにご確認のほどよろしく。")
        }
    }
}
