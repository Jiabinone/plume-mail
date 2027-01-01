import Foundation
import PlumeModels
import PlumeComposeKit

struct QuickReplyTargetPresentation: Equatable {
    let summary: String?
    private let to: [EmailAddress]
    private let cc: [EmailAddress]
    private let usesAddresses: Bool

    init(plan: QuickReplyPlan, security: MessageSecurityReport) {
        to = plan.to.filter(Self.hasAddress)
        cc = plan.cc.filter(Self.hasAddress)
        usesAddresses = security.requiresReplyReview
        let recipients = to + cc
        guard let first = recipients.first else {
            summary = nil
            return
        }
        // 只显示发送计划中真实的目标，风险报告里的 Reply-To 可能与它不同。
        let label = (usesAddresses ? first.address : first.displayLabel).trimmingCharacters(in: .whitespacesAndNewlines)
        summary = recipients.count > 1 ? "\(label) +\(recipients.count - 1)" : label
    }

    var toSummary: String { labels(to) }
    var ccSummary: String { labels(cc) }

    private func labels(_ recipients: [EmailAddress], full: Bool = false) -> String {
        recipients.map { recipient in
            if usesAddresses { return recipient.address.trimmingCharacters(in: .whitespacesAndNewlines) }
            return full ? Self.fullLabel(recipient) : recipient.displayLabel
        }.joined(separator: ", ")
    }

    func helperText(toPrefix: String, ccPrefix: String) -> String? {
        var sections: [String] = []
        if !to.isEmpty {
            sections.append("\(toPrefix): \(labels(to, full: true))")
        }
        if !cc.isEmpty {
            sections.append("\(ccPrefix): \(labels(cc, full: true))")
        }
        return sections.isEmpty ? nil : sections.joined(separator: " · ")
    }

    private static func hasAddress(_ recipient: EmailAddress) -> Bool {
        !recipient.address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private static func fullLabel(_ recipient: EmailAddress) -> String {
        let name = recipient.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty || name.caseInsensitiveCompare(recipient.address) == .orderedSame
            ? recipient.address : "\(name) <\(recipient.address)>"
    }
}
