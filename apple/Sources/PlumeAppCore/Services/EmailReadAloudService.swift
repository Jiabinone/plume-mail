import AVFoundation
import Foundation
import Observation
import PlumeModels
import PlumeReaderKit

private final class ReadAloudUtterance: AVSpeechUtterance {
    let playbackToken: UUID

    init(string: String, playbackToken: UUID) {
        self.playbackToken = playbackToken
        super.init(string: string)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// Manages native macOS `AVSpeechSynthesizer` read-aloud playback for a single email message.
@MainActor
@Observable
package final class EmailReadAloudService: NSObject, AVSpeechSynthesizerDelegate {
    package private(set) var messageId: String?
    package private(set) var document: EmailReadAloudDocument?
    package private(set) var currentChunkIndex: Int = 0
    package private(set) var isPlaying: Bool = false
    package private(set) var isPaused: Bool = false
    package private(set) var speed: EmailReadAloudSpeed
    package private(set) var includeQuotes: Bool = false
    package private(set) var isDemoMode: Bool

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var playbackToken = UUID()

    package init(
        defaults: UserDefaults = .standard,
        isDemoMode: Bool = ProcessInfo.processInfo.arguments.contains("--demo")
    ) {
        self.defaults = defaults
        self.isDemoMode = isDemoMode
        self.speed = EmailReadAloudSpeed.loadSaved(from: defaults, isDemoMode: isDemoMode)
        super.init()
        self.synthesizer.delegate = self
    }

    package func configureForDemoIfNeeded(isDemo: Bool) {
        guard isDemo, !isDemoMode else { return }
        isDemoMode = true
        speed = .x1_0
    }

    package func isActive(for messageId: String) -> Bool {
        self.messageId == messageId && document != nil && (isPlaying || isPaused)
    }

    package var currentChunk: EmailReadAloudChunk? {
        guard let document, document.chunks.indices.contains(currentChunkIndex) else {
            return nil
        }
        return document.chunks[currentChunkIndex]
    }

    package var chunkCount: Int {
        document?.chunks.count ?? 0
    }

    package var canStepPrevious: Bool {
        currentChunkIndex > 0
    }

    package var canStepNext: Bool {
        guard let document else { return false }
        return currentChunkIndex + 1 < document.chunks.count
    }

    package var estimatedRemainingSeconds: Int {
        document?.estimatedSeconds(fromChunkIndex: currentChunkIndex, speed: speed) ?? 0
    }

    package static func hasSpeakableContent(for detail: MessageDetail) -> Bool {
        !EmailReadAloudExtractor.extract(
            subject: nil,
            textBody: detail.textBody,
            htmlBody: detail.sanitizedHtml ?? detail.htmlBody,
            includeQuotes: true
        ).isEmpty
    }

    package func toggle(for detail: MessageDetail) {
        if isActive(for: detail.summary.id) {
            stop()
        } else {
            start(for: detail)
        }
    }

    package func start(for detail: MessageDetail) {
        var resolvedIncludeQuotes = includeQuotes
        var extracted = EmailReadAloudExtractor.extract(
            subject: detail.summary.subject,
            textBody: detail.textBody,
            htmlBody: detail.sanitizedHtml ?? detail.htmlBody,
            includeQuotes: resolvedIncludeQuotes
        )
        if extracted.isEmpty && !resolvedIncludeQuotes {
            let fallback = EmailReadAloudExtractor.extract(
                subject: detail.summary.subject,
                textBody: detail.textBody,
                htmlBody: detail.sanitizedHtml ?? detail.htmlBody,
                includeQuotes: true
            )
            if !fallback.isEmpty {
                extracted = fallback
                resolvedIncludeQuotes = true
            }
        }
        guard !extracted.isEmpty else {
            stop()
            return
        }

        includeQuotes = resolvedIncludeQuotes
        messageId = detail.summary.id
        document = extracted
        currentChunkIndex = 0
        speakCurrentChunk()
    }

    package func togglePlayPause() {
        guard document != nil else { return }
        if isPlaying {
            isPlaying = false
            isPaused = true
            if synthesizer.isSpeaking {
                synthesizer.pauseSpeaking(at: .word)
            }
        } else if isPaused {
            isPaused = false
            isPlaying = true
            if synthesizer.isPaused {
                synthesizer.continueSpeaking()
            } else {
                speakCurrentChunk()
            }
        } else {
            speakCurrentChunk()
        }
    }

    package func nextChunk() {
        guard let document, currentChunkIndex + 1 < document.chunks.count else { return }
        currentChunkIndex += 1
        if isPlaying {
            speakCurrentChunk()
        } else {
            cancelSynthesizerWithoutReset()
        }
    }

    package func previousChunk() {
        guard document != nil, currentChunkIndex > 0 else { return }
        currentChunkIndex -= 1
        if isPlaying {
            speakCurrentChunk()
        } else {
            cancelSynthesizerWithoutReset()
        }
    }

    package func setSpeed(_ newSpeed: EmailReadAloudSpeed) {
        guard newSpeed != speed else { return }
        speed = newSpeed
        newSpeed.save(to: defaults, isDemoMode: isDemoMode)
        guard document != nil else { return }
        if isPlaying {
            speakCurrentChunk()
        } else {
            cancelSynthesizerWithoutReset()
        }
    }

    package func setIncludeQuotes(_ include: Bool, for detail: MessageDetail) {
        guard include != includeQuotes else { return }
        includeQuotes = include
        guard messageId == detail.summary.id else { return }

        let wasPlaying = isPlaying
        let extracted = EmailReadAloudExtractor.extract(
            subject: detail.summary.subject,
            textBody: detail.textBody,
            htmlBody: detail.sanitizedHtml ?? detail.htmlBody,
            includeQuotes: include
        )
        guard !extracted.isEmpty else {
            stop()
            return
        }

        document = extracted
        currentChunkIndex = min(currentChunkIndex, extracted.chunks.count - 1)
        if wasPlaying {
            speakCurrentChunk()
        } else {
            cancelSynthesizerWithoutReset()
        }
    }

    package func stop() {
        playbackToken = UUID()
        if synthesizer.isSpeaking || synthesizer.isPaused {
            synthesizer.stopSpeaking(at: .immediate)
        }
        isPlaying = false
        isPaused = false
        messageId = nil
        document = nil
        currentChunkIndex = 0
    }

    private func cancelSynthesizerWithoutReset() {
        playbackToken = UUID()
        if synthesizer.isSpeaking || synthesizer.isPaused {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }

    private func speakCurrentChunk() {
        guard let document, document.chunks.indices.contains(currentChunkIndex) else {
            stop()
            return
        }

        let token = UUID()
        playbackToken = token
        if synthesizer.isSpeaking || synthesizer.isPaused {
            synthesizer.stopSpeaking(at: .immediate)
        }

        let chunk = document.chunks[currentChunkIndex]
        let utterance = ReadAloudUtterance(string: chunk.text, playbackToken: token)
        utterance.voice = AVSpeechSynthesisVoice(language: document.language.voiceLanguageCode)
        utterance.rate = speed.utteranceRate(
            defaultRate: AVSpeechUtteranceDefaultSpeechRate,
            minRate: AVSpeechUtteranceMinimumSpeechRate,
            maxRate: AVSpeechUtteranceMaximumSpeechRate
        )
        utterance.postUtteranceDelay = 0.14

        isPlaying = true
        isPaused = false
        synthesizer.speak(utterance)
    }

    private func handleUtteranceFinished(token: UUID) {
        guard token == playbackToken else { return }
        guard let document else {
            stop()
            return
        }
        if currentChunkIndex + 1 < document.chunks.count {
            currentChunkIndex += 1
            speakCurrentChunk()
        } else {
            stop()
        }
    }

    package nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didFinish utterance: AVSpeechUtterance
    ) {
        guard let tagged = utterance as? ReadAloudUtterance else { return }
        let finishedToken = tagged.playbackToken
        Task { @MainActor [weak self] in
            self?.handleUtteranceFinished(token: finishedToken)
        }
    }
}
