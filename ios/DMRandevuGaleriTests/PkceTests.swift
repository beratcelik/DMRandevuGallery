import XCTest
@testable import DMRandevuGaleri

/// PKCE sunucunun kuralıyla bire bir uyuşmalı; uyuşmazsa her giriş "invalid_code" ile biter.
/// Android'deki PkceTest ile aynı senaryolar.
final class PkceTests: XCTestCase {

    /// RFC 7636, Ek B.
    func testTheRFCVerifierGivesTheRFCChallenge() {
        XCTAssertEqual(
            Pkce.challenge("dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"),
            "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"
        )
    }

    /// Sunucu `^[A-Za-z0-9._~-]{43,128}$` bekliyor (mobileAuth.VERIFIER_RE).
    func testANewVerifierHasTheServersShapeAndIsDifferentEachTime() throws {
        let a = Pkce.newVerifier()
        let b = Pkce.newVerifier()
        XCTAssertNotNil(a.range(of: "^[A-Za-z0-9._~-]{43,128}$", options: .regularExpression))
        XCTAssertNotEqual(a, b)
        XCTAssertNotNil(Pkce.challenge(a).range(of: "^[A-Za-z0-9_-]{43}$", options: .regularExpression))
    }
}
