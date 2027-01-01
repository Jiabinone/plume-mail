import Foundation
import PlumeModels

struct MessageRowReadingContext {
    let subject: String
    let absoluteTime: String

    var tooltip: String { absoluteTime + "\n" + subject }
    var accessibilityText: String { subject + " · " + absoluteTime }

    init(message: MessageSummary, localeCode: String, timeZone: TimeZone = .autoupdatingCurrent) {
        subject = message.readerSubject(localeCode: localeCode)
        // Foundation 复用相同格式的缓存，并按本地时区保留年、月、日和时分。
        absoluteTime = message.date.formatted(
            Date.FormatStyle(
                date: .abbreviated,
                time: .shortened,
                locale: Locale(identifier: localeCode),
                timeZone: timeZone
            )
        )
    }
}
