import Testing
@testable import DMRandevuGaleri

/// Konuşmanın ne zaman istendiği ve caption'a hangi biçimde eklendiği. Android ikizi
/// `SpeechPrefetchTest.kt`.
struct SpeechPrefetchTests {

    @Test func theFirstFiveSecondsAreTheOperatorsToDecide() {
        #expect(!SpeechPrefetch.due(watchedMS: 0, asked: false))
        #expect(!SpeechPrefetch.due(watchedMS: 3_000, asked: false))
        #expect(!SpeechPrefetch.due(watchedMS: 4_999, asked: false))
    }

    @Test func atFiveSecondsTheSpeechIsAskedFor() {
        #expect(SpeechPrefetch.due(watchedMS: 5_000, asked: false))
        #expect(SpeechPrefetch.due(watchedMS: 12_000, asked: false))
    }

    @Test func onceOnly() {
        #expect(!SpeechPrefetch.due(watchedMS: 5_000, asked: true))
        #expect(!SpeechPrefetch.due(watchedMS: 60_000, asked: true))
    }

    @Test func theTranscriptIsTheWordsInOrder() {
        let words = ["Abi", "şu", "manzaraya", "bak", "ya."].map(word)
        #expect(SpeechPrefetch.transcriptText(words) == "Abi şu manzaraya bak ya.")
    }

    @Test func noSpeechMeansNoTranscriptRatherThanAnEmptyOne() {
        #expect(SpeechPrefetch.transcriptText([]) == nil)
        #expect(SpeechPrefetch.transcriptText([word(" "), word("")]) == nil)
    }

    @Test func aLongTranscriptIsCut() throws {
        let text = try #require(SpeechPrefetch.transcriptText(Array(repeating: word("kelime"), count: 2_000)))
        #expect(text.count <= SpeechPrefetch.maxTranscriptChars)
        #expect(!text.hasSuffix(" "))
    }

    private func word(_ text: String) -> TimedWord { TimedWord(text: text, startUs: 0, endUs: 1) }
}
