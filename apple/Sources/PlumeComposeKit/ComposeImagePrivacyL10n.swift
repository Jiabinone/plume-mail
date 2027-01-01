import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// compose image attachment EXIF/GPS privacy scrubbing and smart resize controls.
public enum ComposeImagePrivacyL10n: Sendable {
    public static let enTable: [String: String] = [
        "image_privacy.chip.gps_risk": "GPS Risk",
        "image_privacy.chip.scrub": "Scrub Images",
        "image_privacy.chip.clean": "Images Clean",
        "image_privacy.chip.compact": "Privacy",
        "image_privacy.chip.help": "Inspect and scrub EXIF/GPS metadata or resize attached photos before sending",
        "image_privacy.popover.title": "Image Privacy & Resize",
        "image_privacy.popover.subtitle_risk": "%lld photo(s) contain metadata",
        "image_privacy.popover.subtitle_gps": "GPS location detected in attachment",
        "image_privacy.popover.subtitle_clean": "All attached images are scrubbed",
        "image_privacy.popover.empty": "No supported image attachments in this draft.",
        "image_privacy.item.gps_badge": "GPS: %@",
        "image_privacy.item.camera_badge": "%@",
        "image_privacy.item.timestamp_badge": "%@",
        "image_privacy.item.tags_count": "%lld tags",
        "image_privacy.item.clean_badge": "Clean",
        "image_privacy.item.saved_badge": "-%@",
        "image_privacy.item.scrub_single": "Scrub",
        "image_privacy.item.reapply_single": "Re-apply",
        "image_privacy.item.unreadable_hint": "Metadata preview unavailable until uploaded file is readable locally",
        "image_privacy.toggle.strip_gps": "Strip GPS Location",
        "image_privacy.toggle.strip_gps_detail": "Remove latitude, longitude, and altitude coordinates",
        "image_privacy.toggle.strip_exif": "Strip EXIF & Camera Tags",
        "image_privacy.toggle.strip_exif_detail": "Remove camera model, timestamps, lens, and IPTC/XMP tags",
        "image_privacy.preset.label": "Max Dimension",
        "image_privacy.preset.original.short": "Original",
        "image_privacy.preset.original.title": "Original Size",
        "image_privacy.preset.balanced1600.short": "1600px",
        "image_privacy.preset.balanced1600.title": "Balanced (1600px)",
        "image_privacy.preset.compact1024.short": "1024px",
        "image_privacy.preset.compact1024.title": "Compact (1024px)",
        "image_privacy.preset.small800.short": "800px",
        "image_privacy.preset.small800.title": "Small (800px)",
        "image_privacy.quality.label": "JPEG Quality",
        "image_privacy.quality.value": "%lld%%",
        "image_privacy.action.scrub_one": "Scrub & Optimize",
        "image_privacy.action.scrub_all": "Scrub All Images (%lld)",
        "image_privacy.action.processing": "Scrubbing…",
        "image_privacy.feedback.success_saved": "Scrubbed %lld tag(s) · Saved %@",
        "image_privacy.feedback.success_clean": "Scrubbed %lld tag(s) · Metadata clean",
        "image_privacy.feedback.batch_saved": "Optimized %lld image(s) · Saved %@",
        "image_privacy.feedback.batch_clean": "Scrubbed %lld image(s) · Metadata clean",
        "image_privacy.feedback.nothing_to_do": "Select at least one metadata scrub option or resize preset",
        "image_privacy.feedback.failed": "Unable to optimize selected image",
        "image_privacy.demo.filename": "SanFrancisco-Trip-IMG_4821.jpg",
    ]

    public static let zhHansTable: [String: String] = [
        "image_privacy.chip.gps_risk": "含定位隐私",
        "image_privacy.chip.scrub": "图片脱敏",
        "image_privacy.chip.clean": "图片已脱敏",
        "image_privacy.chip.compact": "隐私脱敏",
        "image_privacy.chip.help": "发送前检查并抹除图片 EXIF/GPS 隐私信息或智能缩放压缩",
        "image_privacy.popover.title": "图片隐私脱敏与压缩",
        "image_privacy.popover.subtitle_risk": "%lld 张图片包含敏感元数据",
        "image_privacy.popover.subtitle_gps": "检测到附件图片包含 GPS 位置信息",
        "image_privacy.popover.subtitle_clean": "所有附件图片均已完成脱敏",
        "image_privacy.popover.empty": "当前草稿暂无支持的图片附件。",
        "image_privacy.item.gps_badge": "定位: %@",
        "image_privacy.item.camera_badge": "%@",
        "image_privacy.item.timestamp_badge": "%@",
        "image_privacy.item.tags_count": "%lld 项元数据",
        "image_privacy.item.clean_badge": "已脱敏",
        "image_privacy.item.saved_badge": "-%@",
        "image_privacy.item.scrub_single": "脱敏",
        "image_privacy.item.reapply_single": "重新处理",
        "image_privacy.item.unreadable_hint": "暂无法直接读取本地源文件，仍可执行云端重传脱敏",
        "image_privacy.toggle.strip_gps": "抹除 GPS 定位信息",
        "image_privacy.toggle.strip_gps_detail": "移除经纬度与海拔坐标",
        "image_privacy.toggle.strip_exif": "抹除 EXIF 与设备信息",
        "image_privacy.toggle.strip_exif_detail": "移除相机型号、拍摄时间、镜头及 IPTC/XMP 标签",
        "image_privacy.preset.label": "最大边长",
        "image_privacy.preset.original.short": "原图",
        "image_privacy.preset.original.title": "保持原尺寸",
        "image_privacy.preset.balanced1600.short": "1600px",
        "image_privacy.preset.balanced1600.title": "均衡 (1600px)",
        "image_privacy.preset.compact1024.short": "1024px",
        "image_privacy.preset.compact1024.title": "紧凑 (1024px)",
        "image_privacy.preset.small800.short": "800px",
        "image_privacy.preset.small800.title": "轻量 (800px)",
        "image_privacy.quality.label": "JPEG 画质",
        "image_privacy.quality.value": "%lld%%",
        "image_privacy.action.scrub_one": "一键脱敏压缩",
        "image_privacy.action.scrub_all": "全部脱敏优化 (%lld)",
        "image_privacy.action.processing": "正在处理…",
        "image_privacy.feedback.success_saved": "已抹除 %lld 项标签 · 节省 %@",
        "image_privacy.feedback.success_clean": "已抹除 %lld 项标签 · 元数据已清零",
        "image_privacy.feedback.batch_saved": "已优化 %lld 张图片 · 节省 %@",
        "image_privacy.feedback.batch_clean": "已脱敏 %lld 张图片 · 元数据已清零",
        "image_privacy.feedback.nothing_to_do": "请至少开启一项脱敏开关或选择缩放预设",
        "image_privacy.feedback.failed": "无法优化所选图片",
        "image_privacy.demo.filename": "旧金山街景-IMG_4821.jpg",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
