import Foundation

@main
struct DetectionTests {
    static func main() async throws {
        let normal = [Float](repeating: 0.1, count: 48000)
        let later = normal.map { $0 * 2 }
        let first = DetectionSample(normal)
        let quiet = DetectionSample(normal.map { $0 * 0.001 })
        precondition(!first.weak && first.audio == normal)
        precondition(quiet.weak && quiet.audio[0] > 0.001)
        precondition(DetectionSample(Array(normal.prefix(8000))).weak)
        precondition(DetectionSample([]).audio.isEmpty)
        let en = LanguageGuess(code: "en", uncertain: false)
        let weak = LanguageGuess(code: "ko", uncertain: true)
        // Background noise can lift a faint voice above the gain threshold.
        let noisy = [Float](repeating: 0.013, count: 124800)
        let opening = DetectionSample(noisy)
        precondition(opening.audio == noisy)
        let confirmed = try await opening.identify(preview: { later }) { input in
            input == later ? LanguageGuess(code: "zh", uncertain: false) : en
        }
        precondition(confirmed.code == "zh")
        let clean = try await first.identify(preview: { fatalError("unexpected read ahead") }) { _ in en }
        precondition(clean.code == "en")
        let recovered = try await first.identify(preview: { later }) { $0 == normal ? weak : en }
        precondition(recovered.code == "en")
        let retry = try await first.identify(preview: { later }) { input in
            if input == normal { throw Failure("Empty detection") }
            return en
        }
        precondition(retry.code == "en")
        let fallback = try await first.identify(preview: { later }) { input in
            if input == later { throw Failure("Empty detection") }
            return weak
        }
        precondition(fallback.code == "ko")
        let soft = try await quiet.identify(preview: { later }) { input in
            precondition(input == later)
            return en
        }
        precondition(soft.code == "en")
        let short = try await quiet.identify(preview: { [] }) { input in
            precondition(input == quiet.audio)
            return en
        }
        precondition(short.code == "en")
        print("Speech sample and language confirmation tests passed.")
    }
}
