import Foundation

struct Status: Encodable {
    let state: String
    let path: String?
    let count: Int
    let completed: Int
    let message: String?
    var failure: Failure?
    var stage: String?
    var detected: String?
}

final class Subtitler {
    let control: URL
    let job: Job
    let target: Language
    let storage: Storage
    let engines: Engines
    var progress = Progress()

    init(control: URL) throws {
        self.control = control
        var request = try Self.read(control)
        // Resolve before opening storage so automatic and explicit selections share checkpoints.
        if request.detector == "auto", (request.source ?? "").isEmpty {
            let lid = try TinyModels.path("lid", in: request.dataDirectory)
            request.detector = TinyModels.verified(lid) ? "tiny" : "apple"
        }
        job = request
        guard job.media.hasPrefix("/"), job.audio.hasPrefix("/"), job.dataDirectory.hasPrefix("/"),
              job.outputDirectory.isEmpty || job.outputDirectory.hasPrefix("/"), job.duration > 0 else {
            throw Failure("Open a local video and use an absolute output directory.")
        }
        target = try Language(job.target)
        storage = try Storage(job, target: target)
        engines = Engines(job: job, target: target)
    }

    static func read(_ url: URL) throws -> Job {
        try JSONDecoder().decode(Job.self, from: Data(contentsOf: url))
    }

    func report(_ state: String, path: URL? = nil, stage: String? = nil) throws {
        let status = Status(state: state, path: path?.path, count: progress.cues.count,
                            completed: progress.completed, message: nil, stage: stage,
                            detected: (job.source ?? "").isEmpty ? progress.source : nil)
        try JSONEncoder().encode(status).write(to: control.appendingPathExtension("status"), options: .atomic)
    }

    func commit(_ interval: Range<Int>, cue: Cue? = nil) throws {
        guard !interval.isEmpty else { return }
        try storage.checkInputs()
        progress.record(interval, cue: cue)
        try storage.save(progress, publish: cue != nil)
        try report("running", path: progress.cues.isEmpty ? nil : storage.partial)
    }

    func run() async throws {
        if FileManager.default.fileExists(atPath: storage.final.path) {
            try report("complete", path: storage.final, stage: "existing")
            return
        }
        progress = try storage.load()
        if !progress.cues.isEmpty {
            try storage.save(progress, publish: true)
            try report("running", path: storage.partial)
        }
        try report("running", path: progress.cues.isEmpty ? nil : storage.partial, stage: "audio")
        let detector = VoiceDetector()
        var priority = job.position
        var sequence = job.sequence

        gaps: while let gap = progress.next(from: priority, until: job.duration) {
            var cursor = progress.readStart(before: gap.lowerBound)
            let reader = try AudioReader(job, range: cursor..<gap.upperBound)
            while cursor < gap.upperBound {
                let latest = try Self.read(control)
                if latest.sequence != sequence {
                    priority = latest.position
                    sequence = latest.sequence
                    continue gaps
                }

                let lookback = max(0, gap.lowerBound - cursor)
                let requested = min(12_000 + lookback, gap.upperBound - cursor)
                let samples = try reader.read(milliseconds: requested)
                let length = samples.count / samplesPerMS
                let last = length < requested || cursor + length == gap.upperBound
                // Preserve the recorded level for language confidence and external workers.
                let recovered = VoiceDetector.recoverOpening(samples)
                var speech = try detector.speech(in: recovered)
                var through = cursor
                if lookback > 0 {
                    through += SpeechTiming.prioritize(&speech, at: lookback)
                }

                // Keep the trailing audio for the next pass if a word may cross this window.
                var consume = last ? length : length - 500
                if !last, let tail = speech.last, tail.upperBound > consume {
                    // Carry the recognizer's onset context across the boundary without replaying a cue.
                    let start = SpeechTiming.withContext(tail, within: 0..<length).lowerBound
                    if start > 0 {
                        speech.removeLast()
                        consume = max(speech.last?.upperBound ?? 0, start)
                    }
                }
                if progress.source == nil && !speech.isEmpty {
                    let voice = speech.flatMap { samples[($0.lowerBound * samplesPerMS)..<($0.upperBound * samplesPerMS)] }
                    try report("running", stage: "language")
                    let source = try await engines.identify(voice) {
                        // Peek into the existing decoder buffer without consuming or
                        // checkpointing audio that still needs subtitles.
                        let limit = min(gap.upperBound - cursor, consume + 24_000)
                        var offset = consume
                        var preview: [Float] = []
                        while limit - offset >= 3000 {
                            let end = min(limit, offset + 12_000)
                            let buffered = try reader.read(milliseconds: end)
                            let future = Array(buffered.dropFirst(offset * samplesPerMS))
                            for range in try detector.speech(in: future) {
                                preview += future[(range.lowerBound * samplesPerMS)..<(range.upperBound * samplesPerMS)]
                                if preview.count >= 6000 * samplesPerMS { return preview }
                            }
                            if buffered.count < end * samplesPerMS || !DetectionSample(preview).weak { break }
                            offset = end
                        }
                        return preview
                    }
                    if try Self.read(control).sequence != sequence { continue gaps }
                    progress.source = source.code
                    if source.code == target.code {
                        try storage.finish(progress)
                        try report("same")
                        return
                    }
                }

                if job.recognizer == "apple" { speech = SpeechTiming.dialogue(speech) }
                for (index, range) in speech.enumerated() {
                    if try Self.read(control).sequence != sequence { continue gaps }
                    let start = cursor + range.lowerBound
                    let end = cursor + range.upperBound
                    // Only the recognizer sees the context. Subtitle times and checkpoints stay exact.
                    var input = range
                    if job.recognizer != "external" {
                        let limit = index + 1 < speech.count ? speech[index + 1].lowerBound : max(consume, range.upperBound)
                        input = SpeechTiming.withContext(range, within: (through - cursor)..<limit)
                    }
                    let audio = job.recognizer == "external" ? samples : recovered
                    let pcm = Array(audio[(input.lowerBound * samplesPerMS)..<(input.upperBound * samplesPerMS)])
                    let cue = try await subtitle(pcm, start: start, end: end)
                    try commit(through..<end, cue: cue)
                    through = end
                    consume = max(consume, range.upperBound)
                }
                // A clean audio EOF can precede the video end. A decoder error never reaches here.
                let next = last ? gap.upperBound : cursor + consume
                try commit(through..<next)
                cursor = next
                reader.consume(milliseconds: consume)
            }
        }
        try storage.checkInputs()
        try storage.finish(progress)
        try report("complete", path: progress.cues.isEmpty ? nil : storage.final)
    }

    func subtitle(_ samples: [Float], start: Int, end: Int) async throws -> Cue? {
        guard let source = progress.source else { throw Failure("Missing spoken language.") }
        let partial = progress.cues.isEmpty ? nil : storage.partial
        try report("running", path: partial, stage: "speech")
        let text = try await engines.transcribe(samples, source: source).trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return nil }
        try report("running", path: partial, stage: "translation")
        let translated = try await engines.translate(text, source: source)
            .split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        guard !translated.isEmpty else { throw Failure("The translation engine returned no text.") }
        return Cue(start: start, end: end, text: translated)
    }
}

@main
struct Main {
    static func main() async {
        let args = CommandLine.arguments
        if args.count == 4 && args[1] == "--install" {
            do {
                try await TinyModels.install(args[2], in: args[3])
                return
            } catch {
                let info = error as NSError
                print(info.domain, info.code)
                exit(1)
            }
        }
        guard args.count == 2 else { exit(64) }
        let control = URL(fileURLWithPath: CommandLine.arguments[1])
        signal(SIGPIPE, SIG_IGN)

        // IINA has no process handle in utils.exec. Stop even if the window vanishes mid-inference.
        let parent = getppid()
        let timer = DispatchSource.makeTimerSource(queue: .global())
        timer.schedule(deadline: .now() + 0.25, repeating: 0.25)
        timer.setEventHandler {
            guard parent != 1, getppid() == parent,
                  let attributes = try? FileManager.default.attributesOfItem(atPath: control.path),
                  let updated = attributes[.modificationDate] as? Date else { exit(0) }
            if updated.timeIntervalSinceNow <= -30 { exit(75) }
        }
        timer.resume()
        defer { timer.cancel() }
        do {
            try await Subtitler(control: control).run()
        } catch {
            if FileManager.default.fileExists(atPath: control.path) {
                let status = Status(state: "error", path: nil, count: 0, completed: 0,
                                    message: error.localizedDescription, failure: error as? Failure)
                try? JSONEncoder().encode(status).write(to: control.appendingPathExtension("status"), options: .atomic)
                exit(1)
            }
        }
    }
}
