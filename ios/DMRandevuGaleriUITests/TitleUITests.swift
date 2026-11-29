import XCTest

/// Başlık: raydaki düğme sayfayı açıyor, yazılan başlık seçilen biçimde kaydediliyor, video baştan
/// başlayıp başlığı efektiyle gösteriyor ve başlık sayfadan kaldırılabiliyor.
///
/// YALNIZCA YEREL BİR SAHTE SUNUCUYA KARŞI KOŞUYOR (bkz. ``SettingsUITests``): `DMRANDEVU_MOCK_SERVER`
/// yerel ya da özel ağ adresi değilse atlanıyor. Sahte sunucudan beklenen, SettingsUITests'inkiyle
/// aynı: her şifreyi kabul eden gizli demo girişi, `demo_hesap` ve onun `ornek_musteri` müşterisi.
/// Test hiç kaydırmıyor; yalnızca dokunuyor ve yazıyor.
///
/// Efektin kareleri sonuç paketine ekleniyor (`title-…` ekleri): başlığın oynatıcıda nasıl belirdiği
/// gözle de görülebilsin.
final class TitleUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        guard let configured = ProcessInfo.processInfo.environment["DMRANDEVU_MOCK_SERVER"],
              let host = URL(string: configured)?.host,
              Self.isLocalHost(host) else {
            throw XCTSkip("DMRANDEVU_MOCK_SERVER must point at a local stand-in server (127.0.0.1 or a private LAN address)")
        }
        addUIInterruptionMonitor(withDescription: "Local network permission") { alert in
            for label in ["Allow", "OK", "İzin Ver", "Tamam"] where alert.buttons[label].exists {
                alert.buttons[label].tap()
                return true
            }
            return false
        }
        app = XCUIApplication()
        app.launchArguments += ["-debug_server", configured]
        app.launch()
    }

    @MainActor
    func testATitleIsWrittenShownAndRemoved() throws {
        signInIfNeeded()

        // ── 1. Raydaki düğme sayfayı açıyor ───────────────────────────────────
        XCTAssertTrue(
            app.descendants(matching: .any)["toggleTitle"].firstMatch.waitForExistence(timeout: 10),
            "the title button is missing from the rail"
        )
        onScreen("toggleTitle").tap()
        XCTAssertTrue(app.staticTexts["Videoya başlık"].waitForExistence(timeout: 5), "the title sheet did not open")
        XCTAssertFalse(app.buttons["titleSave"].isEnabled, "an empty title can be saved")
        XCTAssertFalse(app.buttons["titleRemove"].exists, "a video without a title offers to remove one")
        snapshot("title-sheet-empty", after: 1.0)

        // ── 2. Yazı, biçim, önizleme ──────────────────────────────────────────
        let field = app.descendants(matching: .any)["titleField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the title field is missing")
        field.tap()
        field.typeText("Sonunda Kaynakçılar\nÖğrenci çocukları da\nİsyan ettirdi!")
        for style in ["Fosforlu", "Patlama", "Flaş", "Köşeli"] {
            app.buttons[style].firstMatch.tap()
            snapshot("title-sheet-\(style)", after: 1.2)
        }
        // Önizlemede sürükleme: başlık yerinden oynuyor ve "Konumu sıfırla" beliriyor.
        XCTAssertFalse(app.buttons["titlePositionReset"].exists, "an untouched title offers a reset")
        let preview = app.descendants(matching: .any)["titlePreview"].firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 5), "the title preview is missing")
        let from = preview.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.2))
        let to = preview.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.8))
        from.press(forDuration: 0.2, thenDragTo: to)
        XCTAssertTrue(app.buttons["titlePositionReset"].waitForExistence(timeout: 3), "dragging did not move the title")
        snapshot("title-sheet-dragged", after: 0.5)
        XCTAssertTrue(app.buttons["titleSave"].isEnabled, "a written title cannot be saved")
        app.buttons["titleSave"].tap()

        // ── 3. Oynatıcıda, baştan, efektiyle ──────────────────────────────────
        XCTAssertTrue(app.staticTexts["Başlık eklendi"].waitForExistence(timeout: 3), "no notice that the title was added")
        for (i, wait) in [0.15, 0.25, 0.3, 0.5, 1.0].enumerated() {
            snapshot("title-playing-\(i)", after: wait)
        }

        // ── 4. Kaldırma ───────────────────────────────────────────────────────
        onScreen("toggleTitle").tap()
        XCTAssertTrue(app.buttons["titleRemove"].waitForExistence(timeout: 5), "a titled video offers no way to remove it")
        app.buttons["titleRemove"].tap()
        XCTAssertTrue(app.staticTexts["Başlık kaldırıldı"].waitForExistence(timeout: 3), "no notice that the title was removed")
    }

    /// Akış komşu sayfayı da çiziyor, yani aynı kimlik birden çok kez var; ekrandaki seçiliyor
    /// (bkz. GalleryUITests.onScreen).
    @MainActor
    private func onScreen(_ identifier: String) -> XCUIElement {
        let matches = app.descendants(matching: .any).matching(identifier: identifier)
        let screen = app.windows.firstMatch.frame
        for index in 0..<matches.count {
            let element = matches.element(boundBy: index)
            guard element.exists else { continue }
            let frame = element.frame
            guard frame.width > 0, frame.height > 0 else { continue }
            if frame.midY >= screen.minY, frame.midY <= screen.maxY { return element }
        }
        return matches.firstMatch
    }

    @MainActor
    private func snapshot(_ name: String, after seconds: TimeInterval) {
        Thread.sleep(forTimeInterval: seconds)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Gizli demo girişi (logoya uzun basınca); zaten girilmişse akış açılıyor demektir.
    @MainActor
    private func signInIfNeeded() {
        let logo = app.descendants(matching: .any)["loginLogo"]
        if logo.waitForExistence(timeout: 8) {
            logo.press(forDuration: 1.2)
            replace(app.alerts["Demo hesabı"].textFields.firstMatch, with: "demo_hesap")
            replace(app.alerts["Demo hesabı"].secureTextFields.firstMatch, with: "demo")
            app.buttons["demoSubmit"].firstMatch.tap()
            for label in ["Not Now", "Şimdi Değil"] where app.buttons[label].waitForExistence(timeout: 4) {
                app.buttons[label].tap()
                break
            }
        }
        let done = app.buttons["Anladım"]
        if done.waitForExistence(timeout: 15) { done.tap() }
        let customer = app.staticTexts.matching(identifier: "customerName")
            .matching(NSPredicate(format: "label CONTAINS %@", "ornek_musteri")).firstMatch
        XCTAssertTrue(customer.waitForExistence(timeout: 40), "the demo customer never appeared")
    }

    @MainActor
    private func replace(_ element: XCUIElement, with text: String) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "a field is missing")
        element.tap()
        let existing = (element.value as? String) ?? ""
        if !existing.isEmpty {
            element.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: existing.count + 2))
        }
        element.typeText(text)
    }

    private static func isLocalHost(_ host: String) -> Bool {
        if host == "localhost" { return true }
        let parts = host.split(separator: ".").compactMap { Int($0) }
        guard parts.count == 4 else { return false }
        return parts[0] == 127 || parts[0] == 10
            || (parts[0] == 192 && parts[1] == 168)
            || (parts[0] == 172 && (16...31).contains(parts[1]))
    }
}
