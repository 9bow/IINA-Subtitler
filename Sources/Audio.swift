import Foundation
import AVFoundation
import SoundAnalysis

let samplesPerMS = 16

// A single ffmpeg process streams the current gap. A seek opens a new stream at the new gap.
final class AudioReader {
    private let process = Process()
    private let pipe = Pipe()
    private var buffer = Data()
    private var eof = false

    init(_ job: Job, range: Range<Int>) throws {
        guard job.stream.range(of: #"^0:(a:)?[0-9]+$"#, options: .regularExpression) != nil else {
            throw Failure("Cannot identify the selected audio stream.")
        }
        guard let executable = (job.ffmpeg.isEmpty ? ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg"] : [job.ffmpeg])
            .first(where: { $0.hasPrefix("/") && FileManager.default.isExecutableFile(atPath: $0) }) else {
            throw Failure("Install FFmpeg or set its full path in Subtitler preferences.")
        }
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = [
            "-nostdin", "-hide_banner", "-loglevel", "error", "-xerror",
            "-protocol_whitelist", "file,pipe", "-ss", String(Double(range.lowerBound) / 1000),
            "-i", job.audio, "-map", job.stream, "-vn", "-sn", "-dn",
            "-t", String(Double(range.count) / 1000),
            "-af", "aresample=16000:async=1:first_pts=0", "-ac", "1", "-ar", "16000", "-f", "f32le", "pipe:1"
        ]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
    }

    func read(milliseconds: Int) throws -> [Float] {
        let bytes = milliseconds * samplesPerMS * MemoryLayout<Float>.size
        while buffer.count < bytes && !eof {
            let chunk = try pipe.fileHandleForReading.read(upToCount: bytes - buffer.count)
            if let chunk, !chunk.isEmpty {
                buffer.append(chunk)
            } else {
                process.waitUntilExit()
                guard process.terminationStatus == 0 else { throw Failure("FFmpeg could not decode the selected audio track.") }
                eof = true
            }
        }
        var samples = [Float](repeating: 0, count: min(bytes, buffer.count) / MemoryLayout<Float>.size)
        _ = samples.withUnsafeMutableBytes { buffer.copyBytes(to: $0) }
        return samples
    }

    func consume(milliseconds: Int) {
        buffer.removeFirst(min(buffer.count, milliseconds * samplesPerMS * MemoryLayout<Float>.size))
    }

    deinit {
        try? pipe.fileHandleForReading.close()
        if process.isRunning { process.terminate() }
    }
}

private final class SpeechWindows: NSObject, SNResultsObserving {
    let finished = DispatchSemaphore(value: 0)
    var windows: [Range<Int>] = []
    var failed = false

    func request(_ request: SNRequest, didProduce result: SNResult) {
        guard let result = result as? SNClassificationResult,
              let speech = result.classification(forIdentifier: "speech"), speech.confidence >= 0.5 else { return }
        let start = Int((result.timeRange.start.seconds * 1000).rounded())
        windows.append(start..<(start + 500))
    }

    func requestDidComplete(_ request: SNRequest) { finished.signal() }
    func request(_ request: SNRequest, didFailWithError error: Error) {
        failed = true
        finished.signal()
    }
}

struct LanguageGuess {
    let code: String
    let uncertain: Bool
}

struct DetectionSample {
    let audio: [Float]
    let weak: Bool

    init(_ samples: [Float]) {
        // RMS is less sensitive to a single click than peak normalization.
        let rms = sqrt(samples.reduce(0) { $0 + $1 * $1 } / Float(max(1, samples.count)))
        // A steady noise floor can mask faint speech. Check more audio without raising the gain threshold.
        weak = samples.count < 3000 * samplesPerMS || rms < 0.02
        if rms > 0 && rms < 0.01 {
            let gain = min(128, 0.025 / rms)
            audio = samples.map { max(-1, min(1, $0 * gain)) }
        } else {
            audio = samples
        }
    }

    func identify(preview: () throws -> [Float],
                  detect: ([Float]) async throws -> LanguageGuess) async throws -> Language {
        // Avoid committing a weak guess (including a false target match) to the
        // entire movie. Preserve the original decision if the preview is unusable.
        var fallback: Result<LanguageGuess, Error>?
        if !weak {
            do {
                let first = try await detect(audio)
                if !first.uncertain { return try Language(first.code) }
                fallback = .success(first)
            } catch {
                fallback = .failure(error)
            }
        }
        try Task.checkCancellation()
        let next = DetectionSample(try preview())
        if !next.weak, let guess = try? await detect(next.audio), !guess.uncertain {
            return try Language(guess.code)
        }
        try Task.checkCancellation()
        if let fallback { return try Language(fallback.get().code) }
        return try await Language(detect(audio).code)
    }
}

struct VoiceDetector {
    // A click can veto the peak-based retry for an entire quiet introduction.
    // Stop at normal audio and keep the same sample indices for cue timing.
    static func recoverOpening(_ samples: [Float]) -> [Float] {
        let block = 250 * samplesPerMS
        var end = 0
        var peak: Float = 0
        var clicks: [Range<Int>] = []
        while end + block <= samples.count {
            let window = samples[end..<(end + block)]
            if let first = window.firstIndex(where: { abs($0) > 0.005 }),
               let last = window.lastIndex(where: { abs($0) > 0.005 }) {
                guard last - first < 2 * samplesPerMS else { break }
                clicks.append(first..<(last + 1))
            }
            for value in window where abs(value) <= 0.005 { peak = max(peak, abs(value)) }
            end += block
        }
        guard end >= 1000 * samplesPerMS, peak >= 0.0001 else { return samples }
        var result = samples
        for click in clicks {
            for i in click { result[i] = 0 }
        }
        let gain = min(1024, 0.35 / peak)
        for i in 0..<end { result[i] *= gain }
        return result
    }

    func speech(in samples: [Float]) throws -> [Range<Int>] {
        let ranges = try detect(samples)
        // A louder speaker can hide quiet speech in the same window. Retry only
        // uncovered audio with 12 to 24 dB of gain, bounded to avoid clipping.
        // Recognition uses the original samples.
        var result: [Range<Int>] = []
        func append(_ range: Range<Int>) {
            // A retry may recover just the beginning of an existing phrase.
            if let previous = result.last, SpeechTiming.canJoin(previous, range) {
                result[result.count - 1] = previous.lowerBound..<range.upperBound
            } else {
                result.append(range)
            }
        }
        var cursor = 0
        let end = samples.count / samplesPerMS
        for range in ranges + [end..<end] {
            if range.lowerBound - cursor >= 1000 || ranges.isEmpty {
                let gap = samples[(cursor * samplesPerMS)..<(range.lowerBound * samplesPerMS)]
                let peak = gap.reduce(Float(0)) { max($0, abs($1)) }
                if peak > 0 && peak < 0.25 {
                    let gain = min(16, 1 / peak)
                    for quiet in try detect(gap.map { $0 * gain }) {
                        append((cursor + quiet.lowerBound)..<(cursor + quiet.upperBound))
                    }
                }
            }
            if !range.isEmpty { append(range) }
            cursor = range.upperBound
        }
        return result
    }

    private func detect(_ samples: [Float]) throws -> [Range<Int>] {
        let duration = samples.count / samplesPerMS
        if duration < 200 { return [] }
        guard samples.contains(where: { $0 != 0 }) else { return [] }
        let format = AVAudioFormat(standardFormatWithSampleRate: 16000, channels: 1)!
        // Zero-pad the last partial classifier window without extending the cue.
        let count = samples.count + 8000
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
              let channel = buffer.floatChannelData?[0] else { throw Failure("Voice detection failed.") }
        buffer.frameLength = buffer.frameCapacity
        channel.update(from: samples, count: samples.count)
        channel.advanced(by: samples.count).initialize(repeating: 0, count: 8000)
        let analyzer = SNAudioStreamAnalyzer(format: format)
        let request = try SNClassifySoundRequest(classifierIdentifier: .version1)
        request.windowDuration = CMTime(value: 8000, timescale: 16000)
        request.overlapFactor = 0.6
        let observer = SpeechWindows()
        try analyzer.add(request, withObserver: observer)
        analyzer.analyze(buffer, atAudioFramePosition: 0)
        analyzer.completeAnalysis()
        guard observer.finished.wait(timeout: .now() + 10) == .success, !observer.failed else {
            throw Failure("Voice detection failed.")
        }
        var ranges: [Range<Int>] = []
        for window in observer.windows {
            let end = min(duration, window.upperBound)
            let start = max(ranges.last?.upperBound ?? 0, window.lowerBound)
            guard start < end else { continue }
            if let previous = ranges.last, SpeechTiming.canJoin(previous, start..<end) {
                ranges[ranges.count - 1] = previous.lowerBound..<end
            } else {
                ranges.append(start..<end)
            }
        }
        // Classifier windows can begin up to half a second before the sound.
        return ranges.compactMap { range in
            let slice = samples[(range.lowerBound * samplesPerMS)..<(range.upperBound * samplesPerMS)]
            guard let onset = slice.firstIndex(where: { abs($0) > 0.00001 }) else { return nil }
            return max(range.lowerBound, onset / samplesPerMS - 80)..<range.upperBound
        }
    }
}
