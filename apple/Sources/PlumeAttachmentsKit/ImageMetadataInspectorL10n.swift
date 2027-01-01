import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for the
/// incoming Image EXIF / GPS / Device Metadata Inspector & Scrubber workshop.
public enum ImageMetadataInspectorL10n: Sendable {
    public static let enTable: [String: String] = [
        "image_inspector.hub.button": "Inspect Metadata",
        "image_inspector.hub.button_help": "Inspect embedded EXIF, GPS location, camera serials, and export a clean copy",
        "image_inspector.sheet.title": "Image Metadata Inspector & Scrubber",
        "image_inspector.sheet.subtitle": "Pure local Apple ImageIO inspection & privacy scrub — zero data leaves this Mac",
        "image_inspector.demo.badge": "Demo Sample",
        "image_inspector.demo.banner": "Viewing this attachment's real metadata. Load the built-in GPS & EXIF sample photo anytime to test deep scrubbing.",
        "image_inspector.demo.banner_sample": "Loaded built-in sample photo with real GPS coordinates, camera serial number, timestamps, and IPTC tags.",
        "image_inspector.demo.load_sample": "Load GPS Sample Photo",
        "image_inspector.demo.restore_attachment": "Restore Attachment",
        "image_inspector.loading": "Inspecting image metadata locally…",
        "image_inspector.error.load_failed": "Unable to load this image attachment (%@).",
        "image_inspector.error.invalid_image": "This file could not be decoded as a supported raster image.",
        "image_inspector.error.scrub_failed": "Failed to scrub and re-encode this image locally.",
        "image_inspector.error.save_failed": "Failed to save clean image: %@",

        "image_inspector.risk.clean": "Clean",
        "image_inspector.risk.caution": "Metadata Present",
        "image_inspector.risk.high": "High Privacy Risk",
        "image_inspector.verdict.clean": "No sensitive GPS, device serial, timestamp, or IPTC/XMP metadata detected.",
        "image_inspector.verdict.caution": "Embedded device, timestamp, software, or IPTC/XMP tags are present in this image.",
        "image_inspector.verdict.high": "Contains sensitive GPS coordinates or camera/lens serial numbers that can identify location or hardware.",

        "image_inspector.kpi.dimensions": "Dimensions",
        "image_inspector.kpi.size": "File Size",
        "image_inspector.kpi.format": "Format",
        "image_inspector.kpi.sensitive": "Sensitive Tags",
        "image_inspector.kpi.gps": "GPS",
        "image_inspector.kpi.gps_none": "None",

        "image_inspector.tab.metadata": "Metadata",
        "image_inspector.tab.scrub": "Scrub & Export",

        "image_inspector.search.placeholder": "Search key, raw tag, or value…",
        "image_inspector.filter.all": "All",
        "image_inspector.filter.sensitive": "Sensitive",
        "image_inspector.filter.location_gps": "GPS",
        "image_inspector.filter.camera_lens": "Camera",
        "image_inspector.filter.capture_software": "Time & Software",
        "image_inspector.filter.iptc_xmp": "IPTC & XMP",
        "image_inspector.filter.technical_color": "Technical",

        "image_inspector.category.location_gps": "Location & GPS",
        "image_inspector.category.camera_lens": "Camera, Lens & Serials",
        "image_inspector.category.capture_software": "Timestamps & Software",
        "image_inspector.category.iptc_xmp": "IPTC & XMP Metadata",
        "image_inspector.category.technical_color": "Technical & Color Profile",

        "image_inspector.badge.sensitive": "Sensitive",
        "image_inspector.badge.will_strip": "Will Strip",
        "image_inspector.entries.empty": "No metadata entries match the current filter or search.",
        "image_inspector.action.copy_value": "Copy value",
        "image_inspector.action.copy_report": "Copy Audit Report (Markdown)",
        "image_inspector.action.run_scrub": "Preview Scrub Result",
        "image_inspector.action.copy_clean_image": "Copy Clean Image",
        "image_inspector.action.save_clean_copy": "Save Clean Copy…",
        "image_inspector.action.scrubbing": "Scrubbing…",
        "image_inspector.action.close": "Close",

        "image_inspector.scrub.policy_header": "Privacy Scrub Policy",
        "image_inspector.scrub.projected_remove": "Projected removal: %lld sensitive tag(s)",
        "image_inspector.scrub.none_selected": "Enable at least one strip option to remove metadata",
        "image_inspector.toggle.gps": "Strip GPS Coordinates & Altitude",
        "image_inspector.toggle.gps_detail": "Removes latitude, longitude, altitude, bearing, and GPS timestamps",
        "image_inspector.toggle.camera": "Strip Camera Make, Lens, Serials & Software",
        "image_inspector.toggle.camera_detail": "Removes camera model, lens, body/lens serials, exposure, software, and MakerNotes",
        "image_inspector.toggle.timestamps": "Strip Capture & Digitized Timestamps",
        "image_inspector.toggle.timestamps_detail": "Removes DateTimeOriginal, DateTimeDigitized, TIFF DateTime, and timezone offsets",
        "image_inspector.toggle.iptc_xmp": "Strip IPTC, Author, Copyright & XMP",
        "image_inspector.toggle.iptc_xmp_detail": "Removes IPTC location/keywords, Artist/Copyright, comments, and XMP packets",
        "image_inspector.toggle.orientation": "Bake Visual Orientation Into Pixels",
        "image_inspector.toggle.orientation_detail": "Applies EXIF rotation directly to pixels so clean copies never appear sideways",
        "image_inspector.scrub.quality": "Output JPEG/HEIC Quality",
        "image_inspector.scrub.png_lossless": "PNG input detected — clean copy preserves lossless PNG format and alpha transparency.",

        "image_inspector.result.title": "Verified Scrub Comparison (Before → After)",
        "image_inspector.result.removed": "Removed: %lld tag(s)",
        "image_inspector.result.remaining": "Remaining sensitive: %lld",
        "image_inspector.result.size_delta": "%@ → %@",

        "image_inspector.save_panel.title": "Save Clean Image Copy",
        "image_inspector.feedback.copied_value": "Copied %@ to clipboard",
        "image_inspector.feedback.copied_report": "Copied Markdown audit report to clipboard",
        "image_inspector.feedback.copied_image": "Copied clean image (%lld tags stripped) to clipboard",
        "image_inspector.feedback.saved": "Saved clean image to %@",

        "image_inspector.report.title": "Image EXIF & Metadata Audit Report",
        "image_inspector.report.file": "File",
        "image_inspector.report.dimensions": "Dimensions",
        "image_inspector.report.format": "Format",
        "image_inspector.report.size": "File Size",
        "image_inspector.report.risk": "Privacy Risk",
        "image_inspector.report.gps": "GPS Coordinates",
        "image_inspector.report.gps_none": "None",
        "image_inspector.report.sensitive": "Sensitive Tags",
        "image_inspector.report.xmp": "XMP Tags",
        "image_inspector.report.entries_header": "Inspected Metadata Entries",
        "image_inspector.report.col_category": "Category",
        "image_inspector.report.col_key": "Key",
        "image_inspector.report.col_raw": "Raw Tag",
        "image_inspector.report.col_value": "Value",
    ]

    public static let zhHansTable: [String: String] = [
        "image_inspector.hub.button": "透视元数据",
        "image_inspector.hub.button_help": "查看图片内嵌 EXIF、GPS 定位、设备序列号并导出隐私脱敏副本",
        "image_inspector.sheet.title": "图片 EXIF / 设备元数据透视与隐私脱敏工坊",
        "image_inspector.sheet.subtitle": "纯本地 Apple ImageIO 解析与脱敏重写 · 零数据上传",
        "image_inspector.demo.badge": "演示样本",
        "image_inspector.demo.banner": "当前展示该图片附件的真实元数据；可随时加载内置含 GPS 与序列号的演示照片体验完整脱敏。",
        "image_inspector.demo.banner_sample": "已加载内置演示照片，包含真实 GPS 经纬度、相机序列号、拍摄时间与 IPTC 标签。",
        "image_inspector.demo.load_sample": "加载 GPS 演示照片",
        "image_inspector.demo.restore_attachment": "恢复原附件",
        "image_inspector.loading": "正在本地解析图片元数据…",
        "image_inspector.error.load_failed": "无法读取该图片附件（%@）。",
        "image_inspector.error.invalid_image": "无法将该文件解析为受支持的位图图片。",
        "image_inspector.error.scrub_failed": "本地脱敏重编码失败。",
        "image_inspector.error.save_failed": "保存脱敏图片失败：%@",

        "image_inspector.risk.clean": "纯净无敏感信息",
        "image_inspector.risk.caution": "含常规元数据",
        "image_inspector.risk.high": "高隐私风险",
        "image_inspector.verdict.clean": "未检测到敏感 GPS 定位、设备序列号、拍摄时间或 IPTC/XMP 标签。",
        "image_inspector.verdict.caution": "图片中包含相机型号、拍摄时间、编辑软件或 IPTC/XMP 等可溯源标签。",
        "image_inspector.verdict.high": "检测到精确 GPS 地理坐标或机身/镜头序列号，可能暴露拍摄位置与设备身份。",

        "image_inspector.kpi.dimensions": "像素尺寸",
        "image_inspector.kpi.size": "文件大小",
        "image_inspector.kpi.format": "格式",
        "image_inspector.kpi.sensitive": "敏感标签",
        "image_inspector.kpi.gps": "GPS 定位",
        "image_inspector.kpi.gps_none": "无",

        "image_inspector.tab.metadata": "元数据透视",
        "image_inspector.tab.scrub": "脱敏与导出",

        "image_inspector.search.placeholder": "搜索字段名、原始 Tag 或值…",
        "image_inspector.filter.all": "全部",
        "image_inspector.filter.sensitive": "仅敏感",
        "image_inspector.filter.location_gps": "GPS 定位",
        "image_inspector.filter.camera_lens": "相机与镜头",
        "image_inspector.filter.capture_software": "时间与软件",
        "image_inspector.filter.iptc_xmp": "IPTC / XMP",
        "image_inspector.filter.technical_color": "技术与色彩",

        "image_inspector.category.location_gps": "位置与 GPS 坐标",
        "image_inspector.category.camera_lens": "相机、镜头与序列号",
        "image_inspector.category.capture_software": "拍摄时间与软件标识",
        "image_inspector.category.iptc_xmp": "IPTC 与 XMP 元数据",
        "image_inspector.category.technical_color": "技术参数与色彩配置",

        "image_inspector.badge.sensitive": "敏感",
        "image_inspector.badge.will_strip": "将清除",
        "image_inspector.entries.empty": "当前筛选或搜索条件下没有匹配的元数据字段。",
        "image_inspector.action.copy_value": "复制字段值",
        "image_inspector.action.copy_report": "复制审计报告 (Markdown)",
        "image_inspector.action.run_scrub": "预览脱敏结果",
        "image_inspector.action.copy_clean_image": "复制纯净图片",
        "image_inspector.action.save_clean_copy": "保存脱敏副本…",
        "image_inspector.action.scrubbing": "正在脱敏…",
        "image_inspector.action.close": "关闭",

        "image_inspector.scrub.policy_header": "隐私脱敏策略",
        "image_inspector.scrub.projected_remove": "预计清除：%lld 项敏感标签",
        "image_inspector.scrub.none_selected": "请至少勾选一项清理策略",
        "image_inspector.toggle.gps": "清除 GPS 坐标与海拔信息",
        "image_inspector.toggle.gps_detail": "移除经纬度、海拔、方向角与 GPS 时间戳",
        "image_inspector.toggle.camera": "清除相机型号、镜头、序列号与软件",
        "image_inspector.toggle.camera_detail": "移除机身/镜头型号、序列号、曝光参数、编辑软件与厂商 MakerNotes",
        "image_inspector.toggle.timestamps": "清除拍摄与数字化时间戳",
        "image_inspector.toggle.timestamps_detail": "移除 DateTimeOriginal、DateTimeDigitized、TIFF 时间与时区偏移",
        "image_inspector.toggle.iptc_xmp": "清除 IPTC、作者、版权与 XMP",
        "image_inspector.toggle.iptc_xmp_detail": "移除 IPTC 城市/关键词、作者/版权、注释及 XMP 数据包",
        "image_inspector.toggle.orientation": "将视觉方向固化到像素",
        "image_inspector.toggle.orientation_detail": "脱敏前将 EXIF 旋转写入像素，确保副本不会侧翻或倒置",
        "image_inspector.scrub.quality": "有损导出质量 (JPEG / HEIC)",
        "image_inspector.scrub.png_lossless": "检测到 PNG 格式——脱敏副本将保留无损 PNG 与 Alpha 透明通道。",

        "image_inspector.result.title": "脱敏前后复检对比（Before → After）",
        "image_inspector.result.removed": "已清除：%lld 项",
        "image_inspector.result.remaining": "剩余敏感：%lld",
        "image_inspector.result.size_delta": "%@ → %@",

        "image_inspector.save_panel.title": "保存脱敏后的纯净图片",
        "image_inspector.feedback.copied_value": "已复制 %@ 到剪贴板",
        "image_inspector.feedback.copied_report": "已复制 Markdown 审计报告到剪贴板",
        "image_inspector.feedback.copied_image": "已复制纯净图片到剪贴板（已清除 %lld 项敏感标签）",
        "image_inspector.feedback.saved": "已保存脱敏图片：%@",

        "image_inspector.report.title": "图片 EXIF 与设备元数据审计报告",
        "image_inspector.report.file": "文件名",
        "image_inspector.report.dimensions": "像素尺寸",
        "image_inspector.report.format": "格式",
        "image_inspector.report.size": "文件体积",
        "image_inspector.report.risk": "隐私风险评级",
        "image_inspector.report.gps": "GPS 坐标",
        "image_inspector.report.gps_none": "无",
        "image_inspector.report.sensitive": "敏感标签数",
        "image_inspector.report.xmp": "XMP 标签数",
        "image_inspector.report.entries_header": "检测到的元数据明细",
        "image_inspector.report.col_category": "分类",
        "image_inspector.report.col_key": "字段",
        "image_inspector.report.col_raw": "原始 Tag",
        "image_inspector.report.col_value": "值",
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
