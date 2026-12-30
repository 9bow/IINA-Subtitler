import Translation

@main
struct TranslationRetryTests {
    static func main() async throws {
        var calls = 0
        let response = try await retryAppleTranslation {
            calls += 1
            if calls == 1 { throw TranslationError.internalError }
            if calls == 2 { throw TranslationError.notInstalled }
            return "OK"
        }
        precondition(response == "OK" && calls == 3)
        calls = 0
        do {
            _ = try await retryAppleTranslation {
                calls += 1
                throw TranslationError.notInstalled
            }
            preconditionFailure()
        } catch TranslationError.notInstalled { precondition(calls == 4) }
        calls = 0
        do {
            _ = try await retryAppleTranslation {
                calls += 1
                throw TranslationError.unsupportedLanguagePairing
            }
            preconditionFailure()
        } catch TranslationError.unsupportedLanguagePairing { precondition(calls == 1) }
        let task = Task {
            try await retryAppleTranslation { throw TranslationError.notInstalled }
        }
        task.cancel()
        do {
            _ = try await task.value
            preconditionFailure()
        } catch is CancellationError {}
        print("Translation retry, permanent failure and cancellation tests passed.")
    }
}
