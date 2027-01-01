import PlumeAppCore
import SwiftUI

package struct SyncErrorDisclosureView: View {
    private let detail: String?
    private let title: String
    private let isExpanded: Binding<Bool>?
    @State private var expanded = false
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(error: String?, title: String, isExpanded: Binding<Bool>? = nil) {
        detail = error.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
        self.title = title
        self.isExpanded = isExpanded
    }

    private var expansion: Binding<Bool> {
        isExpanded ?? $expanded
    }

    package var visibleDetail: String? {
        expansion.wrappedValue ? detail : nil
    }

    package var body: some View {
        Group {
            if detail != nil {
                DisclosureGroup(isExpanded: expansion) {
                    if let visibleDetail {
                        Text(verbatim: visibleDetail)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                            .lineLimit(nil)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.vertical, PlumeMetrics.space1)
                    }
                } label: {
                    Text(title)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                .transaction { transaction in
                    if reduceMotion {
                        transaction.animation = nil
                        transaction.disablesAnimations = true
                    }
                }
            }
        }
        .onChange(of: detail == nil) { _, isMissing in
            if isMissing {
                expansion.wrappedValue = false
            }
        }
    }
}
