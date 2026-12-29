import Foundation

struct TranslationResult: Encodable {
    let text: String
    let elapsed: Double
    let error: String?
}

// Replay frozen English captions through the same engine and IPC path as the plugin.
@main
struct Translate {
    static func main() async throws {
        let args = CommandLine.arguments
        guard args.count == 2, args[1] == "apple" || args[1].hasPrefix("/") else {
            throw Failure("Pass apple or an absolute worker path. Supply one English cue per line.")
        }
        let apple = args[1] == "apple"
        let job = Job(media: "", audio: "", stream: "", duration: 0, position: 0, sequence: 0,
                      dataDirectory: "", outputDirectory: "", target: "ko", ffmpeg: "", recognizer: "apple",
                      translator: apple ? "apple" : "external", recognizerPath: "", translatorPath: args[1],
                      installSpeech: false)
        let engines = try Engines(job: job, bin: URL(fileURLWithPath: "."), target: Language(job.target))
        signal(SIGPIPE, SIG_IGN)
        while let line = readLine() {
            let start = ProcessInfo.processInfo.systemUptime
            var text = ""
            var failure: String?
            do {
                text = try await engines.translate(line, source: "en")
                    .split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
                if text.isEmpty { failure = "Empty translation" }
            } catch {
                failure = error.localizedDescription
            }
            let elapsed = ProcessInfo.processInfo.systemUptime - start
            let result = TranslationResult(text: text, elapsed: elapsed, error: failure)
            try FileHandle.standardOutput.write(contentsOf: JSONEncoder().encode(result) + Data([10]))
        }
    }
}
