import Foundation

/// What should be changed about a video on its way out of the app.
///
/// All off by default: an untouched video is delivered by handing over the downloaded file, which
/// is far quicker than the decode-and-re-encode any of these needs.
struct ExportOptions: Equatable {
    var blurFaces = false
    var blurPlates = false
    /// Account handle to burn into the picture and how it looks, or nil to leave the video unmarked.
    var watermark: Watermark?
    /// Konuşmayı yazıya döküp bu biçimde videoya bas, ya da nil. Biplenen kelimeler altyazıda yıldızlı.
    var subtitles: SubtitleStyle?
    /// Videonun başında efektle beliren başlık, ya da nil. Video başına; operatör yazıyor.
    var title: VideoTitle?
    /// Videonun konuşmasının nereden alınacağı (sunucu, ElevenLabs Scribe). Altyazı da küfür filtresi
    /// de buna dayanıyor; ikisinden biri istenip bu yoksa dışa aktarma bozuluyor.
    var speech: SpeechSource?
    /// Beep over Turkish swearing, leaving the background sound playing underneath.
    var censorAudio = false
    /// Whether milder insults are beeped too, or only outright profanity.
    var censorInsults = false
    /// 9:16 olmayan videoyu ortalayıp 9:16 bir kareye koy, boşluğu bu dolguyla kapat; ya da nil
    /// (videonun kendi biçimi). Zaten 9:16 olan videoya dokunulmuyor (bkz. ``VerticalFrame``).
    var vertical: VerticalFill?

    var changesNothing: Bool {
        !blurFaces && !blurPlates && watermark == nil && subtitles == nil && title == nil && !censorAudio
            && vertical == nil
    }

    static let none = ExportOptions()
}
