import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for the
/// Reader Image Gallery Strip and Lightbox Viewer.
public enum ReaderImageGalleryL10n: Sendable {
    public static let enTable: [String: String] = [
        "reader_gallery.strip.title": "Image Gallery",
        "reader_gallery.strip.count": "%lld images",
        "reader_gallery.strip.count_single": "1 image",
        "reader_gallery.strip.open_gallery": "Open Gallery",
        "reader_gallery.strip.save_all": "Save All…",
        "reader_gallery.strip.demo_badge": "Demo Preview",
        "reader_gallery.strip.loading": "Loading…",
        "reader_gallery.strip.risk_badge": "Check Risk",

        "reader_gallery.lightbox.title": "Image Lightbox",
        "reader_gallery.lightbox.index_counter": "%lld / %lld",
        "reader_gallery.lightbox.previous": "Previous Image (←)",
        "reader_gallery.lightbox.next": "Next Image (→)",
        "reader_gallery.lightbox.zoom_out": "Zoom Out (-)",
        "reader_gallery.lightbox.zoom_in": "Zoom In (+)",
        "reader_gallery.lightbox.zoom_reset": "Reset Zoom & Rotation (0)",
        "reader_gallery.lightbox.rotate": "Rotate 90° Clockwise (R)",
        "reader_gallery.lightbox.copy": "Copy Image",
        "reader_gallery.lightbox.save": "Save…",
        "reader_gallery.lightbox.save_all": "Save All…",
        "reader_gallery.lightbox.close": "Close (Esc)",
        "reader_gallery.lightbox.retry": "Retry Load",
        "reader_gallery.lightbox.loading": "Loading full-resolution image…",
        "reader_gallery.lightbox.demo_banner": "Demo mode: showing high-resolution local preview card for %@.",
        "reader_gallery.lightbox.shortcuts_hint": "←/→ Switch · +/-/0 Zoom · R Rotate · ⌘C Copy · Drag Pan · Esc Close",
        "reader_gallery.lightbox.risk_title": "Safety Check Required",
        "reader_gallery.lightbox.risk_message": "This image attachment was flagged by Attachment Safety Analyzer. Confirm before loading or exporting.",
        "reader_gallery.lightbox.risk_confirm": "Load Image Anyway",

        "reader_gallery.zoom.fit": "Fit",
        "reader_gallery.zoom.x100": "100%",
        "reader_gallery.zoom.x150": "150%",
        "reader_gallery.zoom.x200": "200%",

        "reader_gallery.error.load_failed": "Unable to load image attachment: %@",
        "reader_gallery.error.decode_failed": "This attachment could not be decoded as a supported raster image.",
        "reader_gallery.error.save_failed": "Failed to save image: %@",
        "reader_gallery.error.save_all_partial": "Saved %lld of %lld images (%lld failed).",

        "reader_gallery.feedback.copied": "Copied image to clipboard",
        "reader_gallery.feedback.saved_one": "Saved %@",
        "reader_gallery.feedback.saved_all": "Saved %lld image(s) to %@",
        "reader_gallery.panel.save_title": "Save Image Attachment",
        "reader_gallery.panel.save_all_title": "Choose Folder to Save All Images",
    ]

    public static let zhHansTable: [String: String] = [
        "reader_gallery.strip.title": "图片画廊",
        "reader_gallery.strip.count": "%lld 张图片",
        "reader_gallery.strip.count_single": "1 张图片",
        "reader_gallery.strip.open_gallery": "打开画廊",
        "reader_gallery.strip.save_all": "保存全部…",
        "reader_gallery.strip.demo_badge": "演示预览",
        "reader_gallery.strip.loading": "加载中…",
        "reader_gallery.strip.risk_badge": "需安全确认",

        "reader_gallery.lightbox.title": "图片灯箱预览",
        "reader_gallery.lightbox.index_counter": "%lld / %lld",
        "reader_gallery.lightbox.previous": "上一张 (←)",
        "reader_gallery.lightbox.next": "下一张 (→)",
        "reader_gallery.lightbox.zoom_out": "缩小 (-)",
        "reader_gallery.lightbox.zoom_in": "放大 (+)",
        "reader_gallery.lightbox.zoom_reset": "重置缩放与旋转 (0)",
        "reader_gallery.lightbox.rotate": "顺时针旋转 90° (R)",
        "reader_gallery.lightbox.copy": "复制图片",
        "reader_gallery.lightbox.save": "保存…",
        "reader_gallery.lightbox.save_all": "保存全部…",
        "reader_gallery.lightbox.close": "关闭 (Esc)",
        "reader_gallery.lightbox.retry": "重试加载",
        "reader_gallery.lightbox.loading": "正在加载高清图片…",
        "reader_gallery.lightbox.demo_banner": "演示模式：已为 %@ 自动渲染高清本地预览卡片。",
        "reader_gallery.lightbox.shortcuts_hint": "←/→ 切换 · +/-/0 缩放 · R 旋转 · ⌘C 复制 · 放大拖拽平移 · Esc 关闭",
        "reader_gallery.lightbox.risk_title": "需要安全确认",
        "reader_gallery.lightbox.risk_message": "该图片附件触发了附件安全检查警告，请在加载或导出前确认。",
        "reader_gallery.lightbox.risk_confirm": "仍要加载图片",

        "reader_gallery.zoom.fit": "适合",
        "reader_gallery.zoom.x100": "100%",
        "reader_gallery.zoom.x150": "150%",
        "reader_gallery.zoom.x200": "200%",

        "reader_gallery.error.load_failed": "无法加载图片附件：%@",
        "reader_gallery.error.decode_failed": "无法将该附件解码为受支持的位图图片。",
        "reader_gallery.error.save_failed": "保存图片失败：%@",
        "reader_gallery.error.save_all_partial": "已保存 %lld / %lld 张图片（%lld 张失败）。",

        "reader_gallery.feedback.copied": "已复制图片到剪贴板",
        "reader_gallery.feedback.saved_one": "已保存 %@",
        "reader_gallery.feedback.saved_all": "已将 %lld 张图片保存到 %@",
        "reader_gallery.panel.save_title": "保存图片附件",
        "reader_gallery.panel.save_all_title": "选择保存全部图片的文件夹",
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
