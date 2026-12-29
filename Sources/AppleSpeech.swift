import AVFoundation
import Speech

struct AppleSpeech {
    private let locale: Locale
    private let format: AVAudioFormat

    init(source: String, install: Bool = false) async throws {
        guard SpeechTranscriber.isAvailable,
              let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: source)) else {
            throw Failure("Apple Speech does not support {0} on this Mac. Select Whisper in preferences.", source)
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
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.int16ChannelData?[0] else { throw Failure("Cannot prepare audio for Apple Speech.") }
        buffer.frameLength = buffer.frameCapacity
        for i in samples.indices {
            channel[i] = Int16(clamping: Int(max(-1, min(1, samples[i])) * 32767))
        }
        let transcriber = SpeechTranscriber(locale: locale, preset: .transcription)
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let input = AsyncStream<AnalyzerInput> { stream in
            stream.yield(AnalyzerInput(buffer: buffer))
            stream.finish()
        }
        async let text = transcriber.results.reduce(into: "") { result, segment in
            result += String(segment.text.characters)
        }
        if let last = try await analyzer.analyzeSequence(input) {
            try await analyzer.finalizeAndFinish(through: last)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        return try await text
    }
}
