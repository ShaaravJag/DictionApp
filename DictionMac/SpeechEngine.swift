import DictationCore
import Foundation
import OSLog

/// The speech model in use: loading it, switching it, and keeping its vocabulary current.
@MainActor
final class SpeechEngine: ObservableObject {
    enum State: Equatable {
        case loading(Double)
        case ready
        case failed(String)
    }

    @Published private(set) var state = State.loading(0)
    private(set) var transcriber: ParakeetTranscriber

    private var loading: Task<Void, Never>?
    private var standardTerms: [Vocabulary.Term] = []
    private var casualTerms: [Vocabulary.Term] = []
    private let logger = Logger(subsystem: "com.dictionapp.mac", category: "speech")

    init(model: ParakeetModel) {
        transcriber = ParakeetTranscriber(model: model)
    }

    func load(_ model: ParakeetModel) {
        loading?.cancel()
        let transcriber = ParakeetTranscriber(model: model)
        self.transcriber = transcriber
        pushVocabulary()
        state = .loading(0)
        loading = Task { [weak self] in
            do {
                try await transcriber.prepare { fraction in
                    Task { @MainActor in
                        guard let self, self.transcriber === transcriber, case .loading = self.state else { return }
                        self.state = .loading(fraction)
                    }
                }
                guard !Task.isCancelled else { return }
                self?.state = .ready
            } catch {
                guard !Task.isCancelled else { return }
                self?.logger.error("Model load failed: \(error.localizedDescription, privacy: .public)")
                self?.state = .failed("Couldn't load the speech model: \(error.localizedDescription)")
            }
        }
    }

    /// Sets the terms to listen for, now and after switching models.
    func setVocabulary(standard: [Vocabulary.Term], casual: [Vocabulary.Term]) {
        standardTerms = standard
        casualTerms = casual
        pushVocabulary()
    }

    private func pushVocabulary() {
        let transcriber = self.transcriber, standard = standardTerms, casual = casualTerms
        Task {
            await transcriber.setCommonWordCheck { await ProperNouns.isCommonWord($0) }
            await transcriber.setVocabulary(standard: standard, casual: casual)
        }
    }

    /// Transcribes with the current model, waiting for it if you just switched.
    func transcribe(_ audio: RecordedAudio, boost: VocabularyBoost) async throws -> String {
        while case .loading = state, let loading { await loading.value }
        return try await transcriber.transcribe(audio, boost: boost)
    }
}
