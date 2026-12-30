import Foundation

struct Clip: Decodable {
    let path: String
    let language: String
}

struct Measurement: Encodable {
    let path: String
    let text: String
    let elapsed: Double
    let error: String?
}

@main
struct Measure {
    static func main() async throws {
        let args = CommandLine.arguments
        guard args.count >= 3, ["apple", "detect", "tiny", "tiny-detect", "hybrid", "external"].contains(args[2]),
              ["apple", "detect"].contains(args[2]) || args.count == 4 else {
            throw Failure("Pass clips.json and apple, detect, tiny, tiny-detect, hybrid or external. Tiny models require the data directory. External requires a worker.")
        }
        let clips = try JSONDecoder().decode([Clip].self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
        guard let source = clips.first?.language, clips.allSatisfy({ $0.language == source }) else {
            throw Failure("Supply one language per run.")
        }
        var speech: AppleSpeech?
        var tiny: TinyRecognizer?
        var external: ExternalEngine?
        for clip in clips {
            let data = try Data(contentsOf: URL(fileURLWithPath: clip.path))
            let audio = data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
            let start = ProcessInfo.processInfo.systemUptime
            var text = ""
            var failure: String?
            do {
                switch args[2] {
                case "apple":
                    if speech == nil { speech = try await AppleSpeech(source: source) }
                    text = try await speech!.transcribe(audio)
                case "tiny":
                    if tiny == nil { tiny = try TinyRecognizer(source: source, directory: args[3]) }
                    text = try tiny!.transcribe(audio, source: source)
                case "external":
                    if external == nil { external = try ExternalEngine(path: args[3]) }
                    text = try external!.request(["source": source, "pcm_f32le_16000": data.base64EncodedString()])
                default:
                    let ranges = try VoiceDetector().speech(in: audio)
                    let voice = ranges.flatMap { audio[($0.lowerBound * samplesPerMS)..<($0.upperBound * samplesPerMS)] }
                    if !voice.isEmpty {
                        if args[2] == "tiny-detect" || args[2] == "hybrid" {
                            text = try await TinyModels.identify(voice, in: args[3], checkApple: args[2] == "hybrid").code
                        } else {
                            text = try await AppleSpeech.identify(voice).code
                        }
                    }
                }
            } catch {
                failure = error.localizedDescription
            }
            let elapsed = ProcessInfo.processInfo.systemUptime - start
            let result = Measurement(path: clip.path, text: text, elapsed: elapsed, error: failure)
            try FileHandle.standardOutput.write(contentsOf: JSONEncoder().encode(result) + Data([10]))
        }
    }
}
