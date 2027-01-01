import Foundation
import PlumeModels

package struct InboxInsightsReportContext {
    package let scope: String
    package let window: String
    package let updated: String

    package init(
        report: InboxInsightsReport,
        accounts: [AccountInfo],
        localeCode: String,
        timeZone: TimeZone = .current
    ) {
        if let accountID = report.accountId {
            let account = accounts.first { $0.id == accountID }
            let name = account?.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            let email = account?.email.address.trimmingCharacters(in: .whitespacesAndNewlines)
            scope = [name, email].compactMap { $0 }.first { !$0.isEmpty && $0 != accountID }
                ?? InboxInsightsL10n.string("insights.context.unknown_account", localeCode: localeCode)
        } else {
            scope = InboxInsightsL10n.string("insights.context.all_accounts", localeCode: localeCode)
        }

        window = InboxInsightsL10n.format(
            "insights.context.window", localeCode: localeCode, Int64(report.overview.windowDays)
        )

        if report.generatedAtTs > 0 {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: localeCode)
            formatter.timeZone = timeZone
            formatter.dateStyle = .medium
            formatter.timeStyle = .short
            let date = Date(timeIntervalSince1970: TimeInterval(report.generatedAtTs))
            updated = InboxInsightsL10n.format(
                "insights.context.updated", localeCode: localeCode, formatter.string(from: date)
            )
        } else {
            updated = InboxInsightsL10n.string("insights.context.unknown_update", localeCode: localeCode)
        }
    }
}

package struct InboxInsightsReportRequest: Equatable {
    package let window: InboxInsightsWindow
    package let accountId: String?
    package let revision: UUID

    package init(window: InboxInsightsWindow, accountId: String?, revision: UUID) {
        self.window = window
        self.accountId = accountId
        self.revision = revision
    }
}

package enum InboxInsightsReportPhase: Equatable {
    case loading
    case loaded(InboxInsightsReport)
    case failed
}

package struct InboxInsightsReportResult {
    private let request: InboxInsightsReportRequest
    private let phase: InboxInsightsReportPhase

    package init(request: InboxInsightsReportRequest, phase: InboxInsightsReportPhase) {
        self.request = request
        self.phase = phase
    }

    package func phase(for activeRequest: InboxInsightsReportRequest) -> InboxInsightsReportPhase {
        request == activeRequest ? phase : .loading
    }
}
