import PlumeAppCore
import PlumeModels
import SwiftUI

enum GeneralSettingsPickerTitle: String, CaseIterable {
    case appearance = "appearance.picker"
    case listDensity = "density.picker"
    case language = "language.picker"
    case readingWidth = "reader.width.label"
    case markAsRead = "reader.mark_read.label"
    case syncInterval = "settings.sync.interval"
    case undoDelay = "settings.undo.delay"

    func localized(localeCode: String) -> String {
        L10n.string(rawValue, localeCode: localeCode)
    }
}

struct GeneralSettingsPicker<Selection: Hashable, Options: View>: View {
    enum Style {
        case menu
        case segmented
    }

    let title: String
    let selection: Binding<Selection>
    var style: Style = .menu
    let width: CGFloat
    @ViewBuilder let options: () -> Options

    @Environment(\.plumePalette) private var palette

    var body: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space3) {
            Text(verbatim: title)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
            Spacer(minLength: PlumeMetrics.space3)

            switch style {
            case .menu:
                Picker("", selection: selection, content: options)
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: width, alignment: .trailing)
                    .accessibilityLabel(Text(verbatim: title))
            case .segmented:
                Picker("", selection: selection, content: options)
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: width)
                    // 在组层命名，保留每个原生分段的名称和选中状态。
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(Text(verbatim: title))
            }
        }
    }
}
