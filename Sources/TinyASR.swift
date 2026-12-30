import CryptoKit
import Foundation

enum TinyModels {
    static let revision = "0b8ad96c026b90e3d47e20fa2b3d7b0c87a68239"
    static let files = ["lid": "tinylid.bin", "vad": "silero_vad.onnx", "en": "en-es-it-pt.tzf",
                        "ja": "ja.tzf", "ko": "ko.tzf", "zh": "zh.tzf"]
    static let hashes = [
        "lid": "40237963d6012b31ac8a62a3efe887f0a1a1a07ed6dd99bf0b3e48b739029876",
        "vad": "4f4fd094f7d05a852d037c5c190c91fd2c0b87047f4f788da63ad7322e7fbc13",
        "en": "7f2dcfcf16abd076769291aff538afa48ae08697c1ec69b90c7b9896f28b2e20",
        "ja": "a45ae9ceefd835f445129186d305162ee40a2c7603b2c8bd762e4a51cbb303d7",
        "ko": "90628502ceb88b0d06f7d47a0d01f2a2c5be7ff5df940050c8a58837396a24f0",
        "zh": "533cd1ccf30fc6f4e0308dfa81f80f0323bacc51a927c1850a24e7a8e176bb59"
    ]

    static func path(_ key: String, in directory: String) throws -> URL {
        guard let file = files[key], directory.hasPrefix("/") else {
            throw Failure("TinyASR does not support {0} in this plugin.", key)
        }
        return URL(fileURLWithPath: directory).appendingPathComponent("TinyASR/" + revision + "/" + file)
    }

    static func verified(_ url: URL) -> Bool {
        guard let expected = try? String(contentsOf: url.appendingPathExtension("sha256"), encoding: .utf8),
              let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return false }
        return expected == digest(data)
    }

    static func install(_ key: String, in directory: String) async throws {
        guard ["lid", "en", "ko", "ja", "zh"].contains(key) else { throw URLError(.badURL) }
        for item in key == "lid" ? ["lid"] : ["lid", "vad", key] {
            let url = try path(item, in: directory)
            let marker = url.appendingPathExtension("sha256")
            if verified(url) { continue }
            try await download(item, in: directory)
            let hash = digest(try Data(contentsOf: url, options: .mappedIfSafe))
            try hash.write(to: marker, atomically: true, encoding: .utf8)
        }
    }

    static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func download(_ key: String, in directory: String) async throws {
        let dest = try path(key, in: directory)
        let fm = FileManager.default
        try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        let base = "https://huggingface.co/TelegramMessenger/TinyASR/resolve/" + revision + "/models/"
        let url = URL(string: base + dest.lastPathComponent + ".gz")!
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (archive, response) = try await session.download(from: url)
        defer { try? fm.removeItem(at: archive) }
        guard (response as? HTTPURLResponse)?.statusCode == 200, response.url?.scheme == "https",
              digest(try Data(contentsOf: archive, options: .mappedIfSafe)) == hashes[key] else { throw URLError(.badServerResponse) }
        let tmp = dest.appendingPathExtension(UUID().uuidString)
        defer { try? fm.removeItem(at: tmp) }
        guard fm.createFile(atPath: tmp.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
        let output = try FileHandle(forWritingTo: tmp)
        let gzip = Process()
        gzip.executableURL = URL(fileURLWithPath: "/usr/bin/gzip")
        gzip.arguments = ["-dc", archive.path]
        gzip.standardOutput = output
        try gzip.run()
        gzip.waitUntilExit()
        try output.close()
        guard gzip.terminationStatus == 0, rename(tmp.path, dest.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
    }

    static func identify(_ samples: [Float], in directory: String, checkApple: Bool = false,
                         target: String? = nil) async throws -> LanguageGuess {
        let url = try path("lid", in: directory)
        guard let data = try? Data(contentsOf: url),
              let model = data.withUnsafeBytes({ tinylid_load($0.bindMemory(to: UInt8.self).baseAddress, data.count) })
        else { throw Failure("Download {0} in Subtitler preferences.", "TinyLID") }
        defer { tinylid_free(model) }
        var scores = [Float](repeating: 0, count: Int(tinylid_num_languages(model)))
        var languages: [String: Float] = [:]
        if tinylid_predict(model, samples, samples.count, 16000, 0, &scores) == 0 {
            for (index, score) in scores.enumerated() {
                guard let name = tinylid_language(model, UInt32(index)) else { continue }
                let code = String(cString: name)
                if code != "other" && code != "nospeech" { languages[code] = score }
            }
        }
        guard let best = languages.max(by: { $0.value < $1.value }) else {
            throw Failure("Cannot detect speech. Set the spoken language in preferences and check the Apple Speech model.")
        }
        if checkApple, best.key != target, best.value < 0.5,
           let confirmed = try? await AppleSpeech.identify(samples, alternatives: languages) {
            return confirmed
        }
        return LanguageGuess(code: best.key, uncertain: best.value < 0.5)
    }
}

final class TinyRecognizer {
    private let model: OpaquePointer

    init(source: String, directory: String) throws {
        let file = try TinyModels.path(source, in: directory)
        let vad = try TinyModels.path("vad", in: directory)
        guard let loaded = tinyasr_load_file(file.path, vad.path, nil, 0) else {
            throw Failure("Download {0} in Subtitler preferences.", "TinyASR " + source)
        }
        model = loaded
    }
    deinit { tinyasr_free(model) }

    func transcribe(_ samples: [Float], source: String) throws -> String {
        guard let file = tinyasr_file_new(model, source, 0, nil, 0) else {
            throw Failure("TinyASR does not support {0} in this plugin.", source)
        }
        defer { tinyasr_file_free(file) }
        // Japanese TinyASR can drop the first speaker at a tight speech boundary.
        // Pad only the recognizer input, preserving cue and checkpoint times.
        if source == "ja" {
            let silence = [Float](repeating: 0, count: 400 * samplesPerMS)
            let padded = silence + samples + silence
            tinyasr_file_push(file, padded, padded.count)
        } else {
            tinyasr_file_push(file, samples, samples.count)
        }
        tinyasr_file_finish(file)
        struct Piece: Decodable {
            let text: String
            let join: Bool?
        }
        var text = ""
        while let json = tinyasr_file_next(file) {
            let result = try JSONDecoder().decode([Piece].self, from: Data(String(cString: json).utf8))
            for piece in result {
                if !text.isEmpty && piece.join != true { text += " " }
                text += piece.text
            }
        }
        return text
    }
}
