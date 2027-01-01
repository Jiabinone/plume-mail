import PlumeModels

struct MessageRowMetadataPresentation: Equatable {
    let visibleLabels: [MailLabel]
    let overflowCount: Int

    static func make(labels: [MailLabel], visibleLabelLimit: Int = 2) -> Self {
        let visibleCount = min(labels.count, max(0, visibleLabelLimit))
        return Self(
            visibleLabels: Array(labels.prefix(visibleCount)),
            overflowCount: labels.count - visibleCount
        )
    }
}
