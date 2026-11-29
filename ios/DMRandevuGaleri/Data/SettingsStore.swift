import Foundation

/// Kişinin seçimleri (filtreler, filigran, altyazı) ve giriş yapan hesabın adı.
///
/// Sunucu her zaman cheto.ai; giriş ekranında adres sorulmuyor. Yalnızca hata ayıklama yapısında
/// yerel bir deneme sunucusu verilebiliyor: `-debug_server http://127.0.0.1:3111` başlatma
/// argümanı (UI testleri de böyle bağlanıyor).
final class SettingsStore {

    static let defaultBaseURL = "https://cheto.ai"
    static let defaultIGAccount = ""

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // Kaldırılan iki ayarın eski kayıtları (plaka hızı, elle küfür işaretleme ve işaretlerin
        // kendileri, video başına bir `marks_…` kaydı): artık okunmuyor, yer tutmasınlar.
        for key in Key.retired { defaults.removeObject(forKey: key) }
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(Key.retiredMarksPrefix) {
            defaults.removeObject(forKey: key)
        }
    }

    /// Sunucu: cheto.ai, hata ayıklama yapısında `-debug_server` verilmişse o.
    var baseURL: String {
        #if DEBUG
        if let override = defaults.string(forKey: Key.debugServer)?.trimmingCharacters(in: .whitespaces),
           !override.isEmpty {
            var trimmed = override
            while trimmed.hasSuffix("/") { trimmed.removeLast() }
            return trimmed
        }
        #endif
        return Self.defaultBaseURL
    }

    /// Şifreli girişten kalan anahtarlar: elle yazılan sunucu adresi ve kullanıcı adı. Instagram
    /// girişinde ikisi de kullanılmıyor.
    func forgetPasswordLogin() {
        defaults.removeObject(forKey: Key.legacyBaseURL)
        defaults.removeObject(forKey: Key.legacyAdmin)
    }

    /// Giriş yapan Instagram hesabının adı (sunucudan, /me). Filigran ve hesap kuralları okuyor.
    var igUsername: String {
        get { defaults.string(forKey: Key.ig) ?? Self.defaultIGAccount }
        set {
            let handle = newValue.trimmingCharacters(in: .whitespaces)
            defaults.set(handle.hasPrefix("@") ? String(handle.dropFirst()) : handle, forKey: Key.ig)
        }
    }

    /// Blur faces in every exported video. Off by default: it re-encodes, which takes a while.
    var blurFaces: Bool {
        get { defaults.bool(forKey: Key.blurFaces) }
        set { defaults.set(newValue, forKey: Key.blurFaces) }
    }

    /// Blur licence plates in every exported video. Off by default, like the face filter.
    var blurPlates: Bool {
        get { defaults.bool(forKey: Key.blurPlates) }
        set { defaults.set(newValue, forKey: Key.blurPlates) }
    }

    /// Drift the account handle across every exported video, so a repost still shows whose it is.
    var watermark: Bool {
        get { defaults.bool(forKey: Key.watermark) }
        set { defaults.set(newValue, forKey: Key.watermark) }
    }

    /// Filigranın rengi ve yeri (Ayarlar). Hiç seçilmemişse bugünkü gezinen koyu etiket.
    var watermarkStyle: WatermarkStyle {
        get {
            WatermarkStyle(
                look: .from(id: defaults.string(forKey: Key.watermarkLook)),
                placement: .from(id: defaults.string(forKey: Key.watermarkPlacement))
            )
        }
        set {
            defaults.set(newValue.look.rawValue, forKey: Key.watermarkLook)
            defaults.set(newValue.placement.rawValue, forKey: Key.watermarkPlacement)
        }
    }

    /// Konuşmayı yazıya döküp videonun üstünde göster ve dışa aktarılana bas. Kapalı başlıyor: her
    /// açılan videonun sesi yazıya dökülmek üzere sunucuya gidiyor.
    var subtitles: Bool {
        get { defaults.bool(forKey: Key.subtitles) }
        set { defaults.set(newValue, forKey: Key.subtitles) }
    }

    /// Altyazının görünümü (Ayarlar).
    var subtitleStyle: SubtitleStyle {
        get { .from(id: defaults.string(forKey: Key.subtitleStyle)) }
        set { defaults.set(newValue.rawValue, forKey: Key.subtitleStyle) }
    }

    /// Basılacak altyazının biçimi, ya da kapalıysa nil; bkz. ``activeWatermark()`` neden tek yerde.
    /// Başlığın son seçilen biçimi. Başlığın kendisi video başına ve bellekte (GalleryViewModel);
    /// biçim ise bir sonraki başlığa da aynısı gelsin diye saklanıyor.
    var titleStyle: TitleStyle {
        get { .from(id: defaults.string(forKey: Key.titleStyle)) }
        set { defaults.set(newValue.rawValue, forKey: Key.titleStyle) }
    }

    /// Dışa aktarılan her video 9:16 olsun (Ayarlar). Kapalı başlıyor: video kendi biçiminde çıkıyor.
    /// Açıkken 9:16 olmayan video ortalanıp boşluğu ``verticalFill`` ile kapanıyor.
    var exportVertical: Bool {
        get { defaults.bool(forKey: Key.exportVertical) }
        set { defaults.set(newValue, forKey: Key.exportVertical) }
    }

    /// 9:16 dışa aktarmada boşluğun dolgusu: siyah, beyaz ya da videonun bulanık hâli.
    var verticalFill: VerticalFill {
        get { .from(id: defaults.string(forKey: Key.verticalFill)) }
        set { defaults.set(newValue.rawValue, forKey: Key.verticalFill) }
    }

    /// 9:16 dolgusu, ya da seçenek kapalıysa nil.
    func activeVertical() -> VerticalFill? {
        exportVertical ? verticalFill : nil
    }

    func activeSubtitles() -> SubtitleStyle? {
        subtitles ? subtitleStyle : nil
    }

    /// Basılacak filigran, ya da kapalıysa nil. Önizleme de, her dışa aktarma da buradan alıyor.
    ///
    /// NEDEN TEK YERDE: Caption sayfası ExportOptions'ı kendisi kuruyor (ViewModel'i yok). Ayrı ayrı
    /// kurulduğunda biri bir alanı unutuyordu — Android'de elle işaretleme kipi tam böyle düşmüştü.
    func activeWatermark() -> Watermark? {
        watermark && !igUsername.isEmpty ? Watermark(handle: igUsername, style: watermarkStyle) : nil
    }

    /// Akış tanıtımının en son gösterildiği yapı ("1.0+1"); boş ise hiç gösterilmedi.
    ///
    /// BAYRAK DEĞİL YAPI ADI: hareketler değiştiğinde yapı numarası artırılarak tanıtım bir kez
    /// daha gösterilebiliyor. Düz bir Bool olsaydı, değişen bir hareketi öğrenmenin tek yolu
    /// uygulamayı silip yeniden kurmak olurdu.
    var tourShownBuild: String {
        get { defaults.string(forKey: Key.tourBuild) ?? "" }
        set { defaults.set(newValue, forKey: Key.tourBuild) }
    }

    /// "Planla" (API ile paylaşım) düğmesi video sayfasında görünsün mü. Yalnızca paylaşımın açık
    /// olduğu hesapta anlamlı (``PublishAccount``). Android ikizi: `SettingsStore.publishButton`.
    ///
    /// NEDEN VAR: tanıtım videosu çekilirken bu özellik ekranda görünmemeli; o kişiler henüz
    /// kullanamıyor. Kapatmak yalnızca düğmeyi gizliyor — sıra ve sunucudaki zamanlayıcı çalışmaya
    /// devam ediyor, Ayarlar'daki bölüm de yerinde duruyor.
    var publishButton: Bool {
        get { defaults.object(forKey: Key.publishButton) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.publishButton) }
    }

    /// Beep over Turkish swearing in every exported video. Off by default: it needs a quarter of
    /// a gigabyte of models downloaded before it can do anything.
    var censorAudio: Bool {
        get { defaults.bool(forKey: Key.censorAudio) }
        set { defaults.set(newValue, forKey: Key.censorAudio) }
    }

    /// Beep milder insults too, not only outright profanity. Off by default — "manyak" fired on a
    /// clip where nobody swore.
    var censorInsults: Bool {
        get { defaults.bool(forKey: Key.censorInsults) }
        set { defaults.set(newValue, forKey: Key.censorInsults) }
    }

    private enum Key {
        static let debugServer = "debug_server"
        static let legacyBaseURL = "base_url"
        static let legacyAdmin = "admin_username"
        static let ig = "ig_username"
        static let blurFaces = "blur_faces"
        static let blurPlates = "blur_plates"
        static let watermark = "watermark"
        static let watermarkLook = "watermark_look"
        static let watermarkPlacement = "watermark_placement"
        static let subtitles = "subtitles"
        static let subtitleStyle = "subtitle_style"
        static let titleStyle = "title_style"
        static let exportVertical = "export_vertical"
        static let verticalFill = "vertical_fill"
        static let censorAudio = "censor_audio"
        static let censorInsults = "censor_insults"
        /// Plaka hızı ("hızlı"/"titiz") ve elle küfür işaretleme kaldırıldı; kayıtları açılışta siliniyor.
        static let retired = ["fast_plates", "censor_by_hand"]
        static let retiredMarksPrefix = "marks_"
        static let tourBuild = "tour_shown_build"
        static let publishButton = "publish_button"
    }
}
