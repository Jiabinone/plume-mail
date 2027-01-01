import Foundation
import PlumeModels

package struct SecurityAuditPresentation {
    package struct Group: Identifiable {
        package let id: Int
        package let openMessageID: String?
        package let remediationDomain: String?
        package let subject: String?
        package let sender: String
        package fileprivate(set) var findings: [SecurityAuditFinding]

        package func isRemediationBusy(in busyDomains: Set<String>) -> Bool {
            remediationDomain.map(busyDomains.contains) ?? false
        }
    }

    private struct GroupKey: Hashable {
        let messageID: String
        let sender: String
        let domain: String
        let subject: String?
        let date: Int64
    }

    package let groups: [Group]
    package let findingCount: Int
    package let identifiedMessageCount: Int

    package init(report: SecurityAuditReport, severity: SecurityAuditSeverity?) {
        let findings = report.filteredFindings(severity: severity)
        var groups: [Group] = []
        var groupIndices: [GroupKey: Int] = [:]
        var messageIDs: Set<String> = []

        for (index, finding) in findings.enumerated() {
            let trimmedID = finding.messageId?.trimmingCharacters(in: .whitespacesAndNewlines)
            let openMessageID = trimmedID.flatMap { $0.isEmpty ? nil : $0 }
            let domain = finding.remediationDomain

            if let openMessageID {
                messageIDs.insert(openMessageID)
            }

            // 只有邮件身份、来源与处置目标一致时，才共享操作。
            if openMessageID != nil, let messageID = finding.messageId, let domain,
               !finding.senderAddr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let key = GroupKey(
                    messageID: messageID, sender: finding.senderAddr, domain: domain,
                    subject: finding.subject, date: finding.dateTs
                )
                if let groupIndex = groupIndices[key] {
                    groups[groupIndex].findings.append(finding)
                    continue
                }
                groupIndices[key] = groups.count
            }

            groups.append(Group(
                id: index, openMessageID: openMessageID, remediationDomain: domain,
                subject: finding.subject, sender: finding.senderAddr, findings: [finding]
            ))
        }

        self.groups = groups
        self.findingCount = findings.count
        self.identifiedMessageCount = messageIDs.count
    }
}
