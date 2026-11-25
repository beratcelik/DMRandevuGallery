import XCTest

/// gallery.cheto.ai'nin tanıtım sayfası için ekran görüntüleri: akış, filtre rayı, caption, Ayarlar.
///
/// NEDEN DEMO HESABI: görüntüler halka açık bir sayfada duruyor. Gallery'nin kendi demo hesabı
/// (`galeri.demo`, sunucudaki `gallery-demo/` klasöründeki stok dashcam klipleri) gerçek bir
/// müşterinin videosunu göstermiyor. Oturum açık değilse `DMRANDEVU_USER` / `DMRANDEVU_PASS` ile
/// demo girişi yapılıyor (xcodebuild'e `TEST_RUNNER_` önekiyle verilir); şifre dosyaya yazılmıyor.
///
/// HİÇ KAYDIRMIYOR: başka müşteriye geçmek bir öncekini sunucudan siliyor. Her görüntü ilk
/// sayfada, yalnızca dokunuşla elde ediliyor.
///
/// Çıktı `.keepAlways` ekler:
///
///     xcrun xcresulttool export attachments --path <xcresult> --output-path <klasör>
final class LandingScreenshots: XCTestCase {

    private var app: XCUIApplication!

    @MainActor
    func testCaptureLandingScreenshots() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
        try signInIfNeeded()

        let tourDone = app.buttons["Anladım"]
        if tourDone.waitForExistence(timeout: 8) { tourDone.tap() }

        XCTAssertTrue(onScreen("customerName").waitForExistence(timeout: 45), "the gallery never loaded")
        // İlk kare boyansın, kontroller sönsün.
        sleep(6)
        capture("feed")

        // Filigran önizlemesi videonun üzerinde gezinen hesap adını gösteriyor (ayar kalıcı: sonunda
        // eski hâline dönüyor).
        let watermarkOn = app.staticTexts["Filigran açık — hesap adı videonun üzerinde gezinecek"]
        onScreen("toggleWatermark").tap()
        var turnedOnHere = true
        if !watermarkOn.waitForExistence(timeout: 3) {
            turnedOnHere = false
            sleep(2)
            onScreen("toggleWatermark").tap()
            _ = watermarkOn.waitForExistence(timeout: 3)
        }
        sleep(5)
        capture("filters")
        if turnedOnHere { onScreen("toggleWatermark").tap() }

        onScreen("actionCaption").tap()
        XCTAssertTrue(app.staticTexts["✨ Instagram Caption"].waitForExistence(timeout: 10), "the caption sheet did not open")
        let copy = app.buttons["caption-copy"]
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND isEnabled == true"),
            object: copy
        )
        _ = XCTWaiter().wait(for: [ready], timeout: 95)
        sleep(1)
        capture("caption")
        app.buttons["caption-close"].tap()
        sleep(1)

        onScreen("settingsButton").tap()
        XCTAssertTrue(app.descendants(matching: .any)["subscriptionStatus"].waitForExistence(timeout: 10), "settings did not open")
        sleep(2)
        capture("settings")
    }

    @MainActor
    private func signInIfNeeded() throws {
        let instagram = app.buttons["loginInstagram"]
        guard instagram.waitForExistence(timeout: 8) else { return }
        let environment = ProcessInfo.processInfo.environment
        guard let user = environment["DMRANDEVU_USER"], let secret = environment["DMRANDEVU_PASS"] else {
            throw XCTSkip("Not signed in and no DMRANDEVU_USER / DMRANDEVU_PASS for the demo login")
        }
        app.descendants(matching: .any)["loginLogo"].press(forDuration: 1.2)
        let username = app.alerts["Demo hesabı"].textFields.firstMatch
        XCTAssertTrue(username.waitForExistence(timeout: 5), "the demo login did not open")
        username.tap()
        username.typeText(user)
        let password = app.alerts["Demo hesabı"].secureTextFields.firstMatch
        password.tap()
        password.typeText(secret)
        app.buttons["demoSubmit"].firstMatch.tap()
        for label in ["Not Now", "Şimdi Değil"] where app.buttons[label].waitForExistence(timeout: 4) {
            app.buttons[label].tap()
            break
        }
    }

    @MainActor
    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// GalleryUITests'teki ile aynı: sayfalayıcı komşu sayfaları da tutuyor, ekrandakini seç.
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
}
