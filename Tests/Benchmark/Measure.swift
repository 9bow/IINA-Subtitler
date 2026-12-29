import Foundation
import whisper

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
        let bin = URL(fileURLWithPath: args[3])
        var speech: AppleSpeech?
        var whisper: Whisper?
        var vad: VoiceDetector?
        var external: ExternalEngine?
        whisper_log_set({ _, _, _ in }, nil)
        for clip in clips {
            let data = try Data(contentsOf: URL(fileURLWithPath: clip.path))
            let audio = data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
            let start = ProcessInfo.processInfo.systemUptime
            let text: String
            switch args[2] {
            case "apple":
                if speech == nil { speech = try await AppleSpeech(source: source) }
                text = try await speech!.transcribe(audio)
            case "whisper":
                if whisper == nil { whisper = try Whisper(bin: bin) }
                text = try whisper!.transcribe(audio, source: source)
            case "mlx":
                if external == nil { external = try ExternalEngine(path: args[4]) }
                text = try external!.request(["source": source, "pcm_f32le_16000": data.base64EncodedString()])
            case "detect":
                if vad == nil { vad = try VoiceDetector(bin: bin) }
                if whisper == nil { whisper = try Whisper(bin: bin) }
                let ranges = try vad!.speech(in: audio)
                let voice = ranges.flatMap { audio[($0.lowerBound * samplesPerMS)..<($0.upperBound * samplesPerMS)] }
                text = voice.isEmpty ? "" : try whisper!.detect(voice).code
            default:
                fatalError("Choose apple, whisper, mlx or detect")
            }
            let result = Measurement(path: clip.path, text: text, elapsed: ProcessInfo.processInfo.systemUptime - start)
            try FileHandle.standardOutput.write(contentsOf: JSONEncoder().encode(result) + Data([10]))
        }
    }
}
