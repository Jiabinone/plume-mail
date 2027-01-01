import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// the Compose Confidential PDF & Image Watermark Studio.
public enum ComposeWatermarkL10n: Sendable {
    public static let enTable: [String: String] = [
        "watermark.chip.action": "Watermark",
        "watermark.chip.applied": "Watermarked",
        "watermark.chip.compact": "Mark",
        "watermark.chip.help": "Apply vector PDF or image anti-leak confidential watermarks before sending",
        "watermark.popover.title": "Confidential Watermark Studio",
        "watermark.popover.subtitle": "Vector PDF & image anti-leak stamp",
        "watermark.popover.subtitle_applied": "%lld attachment(s) watermarked",
        "watermark.popover.empty": "Attach a PDF or image to add a confidential watermark.",
        "watermark.target.label": "Attachment",
        "watermark.target.pdf_badge": "PDF",
        "watermark.target.image_badge": "Image",
        "watermark.target.applied_badge": "Stamped",
        "watermark.preview.label": "Live Preview",
        "watermark.preview.text_prefix": "Text: %@",
        "watermark.preview.unavailable": "Preview unavailable until local file is readable",
        "watermark.preset.label": "Preset",
        "watermark.preset.confidential": "Confidential",
        "watermark.preset.draft": "Draft",
        "watermark.preset.do_not_forward": "Do Not Forward",
        "watermark.preset.internal_only": "Internal Only",
        "watermark.preset.custom": "Custom",
        "watermark.stamp.confidential": "CONFIDENTIAL",
        "watermark.stamp.draft": "DRAFT",
        "watermark.stamp.do_not_forward": "DO NOT FORWARD",
        "watermark.stamp.internal_only": "INTERNAL ONLY",
        "watermark.custom.placeholder": "Enter custom watermark text…",
        "watermark.toggle.recipient": "Include recipient (%@)",
        "watermark.toggle.recipient_empty": "Include recipient email",
        "watermark.toggle.date": "Include date stamp",
        "watermark.placement.label": "Layout",
        "watermark.placement.diagonal_tiled": "Diagonal Tile",
        "watermark.placement.center_diagonal": "Center Stamp",
        "watermark.placement.bottom_banner": "Bottom Bar",
        "watermark.tint.label": "Ink",
        "watermark.tint.slate": "Slate",
        "watermark.tint.crimson": "Crimson",
        "watermark.tint.amber": "Amber",
        "watermark.tint.blue": "Cobalt",
        "watermark.opacity.label": "Opacity",
        "watermark.opacity.value": "%lld%%",
        "watermark.angle.label": "Angle",
        "watermark.angle.value": "%lld°",
        "watermark.scale.label": "Scale",
        "watermark.scale.value": "%.1fx",
        "watermark.action.apply": "Apply Watermark",
        "watermark.action.reapply": "Update Watermark",
        "watermark.action.applying": "Rendering…",
        "watermark.feedback.success_pdf": "Watermarked %lld pages · %@",
        "watermark.feedback.success_pdf_single": "Watermarked 1 page · %@",
        "watermark.feedback.success_image": "Watermarked image · %@",
        "watermark.feedback.failed": "Unable to render watermark for this attachment",
        "watermark.demo.pdf_filename": "Series-A-Term-Sheet.pdf",
    ]

    public static let zhHansTable: [String: String] = [
        "watermark.chip.action": "机密水印",
        "watermark.chip.applied": "已加水印",
        "watermark.chip.compact": "水印",
        "watermark.chip.help": "发送前为 PDF 与图片附件添加防外泄矢量水印与收件人溯源戳",
        "watermark.popover.title": "机密水印工坊",
        "watermark.popover.subtitle": "PDF 矢量多页与图片防外泄水印",
        "watermark.popover.subtitle_applied": "已为 %lld 个附件添加防外泄水印",
        "watermark.popover.empty": "当前草稿暂无支持的 PDF 或图片附件。",
        "watermark.target.label": "目标附件",
        "watermark.target.pdf_badge": "PDF",
        "watermark.target.image_badge": "图片",
        "watermark.target.applied_badge": "已加印",
        "watermark.preview.label": "实时预览",
        "watermark.preview.text_prefix": "印记: %@",
        "watermark.preview.unavailable": "暂无法直接读取本地源文件，可上传后预览",
        "watermark.preset.label": "水印预设",
        "watermark.preset.confidential": "机密",
        "watermark.preset.draft": "草稿",
        "watermark.preset.do_not_forward": "禁止转发",
        "watermark.preset.internal_only": "仅供内部",
        "watermark.preset.custom": "自定义",
        "watermark.stamp.confidential": "机密文件 · CONFIDENTIAL",
        "watermark.stamp.draft": "草稿 · DRAFT",
        "watermark.stamp.do_not_forward": "禁止转发 · DO NOT FORWARD",
        "watermark.stamp.internal_only": "仅供内部 · INTERNAL ONLY",
        "watermark.custom.placeholder": "输入自定义水印文字…",
        "watermark.toggle.recipient": "附带收件人 (%@)",
        "watermark.toggle.recipient_empty": "附带收件人邮箱",
        "watermark.toggle.date": "附带发送日期戳",
        "watermark.placement.label": "布局方式",
        "watermark.placement.diagonal_tiled": "斜向平铺",
        "watermark.placement.center_diagonal": "居中斜印",
        "watermark.placement.bottom_banner": "底部溯源条",
        "watermark.tint.label": "色板",
        "watermark.tint.slate": "石板灰",
        "watermark.tint.crimson": "朱红",
        "watermark.tint.amber": "琥珀",
        "watermark.tint.blue": "钴蓝",
        "watermark.opacity.label": "透明度",
        "watermark.opacity.value": "%lld%%",
        "watermark.angle.label": "倾斜角",
        "watermark.angle.value": "%lld°",
        "watermark.scale.label": "字号",
        "watermark.scale.value": "%.1fx",
        "watermark.action.apply": "应用水印",
        "watermark.action.reapply": "更新水印",
        "watermark.action.applying": "正在渲染…",
        "watermark.feedback.success_pdf": "已完成 %lld 页矢量水印 · %@",
        "watermark.feedback.success_pdf_single": "已完成 1 页矢量水印 · %@",
        "watermark.feedback.success_image": "已完成图片水印 · %@",
        "watermark.feedback.failed": "无法为所选附件渲染水印",
        "watermark.demo.pdf_filename": "A轮融资条款清单-TermSheet.pdf",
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
