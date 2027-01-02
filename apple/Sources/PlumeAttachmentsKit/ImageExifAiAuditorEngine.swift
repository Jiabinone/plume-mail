import Foundation
import PlumeModels

/// Pure-Swift, `Sendable` engine for zero-pixel-leak EXIF/GPS/IPTC/XMP privacy auditing,
/// `[SEG N]` bilingual tag translation, 6-hour SQLite KV caching, Fact-Guard-verified
/// cross-language clearance memos, and deterministic `--demo` / offline synthesis.
public enum ImageExifAiAuditorEngine: Sendable {
    public static let cacheTtlSeconds: TimeInterval = 6 * 3600

    public struct TranslatableTagSpec: Sendable, Equatable {
        public let id: String, rawKey: String, label: String
        public let category: ImageMetadataCategory
        public let value: String
        public let isSensitive: Bool

        public init(id: String, rawKey: String, label: String, category: ImageMetadataCategory, value: String, isSensitive: Bool) {
            self.id = id; self.rawKey = rawKey; self.label = label
            self.category = category; self.value = value; self.isSensitive = isSensitive
        }
    }

    private struct CacheEnvelope<Payload: Codable>: Codable {
        let cachedAt: Date
        let payload: Payload
    }

    // MARK: - FNV-1a Fingerprinting & 6-Hour Cache Codecs

    public static func contentFingerprint(report: ImageMetadataInspectionReport, scrubResult: ImageMetadataScrubResult? = nil) -> String {
        var parts: [String] = [
            report.filename, report.formatIdentifier, String(report.pixelWidth),
            String(report.pixelHeight), String(report.byteSize), String(report.sensitiveCount),
            String(report.xmpTagCount), report.gpsDecimalSummary ?? "no-gps",
        ]
        for entry in report.entries { parts.append("\(entry.category.rawValue)|\(entry.rawKey)=\(entry.value)") }
        if let s = scrubResult {
            parts.append("scrub:\(s.suggestedFilename):\(s.removedTagCount):\(s.after.sensitiveCount):\(s.after.riskLevel.rawValue)")
        }
        return String(format: "%016llx", fnv1a64(parts.joined(separator: "\u{1F}")))
    }

    public static func auditCacheKey(report: ImageMetadataInspectionReport, scrubResult: ImageMetadataScrubResult? = nil, targetLanguage: TranslationTargetLanguage) -> String {
        "image_exif_ai_audit:\(contentFingerprint(report: report, scrubResult: scrubResult)):\(targetLanguage.rawValue)"
    }

    public static func bilingualTagsCacheKey(report: ImageMetadataInspectionReport, targetLanguage: TranslationTargetLanguage, glossaryFingerprint: String = "none") -> String {
        "image_exif_ai_tags:\(contentFingerprint(report: report)):\(targetLanguage.rawValue):\(glossaryFingerprint)"
    }

    public static func encodeAuditCache(_ report: ImageExifAiAuditReport, now: Date = Date()) -> String? {
        encodeEnvelope(report, now: now)
    }

    public static func decodeAuditCache(_ json: String, now: Date = Date()) -> ImageExifAiAuditReport? {
        guard var report: ImageExifAiAuditReport = decodeEnvelope(json, now: now) else { return nil }
        report.fromCache = true
        return report
    }

    public static func encodeBilingualTagsCache(_ result: ImageExifBilingualTagResult, now: Date = Date()) -> String? {
        encodeEnvelope(result, now: now)
    }

    public static func decodeBilingualTagsCache(_ json: String, now: Date = Date()) -> ImageExifBilingualTagResult? {
        guard var result: ImageExifBilingualTagResult = decodeEnvelope(json, now: now) else { return nil }
        result.fromCache = true
        return result
    }

    private static func encodeEnvelope<P: Codable>(_ payload: P, now: Date) -> String? {
        (try? JSONEncoder().encode(CacheEnvelope(cachedAt: now, payload: payload))).flatMap { String(data: $0, encoding: .utf8) }
    }

    private static func decodeEnvelope<P: Codable>(_ json: String, now: Date) -> P? {
        guard let data = json.data(using: .utf8),
              let env = try? JSONDecoder().decode(CacheEnvelope<P>.self, from: data),
              now.timeIntervalSince(env.cachedAt) <= cacheTtlSeconds else { return nil }
        return env.payload
    }

    private static func fnv1a64(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 { hash ^= UInt64(byte); hash = hash &* 0x00000100000001b3 }
        return hash
    }

    // MARK: - Privacy-Safe Metadata Serialization & Audit Prompt

    /// Serializes only structured metadata text (never image pixels) and masks exact sub-meter GPS digits.
    public static func serializeMetadataSummary(report: ImageMetadataInspectionReport, scrubResult: ImageMetadataScrubResult? = nil) -> String {
        let active = scrubResult?.after ?? report
        let gpsState: String = if let rawGps = active.gpsDecimalSummary {
            "PRESENT (redacted precision: \(redactGpsCoordinates(rawGps)); ~11m street-level fix)"
        } else if active.entries.contains(where: { $0.category == .locationGps }) {
            "PRESENT (altitude/timestamp/bearing)"
        } else {
            "NONE"
        }

        let entryLines = active.entries.map { entry -> String in
            let safeValue: String = if entry.rawKey == "GPS.Latitude/Longitude" {
                redactGpsCoordinates(entry.value)
            } else if entry.rawKey.contains("Serial") {
                maskSerialToken(entry.value)
            } else {
                entry.value
            }
            return "- [\(entry.category.rawValue)] \(entry.rawKey) (\(entry.key), sensitive=\(entry.isSensitive)): \(safeValue)"
        }.joined(separator: "\n")

        let scrubLine = scrubResult.map {
            "ScrubApplied=true; outputFile=\($0.suggestedFilename); removedTags=\($0.removedTagCount); remainingSensitive=\($0.after.sensitiveCount)"
        } ?? "ScrubApplied=false"

        return """
        File: "\(active.filename)" (\(active.formatDisplayName), \(active.dimensionsSummary), \(active.byteSize) bytes)
        GPS: \(gpsState) | RiskLevel: \(active.riskLevel.rawValue) | SensitiveTags: \(active.sensitiveCount) | XmpTags: \(active.xmpTagCount)
        \(scrubLine)
        ExtractedTags:
        \(entryLines.isEmpty ? "(none)" : entryLines)
        """
    }

    public static func buildAuditPrompt(
        report: ImageMetadataInspectionReport, scrubResult: ImageMetadataScrubResult?,
        targetLanguage: TranslationTargetLanguage, glossaryEntries: [TranslationGlossaryEntry] = []
    ) -> String {
        let summary = serializeMetadataSummary(report: report, scrubResult: scrubResult)
        let glossaryNote = glossaryRulesBlock(glossaryEntries)
        return """
        You are an image EXIF & OPSEC privacy auditor. Analyze ONLY the structured metadata below (no image pixels exist).
        Write all prose in \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)).
        Return ONLY valid JSON (no markdown fences) matching:
        {"riskScore":0,"verdict":"clear_to_share|scrub_before_external_share|high_risk_hold","executiveSummary":"2-3 concise sentences explaining geolocation, device serial, and attribution risks","findings":[{"kind":"geolocation_gps|device_fingerprint|editing_trail|iptc_xmp_text|timestamp_timezone","severity":"low|medium|high","title":"short title","explanation":"concrete real-world privacy/OPSEC impact","evidenceKeys":["GPS.Latitude/Longitude"],"remediationHint":"action"}],"recommendedPreset":{"stripGps":true,"stripCameraAndLens":true,"stripCaptureTimeAndSoftware":true,"stripIptcAndXmp":true,"rationale":"short rationale"}}
        \(glossaryNote)
        Metadata Summary:
        \(summary)
        """
    }

    public static func parseAuditReport(
        raw: String, report: ImageMetadataInspectionReport, scrubResult: ImageMetadataScrubResult?,
        targetLanguage: TranslationTargetLanguage, latencyMs: Int = 0
    ) -> ImageExifAiAuditReport {
        let fallback = heuristicAuditReport(report: report, scrubResult: scrubResult, targetLanguage: targetLanguage, latencyMs: latencyMs)
        guard let jsonStr = extractFirstJsonObject(from: raw),
              let data = jsonStr.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return fallback }

        let summary = firstNonEmpty(obj["executiveSummary"] as? String, obj["executive_summary"] as? String) ?? ""
        guard !summary.isEmpty else { return fallback }

        let score = (obj["riskScore"] as? Int) ?? (obj["risk_score"] as? Int) ?? fallback.riskScore
        let verdict = mapVerdict(firstNonEmpty(obj["verdict"] as? String) ?? "") ?? fallback.verdict

        var findings: [ImageExifLeakFinding] = []
        if let rawFindings = obj["findings"] as? [[String: Any]] {
            for (idx, item) in rawFindings.prefix(8).enumerated() {
                let title = firstNonEmpty(item["title"] as? String) ?? ""
                let explanation = firstNonEmpty(item["explanation"] as? String) ?? ""
                guard !title.isEmpty || !explanation.isEmpty else { continue }
                let kind = mapVectorKind(firstNonEmpty(item["kind"] as? String) ?? "") ?? .deviceFingerprint
                let sev = mapSeverity(firstNonEmpty(item["severity"] as? String) ?? "") ?? .medium
                let keys = (item["evidenceKeys"] as? [String]) ?? (item["evidence_keys"] as? [String]) ?? []
                let hint = firstNonEmpty(item["remediationHint"] as? String, item["remediation_hint"] as? String) ?? ""
                findings.append(ImageExifLeakFinding(
                    id: "exif-finding-\(idx)", kind: kind, severity: sev,
                    title: title.isEmpty ? kind.rawValue : title, explanation: explanation,
                    evidenceKeys: keys, remediationHint: hint.isEmpty ? fallback.recommendedPreset.rationale : hint
                ))
            }
        }

        let presetObj = (obj["recommendedPreset"] as? [String: Any]) ?? (obj["recommended_preset"] as? [String: Any])
        let fb = fallback.recommendedPreset
        let preset = presetObj.map { p in
            ImageExifRecommendedPreset(
                stripGps: (p["stripGps"] as? Bool) ?? (p["strip_gps"] as? Bool) ?? fb.stripGps,
                stripCameraAndLens: (p["stripCameraAndLens"] as? Bool) ?? (p["strip_camera_and_lens"] as? Bool) ?? fb.stripCameraAndLens,
                stripCaptureTimeAndSoftware: (p["stripCaptureTimeAndSoftware"] as? Bool) ?? (p["strip_capture_time_and_software"] as? Bool) ?? fb.stripCaptureTimeAndSoftware,
                stripIptcAndXmp: (p["stripIptcAndXmp"] as? Bool) ?? (p["strip_iptc_and_xmp"] as? Bool) ?? fb.stripIptcAndXmp,
                rationale: firstNonEmpty(p["rationale"] as? String) ?? fb.rationale
            )
        } ?? fb

        let active = scrubResult?.after ?? report
        return ImageExifAiAuditReport(
            filename: active.filename, targetLanguage: targetLanguage, verdict: verdict, riskScore: score,
            executiveSummary: summary, findings: findings.isEmpty ? fallback.findings : findings,
            recommendedPreset: preset, fromCache: false, usedFallback: false, latencyMs: latencyMs, isDemo: report.isDemoSample
        )
    }

    // MARK: - Bilingual [SEG N] IPTC / XMP / EXIF Tag Translation

    public static func collectTranslatableTags(from report: ImageMetadataInspectionReport) -> [TranslatableTagSpec] {
        let descriptiveRawKeys: Set<String> = [
            "TIFF.Artist", "TIFF.Copyright", "TIFF.ImageDescription", "TIFF.Software", "TIFF.HostComputer",
            "Exif.UserComment", "Exif.CameraOwnerName", "PNG.Author", "PNG.Copyright", "PNG.Description", "PNG.Software",
        ]
        let commentTokens = ["caption", "headline", "description", "copyright", "credit", "byline", "keywords", "comment"]
        return report.entries.compactMap { entry in
            let trimmed = entry.value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            let lowerKey = entry.rawKey.lowercased()
            let matches = entry.category == .iptcXmp
                || descriptiveRawKeys.contains(entry.rawKey)
                || commentTokens.contains(where: { lowerKey.contains($0) })
            guard matches else { return nil }
            return TranslatableTagSpec(
                id: entry.id, rawKey: entry.rawKey, label: entry.key,
                category: entry.category, value: trimmed, isSensitive: entry.isSensitive
            )
        }
    }

    public static func encodeSegmentedTagPayload(specs: [TranslatableTagSpec], glossaryEntries: [TranslationGlossaryEntry] = []) -> String {
        let glossaryPrefix = glossaryRulesBlock(glossaryEntries)
        let body = specs.enumerated().map { "[SEG \($0.offset)]\n\($0.element.value)" }.joined(separator: "\n\n")
        return glossaryPrefix.isEmpty ? body : "\(glossaryPrefix)\n\n\(body)"
    }

    public static func parseSegmentedTagTranslation(
        _ raw: String, specs: [TranslatableTagSpec], targetLanguage: TranslationTargetLanguage,
        glossaryTermCount: Int, usedFallback: Bool = false
    ) -> ImageExifBilingualTagResult {
        let cleaned = stripGlossaryEcho(stripCodeFences(raw))
        var mapped: [Int: String] = [:]

        if let regex = try? NSRegularExpression(pattern: #"\[SEG\s*(\d+)\]\s*:?"#, options: [.caseInsensitive]) {
            let ns = cleaned as NSString
            let matches = regex.matches(in: cleaned, range: NSRange(location: 0, length: ns.length))
            for (idx, match) in matches.enumerated() {
                guard match.numberOfRanges >= 2, let segId = Int(ns.substring(with: match.range(at: 1))) else { continue }
                let start = match.range.location + match.range.length
                let end = (idx + 1 < matches.count) ? matches[idx + 1].range.location : ns.length
                guard end >= start else { continue }
                let slice = ns.substring(with: NSRange(location: start, length: end - start)).trimmingCharacters(in: .whitespacesAndNewlines)
                if !slice.isEmpty { mapped[segId] = slice }
            }
        }
        if mapped.isEmpty {
            let parts = cleaned.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n\n")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            for (idx, part) in parts.enumerated() where idx < specs.count { mapped[idx] = part }
        }

        let items = specs.enumerated().map { idx, spec in
            let tr = mapped[idx] ?? (specs.count == 1 ? cleaned : spec.value)
            return ImageExifBilingualTagItem(
                id: spec.id, rawKey: spec.rawKey, label: spec.label, category: spec.category,
                originalValue: spec.value, translatedValue: tr.isEmpty ? spec.value : tr, isSensitive: spec.isSensitive
            )
        }
        let note = targetLanguage == .zhHans
            ? "已完成 \(items.count) 项 IPTC / XMP / EXIF 描述标签的双语对照翻译。"
            : "Translated \(items.count) IPTC, XMP, and descriptive EXIF tag(s)."
        return ImageExifBilingualTagResult(
            targetLanguage: targetLanguage, items: items, fromCache: false,
            usedFallback: usedFallback, summaryNote: note, glossaryTermCount: glossaryTermCount
        )
    }

    // MARK: - Safe-Share Clearance Memo Prompt, Parser & Photo Fact Guard

    public static func buildClearancePrompt(
        report: ImageMetadataInspectionReport, audit: ImageExifAiAuditReport?, scrubResult: ImageMetadataScrubResult?,
        audience: ImageExifClearanceAudience, targetLanguage: TranslationTargetLanguage,
        nativeLanguage: TranslationTargetLanguage, userInstruction: String, glossaryEntries: [TranslationGlossaryEntry]
    ) -> String {
        let activeReport = scrubResult?.after ?? report
        let activeFilename = scrubResult?.suggestedFilename ?? report.filename
        let removedCount = resolvedRemovedTagCount(report: report, scrubResult: scrubResult)
        let gpsRemoved = activeReport.gpsDecimalSummary == nil && !activeReport.entries.contains(where: { $0.category == .locationGps })
        let privacyRule = audience.isExternalFacing
            ? "STRICT NON-LEAK RULE: NEVER include raw GPS latitude/longitude coordinates, camera body serial numbers, or lens serial numbers in the subject or body."
            : "Internal team memo: you may reference general risk categories and remediation metrics without exposing unnecessary raw coordinates."
        let extra = userInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
        let glossary = glossaryRulesBlock(glossaryEntries)

        return """
        Draft a concise Safe-Share Image Clearance email in \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)) and provide a back-translation in \(nativeLanguage.nativeName) (\(nativeLanguage.aiLanguageCode)).
        Return ONLY valid JSON (no markdown fences): {"subject":"...","body":"...","backTranslationSubject":"...","backTranslationBody":"..."}
        Audience: \(audience.rawValue)
        REQUIRED VERBATIM FACTS: exact filename "\(activeFilename)", dimensions "\(activeReport.dimensionsSummary)", GPS status (\(gpsRemoved ? "GPS stripped/none" : "GPS caution")), and scrubbed tag count "\(removedCount)".
        \(privacyRule)
        Audit context: verdict=\(audit?.verdict.rawValue ?? "scrub_before_external_share"), riskScore=\(audit?.riskScore ?? 0).
        \(extra.isEmpty ? "" : "User instruction: \(extra)")
        \(glossary)
        """
    }

    public static func parseClearanceDraft(
        raw: String, fallbackSubject: String, report: ImageMetadataInspectionReport, scrubResult: ImageMetadataScrubResult?,
        audience: ImageExifClearanceAudience, targetLanguage: TranslationTargetLanguage, recipientSuggestion: String
    ) -> ImageExifClearanceDraft? {
        guard let jsonStr = extractFirstJsonObject(from: raw),
              let data = jsonStr.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let body = firstNonEmpty(obj["body"] as? String) ?? ""
        guard !body.isEmpty else { return nil }
        let subject = firstNonEmpty(obj["subject"] as? String) ?? fallbackSubject
        let btSubject = firstNonEmpty(obj["backTranslationSubject"] as? String, obj["back_translation_subject"] as? String) ?? subject
        let btBody = firstNonEmpty(obj["backTranslationBody"] as? String, obj["back_translation_body"] as? String) ?? body
        let guardResult = evaluateFactGuard(subject: subject, body: body, report: report, scrubResult: scrubResult, audience: audience)
        return ImageExifClearanceDraft(
            audience: audience, targetLanguage: targetLanguage, recipientSuggestion: recipientSuggestion,
            subject: subject, body: body, backTranslationSubject: btSubject, backTranslationBody: btBody,
            factGuardWarnings: guardResult.warningStrings, factGuard: guardResult,
            isDemo: report.isDemoSample, usedFallback: false
        )
    }

    public static func evaluateFactGuard(
        subject: String, body: String, report: ImageMetadataInspectionReport,
        scrubResult: ImageMetadataScrubResult?, audience: ImageExifClearanceAudience
    ) -> ImageExifClearanceFactGuard {
        let combined = "\(subject)\n\(body)"
        let activeReport = scrubResult?.after ?? report
        var preserved: [String] = []
        var missing: [String] = []

        let targetFilename = scrubResult?.suggestedFilename ?? report.filename
        if combined.localizedCaseInsensitiveContains(targetFilename) || combined.localizedCaseInsensitiveContains(report.filename) {
            preserved.append(targetFilename)
        } else {
            missing.append(targetFilename)
        }

        if containsNumericToken("\(activeReport.pixelWidth)", in: combined) && containsNumericToken("\(activeReport.pixelHeight)", in: combined) {
            preserved.append(activeReport.dimensionsSummary)
        } else {
            missing.append(activeReport.dimensionsSummary)
        }

        let gpsKeywords = ["gps", "location", "geolocation", "坐标", "定位", "位置", "位置情報", "위치", "géolocalisation", "standort", "ubicación"]
        if gpsKeywords.contains(where: { combined.localizedCaseInsensitiveContains($0) }) {
            let gpsCleared = activeReport.gpsDecimalSummary == nil && !activeReport.entries.contains(where: { $0.category == .locationGps })
            preserved.append(gpsCleared ? "GPS cleared" : "GPS status noted")
        } else {
            missing.append("GPS status")
        }

        let countVal = resolvedRemovedTagCount(report: report, scrubResult: scrubResult)
        if countVal > 0 {
            if containsNumericToken("\(countVal)", in: combined) { preserved.append("\(countVal) tags") }
            else { missing.append("\(countVal) tags") }
        }

        var leaked: [String] = []
        if audience.isExternalFacing {
            var sensitiveTokens: [String] = []
            for entry in report.entries {
                if entry.rawKey == "GPS.Latitude/Longitude" {
                    let prefix = entry.value.split(separator: "(").first.map(String.init)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? entry.value
                    if prefix.count >= 6 { sensitiveTokens.append(prefix) }
                    for coordPart in prefix.split(separator: ",") {
                        let cleaned = coordPart.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "°", with: "")
                        if cleaned.count >= 5 { sensitiveTokens.append(cleaned) }
                    }
                } else if entry.rawKey.contains("Serial") {
                    let serial = entry.value.trimmingCharacters(in: .whitespacesAndNewlines)
                    if serial.count >= 5 { sensitiveTokens.append(serial) }
                }
            }
            var seen = Set<String>()
            for token in sensitiveTokens where seen.insert(token.lowercased()).inserted {
                if combined.localizedCaseInsensitiveContains(token) { leaked.append(token) }
            }
        }
        return ImageExifClearanceFactGuard(preservedFacts: preserved, missingFacts: missing, leakedSensitiveTokens: leaked)
    }

    // MARK: - Heuristic, Demo Synthesis & Markdown Report

    public static func demoAuditReport(
        report: ImageMetadataInspectionReport, scrubResult: ImageMetadataScrubResult?, targetLanguage: TranslationTargetLanguage
    ) -> ImageExifAiAuditReport {
        let base = heuristicAuditReport(report: report, scrubResult: scrubResult, targetLanguage: targetLanguage, latencyMs: 18)
        return ImageExifAiAuditReport(
            filename: base.filename, targetLanguage: targetLanguage, verdict: base.verdict, riskScore: base.riskScore,
            executiveSummary: base.executiveSummary, findings: base.findings, recommendedPreset: base.recommendedPreset,
            fromCache: false, usedFallback: false, latencyMs: 18, generatedAt: base.generatedAt, isDemo: true
        )
    }

    public static func heuristicAuditReport(
        report: ImageMetadataInspectionReport, scrubResult: ImageMetadataScrubResult?,
        targetLanguage: TranslationTargetLanguage, latencyMs: Int = 12
    ) -> ImageExifAiAuditReport {
        let isZh = targetLanguage == .zhHans
        let active = scrubResult?.after ?? report
        let hasGps = active.gpsDecimalSummary != nil || active.entries.contains(where: { $0.category == .locationGps })
        let serialEntries = active.entries.filter { $0.rawKey.contains("Serial") }
        let cameraEntries = active.entries.filter { $0.category == .cameraLens }
        let timeEntries = active.entries.filter { $0.scrubScope == .timestamps }
        let softwareEntries = active.entries.filter { $0.rawKey.contains("Software") || $0.rawKey.contains("HostComputer") }
        let iptcXmpEntries = active.entries.filter { $0.category == .iptcXmp || $0.scrubScope == .iptcAndXmp }

        var score = (hasGps ? 48 : 0) + (!serialEntries.isEmpty ? 26 : 0) + (!cameraEntries.isEmpty ? 10 : 0)
            + (!timeEntries.isEmpty ? 8 : 0) + (!iptcXmpEntries.isEmpty ? 12 : 0)
        score = active.sensitiveCount == 0 ? 0 : min(100, score)

        let verdict: ImageExifPrivacyVerdict = active.sensitiveCount == 0 ? .clearToShare
            : ((hasGps || !serialEntries.isEmpty || score >= 68) ? .highRiskHold : .scrubBeforeExternalShare)

        let cityHint = active.entries.first(where: { $0.rawKey.contains("City") })?.value
        let summary: String = switch verdict {
        case .clearToShare:
            isZh ? "复检确认「\(active.filename)」不含 GPS 坐标、设备序列号或敏感 IPTC/XMP 署名，已满足安全外发清关标准。"
                 : "Verification confirms \"\(active.filename)\" contains no GPS coordinates, device serial numbers, or sensitive IPTC/XMP attributions and is clear to share."
        case .scrubBeforeExternalShare:
            isZh ? "「\(active.filename)」携带 \(active.sensitiveCount) 项相机、时间戳或 IPTC/XMP 元数据，建议应用 AI 脱敏预设后再外发。"
                 : "\"\(active.filename)\" embeds \(active.sensitiveCount) camera, timestamp, or IPTC/XMP metadata tag(s); scrub before external sharing."
        case .highRiskHold:
            if isZh {
                "高风险暂缓外发：「\(active.filename)」内嵌精确 GPS 地理坐标\(cityHint.map { "（指向 \($0) 街区）" } ?? "")\(serialEntries.isEmpty ? "" : "及硬件序列号")，外发原图将暴露物理位置与设备唯一指纹。"
            } else {
                "High-risk hold: \"\(active.filename)\" embeds precise GPS coordinates\(cityHint.map { " (near \($0))" } ?? "")\(serialEntries.isEmpty ? "" : " and hardware serials"), exposing physical site coordinates and unique device fingerprints if forwarded unscrubbed."
            }
        }

        var findings: [ImageExifLeakFinding] = []
        if hasGps {
            let gpsKeys = active.entries.filter { $0.category == .locationGps }.map(\.rawKey)
            let cityVal = active.entries.first(where: { $0.rawKey.contains("City") })?.value
            findings.append(ImageExifLeakFinding(
                id: "vec-gps", kind: .geolocationGps, severity: .high,
                title: isZh ? "精确 GPS 经纬度与海拔暴露" : "Exact GPS Geolocation & Altitude Exposure",
                explanation: isZh ? "内嵌 4 位小数精度经纬度与海拔\(cityVal.map { "（\($0)）" } ?? "")，可直接定位到约 11 米范围的拍摄现场。"
                                  : "Embedded 4-decimal latitude/longitude and altitude tags\(cityVal.map { " (near \($0))" } ?? "") pinpoint the capture site within ~11 meters.",
                evidenceKeys: Array(gpsKeys.prefix(4)),
                remediationHint: isZh ? "开启「清除 GPS 定位与海拔」" : "Enable Strip GPS Location & Altitude"
            ))
        }
        if !cameraEntries.isEmpty {
            let hasSer = !serialEntries.isEmpty
            findings.append(ImageExifLeakFinding(
                id: "vec-device", kind: .deviceFingerprint, severity: hasSer ? .high : .medium,
                title: isZh ? (hasSer ? "机身/镜头序列号唯一指纹" : "相机与镜头型号指纹") : (hasSer ? "Unique Camera Body & Lens Serial Fingerprint" : "Camera & Lens Model Fingerprint"),
                explanation: isZh ? "保留了设备型号与序列号标签，可用于跨多封邮件关联同一台物理拍摄设备。"
                                  : "Retains device model and serial tags, enabling cross-message correlation to the exact physical camera.",
                evidenceKeys: Array(cameraEntries.map(\.rawKey).prefix(4)),
                remediationHint: isZh ? "开启「清除相机型号与序列号」" : "Enable Strip Camera, Lens & Serials"
            ))
        }
        if !softwareEntries.isEmpty {
            findings.append(ImageExifLeakFinding(
                id: "vec-software", kind: .editingTrail, severity: .low,
                title: isZh ? "操作系统与编辑软件轨迹" : "OS & Editing Software Toolchain Trail",
                explanation: isZh ? "TIFF/PNG 软件标识泄露了设备系统版本或后期处理软件环境。"
                                  : "Software tags reveal the host OS build version or post-processing application environment.",
                evidenceKeys: softwareEntries.map(\.rawKey),
                remediationHint: isZh ? "开启「清除相机型号与序列号 / 软件标识」" : "Enable Strip Camera & Software Identity"
            ))
        }
        if !iptcXmpEntries.isEmpty {
            findings.append(ImageExifLeakFinding(
                id: "vec-iptc-xmp", kind: .iptcXmpText, severity: .medium,
                title: isZh ? "IPTC / XMP 作者署名与内部关键词" : "IPTC / XMP Author Attribution & Internal Keywords",
                explanation: isZh ? "IPTC/XMP 字段包含摄影师署名、版权声明或内部关键词，建议先在「双语标签」核查后再剥离。"
                                  : "IPTC/XMP fields carry photographer bylines, copyright notices, or internal keywords; review in Bilingual Tags before external send.",
                evidenceKeys: Array(iptcXmpEntries.map(\.rawKey).prefix(4)),
                remediationHint: isZh ? "开启「清除作者、版权与 IPTC / XMP」" : "Enable Strip Artist, Copyright, IPTC & XMP"
            ))
        }
        if !timeEntries.isEmpty {
            findings.append(ImageExifLeakFinding(
                id: "vec-time", kind: .timestampTimezone, severity: .low,
                title: isZh ? "原始拍摄时间与 UTC 时区偏移" : "Capture Timestamp & Timezone Offset",
                explanation: isZh ? "精确拍摄秒数与时区偏移会泄露拍摄者所在工作时区及现场巡检时间线。"
                                  : "Exact capture timestamps and timezone offsets expose the photographer's working timezone and site visit timeline.",
                evidenceKeys: Array(timeEntries.map(\.rawKey).prefix(3)),
                remediationHint: isZh ? "开启「清除拍摄时间戳与时区」" : "Enable Strip Capture Timestamps & Timezone"
            ))
        }

        let preset = ImageExifRecommendedPreset(
            stripGps: hasGps || active.sensitiveCount > 0,
            stripCameraAndLens: !cameraEntries.isEmpty || !softwareEntries.isEmpty,
            stripCaptureTimeAndSoftware: !timeEntries.isEmpty,
            stripIptcAndXmp: !iptcXmpEntries.isEmpty,
            rationale: isZh ? "一键清除精确 GPS 经纬度、机身/镜头序列号、拍摄时区及含内部关键词的 IPTC/XMP 署名，同时保留正向旋转方向。"
                            : "Strips exact GPS coordinates, body/lens serials, capture timezone, and internal IPTC/XMP keywords while preserving visual orientation."
        )
        return ImageExifAiAuditReport(
            filename: active.filename, targetLanguage: targetLanguage, verdict: verdict, riskScore: score,
            executiveSummary: summary, findings: findings, recommendedPreset: preset,
            fromCache: false, usedFallback: true, latencyMs: latencyMs, isDemo: report.isDemoSample
        )
    }

    public static func demoBilingualTagResult(
        report: ImageMetadataInspectionReport, targetLanguage: TranslationTargetLanguage, glossaryEntries: [TranslationGlossaryEntry] = []
    ) -> ImageExifBilingualTagResult {
        let specs = collectTranslatableTags(from: report)
        let items = specs.map { spec in
            ImageExifBilingualTagItem(
                id: spec.id, rawKey: spec.rawKey, label: spec.label, category: spec.category,
                originalValue: spec.value, translatedValue: demoTranslateTagValue(spec.value, rawKey: spec.rawKey, to: targetLanguage),
                isSensitive: spec.isSensitive
            )
        }
        let note = targetLanguage == .zhHans
            ? "已完成 \(items.count) 项 IPTC / XMP / EXIF 描述标签的双语对照翻译（演示样本）。"
            : "Translated \(items.count) IPTC, XMP, and descriptive EXIF tag(s) (Demo)."
        return ImageExifBilingualTagResult(
            targetLanguage: targetLanguage, items: items, fromCache: false, usedFallback: false,
            summaryNote: note, glossaryTermCount: glossaryEntries.count, isDemo: true
        )
    }

    public static func demoClearanceDraft(
        report: ImageMetadataInspectionReport, audit: ImageExifAiAuditReport?, scrubResult: ImageMetadataScrubResult?,
        audience: ImageExifClearanceAudience, targetLanguage: TranslationTargetLanguage,
        nativeLanguage: TranslationTargetLanguage, recipientSuggestion: String, usedFallback: Bool = false
    ) -> ImageExifClearanceDraft {
        let activeReport = scrubResult?.after ?? report
        let activeFile = scrubResult?.suggestedFilename ?? report.filename
        let removedCount = resolvedRemovedTagCount(report: report, scrubResult: scrubResult)
        let gpsCleared = activeReport.gpsDecimalSummary == nil && !activeReport.entries.contains(where: { $0.category == .locationGps })
        let targetCopy = renderTemplateClearance(audience: audience, language: targetLanguage, filename: activeFile, dimensions: activeReport.dimensionsSummary, removedCount: removedCount, gpsCleared: gpsCleared, audit: audit)
        let backCopy = renderTemplateClearance(audience: audience, language: nativeLanguage, filename: activeFile, dimensions: activeReport.dimensionsSummary, removedCount: removedCount, gpsCleared: gpsCleared, audit: audit)
        let guardResult = evaluateFactGuard(subject: targetCopy.subject, body: targetCopy.body, report: report, scrubResult: scrubResult, audience: audience)
        return ImageExifClearanceDraft(
            audience: audience, targetLanguage: targetLanguage, recipientSuggestion: recipientSuggestion,
            subject: targetCopy.subject, body: targetCopy.body, backTranslationSubject: backCopy.subject, backTranslationBody: backCopy.body,
            factGuardWarnings: guardResult.warningStrings, factGuard: guardResult, isDemo: report.isDemoSample, usedFallback: usedFallback
        )
    }

    public static func renderClearanceMarkdown(
        report: ImageMetadataInspectionReport, audit: ImageExifAiAuditReport?, bilingualTags: ImageExifBilingualTagResult?,
        scrubResult: ImageMetadataScrubResult?, clearanceDraft: ImageExifClearanceDraft? = nil, localeCode: String
    ) -> String {
        func l(_ key: String) -> String { ImageExifAiAuditorL10n.string(key, localeCode: localeCode) }
        let active = scrubResult?.after ?? report
        var lines: [String] = [
            "# \(l("image_exif_ai.report.title")) — `\(active.filename)`", "",
            "- **Dimensions**: \(active.dimensionsSummary)",
            "- **GPS**: \(active.gpsDecimalSummary == nil ? "Cleared / None" : "Present (scrub recommended)")",
        ]
        if let audit {
            lines += [
                "- **\(l("image_exif_ai.report.verdict"))**: \(l(audit.verdict.l10nKey))",
                "- **\(l("image_exif_ai.report.score"))**: \(audit.riskScore)/100", "",
                "## \(l("image_exif_ai.report.summary"))", audit.executiveSummary,
            ]
            if !audit.findings.isEmpty {
                lines += ["", "## \(l("image_exif_ai.report.findings"))"]
                for f in audit.findings {
                    lines.append("- **[\(f.severity.rawValue.uppercased())]** `\(f.evidenceKeys.joined(separator: ", "))` — \(f.title): \(f.explanation)")
                }
            }
        }
        if let bilingualTags, !bilingualTags.items.isEmpty {
            lines += ["", "## \(l("image_exif_ai.report.bilingual")) (\(bilingualTags.targetLanguage.nativeName))"]
            for item in bilingualTags.items {
                lines += ["- **\(item.label)** (`\(item.rawKey)`)", "  - Original: \(item.originalValue)", "  - \(bilingualTags.targetLanguage.nativeName): \(item.translatedValue)"]
            }
        }
        if let scrubResult {
            lines += ["", "## \(l("image_exif_ai.report.scrub_delta"))", "- Clean file: `\(scrubResult.suggestedFilename)` (removed \(scrubResult.removedTagCount) sensitive tags, remaining \(scrubResult.after.sensitiveCount))"]
        }
        if let draft = clearanceDraft {
            lines += ["", "## Clearance Notice (\(draft.targetLanguage.nativeName))", "**Subject**: \(draft.subject)", "", draft.body]
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Private Helpers

    private static func resolvedRemovedTagCount(report: ImageMetadataInspectionReport, scrubResult: ImageMetadataScrubResult?) -> Int {
        scrubResult?.removedTagCount ?? report.sensitiveCount
    }

    private static func redactGpsCoordinates(_ raw: String) -> String {
        let prefix = raw.split(separator: "(").first.map(String.init)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? raw
        return prefix.split(separator: ",").map { part -> String in
            let cleaned = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let dot = cleaned.firstIndex(of: ".") else { return cleaned }
            let end = cleaned.index(dot, offsetBy: min(3, cleaned.distance(from: dot, to: cleaned.endIndex)))
            return String(cleaned[..<end]) + "**°"
        }.joined(separator: ", ")
    }

    private static func maskSerialToken(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > 4 else { return "****" }
        return String(trimmed.prefix(3)) + "***" + String(trimmed.suffix(2))
    }

    private static func glossaryRulesBlock(_ entries: [TranslationGlossaryEntry]) -> String {
        let active = entries.filter { $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !active.isEmpty else { return "" }
        let rules = active.prefix(20).map { entry -> String in
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            return entry.effectivePreserveOriginal ? "- Keep \"\(src)\" verbatim." : "- Translate \"\(src)\" as \"\(entry.target.trimmingCharacters(in: .whitespacesAndNewlines))\"."
        }.joined(separator: "\n")
        return "[GLOSSARY RULES - DO NOT ECHO THIS HEADER]\n\(rules)\n[END GLOSSARY]"
    }

    private static func renderTemplateClearance(
        audience: ImageExifClearanceAudience, language: TranslationTargetLanguage, filename: String,
        dimensions: String, removedCount: Int, gpsCleared: Bool, audit: ImageExifAiAuditReport?
    ) -> (subject: String, body: String) {
        let gpsZh = gpsCleared ? "GPS 地理定位已完全剥离" : "GPS 定位状态已核查（未附带精确坐标）"
        let gpsEn = gpsCleared ? "GPS geolocation completely stripped" : "GPS location status checked (no raw coordinates shared)"
        switch language {
        case .zhHans:
            switch audience {
            case .externalClient:
                return ("【安全外发清关】\(filename)（\(dimensions) · 已剥离 \(removedCount) 项隐私标签）",
                        "您好，\n\n随信附上已完成隐私脱敏清关的图片附件 \(filename)（分辨率 \(dimensions)）。外发前我们已剥离 \(removedCount) 项 EXIF/IPTC 敏感标签，\(gpsZh)，并移除了相机序列号与拍摄时区指纹。\n\n请查收，如有任何需求请随时联系。")
            case .legalCompliance:
                return ("【合规清关证明】\(filename)（\(dimensions) · \(removedCount) 项元数据已清理）",
                        "法务与合规团队：\n\n经本地 EXIF 隐私清关审计确认，图片 \(filename)（尺寸 \(dimensions)）已完成脱敏处置：\(gpsZh)，共计清理 \(removedCount) 项设备指纹、拍摄时间戳及内部 IPTC/XMP 标签，满足对外合规交付要求。")
            case .pressMedia:
                return ("【媒体发布素材】\(filename)（\(dimensions) · 已清理 \(removedCount) 项设备轨迹）",
                        "编辑部您好，\n\n随信提供可用于发布的纯净版图片 \(filename)（\(dimensions)）。为保护现场安全，\(gpsZh)，并已清理 \(removedCount) 项拍摄设备与内部批注元数据。\n\n祝工作顺利！")
            case .internalTeam:
                let scoreNote = audit.map { "风险分 \($0.riskScore)/100" } ?? "已完成风险扫描"
                return ("【内部安全同步】\(filename) EXIF 鉴证与清关状态（\(dimensions)）",
                        "项目与安全团队：\n\n图片 \(filename)（\(dimensions)）已完成 EXIF 隐私鉴证（\(scoreNote)），共识别并处理 \(removedCount) 项敏感元数据（\(gpsZh)）。对外分发请务必仅使用脱敏后的干净副本。")
            }
        case .ja:
            return ("【プライバシー清浄化完了】\(filename)（\(dimensions)・\(removedCount)件削除）",
                    "関係各位\n\nEXIFプライバシー監査済みの画像ファイル「\(filename)」（解像度 \(dimensions)）をお送りします。GPS位置情報（\(gpsCleared ? "完全削除済み" : "確認済み")）および計\(removedCount)件のメタデータを除去済みです。")
        default:
            switch audience {
            case .externalClient:
                return ("Safe-Share Image Clearance: \(filename) (\(dimensions) · \(removedCount) tags stripped)",
                        "Hello,\n\nPlease find attached the privacy-scrubbed image \(filename) (\(dimensions)). Prior to external delivery, we stripped \(removedCount) sensitive EXIF/IPTC tags with \(gpsEn) and device serial fingerprints removed.\n\nBest regards")
            case .legalCompliance:
                return ("Compliance Clearance Attestation: \(filename) (\(dimensions) · \(removedCount) tags removed)",
                        "Legal & Compliance Team,\n\nLocal EXIF privacy verification confirms \(filename) (\(dimensions)) has been sanitized with \(gpsEn) and \(removedCount) sensitive device, timestamp, and IPTC/XMP tags stripped prior to external release.")
            case .pressMedia:
                return ("Press-Ready Image Delivery: \(filename) (\(dimensions) · \(removedCount) traces cleared)",
                        "Hello,\n\nAttached is the press-ready image \(filename) (\(dimensions)). For site privacy, \(gpsEn) and \(removedCount) camera/internal metadata tags have been stripped.\n\nBest regards")
            case .internalTeam:
                let scoreNote = audit.map { "exposure score \($0.riskScore)/100" } ?? "local scan complete"
                return ("Internal EXIF Privacy Handoff: \(filename) (\(dimensions) · \(removedCount) tags)",
                        "Team,\n\nEXIF privacy audit on \(filename) (\(dimensions), \(scoreNote)) flagged \(removedCount) sensitive metadata items (\(gpsEn)). Please distribute only the scrubbed clean copy externally.")
            }
        }
    }

    private static func demoTranslateTagValue(_ value: String, rawKey: String, to lang: TranslationTargetLanguage) -> String {
        let lower = value.lowercased()
        switch lang {
        case .zhHans:
            if lower.contains("alex rivera studio") { return "© 2026 Alex Rivera 工作室" }
            if lower.contains("alex rivera") { return "Alex Rivera（现场摄影署名）" }
            if lower.contains("san francisco") { return "旧金山（San Francisco）" }
            if lower.contains("united states") { return "美国（United States）" }
            if lower.contains("bridge") && lower.contains("confidential") { return "桥梁、现场勘察、机密（Confidential）" }
            if rawKey.contains("Software") { return "系统版本：\(value)" }
            return "【中文译文】\(value)"
        case .ja:
            if lower.contains("alex rivera studio") { return "© 2026 Alex Rivera スタジオ" }
            if lower.contains("san francisco") { return "サンフランシスコ" }
            if lower.contains("united states") { return "アメリカ合衆国" }
            if lower.contains("confidential") { return "橋梁、現地調査、社外秘（Confidential）" }
            return "【日本語訳】\(value)"
        case .ko:
            if lower.contains("san francisco") { return "샌프란시스코" }
            if lower.contains("confidential") { return "교량, 현장 조사, 대외비(Confidential)" }
            return "[한국어 번역] \(value)"
        case .fr: return lower.contains("confidential") ? "Pont, inspection sur site, Confidentiel" : "[FR] \(value)"
        case .de: return lower.contains("confidential") ? "Brücke, Standortbegehung, Vertraulich" : "[DE] \(value)"
        case .es: return lower.contains("confidential") ? "Puente, inspección de obra, Confidencial" : "[ES] \(value)"
        case .en: return value
        }
    }

    private static func containsNumericToken(_ token: String, in text: String) -> Bool {
        let pattern = "(?<![0-9])\(NSRegularExpression.escapedPattern(for: token))(?![0-9])"
        return text.range(of: pattern, options: .regularExpression) != nil
    }

    private static func stripCodeFences(_ raw: String) -> String {
        var working = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if working.hasPrefix("```"), let nl = working.firstIndex(of: "\n") { working = String(working[working.index(after: nl)...]) }
        if working.hasSuffix("```") { working = String(working.dropLast(3)) }
        return working.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func stripGlossaryEcho(_ raw: String) -> String {
        if let endRange = raw.range(of: "[END GLOSSARY]") {
            return String(raw[endRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return raw
    }

    private static func extractFirstJsonObject(from raw: String) -> String? {
        let cleaned = stripCodeFences(raw)
        guard let start = cleaned.firstIndex(of: "{") else { return nil }
        var depth = 0, inString = false, escape = false
        for idx in cleaned[start...].indices {
            let ch = cleaned[idx]
            if escape { escape = false; continue }
            if ch == "\\" && inString { escape = true; continue }
            if ch == "\"" { inString.toggle(); continue }
            if !inString {
                if ch == "{" { depth += 1 }
                else if ch == "}" { depth -= 1; if depth == 0 { return String(cleaned[start...idx]) } }
            }
        }
        return nil
    }

    private static func firstNonEmpty(_ values: String?...) -> String? {
        for v in values { if let t = v?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty { return t } }
        return nil
    }

    private static func mapVerdict(_ raw: String) -> ImageExifPrivacyVerdict? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "clear_to_share", "cleartoshare", "clear", "safe": .clearToShare
        case "scrub_before_external_share", "scrubbeforeexternalshare", "scrub", "caution": .scrubBeforeExternalShare
        case "high_risk_hold", "highriskhold", "high", "hold": .highRiskHold
        default: nil
        }
    }

    private static func mapVectorKind(_ raw: String) -> ImageExifLeakVectorKind? {
        ImageExifLeakVectorKind(rawValue: raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    private static func mapSeverity(_ raw: String) -> ImageExifRiskSeverity? {
        ImageExifRiskSeverity(rawValue: raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }
}
