import Foundation

/// Every piece of text the operator sees. The app ships in Turkish only, exactly as the Android
/// build does, so these sit here rather than in a string catalogue that would have one language
/// in it.
enum Strings {

    static let appName = "Cheto Gallery"

    // MARK: - Giriş (yalnızca Instagram; demo girişi logoya uzun basınca)

    static let loginTitle = "Cheto Gallery"
    static let loginTagline = "Instagram, WhatsApp ve Messenger'a gelen videolar tek ekranda."
    static let loginInstagram = "Instagram ile giriş yap"
    static let loginInstagramHint =
        "Videoların geldiği Instagram işletme ya da içerik üreticisi hesabıyla gir. WhatsApp ve Messenger'ı girdikten sonra Ayarlar'dan bağlarsın."
    static let loginTermsNotice =
        "Giriş yaparak Kullanım Koşulları'nı ve Gizlilik Politikası'nı kabul etmiş olursun."
    static let loginErrorNetwork = "Sunucuya ulaşılamadı. İnternet bağlantını kontrol edip tekrar dene."
    static let loginErrorClosed = "Instagram ile giriş şu an kapalı. Biraz sonra tekrar dene."
    static let loginErrorExpired = "Giriş yarım kaldı ya da süresi doldu. Tekrar dene."
    static let loginErrorBadLogin = "Kullanıcı adı ya da şifre yanlış."
    static let loginErrorNoInstagram = "Bu hesaba bağlı bir Instagram hesabı yok."
    static let loginDemoTitle = "Demo hesabı"
    static let loginUsername = "Kullanıcı adı"
    static let loginPassword = "Şifre"
    static let loginSubmit = "Giriş yap"
    static let checkingSession = "Oturum kontrol ediliyor…"
    static let unreachableTitle = "Sunucuya ulaşılamadı"
    static let unreachableBody = "İnternet bağlantını kontrol edip tekrar dene. Oturumun açık kalıyor."
    static let retry = "Tekrar dene"
    static let termsOfUse = "Kullanım koşulları"

    // MARK: - Ödeme ekranı (abonelik Instagram hesabına bağlı; Android'de alınan burada da geçerli)

    static let paywallTitle = "Bütün videolar tek ekranda"
    static func paywallSignedInAs(_ handle: String) -> String { "@\(handle) olarak giriş yaptın" }
    static let paywallLapsed = "Aboneliğin sona erdi. Videoları görmeye devam etmek için yenile."
    static let paywallFeatureChannels = "Instagram, WhatsApp ve Messenger'a gelen videolar tek akışta"
    static let paywallFeatureFilters = "Yüz ve plaka bulanıklaştırma, küfürlere bip"
    static let paywallFeatureShare = "Altyazı, filigran ve Instagram'a tek dokunuşla paylaşım"
    static func paywallPriceTrial(_ trial: String, _ price: String, _ unit: String) -> String {
        "\(trial) ücretsiz, sonra \(price) / \(unit)"
    }
    static func paywallPrice(_ price: String, _ unit: String) -> String { "\(price) / \(unit)" }
    static let planChooseTitle = "Planını seç"
    static let planNameIg = "Instagram"
    static let planNameChannels = "Tüm kanallar"
    static let planNamePro = "Cheto Profesyonel"
    static let planIgF1 = "Instagram DM'lerine gelen videolar"
    static let planIgF2 = "Ayda 100 video"
    static let planChannelsF1 = "Instagram, WhatsApp ve Messenger videoları"
    static let planChannelsF2 = "Sınırsız video"
    static let planCommonFilters = "Yüz ve plaka bulanıklaştırma, altyazı, filigran, küfür bipi"
    static let planProF1 = "Tüm kanallar planındaki her şey"
    static let planProF2 = "Cheto asistanı: DM'lere 7/24 yanıt, randevu"
    static let planProF3 = "Cheto Profesyonel üyeliği; web'deki üyelikle aynı"
    static let planCurrent = "Mevcut plan"
    static let planChange = "Planı değiştir"
    static let planUpgrade = "Planı yükselt"
    static let planOtherStoreGoogle = "Aboneliğin Google Play'de. Planını Android telefondan değiştirebilirsin."
    static let planFromWeb = "Cheto üyeliğinle Cheto Profesyonel planın açık; burada ayrıca abone olman gerekmiyor."
    static let planFromWebPlan = "Planın web'den alındı; burada ayrıca abone olman gerekmiyor."
    static let planWebTrial = "Ücretsiz denemen sürüyor; burada ayrıca abone olman gerekmiyor."
    static let planManaged = "Bu hesap yönetilen bir hesap; bütün planlar açık."
    static let quotaReachedTitle = "Bu ayın video hakkı doldu"
    static func quotaReachedBody(_ limit: Int) -> String {
        "Instagram planı ayda \(limit) video gösterir. Sınırsız video ve WhatsApp, Messenger için Tüm kanallar planına geç."
    }
    static let planMonthly = "Aylık"
    static let planYearly = "Yıllık"
    static func planSavings(_ percent: Int) -> String { "%\(percent) indirim" }
    static func planPerMonth(_ price: String) -> String { "ayda \(price)" }
    static let paywallStartTrial = "Ücretsiz denemeyi başlat"
    static let paywallSubscribe = "Abone ol"
    static let paywallRestore = "Satın alımları geri yükle"
    static let paywallRenewalNotice =
        "Abonelik iptal edilmedikçe her dönemin sonunda otomatik yenilenir ve ücret Apple kimliğinden alınır. Deneme süresi bitmeden en az 24 saat önce iptal edersen ücret alınmaz. Ayarlar > Apple Kimliği > Abonelikler bölümünden istediğin zaman iptal edebilirsin. Abonelik Instagram hesabına bağlıdır; aynı hesapla Android'de de geçerlidir."
    static let paywallLoading = "Abonelik bilgisi yükleniyor…"
    static let paywallUnavailable = "Abonelik bilgisi yüklenemedi. Biraz sonra tekrar dene."
    static let paywallSwitchAccount = "Başka hesapla gir"
    static let paywallPending = "Ödeme onay bekliyor. Onaylanınca abonelik kendiliğinden açılır."
    static let paywallFailed = "Satın alma tamamlanamadı."
    static let paywallVerifyFailed =
        "Ödeme alındı ama henüz doğrulanamadı. Birazdan \"Satın alımları geri yükle\"ye bas."
    static let paywallNothingToRestore = "Bu Apple kimliğinde Cheto Gallery aboneliği bulunamadı."
    static let paywallStoreUnavailable = "App Store'a ulaşılamadı."
    static func periodLength(_ count: Int, _ unit: String) -> String { "\(count) \(unit)" }
    static let periodDay = "gün"
    static let periodWeek = "hafta"
    static let periodMonth = "ay"
    static let periodYear = "yıl"

    // MARK: - Gallery

    static let emptyGallery = "Videolu konuşma bulunamadı"
    static let allSeen = "Hepsini gördün"
    /// Sunucu silmedi: müşteri, liste yüklendikten sonra yeniden yazdı. Akışın sonunda yeni
    /// videolarıyla geri geliyor.
    static func deleteRefusedNewMessage(_ name: String) -> String { "\(name) yeni mesaj gönderdi — silinmedi" }
    static let endOfFeed = "Son müşteriye ulaşıldı"
    static let videoExpired = "Video süresi doldu"
    static let videoFailed = "Video yüklenemedi"
    static let videoRetry = "Tekrar dene"
    static let videoRefreshFailed =
        "Yeni bağlantı alınamadı — video sunucuda da yok olabilir"

    // MARK: - Actions

    static let download = "İndir"
    static let downloading = "İndiriliyor…"
    static let downloadDone = "Galeriye kaydedildi"
    static let downloadFailed = "İndirme başarısız"
    static let caption = "Caption"
    static let story = "Hikaye"
    static let reels = "Reels"
    static let instagramMissing = "Instagram yüklü değil"
    static let reelsReady = "Video galeriye kaydedildi, caption kopyalandı — Reels'te videoyu seçip caption'ı yapıştırın"
    static let reelsComposerReady = "Reels açılıyor — caption panoda, yapıştırmanız yeterli"
    static let reelsComposerNoCaption = "Reels açılıyor — caption üretilemedi"
    static let reelsReadyNoCaption = "Video galeriye kaydedildi — caption üretilemedi, Reels'te videoyu seçin"
    static let photosDenied = "Fotoğraflar erişimi yok — Ayarlar'dan izin verin"

    // MARK: - Filters

    static let faceBlurToggle = "Yüz filtresi"
    // Açma/kapama bildirimleri yalnızca durumu söylüyor; ne yaptıkları tanıtımda ve Ayarlar'da.
    static let faceBlurOn = "Yüz filtresi açık"
    static let faceBlurOff = "Yüz filtresi kapalı"
    static let plateBlurToggle = "Plaka filtresi"
    static let plateBlurOn = "Plaka filtresi açık"
    static let plateBlurOff = "Plaka filtresi kapalı"
    static let watermarkToggle = "Filigran"
    static let watermarkOn = "Filigran açık"
    static let watermarkOff = "Filigran kapalı"
    static let subtitlesToggle = "Altyazı"
    static let subtitlesOn = "Altyazı açık"
    static let subtitlesOff = "Altyazı kapalı"
    static let subtitlesFailed = "Altyazı alınamadı — yeniden denemek için dokun"
    static let titleToggle = "Başlık"
    static let settingsVertical = "9:16 dışa aktarma"
    static let settingsVerticalSwitch = "Her zaman 9:16 dışa aktar"
    static let settingsVerticalHintOn = "9:16 olmayan video kırpılmadan ortalanır, boşluğu seçtiğin dolgu kapatır. Zaten 9:16 olan videoya dokunulmaz."
    static let settingsVerticalHintAlready = "Bu video zaten 9:16; olduğu gibi dışa aktarılır. Yatay ya da kare videolar seçtiğin dolguyla 9:16 olur."
    static let settingsVerticalHintOff = "Kapalıyken her video kendi biçiminde dışa aktarılır."
    static let verticalFillBlack = "Siyah"
    static let verticalFillWhite = "Beyaz"
    static let verticalFillBlur = "Bulanık"
    static let titleSheetTitle = "Videoya başlık"
    static let titleHint = "Videonun ilk dört saniyesinde, seçtiğin efektle belirir; indirilene ve paylaşılana da aynısı basılır."
    static let titlePlaceholder = "Başlığı yaz; satırı istediğin yerden kırabilirsin"
    static let titleSample = "Başlığın burada böyle görünecek!"
    static let titleStyleBracket = "Köşeli"
    static let titleStyleHighlight = "Fosforlu"
    static let titleStylePop = "Patlama"
    static let titleStyleFlash = "Flaş"
    static let titleSave = "Tamam"
    static let titleDragHint = "Başlığı önizlemede sürükleyerek yerini değiştirebilirsin."
    static let titlePositionReset = "Konumu sıfırla"
    static let titleRemove = "Kaldır"
    static let titleAdded = "Başlık eklendi"
    static let titleRemoved = "Başlık kaldırıldı"
    static let censorAudioToggle = "Küfür filtresi"
    static let censorAudioOn = "Küfür filtresi açık"
    static let censorAudioOff = "Küfür filtresi kapalı"
    static let playbackPosition = "Oynatma konumu"
    static let exportFailed = "Video işlenemedi — aktarılmadı. Ham haliyle aktarmak için filtreleri kapatın."

    static func progress(_ percent: Int) -> String { "%\(percent)" }

    // MARK: - Trafik İhbar köprüsü

    static let ihbarMark = "İhlal olarak işaretle"
    static let ihbarMarking = "Gönderiliyor…"
    static let ihbarMarked = "İhlal olarak işaretlendi"
    static let ihbarApproved = "İhbar onaylandı"
    static let ihbarNeedsInfo = "İşaretlendi — bilgi eksik"
    static let ihbarBlocked = "İşaretlendi — gönderilemiyor"
    static let ihbarPending = "İhbar kaydı hazır değil"
    static let ihbarError = "İşaretlenemedi — dokunup tekrar deneyin"
    static let ihbarNetworkError = "İhbar sunucusuna ulaşılamadı"
    static func ihbarMissingFields(_ fields: String) -> String { "\(fields) eksik" }
    // Olumsuz dokunuşun KENDİ metinleri — olumlu yoldan ödünç ALINMIYOR.
    // Bir süre alınıyordu; gerekçe "hangi düğmenin konuştuğunu rengiyle konumu
    // söyler"di. Söylemiyor: hata hâlinde İKİ düğme de kırmızıya dönüyor, yani
    // rengin ayırt ediciliği tam da metnin en çok gerektiği anda kayboluyor.
    // Üstelik ödünç alınan metin ("İşaretlenemedi") olumsuz düğmede BAŞARISIZ
    // OLANIN TERSİNİ söylüyordu — sahip, elemenin değil işaretlemenin
    // patladığını sanıp öteki düğmeye basar ve ihbarı emniyete gönderirdi.
    // Android tarafı bu ayrımı zaten yapıyor; metinler onunla birebir.
    static let ihbarNotViolation = "İhlal değil"
    static let ihbarNotViolationSending = "Eleniyor…"
    static let ihbarNotViolationMarked = "İhlal değil — elendi"
    static let ihbarNotViolationError = "Elenemedi — dokunup tekrar deneyin"
    static let cancel = "Vazgeç"

    // MARK: - Ayarlar
    static let settings = "Ayarlar"
    static let settingsAccount = "Hesap"
    static let settingsInstagram = "Instagram hesabı"
    static let settingsVersion = "Sürüm"
    static let logout = "Çıkış yap"
    static let settingsLogoutTitle = "Çıkış yapılsın mı?"
    static let settingsLogoutBody =
        "Bu telefondaki oturum kapanır. Aboneliğin hesabında kalır; aynı Instagram hesabıyla yeniden girebilirsin."
    static let settingsSubscription = "Abonelik"
    static let subscriptionManaged = "Ücretsiz (yönetilen hesap)"
    static let subscriptionDemo = "Demo hesabı"
    static func subscriptionTrialRenews(_ date: String) -> String { "Deneme süresi; \(date) tarihinde ücretli aboneliğe geçer" }
    static func subscriptionTrialEnds(_ date: String) -> String { "Deneme süresi; \(date) tarihinde biter" }
    static func subscriptionRenews(_ date: String) -> String { "Etkin; \(date) tarihinde yenilenir" }
    static func subscriptionEnds(_ date: String) -> String { "İptal edildi; \(date) tarihine kadar açık" }
    static let subscriptionPaymentIssue = "Ödeme alınamadı. Mağazadan ödeme yöntemini güncelle."
    static let subscriptionInactive = "Abonelik yok"
    static let subscriptionManage = "Aboneliği yönet"
    static let subscriptionManageGoogle = "Android'de alındı; Google Play'den yönetilir."
    static func subscriptionQuota(_ used: Int, _ limit: Int) -> String { "Bu ay \(used) / \(limit) video" }
    static let channelLocked = "Tüm kanallar planında"
    static let channelUpgrade = "Yükselt"
    static let assistantTitle = "Cheto asistanı"
    static let assistantOn = "Açık"
    static let assistantOff = "Kapalı"
    static let assistantHintLocked =
        "Asistan Instagram, WhatsApp ve Messenger DM'lerine 7/24 yanıt verir, randevu alır. Cheto Profesyonel üyeliğiyle açılır."
    static let assistantUpgrade = "Cheto Profesyonel'e geç"
    static let assistantHintSetup = "Asistanı Cheto'da kurup açabilirsin; ayarlar tarayıcıda açılır."
    static let assistantSetup = "Asistanı kur ve aç"
    static let assistantSettings = "Asistan ayarları"
    static let settingsChannels = "Kanallar"
    static let settingsChannelsHint =
        "Bağlı kanallara gelen videolar galeride görünür. Bağlama sayfası tarayıcıda açılır; bitince uygulamaya dönülür."
    static let channelInstagram = "Instagram"
    static let channelConnected = "Bağlı"
    static let channelConnect = "Bağla"
    static let channelReconnect = "Yeniden bağla"
    static let channelOpenFailed = "Bağlantı sayfası açılamadı. Biraz sonra tekrar dene."
    static let settingsPrivacy = "Gizlilik politikası"
    static let settingsWatermark = "Filigran"
    static let settingsWatermarkLook = "Renk"
    static let settingsWatermarkPlacement = "Konum"
    static let settingsWatermarkHintOn =
        "Seçtiğin biçim hem oynatıcıda hem dışa aktarılan videoda görünür."
    static let settingsWatermarkHintOff =
        "Filigran şu an kapalı. Videonun sağındaki filigran düğmesiyle açılır; seçtiğin biçim hem oynatıcıda hem dışa aktarılan videoda görünür."
    static let watermarkLookDark = "Koyu"
    static let watermarkLookYellow = "Sarı"
    static let watermarkLookLight = "Beyaz"
    static let watermarkLookShadow = "Gölgeli"
    static let watermarkPlacementWander = "Gezinen"
    static let watermarkPlacementTop = "Üstte sabit"
    static let watermarkPlacementCenter = "Ortada"
    static let settingsSubtitles = "Altyazı"
    static let settingsSubtitlesHintOn =
        "Video açılınca konuşma yazıya dökülür; birkaç saniye içinde videonun üstünde görünür, indirilene de aynısı basılır. Küfür filtresi açıksa küfürler yıldızlı yazılır."
    static let settingsSubtitlesHintOff =
        "Altyazı şu an kapalı. Videonun sağındaki altyazı düğmesiyle açılır; konuşma yazıya dökülüp seçtiğin biçimde videonun üstünde gösterilir ve indirilene basılır."
    static let subtitleStyleClassic = "Klasik"
    static let subtitleStyleBoxed = "Kutulu"
    static let subtitleStyleWords = "Kelime kelime"
    static let subtitleSample = "Altyazı burada böyle görünecek. Videodaki konuşmayı takip eder."

    // MARK: - Kaydırarak karar
    //
    // Android ile BİREBİR aynı metinler: aynı kararı iki telefonda iki farklı
    // cümleyle anlatmak, sahibin hangi uygulamada ne yaptığını hatırlamasını
    // gerektirirdi.

    static let swipeReport = "İHBAR ET"
    static let swipeDismiss = "İHLAL DEĞİL"
    static let swipeReported = "İhbar ediliyor"
    static let swipeDismissed = "Eleniyor"
    static let swipeUndo = "Geri al"
    static let swipeUndone = "Karar geri alındı"
    static func videoPosition(_ index: Int, _ total: Int) -> String { "\(index)/\(total)" }
    static let ihbarVerifiedPending = "Teyit alındı"
    static let ihbarVerifiedPendingDetail = "Kayıt açılınca ihbar edilecek"
    static func ihbarMediaCount(_ count: Int) -> String { "\(count) videoluk ihbar" }
    static let ihbarAlreadyReported = "Bu video zaten ihbar edildi"
    static let ihbarAlreadyDismissed = "Bu video zaten elendi"
    static let ihbarInFlight = "İstek yolda — bekleyin"

    // MARK: - Kanal etiketi

    // Başlıktaki kanal etiketi; Instagram'da çizilmiyor. Marka adları, çevrilmiyor.
    static let channelFacebook = "Messenger"
    static let channelWhatsapp = "WhatsApp"

    // MARK: - Playback

    static func playbackSpeed(_ times: Int) -> String { "\(times)×" }
    static let resume = "Devam et"

    // MARK: - Caption sheet

    static let captionTitle = "✨ Instagram Caption"
    static let captionGenerating = "Caption üretiliyor…"
    static let captionFailed = "Caption üretilemedi"
    static let captionExplanationHint = "Videoyu açıklayın (isteğe bağlı)"
    static let captionRegenerate = "Açıklamayla yeniden üret"
    static let captionShare = "Reels olarak paylaş"
    static let captionRestored = "Caption panoya geri kondu — Reels'e dönüp yapıştırın"
    static let captionCopied = "Caption panoya kopyalandı"
    static let captionCopy = "Kopyala"
    static let captionCopiedShort = "Kopyalandı"
    static let sharePreparing = "Video hazırlanıyor…"
    static let shareFailed = "Paylaşım başarısız"
    static let close = "Kapat"

    // MARK: - Akış tanıtımı (kurulum başına bir kez)

    static let tourTitle = "Nasıl kullanılır"
    static let tourGestures = "Hareketler"
    static let tourButtons = "Düğmeler"
    static let tourDone = "Anladım"

    static let tourRightTitle = "Sağa at · İhbar et"
    static let tourRightDetail = "Videoda kural ihlali var. Karar üç saniye bekliyor; o sürede \"Geri al\"a basmak ya da videoya geri kaydırmak iptal ediyor."
    static let tourLeftTitle = "Sola at · İhbar etme"
    static let tourLeftDetail = "Video ihbardan düşüyor. Birden çok videolu bir ihbarda yalnızca bu video ayrılıyor, kalanı memurda duruyor."
    static let tourUpTitle = "Yukarı kaydır · Sonraki video"
    static let tourUpDetail = "Aynı müşterinin sıradaki videosu. Videoları bitince sonraki müşteriye geçiyor ve geride kalan konuşma siliniyor."
    static let tourBackTitle = "Aşağı kaydır · Vazgeç"
    static let tourBackDetail = "Karar verdiğin videoya geri dönmek kararı iptal ediyor; ayrıldığın müşteriye dönmek silmeyi iptal ediyor."
    static let tourBackDetailPlain = "Ayrıldığın müşteriye beş saniye içinde geri dönmek silmeyi iptal ediyor."
    static let tourTapTitle = "Dokun · Duraklat"
    static let tourTapDetail = "Bir daha dokunmak devam ettiriyor. Dokunuş aynı zamanda ilerleme çubuğunu getiriyor."
    static let tourHoldTitle = "Basılı tut · 3× hızlı"
    static let tourHoldDetail = "Parmağını kaldırınca normal hıza dönüyor."

    static let tourFaceDetail = "Dışa aktarılan videoda yüzleri bulanıklaştırır."
    static let tourPlateDetail = "Dışa aktarılan videoda plakaları bulanıklaştırır."
    static let tourWatermarkDetail = "Videoya hesap filigranı basar; rengini ve yerini Ayarlar'dan seçersin. Oynatıcıda da görünür: burada ne görüyorsan dışa aktarılan da odur."
    static let tourSubtitlesDetail = "Konuşmayı yazıya döküp videoya basar; biçimini Ayarlar'dan seçersin. Video oynarken de görünür."
    static let tourTitleDetail = "Videonun başına dikkat çeken bir başlık koyar; yazıyı ve efekti sen seçersin. Video oynarken de görünür."
    static let tourCensorDetail = "Konuşmadaki küfürleri bulup dışa aktarılan videoda bipler."
    static let tourDownloadDetail = "Videoyu seçili filtrelerle telefona kaydeder."
    static let tourStoryDetail = "Videoyu doğrudan Instagram Hikaye düzenleyicisine verir."
    static let tourReelsDetail = "Videoyu fotoğraflara kaydeder ve caption'ı panoya kopyalar; Reels'te videoyu seçip yapıştırırsın."
    static let tourCaptionDetail = "Konuşmadan yapay zekâ ile haber metni üretir."

    // MARK: - API ile paylaşım ("Planla"); Android ikizleri strings.xml'deki publish_* satırları.

    static let publish = "Planla"
    static let publishUploading = "Yükleniyor…"
    static func publishQueued(_ position: Int, _ at: String) -> String { "Sıraya eklendi — \(position). sırada, \(at) paylaşılacak" }
    static func publishQueuedNoTime(_ position: Int) -> String { "Sıraya eklendi — \(position). sırada" }
    static func publishQueuedBlocked(_ problem: String) -> String { "Sıraya eklendi, ama şu an paylaşılamıyor: \(problem)" }
    static let publishCaptionFailed = "Caption üretilemediği için sıraya eklenmedi; tekrar deneyin."
    static let publishFailed = "Sıraya eklenemedi"
    static let publishDisabled = "Bu hesapta API ile paylaşım kapalı"
    static let settingsPublish = "Otomatik paylaşım (Instagram API)"
    static let settingsPublishHint = "Planla'ya basılan videolar seçtiğin günlerde ve saatlerde, sırayla ve art arda Reels olarak paylaşılır."
    static let settingsPublishButton = "Planla düğmesini göster"
    static let settingsPublishDays = "Günler"
    static let settingsPublishFrom = "Başlangıç"
    static let settingsPublishTo = "Bitiş"
    static let settingsPublishSave = "Kaydet"
    static let settingsPublishSaved = "Kaydedildi"
    static let settingsPublishQueue = "Sıra"
    static let settingsPublishQueueEmpty = "Sırada video yok."
    static let publishStatusQueued = "Sırada"
    static let publishStatusPublishing = "Paylaşılıyor"
    static let publishStatusPublished = "Paylaşıldı"
    static let publishStatusFailed = "Başarısız"
    static let publishOpen = "Instagram'da aç"
    static let publishRemove = "Sıradan çıkar"
    static let publishNoCaption = "(açıklamasız)"
    static let publishCaptionEdit = "Açıklamayı düzenle"
    static let publishCaptionShow = "Açıklamayı gör"
    static let publishCaptionTitle = "Açıklama"
    static let publishCaptionSave = "Kaydet"
    static let publishCaptionSaved = "Açıklama kaydedildi"
    static let publishDaysShort = ["Pzt", "Sal", "Çar", "Per", "Cum", "Cmt", "Paz"]
}
