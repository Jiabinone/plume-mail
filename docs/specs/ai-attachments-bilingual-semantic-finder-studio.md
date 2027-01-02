# Spec: Attachments Hub AI Bilingual Semantic Finder & Grounded Multi-File Q&A Studio

## Problem Statement

Professionals working across languages accumulate dozens to hundreds of PDFs, quotes, SOWs, invoices, spreadsheets, and specs in English, Japanese, German, and Chinese inside **Attachments Hub** (`--view attachments`). Currently, Attachments Hub search performs literal substring matching over filenames and indexed text: searching in Chinese for *"那个日本供应商的质保条款或离岸价报价单"* or in English for *"SOC 2 renewal cap in euros"* returns **0 results** when the actual files are written in another language or use different terminology. While existing studios handle single-file summary/translation (`AttachmentAiStudio`), manual multi-file comparison (`AttachmentsHubAiSynthesizer`), and single-image OCR (`AttachmentOcrBilingual`), users still lack **cross-language semantic search and grounded Q&A across their entire attachment catalog**.

## Solution

Add a native **Attachments Hub AI Bilingual Semantic Finder & Grounded Q&A Studio** mounted inside `AttachmentsHubView.swift`'s wrapping `AttachmentFlowLayout` (via `AttachmentsHubView+AiSemanticFinder.swift`), keeping full orthogonal separation from `AttachmentsHubView+Detail.swift` and all other domains:

1. **Cross-Language Local Hybrid Pre-Ranker (`AttachmentSemanticFinderEngine`)**:
   - Builds a bounded catalog snapshot from `store.combinedVisibleAttachments()` enriched with extracted snippets from `store.attachmentContentRecord(for: item.id)` (plus realistic multilingual demo snippets when running `--demo` or when files are unindexed).
   - Provides zero-latency local scoring using multilingual keyword/synonym expansion (e.g., mapping Chinese/English/Japanese business terms like `报价/quote/見積`, `合同/contract/契約`, `发票/invoice/請求書`, `质保/warranty/保証`, `安全/SOC2/security`) so relevant attachments surface instantly before AI finishes.
2. **Real AI Cross-Language Semantic Ranking & Grounded Bilingual Q&A (`ai.complete_text`)**:
   - Calls `store.client.aiCompleteText` (`scenario: "search"`, `responseFormat: "json"`, `glossary: TranslationGlossaryStore.shared.rpcGlossaryParams`) with the user's natural-language query and the attachment catalog digest.
   - Returns:
     - `detectedQueryLanguage` + `expandedCrossLanguageTerms` (displayed as translucent query-expansion chips);
     - `directBilingualAnswer` (grounded synthesis directly answering the user's question in their UI language with `[#1]`, `[#2]` file citations);
     - Ranked `AttachmentSemanticMatch` cards with `relevanceScore` (`0–100`), `matchReasonBilingual`, `originalExcerpt`, `translatedEvidenceExcerpt` (translated passage from the foreign attachment into user's native language), and extracted `factBadges` (amounts, currencies, dates, entities).
3. **One-Click Navigation & Evidence Export**:
   - **Select in Hub**: immediately sets `store.selectedAttachmentId = match.attachmentId` and dismisses the sheet so the user lands directly on the matched attachment preview.
   - **Copy Bilingual Evidence Brief**: copies the direct answer + cited translated excerpts in clean Markdown.
   - **Quick Starter Queries** + **Category Filter Pills** + **Recent Session Queries** for fast exploration.
4. **Rich `--demo` Experience**:
   - Works out-of-the-box under `--view attachments --demo` with realistic cross-language starter queries, multi-language demo attachment excerpts (EN/JA/DE/ZH invoices, contracts, technical specs), instant local recall, and rich demo semantic Q&A results when AI is off or in demo mode.

## Non-Goals & Guardrails

- Zero third-party Swift dependencies; pure SwiftUI + Foundation (`PlumeAttachmentsKit` / `PlumeAttachmentsUI`).
- Never modify `AttachmentsHubView+Detail.swift`, `PlumeModels`, `PlumeAppCore`, or Rust crates.
- Every `.swift` file stays strictly `<= 800` lines with 100% EN / `zh-Hans` localization parity.
