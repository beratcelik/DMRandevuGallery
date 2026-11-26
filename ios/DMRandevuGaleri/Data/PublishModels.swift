import Foundation

// API ile paylaşımın ("Planla") sunucudaki hâli: sahibin seçtiği pencere, sıra ve paylaşımın şu an
// çalışıp çalışmadığı. Sunucu: DMRandevu `routes/galleryPublishRoutes.js`. Android ikizi:
// `data/PublishModels.kt`.

/// Hangi günler ve hangi saatler arasında.
///
/// Günler ISO: 1 = Pazartesi … 7 = Pazar. Saatler Türkiye saatiyle; `endHour` dahil değil (9–21,
/// 20:59'a kadar). Kuralların asıl sahibi sunucu; yanlış bir pencereyi Türkçe bir cümleyle
/// reddediyor ve o cümle ekranda olduğu gibi gösteriliyor.
///
/// İKİ PAYLAŞIM ARASI YOK: sıradakiler pencere açıkken art arda paylaşılıyor. Sunucu eski
/// uygulamalar için `intervalMinutes`'i göndermeye devam ediyor; burada okunmuyor da gönderilmiyor da.
struct PublishWindow: Codable, Equatable {
    var days: [Int] = [1, 2, 3, 4, 5, 6, 7]
    var startHour: Int = 9
    var endHour: Int = 21

    enum CodingKeys: String, CodingKey { case days, startHour, endHour }

    init(days: [Int] = [1, 2, 3, 4, 5, 6, 7], startHour: Int = 9, endHour: Int = 21) {
        self.days = days
        self.startHour = startHour
        self.endHour = endHour
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        days = try c.decodeIfPresent([Int].self, forKey: .days) ?? [1, 2, 3, 4, 5, 6, 7]
        startHour = try c.decodeIfPresent(Int.self, forKey: .startHour) ?? 9
        endHour = try c.decodeIfPresent(Int.self, forKey: .endHour) ?? 21
    }
}

struct PublishItem: Decodable, Identifiable, Equatable {
    var id: String
    /// "queued", "publishing", "published" ya da "failed".
    var status: String
    var caption: String = ""
    var createdAt: String?
    /// Sıradakiler için tahmini paylaşım anı; asıl kararı sunucunun zamanlayıcısı veriyor.
    var scheduledAt: String?
    var publishedAt: String?
    var permalink: String?
    /// Başarısızın sebebi ya da sıradakinin son yeniden deneme sebebi (Türkçe, sunucudan).
    var error: String?

    /// Açıklaması hâlâ değiştirilebilir mi: yalnızca sırada beklerken. Paylaşım başlayınca açıklama
    /// Instagram'a gitmiş oluyor.
    var captionEditable: Bool { isQueued }

    var isQueued: Bool { status == "queued" }
    var isPublishing: Bool { status == "publishing" }
    var isPublished: Bool { status == "published" }
    var isFailed: Bool { status == "failed" }

    enum CodingKeys: String, CodingKey {
        case id, status, caption, createdAt, scheduledAt, publishedAt, permalink, error
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        status = try c.decode(String.self, forKey: .status)
        caption = try c.decodeIfPresent(String.self, forKey: .caption) ?? ""
        createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt)
        scheduledAt = try c.decodeIfPresent(String.self, forKey: .scheduledAt)
        publishedAt = try c.decodeIfPresent(String.self, forKey: .publishedAt)
        permalink = try c.decodeIfPresent(String.self, forKey: .permalink)
        error = try c.decodeIfPresent(String.self, forKey: .error)
    }
}

struct PublishState: Decodable, Equatable {
    var enabled: Bool
    var window: PublishWindow
    /// Instagram'a şu an yayın yapılabiliyor mu. Yapılamıyorsa `problem` nedenini söylüyor
    /// (çoğunlukla: hesabın anahtarında içerik yayınlama izni yok). Sıraya eklemek yine mümkün;
    /// sorun giderilince sıra kendiliğinden ilerliyor.
    var canPublish: Bool
    var problem: String?
    /// Paylaşılan, sonra sıradakiler (sırayla), sonra son başarısız olanlar. Paylaşılmış olanlar
    /// listede yok: sıra uzadıkça ekranı dolduruyorlardı ve Instagram'da zaten görünüyorlar.
    var items: [PublishItem]

    enum CodingKeys: String, CodingKey { case enabled, window, canPublish, problem, items }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        window = try c.decodeIfPresent(PublishWindow.self, forKey: .window) ?? PublishWindow()
        canPublish = try c.decodeIfPresent(Bool.self, forKey: .canPublish) ?? false
        problem = try c.decodeIfPresent(String.self, forKey: .problem)
        // Sunucu artık paylaşılanları göndermiyor; eski bir sunucu gönderse de burada eleniyor.
        items = (try c.decodeIfPresent([PublishItem].self, forKey: .items) ?? []).filter { !$0.isPublished }
    }
}

struct PublishUpload: Decodable {
    var uploadId: String
}

struct PublishEnqueued: Decodable {
    var id: String
    /// Sıradaki yeri, 1'den.
    var position: Int
    var scheduledAt: String?
    var state: PublishState
}

/// Sunucu bu hesapta API paylaşımını açmıyor (403 not_enabled) ya da bu yolu hiç tanımıyor (404).
struct PublishDisabledError: Error {}

/// Sunucu isteği reddetti; `serverMessage` Türkçe, doğrudan ekranda gösterilebilir.
struct PublishFailedError: Error {
    var status: Int
    var serverMessage: String?
}
