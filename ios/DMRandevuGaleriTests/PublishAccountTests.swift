import XCTest
@testable import DMRandevuGaleri

/// API ile paylaşım düğmesinin görünürlüğü. Doğru hesapta kaybolursa sahip sıraya video
/// ekleyemez; yanlış hesapta belirirse Meta izni olmayan bir hesap için düğme görünür.
/// Android'deki PublishAccountTest ile aynı senaryolar.
final class PublishAccountTests: XCTestCase {

    func testTheOwnAccountMatchesInEveryWriting() {
        XCTAssertTrue(PublishAccount.matches("trafik_cezasi"))
        XCTAssertTrue(PublishAccount.matches("@trafik_cezasi"))
        XCTAssertTrue(PublishAccount.matches("  @trafik_cezasi  "))
        XCTAssertTrue(PublishAccount.matches("@ trafik_cezasi"))
    }

    /// Küçültme Türkçe yerelinde "I"yı noktasız "ı"ya düşürüyor; eşleşme buna takılmamalı.
    func testCaseDoesNotDecideIt() {
        XCTAssertTrue(PublishAccount.matches("TRAFIK_CEZASI"))
        XCTAssertTrue(PublishAccount.matches("Trafik_Cezasi"))
    }

    func testTheNumericIdIsAcceptedToo() {
        XCTAssertTrue(PublishAccount.matches("17841468848724091"))
        XCTAssertTrue(PublishAccount.matches(" 17841468848724091 "))
    }

    /// Meta izni gelene kadar öteki hesap kapalı.
    func testTheOtherAccountDoesNotMatch() {
        XCTAssertFalse(PublishAccount.matches("trafykamerasi"))
        XCTAssertFalse(PublishAccount.matches("17841472755272054"))
    }

    func testEmptyIsNotAnAccount() {
        XCTAssertFalse(PublishAccount.matches(nil))
        XCTAssertFalse(PublishAccount.matches(""))
        XCTAssertFalse(PublishAccount.matches("   "))
        XCTAssertFalse(PublishAccount.matches("@"))
    }

    func testALookalikeHandleIsNotTheAccount() {
        XCTAssertFalse(PublishAccount.matches("trafik_cezasi_2"))
        XCTAssertFalse(PublishAccount.matches("xtrafik_cezasi"))
    }
}
