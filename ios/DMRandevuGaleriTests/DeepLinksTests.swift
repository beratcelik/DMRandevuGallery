import XCTest
@testable import DMRandevuGaleri

/// Tarayıcıdan dönen bağlantılar. Yanlış okunursa ya giriş hiç bitmez (kod kaybolur) ya da başka bir
/// uygulamanın şeması bu uygulamada giriş sayılır. Android'deki DeepLinksTest ile aynı senaryolar.
final class DeepLinksTests: XCTestCase {

    func testTheSignInReturnCarriesTheCode() {
        XCTAssertEqual(DeepLinks.parse("ai.cheto.gallery://auth?code=abc_DEF-123"), .auth(code: "abc_DEF-123"))
    }

    func testTheConnectReturnCarriesMessageOrErrorInEncodedTurkish() {
        XCTAssertEqual(
            DeepLinks.parse("ai.cheto.gallery://return?msg=WhatsApp%20ba%C4%9Fland%C4%B1"),
            .return(message: "WhatsApp bağlandı", error: nil)
        )
        XCTAssertEqual(DeepLinks.parse("ai.cheto.gallery://return?err=%C4%B0ptal"), .return(message: nil, error: "İptal"))
        XCTAssertEqual(DeepLinks.parse("ai.cheto.gallery://return"), .return(message: nil, error: nil))
    }

    func testTheBusinessAppsSchemeIsNotASignInHere() {
        XCTAssertNil(DeepLinks.parse("ai.cheto.business://auth?code=abc"))
        XCTAssertNil(DeepLinks.parse("https://cheto.ai/auth?code=abc"))
    }

    func testAMissingCodeOrAnUnknownLinkIsIgnored() {
        XCTAssertNil(DeepLinks.parse("ai.cheto.gallery://auth"))
        XCTAssertNil(DeepLinks.parse("ai.cheto.gallery://auth?code="))
        XCTAssertNil(DeepLinks.parse("ai.cheto.gallery://settings?x=1"))
        XCTAssertNil(DeepLinks.parse(nil as String?))
        XCTAssertNil(DeepLinks.parse("not a uri at all"))
    }
}
