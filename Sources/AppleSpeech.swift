import AVFoundation
import Speech

struct AppleSpeech {
    private let locale: Locale
    private let format: AVAudioFormat

    init(source: String, install: Bool = false) async throws {
        guard SpeechTranscriber.isAvailable,
              let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: source)) else {
            throw Failure("Apple Speech does not support {0} on this Mac. Select an external speech worker.", source)
        }
        let module = SpeechTranscriber(locale: locale, preset: .transcription)
        if !(await SpeechTranscriber.installedLocales.contains { $0.identifier == locale.identifier }) {
            guard install else {
                throw Failure("Missing {0} model. Choose Download Apple Speech model and resume in the Plugin menu.", locale.identifier)
            }
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
                try await request.downloadAndInstall()
            }
        }
        guard let format = await module.availableCompatibleAudioFormats.first(where: {
            $0.sampleRate == 16000 && $0.channelCount == 1 && $0.commonFormat == .pcmFormatInt16
        }) else {
            throw Failure("Apple Speech does not accept 16 kHz audio on this Mac.")
        }
        self.locale = locale
        self.format = format
    }

    func transcribe(_ samples: [Float]) async throws -> String {
        try await recognize(samples).text
    }

    // Compare the same short speech sample across installed input locales.
    static func identify(_ samples: [Float]) async throws -> String {
        let installed = await SpeechTranscriber.installedLocales
        let codes = Set(installed.compactMap { $0.language.languageCode?.identifier })
        let clip = Array(samples.prefix(6 * 16000))
        var best: (code: String, score: Double)?
        for code in codes.sorted() {
            try Task.checkCancellation()
            guard let model = try? await AppleSpeech(source: code),
                  let result = try? await model.recognize(clip), !result.text.isEmpty else { continue }
            if result.score > (best?.score ?? 0) { best = (code, result.score) }
        }
        guard let best else { throw Failure("Cannot detect speech. Set the spoken language in preferences and check the Apple Speech model.") }
        return best.code
    }

    private func recognize(_ samples: [Float]) async throws -> (text: String, score: Double) {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.int16ChannelData?[0] else { throw Failure("Cannot prepare audio for Apple Speech.") }
        buffer.frameLength = buffer.frameCapacity
        for i in samples.indices {
            channel[i] = Int16(clamping: Int(max(-1, min(1, samples[i])) * 32767))
        }
        let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [],
            reportingOptions: [], attributeOptions: [.transcriptionConfidence])
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let input = AsyncStream<AnalyzerInput> { stream in
            stream.yield(AnalyzerInput(buffer: buffer))
            stream.finish()
        }
        async let text = transcriber.results.reduce(into: (text: "", total: 0.0, count: 0)) { result, segment in
            result.text += String(segment.text.characters)
            for run in segment.text.runs {
                if let confidence = run.transcriptionConfidence {
                    result.total += Double(confidence)
                    result.count += 1
                }
            }
        }
        if let last = try await analyzer.analyzeSequence(input) {
            try await analyzer.finalizeAndFinish(through: last)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        let result = try await text
        return (result.text, result.total / Double(max(1, result.count)))
    }
}
