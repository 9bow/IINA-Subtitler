import Foundation
import CryptoKit

// Keep the English diagnostic for CLI clients. IINA translates the template
// at display time, independently of the language of the subtitle job.
struct Failure: LocalizedError, Encodable {
    let template: String
    let arguments: [String]

    init(_ template: String, _ arguments: String...) {
        self.template = template
        self.arguments = arguments
    }

    var errorDescription: String? {
        arguments.enumerated().reduce(template) { text, argument in
            text.replacingOccurrences(of: "{\(argument.offset)}", with: argument.element)
        }
    }
}

struct Job: Decodable {
    let media: String
    let audio: String
    let stream: String
    let duration: Int
    let position: Int
    let sequence: Int
    let dataDirectory: String
    let outputDirectory: String
    let target: String
    let ffmpeg: String
    let recognizer: String
    let translator: String
    let recognizerPath: String
    let translatorPath: String
    let installSpeech: Bool?
    var source: String? = nil
    var detector: String? = nil
}

struct Language {
    let tag: String
    let code: String

    func prefersLowLatency(from source: String) -> Bool {
        code == "ko" && ["en", "ja", "zh"].contains(source)
    }

    init(_ value: String) throws {
        let input = value.isEmpty ? Locale.preferredLanguages.first ?? "en" : value
        let locale = Locale.Language(identifier: input)
        guard input.range(of: #"^[a-zA-Z]{2,3}([-_][a-zA-Z0-9]{2,8})*$"#, options: .regularExpression) != nil,
              let base = locale.languageCode, base.isISOLanguage, base.identifier != "und" else {
            throw Failure("Use a language code such as en, ko, ja or zh-Hans.")
        }
        code = base.identifier
        tag = locale.minimalIdentifier
    }
}

struct Cue: Codable {
    let start: Int
    let end: Int
    let text: String

    static func time(_ ms: Int) -> String {
        String(format: "%02d:%02d:%02d,%03d", ms / 3_600_000, ms / 60_000 % 60, ms / 1000 % 60, ms % 1000)
    }
}

enum SpeechTiming {
    // Keep short pauses inside a phrase. The normal VAD limit is seven seconds plus padding.
    static func canJoin(_ first: Range<Int>, _ second: Range<Int>) -> Bool {
        second.lowerBound - first.upperBound <= 300 && second.upperBound - first.lowerBound <= 7200
    }

    // Keep neighbouring turns together for Apple Speech without changing the
    // audio used for language detection or including long silent intervals.
    static func dialogue(_ ranges: [Range<Int>]) -> [Range<Int>] {
        var phrases: [Range<Int>] = []
        for range in ranges {
            if let last = phrases.last, range.lowerBound - last.upperBound <= 1000,
               range.upperBound - last.lowerBound <= 8000 {
                phrases[phrases.count - 1] = last.lowerBound..<range.upperBound
            } else {
                phrases.append(range)
            }
        }
        return phrases
    }

    // Speech recognizers can miss initial consonants when the clip starts at the detected onset.
    static func withContext(_ speech: Range<Int>, within available: Range<Int>) -> Range<Int> {
        max(available.lowerBound, speech.lowerBound - 350)..<min(available.upperBound, speech.upperBound + 350)
    }

    // Keep the phrase that crosses the seek point. Earlier phrases still need backfilling.
    static func prioritize(_ speech: inout [Range<Int>], at offset: Int) -> Int {
        let previous = speech.last { $0.upperBound <= offset }?.upperBound ?? 0
        speech.removeAll { $0.upperBound <= offset }
        guard let first = speech.first else { return offset }
        let start = withContext(first, within: previous..<first.upperBound).lowerBound
        return min(start, offset)
    }
}

// Media time in milliseconds. Coverage includes silence and can be disjoint after seeking.
struct Progress: Codable {
    var source: String?
    var covered: [Range<Int>] = []
    var cues: [Cue] = []

    var completed: Int { covered.reduce(0) { $0 + $1.count } }

    func next(from position: Int, until end: Int) -> Range<Int>? {
        var cursor = max(0, position)
        for range in covered {
            if range.lowerBound > cursor { return cursor..<min(end, range.lowerBound) }
            cursor = max(cursor, range.upperBound)
        }
        if cursor < end { return cursor..<end }
        return position > 0 ? next(from: 0, until: end) : nil
    }

    // Allow one full VAD phrase and its padding, without reading a completed interval again.
    func readStart(before position: Int) -> Int {
        let boundary = covered.last { $0.upperBound <= position }?.upperBound ?? 0
        return max(boundary, position - 8000)
    }

    mutating func record(_ interval: Range<Int>, cue: Cue?) {
        var merged: [Range<Int>] = []
        for range in (covered + [interval]).sorted(by: { $0.lowerBound < $1.lowerBound }) {
            if let last = merged.last, last.upperBound >= range.lowerBound {
                merged[merged.count - 1] = last.lowerBound..<max(last.upperBound, range.upperBound)
            } else {
                merged.append(range)
            }
        }
        covered = merged
        if let cue {
            let index = cues.firstIndex { $0.start > cue.start } ?? cues.endIndex
            cues.insert(cue, at: index)
        }
    }

    var srt: String {
        cues.enumerated().map { index, cue in
            "\(index + 1)\n\(Cue.time(cue.start)) --> \(Cue.time(cue.end))\n\(cue.text)\n\n"
        }.joined()
    }
}

final class Storage {
    let partial: URL
    let final: URL
    let checkpoint: URL
    private let lock: FileHandle
    private let files = FileManager.default
    private let inputs: [String: String]

    // A same-volume rename preserves file identity. A replacement at the old path does not.
    private static func identity(_ path: String) throws -> String {
        let info = try FileManager.default.attributesOfItem(atPath: path)
        guard info[.type] as? FileAttributeType == .typeRegular, let size = info[.size] as? NSNumber,
              let modified = info[.modificationDate] as? Date else {
            throw Failure("The input must be a local media file.")
        }
        var key = path
        if let volume = info[.systemNumber] as? NSNumber, let file = info[.systemFileNumber] as? NSNumber, file != 0 {
            key = "\(volume):\(file)"
        }
        return "\(key)|\(size)|\(modified.timeIntervalSince1970)"
    }

    func checkInputs() throws {
        for (path, identity) in inputs where (try? Self.identity(path)) != identity {
            throw Failure("The media moved or changed. Open it again to resume.")
        }
    }

    init(_ job: Job, target: Language) throws {
        let video = URL(fileURLWithPath: job.media)
        let output = job.outputDirectory.isEmpty ? video.deletingLastPathComponent() : URL(fileURLWithPath: job.outputDirectory)
        let directory = URL(fileURLWithPath: job.dataDirectory)
        let media = try Self.identity(job.media)
        let audio = job.media == job.audio ? media : try Self.identity(job.audio)
        inputs = [job.media: media].merging([job.audio: audio]) { original, _ in original }
        var key = [media, audio, job.stream, target.tag, job.outputDirectory,
                   job.recognizer, job.recognizerPath, job.translator, job.translatorPath]
        if let source = job.source, !source.isEmpty { key.append(source) }
        else if job.detector == "tiny" { key.append("detector:tiny") }
        let digest = SHA256.hash(data: try JSONEncoder().encode(key))
        let id = digest.prefix(8).map { String(format: "%02x", $0) }.joined()
        let stem = video.deletingPathExtension().lastPathComponent
        let name = "\(stem).Subtitler-\(id).\(target.tag)"
        partial = output.appendingPathComponent("\(name)-wip-.srt")
        final = output.appendingPathComponent("\(name).srt")
        checkpoint = directory.appendingPathComponent("\(id).json")
        let fd = open(directory.appendingPathComponent("\(id).lock").path, O_CREAT | O_RDWR | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw Failure("Cannot open the subtitle job lock.") }
        lock = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        for _ in 0..<40 {
            if flock(fd, LOCK_EX | LOCK_NB) == 0 { return }
            usleep(50_000)
        }
        throw Failure("This audio track is already being subtitled in another window.")
    }

    func load() throws -> Progress {
        if files.fileExists(atPath: checkpoint.path) {
            return try JSONDecoder().decode(Progress.self, from: Data(contentsOf: checkpoint))
        }
        guard !files.fileExists(atPath: partial.path) else {
            throw Failure("A work file exists without its checkpoint. Move it aside to start again.")
        }
        return Progress()
    }

    func save(_ progress: Progress, publish: Bool) throws {
        // Commit coverage and translated cues together. Rebuild the SRT from this snapshot on restart.
        try JSONEncoder().encode(progress).write(to: checkpoint, options: .atomic)
        if publish && !progress.cues.isEmpty {
            try files.createDirectory(at: partial.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(progress.srt.utf8).write(to: partial, options: .atomic)
        }
    }

    func finish(_ progress: Progress) throws {
        if !progress.cues.isEmpty {
            try files.moveItem(at: partial, to: final)
        }
        if files.fileExists(atPath: checkpoint.path) { try files.removeItem(at: checkpoint) }
    }
}
