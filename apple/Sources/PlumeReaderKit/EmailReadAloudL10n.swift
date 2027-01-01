import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// the Native Email Read-Aloud TTS player.
public enum EmailReadAloudL10n: Sendable {
    public static let enTable: [String: String] = [
        "read_aloud.button.start": "Read Aloud",
        "read_aloud.button.stop": "Stop Reading",
        "read_aloud.button.empty_body": "No readable text in this email",
        "read_aloud.button.draft_disabled": "Drafts cannot be read aloud",
        "read_aloud.player.title": "Read Aloud",
        "read_aloud.player.play": "Play",
        "read_aloud.player.pause": "Pause",
        "read_aloud.player.previous": "Previous Paragraph",
        "read_aloud.player.next": "Next Paragraph",
        "read_aloud.player.close": "Stop & Close",
        "read_aloud.player.speed_help": "Playback speed (%@)",
        "read_aloud.player.quotes_toggle": "Quotes",
        "read_aloud.player.quotes_help_off": "Quoted replies and signatures are skipped (click to include)",
        "read_aloud.player.quotes_help_on": "Including quoted replies and signatures (click to skip)",
        "read_aloud.player.chunk_progress": "%lld / %lld",
        "read_aloud.player.lang_en": "EN",
        "read_aloud.player.lang_zh": "中文",
        "read_aloud.player.empty_notice": "No speakable content found",
        "read_aloud.duration.seconds": "~%llds",
        "read_aloud.duration.minutes": "~%lldm",
        "read_aloud.duration.minutes_seconds": "~%lldm %llds",
    ]

    public static let zhHansTable: [String: String] = [
        "read_aloud.button.start": "朗读邮件",
        "read_aloud.button.stop": "停止朗读",
        "read_aloud.button.empty_body": "此邮件暂无可朗读文本",
        "read_aloud.button.draft_disabled": "草稿暂不支持朗读",
        "read_aloud.player.title": "语音朗读",
        "read_aloud.player.play": "播放",
        "read_aloud.player.pause": "暂停",
        "read_aloud.player.previous": "上一段",
        "read_aloud.player.next": "下一段",
        "read_aloud.player.close": "停止并关闭",
        "read_aloud.player.speed_help": "朗读倍速（%@）",
        "read_aloud.player.quotes_toggle": "含引用",
        "read_aloud.player.quotes_help_off": "已跳过引用回复与签名（点击改为朗读）",
        "read_aloud.player.quotes_help_on": "当前包含引用回复与签名（点击仅朗读正文）",
        "read_aloud.player.chunk_progress": "%lld / %lld",
        "read_aloud.player.lang_en": "EN",
        "read_aloud.player.lang_zh": "中文",
        "read_aloud.player.empty_notice": "未检测到可朗读正文",
        "read_aloud.duration.seconds": "约 %lld 秒",
        "read_aloud.duration.minutes": "约 %lld 分钟",
        "read_aloud.duration.minutes_seconds": "约 %lld 分 %lld 秒",
    ]

    public static func l(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func lf(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = l(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }

    public static func formatRemainingDuration(seconds: Int, localeCode: String) -> String {
        let clamped = max(0, seconds)
        if clamped < 60 {
            return lf("read_aloud.duration.seconds", localeCode: localeCode, Int64(clamped))
        }
        let mins = clamped / 60
        let secs = clamped % 60
        if secs == 0 {
            return lf("read_aloud.duration.minutes", localeCode: localeCode, Int64(mins))
        }
        return lf("read_aloud.duration.minutes_seconds", localeCode: localeCode, Int64(mins), Int64(secs))
    }
}
