import Foundation

/// Formats attachment byte counts using Foundation's locale-aware `.byteCount` style.
public enum AttachmentSizeFormatter {
    public static func format(bytes: UInt64, locale: Locale) -> String {
        let clamped = Int64(min(bytes, UInt64(Int64.max)))
        return clamped.formatted(.byteCount(style: .file).locale(locale))
    }

    public static func format(bytes: UInt64, localeCode: String) -> String {
        format(bytes: bytes, locale: Locale(identifier: localeCode))
    }
}
