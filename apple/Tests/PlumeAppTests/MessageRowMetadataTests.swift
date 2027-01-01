import Testing
import PlumeModels
@testable import PlumeApp

@Suite("Message Row Metadata")
struct MessageRowMetadataTests {
    @Test func labelPresentationReportsExactOverflowAtCommonAndCrowdedCounts() {
        let labels = (0..<4).map { index in
            MailLabel(id: "label-\(index)", name: "Label \(index)")
        }

        let empty = MessageRowMetadataPresentation.make(labels: [])
        #expect(empty.visibleLabels.isEmpty)
        #expect(empty.overflowCount == 0)

        let common = MessageRowMetadataPresentation.make(labels: Array(labels.prefix(2)))
        #expect(common.visibleLabels.map(\.id) == ["label-0", "label-1"])
        #expect(common.overflowCount == 0)

        let crowded = MessageRowMetadataPresentation.make(labels: labels)
        #expect(crowded.visibleLabels.map(\.id) == ["label-0", "label-1"])
        #expect(crowded.overflowCount == 2)
    }

    @Test func labelPresentationHandlesZeroAndCustomLimits() {
        let labels = (0..<3).map { index in
            MailLabel(id: "label-\(index)", name: "Label \(index)")
        }

        let noneVisible = MessageRowMetadataPresentation.make(labels: labels, visibleLabelLimit: 0)
        #expect(noneVisible.visibleLabels.isEmpty)
        #expect(noneVisible.overflowCount == 3)

        let allVisible = MessageRowMetadataPresentation.make(labels: labels, visibleLabelLimit: 5)
        #expect(allVisible.visibleLabels.map(\.id) == ["label-0", "label-1", "label-2"])
        #expect(allVisible.overflowCount == 0)

        let negativeLimit = MessageRowMetadataPresentation.make(labels: labels, visibleLabelLimit: -1)
        #expect(negativeLimit.visibleLabels.isEmpty)
        #expect(negativeLimit.overflowCount == 3)
    }
}
