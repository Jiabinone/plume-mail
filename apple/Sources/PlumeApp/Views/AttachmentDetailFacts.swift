import Foundation
import PlumeModels
import SwiftUI

struct AttachmentDetailFacts: Equatable {
    let displayType: String
    let fullContentType: String?

    init(report: AttachmentSafetyReport, rawContentType: String) {
        let normalizedType = report.normalizedContentType.trimmingCharacters(in: .whitespacesAndNewlines)
        displayType = normalizedType.isEmpty
            ? report.effectiveExtension?.uppercased() ?? "—"
            : normalizedType

        fullContentType = rawContentType.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? nil
            : rawContentType
    }
}

struct AttachmentDetailTypeValue: View {
    let displayType: String
    let fullContentType: String

    var body: some View {
        Text(displayType)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
            .accessibilityLabel(fullContentType)
            .help(fullContentType)
    }
}
