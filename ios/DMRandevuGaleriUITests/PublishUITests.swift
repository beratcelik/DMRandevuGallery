import XCTest

/// "Planla" (API ile paylaşım): düğme izinli hesapta görünüyor, videoyu sıraya ekliyor ve Ayarlar'dan
/// gizlenebiliyor.
///
/// YALNIZCA YEREL BİR SAHTE SUNUCUYA KARŞI KOŞUYOR (bkz. ``SettingsUITests``): `DMRANDEVU_MOCK_SERVER`
/// yerel ya da özel ağ adresi değilse test atlanıyor. Gerçek sunucuda bu test bir videoyu Instagram'a
/// paylaşılmak üzere sıraya koyardı. Sahte sunucu demo girişinde (`/api/gallery/v1/auth/password`)
/// `trafik_cezasi` kullanıcı adına 17841468848724091 kimlikli, abonelikli bir hesap vermeli ve
/// `/admin/gallery-publish` yollarını (durum, pencere, yükleme, sıra, silme) taklit etmeli. Uygulama
/// sahte sunucuya `-debug_server` başlatma argümanıyla bağlanıyor (yalnızca hata ayıklama yapısında).
final class PublishUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        let environment = ProcessInfo.processInfo.environment
        guard let configured = environment["DMRANDEVU_MOCK_SERVER"],
              let host = URL(string: configured)?.host,
              host == "127.0.0.1" || host == "localhost" || host.hasPrefix("192.168.") || host.hasPrefix("10.") else {
            throw XCTSkip("DMRANDEVU_MOCK_SERVER must point at a local stand-in server")
        }
        app = XCUIApplication()
        app.launchArguments += ["-debug_server", configured]
        app.launch()
    }

    @MainActor
    func testPlanlaQueuesTheVideoAndCanBeHidden() throws {
        signIn(account: "trafik_cezasi")
        let done = app.buttons["Anladım"]
        if done.waitForExistence(timeout: 20) { done.tap() }

        // ── Düğme izinli hesapta, sunucu "açık" deyince çıkıyor ──────────────────────
        // Akış komşu sayfayı önceden hazırlıyor; düğme her sayfada bir kez var, dokunulan ekrandaki.
        let publish = app.buttons.matching(identifier: "actionPublish")
        XCTAssertTrue(publish.firstMatch.waitForExistence(timeout: 30), "the Planla button never appeared")

        // ── Basınca: dışa aktarma, caption, yükleme, sıra ────────────────────────────
        let visible = publish.allElementsBoundByIndex.first { $0.isHittable }
        XCTAssertNotNil(visible, "no Planla button on the visible page")
        visible?.tap()
        let queued = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Sıraya eklendi'")).firstMatch
        XCTAssertTrue(queued.waitForExistence(timeout: 90), "no 'Sıraya eklendi' notice")
        attach("planla-sirada")

        // ── Ayarlar: bölüm var, anahtar düğmeyi gizliyor ─────────────────────────────
        openSettings()
        let toggle = app.switches["publishButtonToggle"]
        XCTAssertTrue(scrollTo(toggle), "the publish section is missing from Settings")
        attach("planla-ayarlar")
        flip(toggle)
        app.buttons["Vazgeç"].tap()
        XCTAssertTrue(
            publish.firstMatch.waitForNonExistence(timeout: 5),
            "the Planla button stayed after it was switched off"
        )

        // Geri aç: sonraki çalıştırma aynı yerden başlasın.
        openSettings()
        XCTAssertTrue(scrollTo(toggle))
        flip(toggle)
        app.buttons["Vazgeç"].tap()
        XCTAssertTrue(publish.firstMatch.waitForExistence(timeout: 5), "the Planla button did not come back")
    }

    @MainActor
    private func openSettings() {
        let gear = app.buttons["settingsButton"]
        XCTAssertTrue(gear.waitForExistence(timeout: 5), "the settings gear is missing")
        gear.tap()
    }

    /// Form satırları ekrana girdikçe çiziliyor; aranan öğe görünene kadar yukarı kaydırılıyor.
    @MainActor
    private func scrollTo(_ element: XCUIElement) -> Bool {
        for _ in 0..<8 {
            if element.exists && element.isHittable { return true }
            app.swipeUp()
        }
        return element.exists
    }

    /// SwiftUI'nin Toggle'ı etiketine dokununca değil, anahtarın kendisine dokununca değişiyor.
    @MainActor
    private func flip(_ toggle: XCUIElement) {
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    }

    /// Gizli demo girişi (logoya uzun basınca); sahte sunucu kullanıcı adını hesap adı sayıyor.
    @MainActor
    private func signIn(account: String) {
        let logo = app.descendants(matching: .any)["loginLogo"]
        XCTAssertTrue(logo.waitForExistence(timeout: 15), "the login screen is not showing")
        logo.press(forDuration: 1.2)
        replace(app.alerts["Demo hesabı"].textFields.firstMatch, with: account)
        replace(app.alerts["Demo hesabı"].secureTextFields.firstMatch, with: "demo")
        app.buttons["demoSubmit"].firstMatch.tap()
        // iOS "Parolayı kaydet?" diye soruyor; açık kalırsa her şeyin önünde duruyor.
        for label in ["Not Now", "Şimdi Değil"] where app.buttons[label].waitForExistence(timeout: 4) {
            app.buttons[label].tap()
            break
        }
    }

    @MainActor
    private func replace(_ element: XCUIElement, with text: String) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        element.tap()
        if let current = element.value as? String, !current.isEmpty, current != element.placeholderValue {
            element.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
        }
        element.typeText(text)
    }

    @MainActor
    private func attach(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
