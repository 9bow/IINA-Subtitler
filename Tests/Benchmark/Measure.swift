import Foundation

struct Clip: Decodable {
    let path: String
    let language: String
}

struct Measurement: Encodable {
    let path: String
    let text: String
    let elapsed: Double
}

@main
struct Measure {
    static func main() async throws {
        let args = CommandLine.arguments
        let clips = try JSONDecoder().decode([Clip].self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
        let source = clips[0].language
        var speech: AppleSpeech?
        var external: ExternalEngine?
        for clip in clips {
            let data = try Data(contentsOf: URL(fileURLWithPath: clip.path))
            let audio = data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
            let start = ProcessInfo.processInfo.systemUptime
            let text: String
            switch args[2] {
            case "apple":
                if speech == nil { speech = try await AppleSpeech(source: source) }
                text = try await speech!.transcribe(audio)
            case "external":
                if external == nil { external = try ExternalEngine(path: args[3]) }
                text = try external!.request(["source": source, "pcm_f32le_16000": data.base64EncodedString()])
            case "detect":
                let ranges = try VoiceDetector().speech(in: audio)
                let voice = ranges.flatMap { audio[($0.lowerBound * samplesPerMS)..<($0.upperBound * samplesPerMS)] }
                text = voice.isEmpty ? "" : try await AppleSpeech.identify(voice)
            default:
                fatalError("Choose apple, external or detect")
            }
            let result = Measurement(path: clip.path, text: text, elapsed: ProcessInfo.processInfo.systemUptime - start)
            try FileHandle.standardOutput.write(contentsOf: JSONEncoder().encode(result) + Data([10]))
        }
    }
}
