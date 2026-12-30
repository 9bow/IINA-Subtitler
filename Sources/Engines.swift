import Foundation
import Translation

// One persistent JSON-lines worker per selected external engine, so the model stays warm.
final class ExternalEngine {
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()

    init(path: String) throws {
        guard path.hasPrefix("/"), FileManager.default.isExecutableFile(atPath: path) else {
            throw Failure("Select an executable by its absolute path in Subtitler preferences.")
        }
        process.executableURL = URL(fileURLWithPath: path)
        process.standardInput = input
        process.standardOutput = output
        try process.run()
    }

    deinit {
        try? input.fileHandleForWriting.close()
        // Give long-lived workers a chance to release their model and shut down on EOF.
        for _ in 0..<20 where process.isRunning { usleep(10_000) }
        if process.isRunning { process.terminate() }
    }

    func request(_ fields: [String: String]) throws -> String {
        let timeout = DispatchWorkItem { [process] in
            if process.isRunning { process.terminate() }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + 120, execute: timeout)
        defer { timeout.cancel() }
        var message = try JSONEncoder().encode(fields)
        message.append(10)
        try input.fileHandleForWriting.write(contentsOf: message)
        var response = Data()
        while response.last != 10 {
            let part = output.fileHandleForReading.availableData
            guard !part.isEmpty, response.count + part.count <= 65536 else {
                throw Failure("The external engine stopped or returned an invalid reply.")
            }
            response.append(part)
        }
        let result = try JSONDecoder().decode([String: String].self, from: response)
        if let error = result["error"] { throw Failure("External engine: {0}", String(error.prefix(200))) }
        guard let text = result["text"] else { throw Failure("External engine reply has no text.") }
        return text
    }
}

final class Engines {
    private let job: Job
    private let target: Language
    private var speech: AppleSpeech?
    private var tiny: TinyRecognizer?
    private var recognizer: ExternalEngine?
    private var translator: ExternalEngine?
    private var session: TranslationSession?

    init(job: Job, target: Language) {
        self.job = job
        self.target = target
    }

    private func detect(_ samples: [Float]) async throws -> LanguageGuess {
        if job.detector == "tiny" {
            let verify = job.recognizer == "apple" && job.installSpeech != true
            return try await TinyModels.identify(samples, in: job.dataDirectory,
                                                 checkApple: verify, target: target.code)
        }
        return try await AppleSpeech.identify(samples)
    }

    func identify(_ voice: [Float], preview: () throws -> [Float]) async throws -> Language {
        if let source = job.source, !source.isEmpty { return try Language(source) }
        return try await DetectionSample(voice).identify(preview: preview, detect: detect)
    }

    func transcribe(_ samples: [Float], source: String) async throws -> String {
        switch job.recognizer {
        case "apple":
            if speech == nil { speech = try await AppleSpeech(source: source, install: job.installSpeech == true) }
            return try await speech!.transcribe(samples)
        case "tiny":
            if tiny == nil { tiny = try TinyRecognizer(source: source, directory: job.dataDirectory) }
            return try tiny!.transcribe(samples, source: source)
        case "external":
            if recognizer == nil { recognizer = try ExternalEngine(path: job.recognizerPath) }
            let pcm = samples.withUnsafeBytes { Data($0).base64EncodedString() }
            return try recognizer!.request(["source": source, "pcm_f32le_16000": pcm])
        default:
            throw Failure("Unknown speech recognition engine.")
        }
    }

    private func appleSession(source: String) async throws -> TranslationSession {
        let from = Locale.Language(identifier: source)
        let to = Locale.Language(identifier: target.tag)
        #if compiler(>=6.3)
        // Keep the system strategy for unmeasured pairs and missing low-latency packs.
        if #available(macOS 26.4, *), target.prefersLowLatency(from: source),
           case .installed = await LanguageAvailability(preferredStrategy: .lowLatency).status(from: from, to: to) {
            return TranslationSession(installedSource: from, target: to, preferredStrategy: .lowLatency)
        }
        #endif
        switch await LanguageAvailability().status(from: from, to: to) {
        case .installed:
            return TranslationSession(installedSource: from, target: to)
        case .supported:
            throw TranslationError.notInstalled
        default:
            throw TranslationError.unsupportedLanguagePairing
        }
    }

    func translate(_ text: String, source: String) async throws -> String {
        switch job.translator {
        case "apple":
            do {
                return try await retryAppleTranslation {
                    do {
                        if session == nil { session = try await appleSession(source: source) }
                        return try await session!.translate(text).targetText
                    } catch {
                        session = nil
                        throw error
                    }
                }
            } catch TranslationError.notInstalled {
                throw Failure("Download {0} and {1} in System Settings > General > Language & Region > Translation Languages.", source, target.tag)
            } catch TranslationError.unsupportedLanguagePairing, TranslationError.unsupportedSourceLanguage,
                    TranslationError.unsupportedTargetLanguage {
                throw Failure("Apple Translation does not support {0} to {1}. Select an external engine.", source, target.tag)
            } catch let error as TranslationError {
                throw Failure("Apple Translation failed ({0} to {1}). {2}", source, target.tag,
                              error.failureReason ?? error.localizedDescription)
            }
        case "external":
            if translator == nil { translator = try ExternalEngine(path: job.translatorPath) }
            return try translator!.request(["source": source, "target": target.tag, "text": text])
        default:
            throw Failure("Unknown translation engine.")
        }
    }
}
