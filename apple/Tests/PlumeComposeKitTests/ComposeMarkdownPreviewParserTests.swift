import Testing
@testable import PlumeModels
@testable import PlumeComposeKit

// MARK: - ComposeMarkdownPreviewParser Tests

@Test func emptyAndWhitespaceOnlyInputReturnsNoBlocks() {
    #expect(ComposeMarkdownPreviewParser.parse("").isEmpty)
    #expect(ComposeMarkdownPreviewParser.parse("   \n\t\n  ").isEmpty)
}

@Test func parsesHeadingsAndTreatsHashtagsWithoutSpaceAsParagraphs() {
    let md = """
    # Heading One
    ## Heading Two
    ### Heading Three
    #hashtag
    #### Heading Four Fallback
    Notes about #release-2026
    and #urgent stay in one paragraph.
    """

    let blocks = ComposeMarkdownPreviewParser.parse(md)
    #expect(blocks == [
        .heading(id: 0, level: 1, text: "Heading One"),
        .heading(id: 1, level: 2, text: "Heading Two"),
        .heading(id: 2, level: 3, text: "Heading Three"),
        .paragraph(id: 3, text: "#hashtag\n#### Heading Four Fallback\nNotes about #release-2026\nand #urgent stay in one paragraph."),
    ])
    #expect(blocks.map(\.id) == [0, 1, 2, 3])
}

@Test func parsesUnorderedAndOrderedListItems() {
    let md = """
    - Dash item
    * Star item

    1. First step
    12. Twelfth step
    """

    let blocks = ComposeMarkdownPreviewParser.parse(md)
    #expect(blocks == [
        .listItem(id: 0, marker: "•", text: "Dash item"),
        .listItem(id: 1, marker: "•", text: "Star item"),
        .listItem(id: 2, marker: "1.", text: "First step"),
        .listItem(id: 3, marker: "12.", text: "Twelfth step"),
    ])
}

@Test func paragraphSplitsBeforeOrderedListAndHorizontalRulesWithoutBlankLine() {
    let md = """
    Action items below:
    1. Confirm timeline
    2. Ship release notes
    Closing sentence before divider.
    ---
    Another paragraph.
    ***
    Final paragraph.
    ___
    """

    let blocks = ComposeMarkdownPreviewParser.parse(md)
    #expect(blocks == [
        .paragraph(id: 0, text: "Action items below:"),
        .listItem(id: 1, marker: "1.", text: "Confirm timeline"),
        .listItem(id: 2, marker: "2.", text: "Ship release notes"),
        .paragraph(id: 3, text: "Closing sentence before divider."),
        .horizontalRule(id: 4),
        .paragraph(id: 5, text: "Another paragraph."),
        .horizontalRule(id: 6),
        .paragraph(id: 7, text: "Final paragraph."),
        .horizontalRule(id: 8),
    ])
}

@Test func mergesConsecutiveBlockquoteLines() {
    let md = """
    > First quoted line
    > Second quoted line
    >Third line without space
    """

    let blocks = ComposeMarkdownPreviewParser.parse(md)
    #expect(blocks == [
        .blockquote(id: 0, text: "First quoted line\nSecond quoted line\nThird line without space"),
    ])
}

@Test func parsesFencedCodeBlocksWithLanguageWithoutLanguageAndUnclosedEOF() {
    let md = """
    ```swift
    let greeting = "Hello"
    print(greeting)
    ```

    ```
    plain code
    ```

    ```json
    {"ok": true}
    """

    let blocks = ComposeMarkdownPreviewParser.parse(md)
    #expect(blocks == [
        .codeBlock(id: 0, language: "swift", code: "let greeting = \"Hello\"\nprint(greeting)"),
        .codeBlock(id: 1, language: nil, code: "plain code"),
        .codeBlock(id: 2, language: "json", code: "{\"ok\": true}"),
    ])
}

@Test func normalizesCRLFAndCRLineEndings() {
    let md = "# Title\r\n\r\nFirst line\rSecond line\r\n1. Item\r---"

    let blocks = ComposeMarkdownPreviewParser.parse(md)
    #expect(blocks == [
        .heading(id: 0, level: 1, text: "Title"),
        .paragraph(id: 1, text: "First line\nSecond line"),
        .listItem(id: 2, marker: "1.", text: "Item"),
        .horizontalRule(id: 3),
    ])
}

@Test func parsesBilingualComposeEmailSampleWithSequentialIDs() {
    let md = """
    ## Weekly Sync / 每周同步
    Hi team,
    以下是本周进展：
    - 完成解析器抽离 (Parser extracted)
    1. Run targeted Swift tests
    > 请在周五前确认。
    ---
    ```bash
    swift test --filter ComposeMarkdownPreviewParserTests
    ```
    """

    let blocks = ComposeMarkdownPreviewParser.parse(md)
    #expect(blocks == [
        .heading(id: 0, level: 2, text: "Weekly Sync / 每周同步"),
        .paragraph(id: 1, text: "Hi team,\n以下是本周进展："),
        .listItem(id: 2, marker: "•", text: "完成解析器抽离 (Parser extracted)"),
        .listItem(id: 3, marker: "1.", text: "Run targeted Swift tests"),
        .blockquote(id: 4, text: "请在周五前确认。"),
        .horizontalRule(id: 5),
        .codeBlock(id: 6, language: "bash", code: "swift test --filter ComposeMarkdownPreviewParserTests"),
    ])
    #expect(blocks.map(\.id) == Array(0..<blocks.count))
}
