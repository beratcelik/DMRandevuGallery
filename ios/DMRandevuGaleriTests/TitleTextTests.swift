import XCTest
@testable import DMRandevuGaleri

/// Android ikizi `TitleTextTest.kt`; durumlar bire bir aynı.
final class TitleTextTests: XCTestCase {

    /// Her karakter bir birim: bölmenin kuralını yazı tipinden bağımsız sınamak için.
    private let chars: (String) -> Double = { Double($0.count) }

    func testTypingNoiseIsCleanedButTheOperatorsOwnLineBreaksStay() {
        XCTAssertEqual(
            TitleText.normalize("  Sonunda   Kaynakçılar \n\n Öğrenci çocukları da\r\nİsyan ettirdi!  \n"),
            "Sonunda Kaynakçılar\nÖğrenci çocukları da\nİsyan ettirdi!"
        )
        XCTAssertEqual(TitleText.normalize(" \n \t "), "")
    }

    func testLetterCaseIsLeftAsTyped() {
        // Türkçe "i"yi büyütmek yerel ayara bağlı; başlık yazıldığı gibi basılıyor.
        XCTAssertEqual(TitleText.normalize("istanbul İZMİR ılgaz"), "istanbul İZMİR ılgaz")
    }

    func testATitleIsCappedAtTheFieldsLength() {
        let long = String(repeating: "a", count: TitleText.maxChars + 30)
        XCTAssertEqual(TitleText.normalize(long).count, TitleText.maxChars)
        // Kesilen yerde boşluk kalmıyor.
        let spaced = String(repeating: "ab ", count: TitleText.maxChars)
        XCTAssertFalse(TitleText.normalize(spaced).hasSuffix(" "))
    }

    func testWordsFillALineGreedilyAndNeverSplit() {
        XCTAssertEqual(
            TitleText.wrap("bir iki üç dört beş", limit: 7, measure: chars),
            ["bir iki", "üç dört", "beş"]
        )
        // Sığmayan bir kelime kendi satırında, bölünmeden.
        XCTAssertEqual(TitleText.wrap("a uzunkelime b", limit: 4, measure: chars), ["a", "uzunkelime", "b"])
    }

    func testEachTypedLineStartsANewLine() {
        XCTAssertEqual(TitleText.wrap("kısa\nikinci satır", limit: 20, measure: chars), ["kısa", "ikinci satır"])
    }

    func testATitleThatFitsIsKeptAtFullSize() {
        let fit = TitleText.fit("Sonunda geldi", maxWidth: 20, measure: chars)
        XCTAssertEqual(fit.lines, ["Sonunda geldi"])
        XCTAssertEqual(fit.scale, 1)
    }

    func testTooManyLinesShrinkTheTypeUntilTheyFit() {
        // 20 birimde beş satır tutuyor; yazı küçülünce sınır büyüyor ve dörde iniyor.
        let text = "aaaa bbbb cccc dddd eeee ffff gggg hhhh iiii jjjj"
        let fit = TitleText.fit(text, maxWidth: 10, measure: chars)
        XCTAssertLessThanOrEqual(fit.lines.count, TitleText.maxLines)
        XCTAssertLessThan(fit.scale, 1)
        for line in fit.lines {
            XCTAssertLessThanOrEqual(Double(line.count) * fit.scale, 10 + 1e-4, line)
        }
    }

    func testAWordWiderThanTheFrameShrinksTheType() {
        let fit = TitleText.fit("çokçokuzunkelime", maxWidth: 14, measure: chars)
        XCTAssertEqual(fit.lines, ["çokçokuzunkelime"])
        XCTAssertLessThanOrEqual(16 * fit.scale, 14)
    }

    func testWhenEvenTheSmallestSizeCannotFitThatSizeIsUsedAnyway() {
        let fit = TitleText.fit(String(repeating: "x", count: 40), maxWidth: 10, measure: chars)
        XCTAssertEqual(fit.scale, 0.6)
        XCTAssertEqual(fit.lines.count, 1)
    }

    func testPopWordsComeInReadingOrderAcrossLines() {
        XCTAssertEqual(TitleText.words(["bir iki", "üç"]), ["bir", "iki", "üç"])
    }
}
