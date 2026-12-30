import Translation

// Installation status can temporarily regress to .supported during session startup.
// Retry both the status lookup and the same cue, with a fresh session each time.
func retryAppleTranslation(_ attempt: () async throws -> String) async throws -> String {
    var delays = [250, 500, 1000].makeIterator()
    while true {
        try Task.checkCancellation()
        do {
            return try await attempt()
        } catch let error as TranslationError {
            switch error {
            case .notInstalled, .internalError:
                guard let delay = delays.next() else { throw error }
                try await Task.sleep(for: .milliseconds(delay))
            default:
                throw error
            }
        }
    }
}
