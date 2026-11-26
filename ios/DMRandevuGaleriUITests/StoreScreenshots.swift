import XCTest

/// App Store ve Google Play görsellerinin uygulama ekranları, demo hesabının ilk takipçisinin iki
/// videosu üzerinde: akış, oynarken altyazı, yapay zekâ açıklaması, filigran önizlemesi, Ayarlar.
/// Yazılan açıklama da metin eki olarak kaydediliyor (gallery.cheto.ai onu harf harf yazıyor).
///
/// NEDEN DEMO HESABI: görüntüler mağazada ve halka açık sayfada duruyor. Demo hesabının videoları
/// stok çekim (`galleryDemo.js`). `store/` içindeki görseller 2026-11-26'da "deniz.vapurda" (vapur +
/// Galata Köprüsü) akışın başındayken çekildi; demo akışı artık bir dashcam videosuyla açılıyor
/// (açıklama yazıcısı trafik haberi yazıyor), aynı kareler için Deniz'i bir seferliğine öne almak
/// gerekiyor (`galleryDemo.seed()` öncesi `ago`'su küçültülerek).
///
/// NEDEN YALNIZCA BİR KEZ VE AYNI TAKİPÇİDE KAYDIRIYOR: başka müşteriye geçmek bir öncekini
/// sunucudan siliyor. Test yalnızca "1/2"den "2/2"ye, aynı takipçinin ikinci videosuna geçiyor;
/// sayfa "1/2" değilse ya da kaydırmadan sonra takipçi değişmişse kaydırmadan duruyor.
///
/// Demo girişi `DMRANDEVU_USER` / `DMRANDEVU_PASS` ile (xcodebuild'e `TEST_RUNNER_` önekiyle);
/// şifre dosyaya yazılmıyor. Ekler: `xcrun xcresulttool export attachments`.
final class StoreScreenshots: XCTestCase {

    private var app: XCUIApplication!

    @MainActor
    func testCaptureStoreScreenshots() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
        try signInIfNeeded()

        let tourDone = app.buttons["Anladım"]
        if tourDone.waitForExistence(timeout: 8) { tourDone.tap() }
        XCTAssertTrue(onScreen("customerName").waitForExistence(timeout: 45), "the gallery never loaded")
        let firstSender = onScreen("customerName").label
        guard onScreen("videoPosition").exists, onScreen("videoPosition").label == "1/2" else {
            throw XCTSkip("The first page is not the first of a two-video follower (\(firstSender)); not swiping")
        }
        sleep(6)
        capture("01-feed")

        // Oynarken altyazı: konuşma sunucudan gelene kadar "hazırlanıyor" yazıyor. Yeni kurulumda
        // altyazı kapalı; sonunda yeniden kapatılıyor.
        onScreen("toggleSubtitles").tap()
        let status = app.descendants(matching: .any)["subtitleStatus"]
        _ = status.waitForExistence(timeout: 5)
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: status)
        _ = XCTWaiter().wait(for: [gone], timeout: 90)
        for i in 0..<5 {
            sleep(1)
            capture("02-subtitles-\(i)")
        }

        onScreen("actionCaption").tap()
        XCTAssertTrue(app.staticTexts["✨ Instagram Caption"].waitForExistence(timeout: 10), "the caption sheet did not open")
        let copy = app.buttons["caption-copy"]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND isEnabled == true"), object: copy)
        _ = XCTWaiter().wait(for: [ready], timeout: 95)
        sleep(1)
        capture("03-caption")
        let texts = app.staticTexts.allElementsBoundByIndex.map(\.label)
        if let caption = texts.max(by: { $0.count < $1.count }), caption.count > 40 {
            let note = XCTAttachment(string: caption)
            note.name = "caption-text"
            note.lifetime = .keepAlways
            add(note)
        }
        app.buttons["caption-close"].tap()
        sleep(1)
        onScreen("toggleSubtitles").tap()

        // Aynı takipçinin ikinci videosu: Galata Köprüsü, filigran önizlemesiyle.
        app.swipeUp()
        sleep(3)
        guard onScreen("customerName").label == firstSender else {
            app.swipeDown()
            XCTFail("Swiping left \(firstSender); went back at once")
            return
        }
        XCTAssertEqual(onScreen("videoPosition").label, "2/2")
        let watermarkOn = app.staticTexts["Filigran açık — hesap adı videonun üzerinde gezinecek"]
        onScreen("toggleWatermark").tap()
        var turnedOnHere = true
        if !watermarkOn.waitForExistence(timeout: 3) {
            turnedOnHere = false
            sleep(2)
            onScreen("toggleWatermark").tap()
            _ = watermarkOn.waitForExistence(timeout: 3)
        }
        sleep(6)
        capture("04-watermark")
        if turnedOnHere { onScreen("toggleWatermark").tap() }

        onScreen("settingsButton").tap()
        XCTAssertTrue(app.descendants(matching: .any)["subscriptionStatus"].waitForExistence(timeout: 10), "settings did not open")
        sleep(2)
        capture("05-settings")
    }

    /// Yalnızca ilk sayfanın açıklaması, hiç kaydırmadan. Açıklama yazıcısı trafik haberi yazıyor
    /// (sunucudaki `traffic-violation-caption.txt`): demo hesabının ilk takipçisi bir dashcam
    /// videosu gönderen "mert.surucu"; vapur videosunda haklı olarak yazmayı reddediyor.
    @MainActor
    func testCaptureCaption() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
        try signInIfNeeded()
        let tourDone = app.buttons["Anladım"]
        if tourDone.waitForExistence(timeout: 8) { tourDone.tap() }
        XCTAssertTrue(onScreen("customerName").waitForExistence(timeout: 45), "the gallery never loaded")
        sleep(4)
        onScreen("actionCaption").tap()
        XCTAssertTrue(app.staticTexts["✨ Instagram Caption"].waitForExistence(timeout: 10), "the caption sheet did not open")
        let copy = app.buttons["caption-copy"]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND isEnabled == true"), object: copy)
        _ = XCTWaiter().wait(for: [ready], timeout: 95)
        sleep(1)
        capture("03-caption")
        let texts = app.staticTexts.allElementsBoundByIndex.map(\.label)
        if let caption = texts.max(by: { $0.count < $1.count }), caption.count > 40 {
            let note = XCTAttachment(string: caption)
            note.name = "caption-text"
            note.lifetime = .keepAlways
            add(note)
        }
        app.buttons["caption-close"].tap()
    }

    /// Akışın ilk sayfası, hiç kaydırmadan: gallery.cheto.ai'nin "Üç kanal. Tek akış." bölümündeki
    /// kareler, uygulama ekranda nasılsa öyle (ad, kanal, filtre rayı, alt çubuk). Her kare için demo
    /// akışı sunucuda o takipçiyle açılacak biçimde yeniden yazılıyor ve test bir kez daha koşuyor.
    @MainActor
    func testCaptureFirstPage() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
        try signInIfNeeded()
        let tourDone = app.buttons["Anladım"]
        if tourDone.waitForExistence(timeout: 8) { tourDone.tap() }
        XCTAssertTrue(onScreen("customerName").waitForExistence(timeout: 45), "the gallery never loaded")
        sleep(4)
        capture("first-" + onScreen("customerName").label)
    }

    /// Sayfanın en üstündeki telefon için: ilk videoda altyazı ve filigran açık, video oynuyor. Ekran
    /// dışarıdan `xcrun simctl io … recordVideo` ile kaydediliyor; test yalnızca açıp bekliyor ve
    /// sonunda ikisini de eski hâline getiriyor. Kaydırmıyor.
    @MainActor
    func testHeroPlayback() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
        try signInIfNeeded()
        let tourDone = app.buttons["Anladım"]
        if tourDone.waitForExistence(timeout: 8) { tourDone.tap() }
        XCTAssertTrue(onScreen("customerName").waitForExistence(timeout: 45), "the gallery never loaded")
        sleep(2)
        onScreen("toggleSubtitles").tap()
        let watermarkOn = app.staticTexts["Filigran açık — hesap adı videonun üzerinde gezinecek"]
        sleep(3)
        onScreen("toggleWatermark").tap()
        var turnedOnHere = true
        if !watermarkOn.waitForExistence(timeout: 3) {
            turnedOnHere = false
            sleep(2)
            onScreen("toggleWatermark").tap()
        }
        let status = app.descendants(matching: .any)["subtitleStatus"]
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: status)
        _ = XCTWaiter().wait(for: [gone], timeout: 90)
        sleep(20)
        onScreen("toggleSubtitles").tap()
        if turnedOnHere { onScreen("toggleWatermark").tap() }
    }

    /// gallery.cheto.ai'nin oynayan akışları için bir takipçinin ilk sayfası, ekran dışarıdan
    /// kaydedilirken: önce ~9 sn dokunulmadan (Üç kanal akışı), sonra altyazı ve filigran açık (en
    /// üstteki telefon). Küfür filtresi açılmıyor: açıkken oynatma denetimleri ve "küfrü işaretle"
    /// çubuğu ekranda kalıyor. Sonunda hepsi eski hâline dönüyor. Kaydırmıyor; her takipçi için akış
    /// sunucuda yeniden yazılıyor.
    @MainActor
    func testRecordFirstPage() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
        try signInIfNeeded()
        let tourDone = app.buttons["Anladım"]
        if tourDone.waitForExistence(timeout: 8) { tourDone.tap() }
        XCTAssertTrue(onScreen("customerName").waitForExistence(timeout: 45), "the gallery never loaded")
        sleep(9)
        onScreen("toggleSubtitles").tap()
        sleep(3)
        let watermarkOn = app.staticTexts["Filigran açık — hesap adı videonun üzerinde gezinecek"]
        onScreen("toggleWatermark").tap()
        var turnedOnHere = true
        if !watermarkOn.waitForExistence(timeout: 3) {
            turnedOnHere = false
            sleep(2)
            onScreen("toggleWatermark").tap()
        }
        let status = app.descendants(matching: .any)["subtitleStatus"]
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: status)
        _ = XCTWaiter().wait(for: [gone], timeout: 90)
        sleep(14)
        onScreen("toggleSubtitles").tap()
        if turnedOnHere { onScreen("toggleWatermark").tap() }
        sleep(1)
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
