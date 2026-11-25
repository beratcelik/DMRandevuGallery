import Foundation

/// Remembers everything needed to log back in except the password.
final class SettingsStore {

    static let defaultBaseURL = "https://cheto.ai"
    // BOŞ: her kişi kendi hesabını yazıyor. Eskiden "trafik_cezasi" geliyordu ve başka hesabın
    // kullanıcısı, yanlış hesabı fark etmeden "hesap bulunamadı" ile karşılaşıyordu.
    static let defaultIGAccount = ""

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // UserDefaults answers `false` for an absent Bool, which happens to be the wanted
        // default for all three filters — but not for the plate speed, which starts on.
        defaults.register(defaults: [Key.fastPlates: true])
    }

    var baseURL: String {
        get { defaults.string(forKey: Key.baseURL) ?? Self.defaultBaseURL }
        set {
            var trimmed = newValue
            while trimmed.hasSuffix("/") { trimmed.removeLast() }
            defaults.set(trimmed, forKey: Key.baseURL)
        }
    }

    var adminUsername: String {
        get { defaults.string(forKey: Key.admin) ?? "" }
        set { defaults.set(newValue.trimmingCharacters(in: .whitespaces), forKey: Key.admin) }
    }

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

    /// Run the plate detector at the smaller input size: quicker, and it finds fewer of the
    /// smaller plates. On by default while the trade is being lived with.
    var fastPlates: Bool {
        get { defaults.bool(forKey: Key.fastPlates) }
        set { defaults.set(newValue, forKey: Key.fastPlates) }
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

    /// Whether the censor listens to the video or only beeps what was marked by hand.
    ///
    /// Automatic on a clip the recognizer manages; by hand on the ones it does not, where running
    /// it costs minutes to be told what the operator has already said.
    var censorByHand: Bool {
        get { defaults.bool(forKey: Key.censorByHand) }
        set { defaults.set(newValue, forKey: Key.censorByHand) }
    }

    /// Beep milder insults too, not only outright profanity. Off by default — "manyak" fired on a
    /// clip where nobody swore.
    var censorInsults: Bool {
        get { defaults.bool(forKey: Key.censorInsults) }
        set { defaults.set(newValue, forKey: Key.censorInsults) }
    }

    private enum Key {
        static let baseURL = "base_url"
        static let admin = "admin_username"
        static let ig = "ig_username"
        static let blurFaces = "blur_faces"
        static let blurPlates = "blur_plates"
        static let fastPlates = "fast_plates"
        static let watermark = "watermark"
        static let watermarkLook = "watermark_look"
        static let watermarkPlacement = "watermark_placement"
        static let subtitles = "subtitles"
        static let subtitleStyle = "subtitle_style"
        static let censorAudio = "censor_audio"
        static let censorInsults = "censor_insults"
        static let censorByHand = "censor_by_hand"
        static let tourBuild = "tour_shown_build"
        static let publishButton = "publish_button"
    }
}
