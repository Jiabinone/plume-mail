import Foundation
import PlumeModels
import PlumeComposeKit

struct QuickReplyTargetPresentation: Equatable {
    let summary: String?
    private let to: [EmailAddress]
    private let cc: [EmailAddress]

    init(plan: QuickReplyPlan) {
        to = plan.to.filter(Self.hasAddress)
        cc = plan.cc.filter(Self.hasAddress)
        let recipients = to + cc
        guard let first = recipients.first else {
            summary = nil
            return
        }
        let label = first.displayLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        summary = recipients.count > 1 ? "\(label) +\(recipients.count - 1)" : label
    }

    func helperText(toPrefix: String, ccPrefix: String) -> String? {
        var sections: [String] = []
        if !to.isEmpty {
            sections.append("\(toPrefix): \(to.map(Self.fullLabel).joined(separator: ", "))")
        }
        if !cc.isEmpty {
            sections.append("\(ccPrefix): \(cc.map(Self.fullLabel).joined(separator: ", "))")
        }
        return sections.isEmpty ? nil : sections.joined(separator: " · ")
    }

    private static func hasAddress(_ recipient: EmailAddress) -> Bool {
        !recipient.address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private static func fullLabel(_ recipient: EmailAddress) -> String {
        let name = recipient.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? recipient.address : "\(name) <\(recipient.address)>"
    }
}
