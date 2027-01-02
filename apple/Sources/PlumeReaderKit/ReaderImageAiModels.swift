import Foundation
import PlumeModels

/// Normalized `[0, 1]` top-left-origin bounding box for an OCR text block inside the source image.
public struct ReaderImageOcrRect: Codable, Sendable, Equatable, Hashable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        let clampedX = min(max(0, x), 1)
        let clampedY = min(max(0, y), 1)
        self.x = clampedX
        self.y = clampedY
        self.width = min(max(0, width), 1 - clampedX)
        self.height = min(max(0, height), 1 - clampedY)
    }
}

/// Single reading-order OCR text block recognized locally via Apple Vision (`VNRecognizeTextRequest`).
public struct ReaderImageOcrBlock: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let index: Int
    public let text: String
    public let confidence: Float
    public let boundingBox: ReaderImageOcrRect?

    public init(
        id: String,
        index: Int,
        text: String,
        confidence: Float,
        boundingBox: ReaderImageOcrRect? = nil
    ) {
        self.id = id
        self.index = index
        self.text = text
        self.confidence = confidence
        self.boundingBox = boundingBox
    }
}

/// Complete on-device Apple Vision OCR transcript for an email image attachment.
public struct ReaderImageOcrTranscript: Codable, Sendable, Equatable {
    public let blocks: [ReaderImageOcrBlock]
    public let rawText: String
    public let detectedLanguageHint: String
    public let isDemoTranscript: Bool

    public var isEmpty: Bool { blocks.isEmpty }

    public init(
        blocks: [ReaderImageOcrBlock],
        rawText: String,
        detectedLanguageHint: String,
        isDemoTranscript: Bool = false
    ) {
        self.blocks = blocks
        self.rawText = rawText
        self.detectedLanguageHint = detectedLanguageHint
        self.isDemoTranscript = isDemoTranscript
    }
}

/// Semantic visual category classified from the OCR transcript and email context.
public enum ReaderImageVisualKind: String, Codable, Sendable, CaseIterable, Identifiable {
    case screenshotUi
    case receiptInvoice
    case posterFlyer
    case chartSlide
    case errorLog
    case documentScan
    case general

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .screenshotUi: "macwindow"
        case .receiptInvoice: "receipt"
        case .posterFlyer: "megaphone"
        case .chartSlide: "chart.bar.xaxis"
        case .errorLog: "exclamationmark.terminal"
        case .documentScan: "doc.text.viewfinder"
        case .general: "photo.artframe"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ReaderImageAiL10n.string("img_ai.kind.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> ReaderImageVisualKind {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: "-", with: "")
        switch norm {
        case "screenshotui", "screenshot", "ui", "chat": return .screenshotUi
        case "receiptinvoice", "receipt", "invoice", "bill": return .receiptInvoice
        case "posterflyer", "poster", "flyer", "event": return .posterFlyer
        case "chartslide", "chart", "slide", "graph", "diagram": return .chartSlide
        case "errorlog", "error", "log", "stacktrace", "crash": return .errorLog
        case "documentscan", "document", "scan", "form", "contract": return .documentScan
        default: return .general
        }
    }
}

/// Category icon mapping for extracted structured image facts.
public enum ReaderImageFactCategory: String, Codable, Sendable, CaseIterable {
    case amount
    case date
    case code
    case url
    case email
    case action
    case general

    public var systemImage: String {
        switch self {
        case .amount: "banknote"
        case .date: "calendar"
        case .code: "number.square"
        case .url: "link"
        case .email: "envelope"
        case .action: "checklist"
        case .general: "tag"
        }
    }

    public static func from(raw: String?) -> ReaderImageFactCategory {
        let norm = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch norm {
        case "amount", "price", "currency", "money", "total": return .amount
        case "date", "time", "deadline": return .date
        case "code", "id", "order", "tracking", "error", "reference": return .code
        case "url", "link": return .url
        case "email", "contact": return .email
        case "action", "todo", "task": return .action
        default: return .general
        }
    }
}

/// Structured fact extracted from the OCR transcript and cross-checked against raw OCR text.
public struct ReaderImageExtractedFact: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let category: String
    public let label: String
    public let value: String
    public let verifiedInOcr: Bool

    public var kind: ReaderImageFactCategory {
        ReaderImageFactCategory.from(raw: category)
    }

    public init(
        id: String,
        category: String,
        label: String,
        value: String,
        verifiedInOcr: Bool
    ) {
        self.id = id
        self.category = category
        self.label = label
        self.value = value
        self.verifiedInOcr = verifiedInOcr
    }
}

/// Single interleaved bilingual OCR block pairing original text with its translated output.
public struct ReaderImageTranslatedBlock: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let index: Int
    public let originalText: String
    public let translatedText: String

    public init(id: String, index: Int, originalText: String, translatedText: String) {
        self.id = id
        self.index = index
        self.originalText = originalText
        self.translatedText = translatedText
    }
}

/// Deterministic OCR Fact Guard verification comparing AI summary/facts/reply against raw OCR tokens.
public struct ReaderImageFactGuardReport: Codable, Sendable, Equatable {
    public let checkedTokens: [String]
    public let missingTokens: [String]
    public let inventedTokens: [String]
    public let isClean: Bool

    public static let empty = ReaderImageFactGuardReport(
        checkedTokens: [],
        missingTokens: [],
        inventedTokens: [],
        isClean: true
    )

    public init(
        checkedTokens: [String],
        missingTokens: [String],
        inventedTokens: [String],
        isClean: Bool
    ) {
        self.checkedTokens = checkedTokens
        self.missingTokens = missingTokens
        self.inventedTokens = inventedTokens
        self.isClean = isClean
    }
}

/// Full AI bilingual decode report for one email image in a specific target language.
public struct ReaderImageAiDecodeReport: Codable, Sendable, Equatable {
    public let imageKey: String
    public let visualKind: ReaderImageVisualKind
    public let detectedSourceLanguage: String
    public let targetLanguage: TranslationTargetLanguage
    public let headline: String
    public let summary: String
    public let keyTakeaways: [String]
    public let facts: [ReaderImageExtractedFact]
    public let blocks: [ReaderImageTranslatedBlock]
    public let factGuard: ReaderImageFactGuardReport
    public let generatedAtTs: Int64
    public var fromCache: Bool
    public let isDemo: Bool

    public init(
        imageKey: String,
        visualKind: ReaderImageVisualKind,
        detectedSourceLanguage: String,
        targetLanguage: TranslationTargetLanguage,
        headline: String,
        summary: String,
        keyTakeaways: [String],
        facts: [ReaderImageExtractedFact],
        blocks: [ReaderImageTranslatedBlock],
        factGuard: ReaderImageFactGuardReport,
        generatedAtTs: Int64,
        fromCache: Bool = false,
        isDemo: Bool = false
    ) {
        self.imageKey = imageKey
        self.visualKind = visualKind
        self.detectedSourceLanguage = detectedSourceLanguage
        self.targetLanguage = targetLanguage
        self.headline = headline
        self.summary = summary
        self.keyTakeaways = keyTakeaways
        self.facts = facts
        self.blocks = blocks
        self.factGuard = factGuard
        self.generatedAtTs = generatedAtTs
        self.fromCache = fromCache
        self.isDemo = isDemo
    }
}

/// Reply goal presets tailored to decoded email images and screenshots.
public enum ReaderImageReplyIntent: String, Codable, Sendable, CaseIterable, Identifiable {
    case acknowledgeConfirm
    case clarifyDetail
    case reportScreenshotError
    case shareBilingualSummary

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .acknowledgeConfirm: "checkmark.seal"
        case .clarifyDetail: "questionmark.bubble"
        case .reportScreenshotError: "ladybug"
        case .shareBilingualSummary: "globe.badge.chevron.backward"
        }
    }

    public var promptDirective: String {
        switch self {
        case .acknowledgeConfirm:
            "Acknowledge receipt of the image/screenshot, confirm the key figures or details extracted from it, and state clear next steps."
        case .clarifyDetail:
            "Politely ask for clarification on specific items, amounts, dates, or cut-off details observed in the image."
        case .reportScreenshotError:
            "Report or escalate the exact error code, status message, and UI state captured in the screenshot concisely for faster resolution."
        case .shareBilingualSummary:
            "Share a crisp bilingual-friendly summary of the image's key takeaways and extracted facts so cross-language recipients align immediately."
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ReaderImageAiL10n.string("img_ai.reply.intent.\(rawValue)", localeCode: localeCode)
    }
}

/// Tone presets for drafting replies grounded in decoded image facts.
public enum ReaderImageReplyTone: String, Codable, Sendable, CaseIterable, Identifiable {
    case warmProfessional
    case executiveCrisp
    case technicalConcise
    case politeFormal

    public var id: String { rawValue }

    public var promptDirective: String {
        switch self {
        case .warmProfessional: "Warm, collaborative, and professional."
        case .executiveCrisp: "Executive, crisp, outcome-oriented, and brief."
        case .technicalConcise: "Technical, exact, referencing exact codes and observed states."
        case .politeFormal: "Polite, respectful, and formal business correspondence."
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ReaderImageAiL10n.string("img_ai.reply.tone.\(rawValue)", localeCode: localeCode)
    }
}

/// Generated reply draft with back-translation verification and OCR Fact Guard status.
public struct ReaderImageReplyDraft: Codable, Sendable, Equatable {
    public var subject: String
    public var body: String
    public var backTranslation: String
    public var targetLanguage: TranslationTargetLanguage
    public var factGuard: ReaderImageFactGuardReport
    public var isDemo: Bool

    public init(
        subject: String,
        body: String,
        backTranslation: String,
        targetLanguage: TranslationTargetLanguage,
        factGuard: ReaderImageFactGuardReport,
        isDemo: Bool = false
    ) {
        self.subject = subject
        self.body = body
        self.backTranslation = backTranslation
        self.targetLanguage = targetLanguage
        self.factGuard = factGuard
        self.isDemo = isDemo
    }
}

/// 24-hour SQLite KV cache envelope stored under `img_ai:<fnv1a>`.
public struct ReaderImageAiCacheEnvelope: Codable, Sendable, Equatable {
    public static let ttlSeconds: Int64 = 86_400

    public let cachedAtTs: Int64
    public let report: ReaderImageAiDecodeReport

    public init(cachedAtTs: Int64 = Int64(Date().timeIntervalSince1970), report: ReaderImageAiDecodeReport) {
        self.cachedAtTs = cachedAtTs
        self.report = report
    }
}

/// Display filter for OCR text blocks inside the decoder drawer.
public enum ReaderImageBlockDisplayMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case bilingual
    case original
    case translated

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ReaderImageAiL10n.string("img_ai.mode.\(rawValue)", localeCode: localeCode)
    }
}

/// Bundled state container held via a single `@State` property inside `ReaderImageLightboxSheetView`.
public struct ReaderImageAiDecoderState: Sendable {
    public var isDrawerOpen: Bool = false
    public var isRunningOcr: Bool = false
    public var isRunningAi: Bool = false
    public var targetLanguage: TranslationTargetLanguage = .en
    public var hasInitializedTargetLanguage: Bool = false
    public var displayMode: ReaderImageBlockDisplayMode = .bilingual
    public var transcriptsByImageId: [String: ReaderImageOcrTranscript] = [:]
    public var reportsByCacheSlot: [String: ReaderImageAiDecodeReport] = [:]
    public var errorByImageId: [String: String] = [:]
    public var hoveredOcrBlockId: String? = nil
    public var selectedOcrBlockId: String? = nil

    public var isReplySheetPresented: Bool = false
    public var replyIntent: ReaderImageReplyIntent = .acknowledgeConfirm
    public var replyTone: ReaderImageReplyTone = .warmProfessional
    public var replyTargetLanguage: TranslationTargetLanguage = .en
    public var replyUserNote: String = ""
    public var replyDraft: ReaderImageReplyDraft? = nil
    public var isGeneratingReply: Bool = false
    public var replyErrorMessage: String? = nil

    public init() {}

    public func reportSlotKey(imageId: String, targetLanguage: TranslationTargetLanguage) -> String {
        "\(imageId)|\(targetLanguage.rawValue)"
    }
}
