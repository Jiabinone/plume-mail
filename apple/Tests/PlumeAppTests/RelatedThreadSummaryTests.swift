import PlumeReaderUI
import Testing

@Test("Related thread summary skips blank subjects")
func relatedThreadSummaryUsesFirstReadableSubject() {
    let subject = RelatedThreadSummary.displaySubject(
        from: ["  \n", "  Release review  ", "Later subject"],
        fallback: "No subject"
    )

    #expect(subject == "Release review")
}

@Test("Related thread summary uses fallback for empty subjects and preserves long text")
func relatedThreadSummaryHandlesEmptyAndLongSubjects() {
    let fallback = RelatedThreadSummary.displaySubject(from: ["", " \t "], fallback: "No subject")
    let longSubject = Array(repeating: "Quarterly planning update", count: 12).joined(separator: " ")
    let displayed = RelatedThreadSummary.displaySubject(from: [longSubject], fallback: "No subject")

    #expect(fallback == "No subject")
    #expect(displayed == longSubject)
}
