import Foundation

/// Altyazının görünümü.
///
/// `rawValue` tercihlerde saklanan değer; Android ile iOS aynı dizgeyi yazıyor. DEĞİŞTİRİLMEZ: bir
/// kimliği yeniden adlandırmak, onu seçmiş herkesi sessizce varsayılana döndürür.
enum SubtitleStyle: String, CaseIterable, Sendable {
    /// Altta, siyah konturlu beyaz yazı; iki satıra kadar. Televizyon altyazısı.
    case classic = "klasik"
    /// Altta, yarı saydam koyu bir kutunun içinde beyaz yazı: her zeminde okunuyor.
    case boxed = "kutulu"
    /// Ortanın biraz altında, iri, birkaç kelime birden; söylenen kelime sarı. Reels tarzı.
    case words = "kelime"

    static let `default` = SubtitleStyle.classic

    /// Tanınmayan ya da hiç yazılmamış bir değer varsayılana düşer.
    static func from(id: String?) -> SubtitleStyle {
        id.flatMap(SubtitleStyle.init(rawValue:)) ?? .default
    }
}

/// Ekranda birlikte duran kelimelerin biri; `text` gerekiyorsa zaten maskelenmiş.
struct CueWord: Equatable, Sendable {
    var text: String
    var startUs: Int64
    var endUs: Int64
}

/// Bir arada gösterilen kelimeler: bir satır ya da iki satırlık bir altyazı.
struct SubtitleCue: Equatable, Sendable {
    var startUs: Int64
    var endUs: Int64
    var words: [CueWord]

    var text: String { words.map(\.text).joined(separator: " ") }

    /// `timeUs` anında söylenmekte olan kelime: başlamış olanların sonuncusu.
    func activeWord(at timeUs: Int64) -> Int {
        words.lastIndex { $0.startUs <= timeUs } ?? 0
    }
}

/// Tanınan kelimeleri ekranda duracak altyazılara böler.
///
/// Saf mantık, platformdan bağımsız: hangi kelimenin ne zaman ve hangi kelimelerle birlikte
/// göründüğü burada kararlaştırılıyor, çizim platformun işi. Android ikizi `SubtitleCues.kt`; sayılar
/// aynı.
enum SubtitleCues {

    /// `words` zaman sırasında. `masked` içindeki sıralar yıldızlanıyor (bkz. ``mask(_:)``).
    ///
    /// Bir altyazı şunlardan biri olunca bitiyor: sığacağından uzun oluyor, kelimeler arasında
    /// belirgin bir sessizlik var, cümle bitti, ya da ekranda fazla uzun kaldı. Okunması için biraz
    /// daha tutuluyor, ama bir sonrakinin üstüne binmiyor.
    static func build(_ words: [TimedWord], style: SubtitleStyle, masked: Set<Int> = []) -> [SubtitleCue] {
        let limits = Limits.of(style)
        var groups: [[CueWord]] = []
        var current: [CueWord] = []
        var chars = 0

        for (index, word) in speechOnly(words) {
            // Tanıyıcı konuşmacı değişimini kelimenin başına tireyle işaretliyor ("-Dur dur."); ekranda
            // bir tire bir şey anlatmıyor, yalnızca kirli duruyor.
            var said = Substring(word.text)
            while let first = said.first, "-–—".contains(first) { said.removeFirst() }
            let spoken = said.isEmpty ? word.text : String(said)
            let text = masked.contains(index) ? mask(spoken) : spoken
            let cueWord = CueWord(text: text, startUs: word.startUs, endUs: max(word.endUs, word.startUs))
            if let last = current.last, let first = current.first {
                let tooLong = chars + 1 + text.count > limits.maxChars
                let tooMany = current.count >= limits.maxWords
                let pause = word.startUs - last.endUs > limits.gapUs
                let tooSlow = word.endUs - first.startUs > limits.maxDurationUs
                let sentenceEnded = last.text.last.map(sentenceEnd.contains) ?? false
                if tooLong || tooMany || pause || tooSlow || sentenceEnded {
                    groups.append(current)
                    current = []
                    chars = 0
                }
            }
            chars += (current.isEmpty ? 0 : 1) + text.count
            current.append(cueWord)
        }
        if !current.isEmpty { groups.append(current) }

        return groups.enumerated().compactMap { i, group in
            let start = max(group[0].startUs, 0)
            let nextStart = i + 1 < groups.count ? groups[i + 1][0].startUs : Int64.max
            let wanted = max(group[group.count - 1].endUs + holdUs, start + minCueUs)
            let cue = SubtitleCue(startUs: start, endUs: min(wanted, nextStart), words: group)
            return cue.endUs > cue.startUs ? cue : nil
        }
    }

    /// Altyazının ekrana yazılacak hâli: uzunsa iki dengeli satıra bölünmüş.
    ///
    /// NEDEN BURADA, ÇİZİCİDE DEĞİL: çizicinin kendi satır kaydırması satırı doldurup kalanı alta
    /// atıyor — "Sürücü yayaya çarpmak üzereydi ama / son" gibi tek kelimelik bir ikinci satır
    /// kalıyordu. Burada satırlar harf sayısı olarak eşitleniyor, ve iki platform aynı yerden
    /// bölüyor. Kelimelerin arasındaki ayırıcı ya boşluk ya satır sonu; ikisi de tek karakter, yani
    /// kelimelerin metindeki yeri ``SubtitleCue/text`` ile aynı kalıyor.
    static func displayText(_ cue: SubtitleCue, style: SubtitleStyle) -> String {
        let text = cue.text
        guard text.count > Limits.of(style).lineChars, cue.words.count >= 2 else { return text }
        var best = 1
        var bestDiff = Int.max
        var before = 0
        for split in 1..<cue.words.count {
            before += cue.words[split - 1].text.count + (split > 1 ? 1 : 0)
            let after = text.count - before - 1
            let diff = abs(before - after)
            if diff < bestDiff {
                bestDiff = diff
                best = split
            }
        }
        return cue.words[..<best].map(\.text).joined(separator: " ") + "\n"
            + cue.words[best...].map(\.text).joined(separator: " ")
    }

    /// `timeUs` anında ekranda olan altyazı, ya da yoksa nil. `cues` ``build(_:style:masked:)``'in
    /// döndürdüğü sırada.
    static func at(_ cues: [SubtitleCue], timeUs: Int64) -> Int? {
        var low = 0
        var high = cues.count - 1
        while low <= high {
            let mid = (low + high) / 2
            if timeUs < cues[mid].startUs {
                high = mid - 1
            } else if timeUs >= cues[mid].endUs {
                low = mid + 1
            } else {
                return mid
            }
        }
        return nil
    }

    /// Biplenen bir kelimenin altyazıdaki hâli: ilk harf kalıyor, gerisi yıldız, noktalama yerinde.
    ///
    /// NEDEN İLK HARF: sesi biplenmiş bir kelimenin altyazıda açıkça yazılması bipi boşa çıkarır;
    /// tamamen silmek ise cümleyi anlamsız bırakır. "s********" hem söylendiğini hem söylenmediğini
    /// gösteriyor — televizyonun yaptığı da bu.
    static func mask(_ word: String) -> String {
        guard let first = word.firstIndex(where: { $0.isLetter || $0.isNumber }) else { return word }
        return String(word.indices.map { i in
            i > first && (word[i].isLetter || word[i].isNumber) ? "*" : word[i]
        })
    }

    /// Altyazıda yıldızlanacak kelimeler: zamanı biplenen bir aralığa değenler ve sözlüğün küfür
    /// dediği her kelime (`flagged`).
    ///
    /// İKİSİ BİRDEN: bip aralığı küfür filtresinin kendi tanımasından geliyor, altyazının kelime
    /// zamanları ise cümle içinde paylaştırılmış; ikisi birkaç yüz milisaniye kayabiliyor. Sözlük
    /// metne bakıyor. Fazladan bir yıldız, ekranda açıkça yazılmış bir küfürden iyidir.
    static func maskedIndices(_ words: [TimedWord], beeped: [CensorWindow], flagged: Set<Int>) -> Set<Int> {
        var masked = flagged
        for (i, word) in words.enumerated()
        where beeped.contains(where: { $0.startUs < word.endUs && word.startUs < $0.endUs }) {
            masked.insert(i)
        }
        return masked
    }

    /// Konuşma olmayanlar atılmış kelimeler, özgün sıralarıyla.
    ///
    /// whisper sessizliği ve müziği köşeli ya da normal parantez içinde yazıyor ("[MÜZİK ÇALIYOR]",
    /// "(alkış)"). Bir de Türkçede iyi bilinen bir uydurması var: hiç konuşma olmayan yere
    /// "Altyazı M.K." yazıyor — eğitildiği altyazı dosyalarının imzası. İkisi de videoya basılırsa
    /// operatörün değil tanıyıcının sesi olur.
    static func speechOnly(_ words: [TimedWord]) -> [(index: Int, word: TimedWord)] {
        var kept: [(index: Int, word: TimedWord)] = []
        var depth = 0
        var i = 0
        while i < words.count {
            let text = words[i].text.trimmingCharacters(in: .whitespaces)
            let opens = text.hasPrefix("[") || text.hasPrefix("(")
            let closes = text.hasSuffix("]") || text.hasSuffix(")")
            if depth > 0 || opens {
                depth = closes ? 0 : 1
            } else if text.isEmpty || !text.contains(where: { $0.isLetter || $0.isNumber }) {
                // yalnızca noktalama ya da "♪"
            } else if isSignature(words, i) {
                i += 1 // "M.K." de atlanıyor
            } else {
                kept.append((i, words[i]))
            }
            i += 1
        }
        return kept
    }

    private static func isSignature(_ words: [TimedWord], _ i: Int) -> Bool {
        var here = words[i].text.trimmingCharacters(in: .whitespaces)
        while let last = here.last, last == ":" || last == "." { here.removeLast() }
        // Dile bağlı olmayan küçük harf: Türkçe yerelde "I" noktasız "ı" oluyor (bkz. IhbarAccount).
        let lowered = here.lowercased(with: Locale(identifier: "en_US_POSIX"))
        guard lowered == "altyazı" || lowered == "altyazi", i + 1 < words.count else { return false }
        return words[i + 1].text.trimmingCharacters(in: .whitespaces)
            .lowercased(with: Locale(identifier: "en_US_POSIX")).hasPrefix("m.k")
    }

    private static let sentenceEnd: Set<Character> = [".", "?", "!", "…"]

    /// Okunsun diye son kelimeden sonra tutulan süre.
    static let holdUs: Int64 = 400_000

    /// Bir altyazının ekranda kalacağı en kısa süre (bir sonrakine yer kalırsa).
    static let minCueUs: Int64 = 800_000

    private struct Limits {
        var maxChars: Int
        var maxWords: Int
        var gapUs: Int64
        var maxDurationUs: Int64
        /// Bundan uzun bir altyazı iki satıra bölünüyor.
        var lineChars: Int

        static func of(_ style: SubtitleStyle) -> Limits {
            switch style {
            // İki kısa satır: dikey videoda bu yazı boyunda bir satıra ~24 harf rahat sığıyor.
            case .classic, .boxed:
                Limits(maxChars: 42, maxWords: .max, gapUs: 700_000, maxDurationUs: 4_000_000, lineChars: 24)
            // Reels tarzı: birkaç kelime, tek satır, hızlı değişiyor. 18 harf iri ve kalın yazıyla
            // genişliğin ancak sığdığı yer.
            case .words:
                Limits(maxChars: 18, maxWords: 3, gapUs: 500_000, maxDurationUs: 2_500_000, lineChars: 18)
            }
        }
    }
}

/// Altyazının karedeki yeri ve boyu: önizleme ile dışa aktarma aynı sayıları buradan alıyor.
///
/// Konum karenin merkezinden ölçülüyor, yarım kare biriminde, y YUKARI (bkz. ``WatermarkLayout``).
enum SubtitleLayout {

    /// Yazı boyu (piksel): karenin kısa kenarına oranla, ki yatay videoda da aynı büyüklükte dursun.
    static func textPixels(_ style: SubtitleStyle, frameWidth: Double, frameHeight: Double) -> Double {
        min(frameWidth, frameHeight) * (style == .words ? wordsText : text)
    }

    /// Satırların sarılacağı genişlik: kenarlarda oynatıcıların ve kırpmaların yediği pay kalıyor.
    static func maxTextWidth(frameWidth: Double) -> Double { frameWidth * textWidth }

    /// Altyazı bloğunun merkezi (y, yarım kare birimi). `blockHeight` blok yüksekliğinin kare
    /// yüksekliğine oranı.
    ///
    /// NEDEN ALTTA AMA EN ALTTA DEĞİL: Reels karenin alt kısmını hesap adı, açıklama ve ses satırıyla
    /// kaplıyor; altyazı oraya düşerse okunmuyor. Klasik ve kutulu, alt kenarı karenin altından
    /// ``bottomInset`` kadar yukarıda duruyor; iri "kelime kelime" biraz daha yukarıda, ortanın altında.
    static func centreY(_ style: SubtitleStyle, blockHeight: Double) -> Double {
        let y = style == .words ? wordsCentre : -(1 - 2 * bottomInset) + blockHeight
        return min(max(y, -(1 - blockHeight)), 1 - blockHeight)
    }

    private static let text = 0.058
    private static let wordsText = 0.08
    private static let textWidth = 0.86

    /// Klasik ve kutulu altyazının alt kenarı, kare yüksekliğinin bu payı kadar yukarıda.
    static let bottomInset = 0.25

    /// "Kelime kelime"nin merkezi: karenin üstünden yaklaşık %62 aşağıda.
    static let wordsCentre = -0.24
}
