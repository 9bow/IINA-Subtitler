import Foundation
import Metal
import whisper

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

final class VoiceDetector {
    private let context: OpaquePointer

    init(bin: URL) throws {
        var params = whisper_vad_default_context_params()
        params.n_threads = 2
        params.use_gpu = false
        guard let vad = whisper_vad_init_from_file_with_params(bin.appendingPathComponent("ggml-silero-v6.2.0.bin").path, params) else {
            throw Failure("Could not load Silero VAD.")
        }
        context = vad
    }

    deinit { whisper_vad_free(context) }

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
        var params = whisper_vad_default_params()
        params.min_silence_duration_ms = 160
        params.min_speech_duration_ms = 200
        params.speech_pad_ms = 100
        params.max_speech_duration_s = 7
        guard let segments = whisper_vad_segments_from_samples(context, params, samples, Int32(samples.count)) else {
            throw Failure("Voice detection failed.")
        }
        defer { whisper_vad_free_segments(segments) }
        var ranges: [Range<Int>] = []
        for index in 0..<whisper_vad_segments_n_segments(segments) {
            let start = max(0, Int(whisper_vad_segments_get_segment_t0(segments, index) * 10))
            let end = min(duration, Int(whisper_vad_segments_get_segment_t1(segments, index) * 10))
            guard start < end else { continue }
            ranges.append(start..<end)
        }
        return ranges
    }
}

final class Whisper {
    private let context: OpaquePointer
    private let threads = Int32(min(4, ProcessInfo.processInfo.activeProcessorCount))

    init(bin: URL) throws {
        let path = bin.appendingPathComponent("ggml-base-q8_0.bin").path
        var params = whisper_context_default_params()
        #if arch(arm64)
        params.use_gpu = MTLCreateSystemDefaultDevice()?.makeBuffer(length: 4096, options: .storageModePrivate) != nil
        #else
        params.use_gpu = false
        #endif
        guard let model = whisper_init_from_file_with_params(path, params) else {
            throw Failure("Could not load the multilingual Whisper model.")
        }
        context = model
    }

    deinit { whisper_free(context) }

    func detect(_ samples: [Float]) throws -> Language {
        guard whisper_pcm_to_mel(context, samples, Int32(samples.count), threads) == 0 else {
            throw Failure("Could not analyze the audio.")
        }
        let id = whisper_lang_auto_detect(context, 0, threads, nil)
        guard id >= 0, let code = whisper_lang_str(id) else { throw Failure("Cannot detect the spoken language.") }
        return try Language(String(cString: code))
    }

    func transcribe(_ samples: [Float], source: String) throws -> String {
        var params = whisper_full_default_params(WHISPER_SAMPLING_GREEDY)
        params.n_threads = threads
        params.no_context = true
        params.no_timestamps = true
        params.single_segment = true
        params.suppress_nst = true
        params.print_progress = false
        params.print_timestamps = false
        params.print_realtime = false
        params.temperature_inc = 0
        params.greedy.best_of = 1
        let result = source.withCString { code in
            params.language = code
            return whisper_full(context, params, samples, Int32(samples.count))
        }
        guard result == 0 else { throw Failure("Whisper transcription failed.") }
        return (0..<whisper_full_n_segments(context)).compactMap { index -> String? in
            guard whisper_full_get_segment_no_speech_prob(context, index) < 0.7,
                  let text = whisper_full_get_segment_text(context, index) else { return nil }
            return String(cString: text)
        }.joined()
    }
}
