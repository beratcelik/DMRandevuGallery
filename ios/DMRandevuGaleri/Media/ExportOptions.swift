import Foundation

/// What should be changed about a video on its way out of the app.
///
/// All off by default: an untouched video is delivered by handing over the downloaded file, which
/// is far quicker than the decode-and-re-encode any of these needs.
struct ExportOptions: Equatable {
    var blurFaces = false
    var blurPlates = false
    /// Whether the plate pass runs at the quicker, less thorough setting.
    var fastPlates = true
    /// Account handle to burn into the picture and how it looks, or nil to leave the video unmarked.
    var watermark: Watermark?
    /// Konuşmayı yazıya döküp bu biçimde videoya bas, ya da nil. Biplenen kelimeler altyazıda yıldızlı.
    var subtitles: SubtitleStyle?
    /// Videonun konuşmasının nereden alınacağı (sunucu, ElevenLabs Scribe). Altyazı da, otomatik kipteki
    /// küfür filtresi de buna dayanıyor; ikisinden biri istenip bu yoksa dışa aktarma bozuluyor.
    var speech: SpeechSource?
    /// Beep over Turkish swearing, leaving the background sound playing underneath.
    var censorAudio = false
    /// Whether milder insults are beeped too, or only outright profanity.
    var censorInsults = false
    /// Beep only what was marked by hand, without listening to the video at all.
    var censorByHand = false
    /// Stretches the operator marked by hand, beeped whatever the recognizer makes of them.
    var manualWindows: [CensorWindow] = []

    var changesNothing: Bool {
        !blurFaces && !blurPlates && watermark == nil && subtitles == nil && !censorAudio
    }

    static let none = ExportOptions()
}
