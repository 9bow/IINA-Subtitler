import Foundation

@main
struct ProgressTests {
    static func main() throws {
        for (input, expected) in [("en-GB", "en"), ("eng", "en"), ("kor", "ko"), ("ko_KR", "ko"),
                                  ("ja-JP", "ja"), ("zh-Hans", "zh"), ("zh-Hant", "zh")] {
            let language = try Language(input)
            precondition(language.code == expected)
        }
        for invalid in ["und", "not a language", "../en", "ko/../../file"] {
            precondition((try? Language(invalid)) == nil)
        }
        let system = try Language("")
        let korean = try Language("ko-KR")
        for source in ["en", "ja", "zh"] {
            precondition(korean.prefersLowLatency(from: source))
        }
        precondition(!korean.prefersLowLatency(from: "fr"))
        let japanese = try Language("ja")
        precondition(!japanese.prefersLowLatency(from: "zh"))
        let simplified = try Language("zh-Hans")
        let traditional = try Language("zh-Hant")
        precondition(simplified.tag != traditional.tag)
        precondition(Locale.Language(identifier: simplified.tag).script?.identifier == "Hans")
        precondition(Locale.Language(identifier: traditional.tag).script?.identifier == "Hant")
        let preferred = try Language(Locale.preferredLanguages.first!)
        precondition(system.tag == preferred.tag)
        precondition(Cue.time(3_661_007) == "01:01:01,007")

        // Brief hesitations stay in one translation. A long pause or a long caption starts a new cue.
        precondition(SpeechTiming.canJoin(0..<2100, 2400..<7200))
        precondition(!SpeechTiming.canJoin(0..<2100, 2401..<4300))
        precondition(!SpeechTiming.canJoin(0..<5000, 5200..<7201))
        precondition(SpeechTiming.dialogue([]).isEmpty)
        precondition(SpeechTiming.dialogue([0..<3000, 4000..<8000]) == [0..<8000])
        let separate = [0..<3000, 4001..<6000, 7000..<12002]
        precondition(SpeechTiming.dialogue(separate) == separate)
        // Extra audio for recognition must stay inside the unclaimed room between voices.
        let spoken = 1000..<3000
        precondition(SpeechTiming.withContext(spoken, within: 0..<4000) == 650..<3350)
        precondition(SpeechTiming.withContext(spoken, within: 950..<3030) == 950..<3030)
        precondition(SpeechTiming.withContext(spoken, within: spoken) == spoken)

        var phrases = [200..<900, 1000..<3000, 5000..<7000]
        precondition(SpeechTiming.prioritize(&phrases, at: 2400) == 900)
        precondition(phrases == [1000..<3000, 5000..<7000])
        precondition(SpeechTiming.prioritize(&phrases, at: 3000) == 3000)
        precondition(phrases == [5000..<7000])
        precondition(SpeechTiming.prioritize(&phrases, at: 4990) == 4650)
        precondition(SpeechTiming.prioritize(&phrases, at: 7600) == 7600)
        precondition(phrases.isEmpty)

        var state = Progress()
        state.record(4000..<5000, cue: Cue(start: 4200, end: 5000, text: "Second"))
        state.record(0..<2000, cue: nil)
        precondition(state.readStart(before: 0) == 0)
        precondition(state.readStart(before: 3600) == 2000)
        precondition(state.readStart(before: 5000) == 5000)
        precondition(state.readStart(before: 21000) == 13000)
        precondition(state.next(from: 4500, until: 6000) == 5000..<6000)
        state.record(5000..<6000, cue: nil)
        precondition(state.next(from: 5500, until: 6000) == 2000..<4000)
        state.record(2000..<4000, cue: Cue(start: 2500, end: 4000, text: "First"))
        let saved = try JSONEncoder().encode(state)
        let loaded = try JSONDecoder().decode(Progress.self, from: saved)
        precondition(loaded.completed == 6000)
        precondition(loaded.next(from: 0, until: 6000) == nil)
        precondition(loaded.srt == "1\n00:00:02,500 --> 00:00:04,000\nFirst\n\n2\n00:00:04,200 --> 00:00:05,000\nSecond\n\n")

        // Thousands of nonsequential jumps must not produce duplicate work or permanent holes.
        var jumped = Progress()
        for i in 0..<997 {
            guard let gap = jumped.next(from: i * 317 % 997, until: 997) else { fatalError("Premature EOF") }
            jumped.record(gap.prefix(1), cue: nil)
            precondition(jumped.completed == i + 1)
        }
        precondition(jumped.next(from: 998, until: 997) == nil)
        print("Language, timestamp, checkpoint and seek tests passed.")
    }
}
