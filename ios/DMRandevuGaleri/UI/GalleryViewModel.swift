import Foundation
import Observation

@MainActor
@Observable
final class GalleryViewModel {

    private(set) var items: [Conversation] = []

    /// Proxy urls that failed to play, and what kind of failure each one hit.
    ///
    /// The distinction matters: a dead link is worth asking the server about again, while a
    /// dropped connection is worth simply trying again. Treating every failure as an expiry —
    /// which this did until the Android build was measured and this one was not — writes off
    /// perfectly good videos for the rest of the session.
    private(set) var failures: [String: PlaybackFailure] = [:]

    /// Video başına ihlal düğmesinin durumu; anahtarı konuşma + video sırası.
    ///
    /// NEDEN SAYFADA DEĞİL DE BURADA: dikey akış yalnızca görünen sayfaları
    /// derli tutuyor, iki konuşma aşağı kaydırıp geri dönmek sayfayı sıfırdan
    /// oluşturuyor. Durum sayfada dursaydı yeşile dönmüş bir düğme her dönüşte
    /// nötre döner ve sahip aynı videoyu ikinci kez işaretlerdi.
    ///
    /// NEDEN DİSKE YAZILMIYOR: tek doğru kaynak sunucu. Saklanan bir "yeşil",
    /// yönetici konsolunda geri çekilen bir ihbarda yalan söylemeye devam
    /// ederdi; uygulama yeniden açıldığında sayfa zaten tek istekte boyanıyor.
    private(set) var ihbarMarks: [String: IhbarMark] = [:]

    private(set) var loading = true
    private(set) var hasMore = true

    /// How many video-carrying conversations are left for this account.
    private(set) var remaining = 0

    /// Raised when the server rejects the session; the UI drops back to the login screen.
    private(set) var sessionLost = false

    /// Hesap oturumu doğrulamaya başladı; bir sonraki 401 yeniden haber verebilsin.
    func sessionCheckStarted() { sessionLost = false }

    /// A message to flash over the video, cleared by the view once shown.
    var toast: String?

    /// Açık plan değiştirme sayfası ve önceden seçili plan; kapalıysa nil.
    var upgradeTier: PlanTier?

    /// Instagram planı: bu ayın video hakkı doldu (sunucunun sayfası söyledi). Akışın sonu "hepsini
    /// gördün" yerine bunu ve yükseltmeyi gösteriyor.
    private(set) var quotaReached = false

    private(set) var blurFaces: Bool
    private(set) var blurPlates: Bool
    private(set) var watermark: Bool
    private(set) var watermarkStyle: WatermarkStyle
    private(set) var subtitles: Bool
    private(set) var subtitleStyle: SubtitleStyle
    private(set) var censorAudio: Bool

    /// Videolara konan başlıklar, sayfa kimliğiyle (``FeedPage/id``). Filtrelerden farklı olarak video
    /// başına: bir başlık o videonun konusunu söylüyor, sonrakine taşınmamalı.
    ///
    /// YALNIZCA BELLEKTE: başlık paylaşmadan hemen önce yazılıyor; uygulama kapanınca gitmesi bir
    /// kayıp değil, ama bir sonraki gün aynı videoda eski bir başlığın sessizce durması olurdu.
    private(set) var titles: [String: VideoTitle] = [:]

    /// Başlık sayfasının açılışta seçili getirdiği biçim: en son kullanılan.
    private(set) var titleStyle: TitleStyle

    /// 9:16 dışa aktarma ve dolgusu (Ayarlar). Dışa aktarma ayarı o an okuyor; burada tutulmasının
    /// nedeni oynatıcıdaki başlık: 9:16 açıkken yatay bir videonun başlığı videonun üstündeki banda
    /// iniyor, Ayarlar'da değişince sayfa hemen yenilenmeli.
    private(set) var exportVertical: Bool
    private(set) var verticalFill: VerticalFill

    /// 9:16 açıksa dolgusu, değilse nil.
    var activeVertical: VerticalFill? { exportVertical ? verticalFill : nil }

    private let igId: String

    /// İhbar düğmesinin bu hesapta çizilip çizilmeyeceği.
    ///
    /// İhbar sistemi tek bir Instagram hesabını dinliyor (bkz. ``IhbarAccount``),
    /// galeri ise iki hesap geziyor. Karar burada bir kez veriliyor ve hem
    /// düğmenin görünürlüğünü hem de ağa çıkan iki isteği aynı anda kesiyor;
    /// yalnızca görünümde saklamak, arka planda çalışan toplu durum sorgusunu
    /// yanlış hesapta da attırmaya devam ederdi.
    ///
    /// NEDEN ``SettingsStore/igUsername`` DEĞİL DE ``igId``: ekrandaki videolar
    /// bu kimlikle sayfalanıyor, yani gerçekten GEZİLEN hesap bu. igUsername
    /// giriş ekranına yazılmış bir metin; ikisinin ayrıştığı bir an olursa karar
    /// ekranda ne olduğuna göre verilmeli.
    ///
    /// NEDEN AYRICA "hesap değişti" DİYE ÖNBELLEK TEMİZLENMİYOR: hesap bu görünüm
    /// modelinin kimliği. ``igId`` değişmez ve hesap değiştirmenin tek yolu giriş
    /// ekranından geçmek — orada `igId` bir an nil oluyor, GalleryView `.id(igId)`
    /// ile sıfırdan kuruluyor ve ``ihbarMarks`` yeni örnekte boş başlıyor. Bir
    /// hesabın işaretlerinin diğerinde görünmesi bu yüzden mümkün değil.
    let ihbarAvailable: Bool

    /// Kaydırmanın açık olduğu kanallar; ihbar sisteminden okunuyor
    /// (``loadIhbarChannels()``). Okunana kadar ve okunamazsa yalnızca Instagram.
    private(set) var ihbarChannels = IhbarAccount.defaultChannels

    /// Bu konuşmanın videoları ihbar sistemine gidebilir mi?
    ///
    /// HESAP YETMİYOR, KANAL DA İHBAR SİSTEMİNİN ALDIĞI BİR KANAL OLMALI: ihbar
    /// sisteminde kaydı olmayan bir kanalın videosunda kaydırma, onaylanacak bir şeyi
    /// olmayan bir kararı vaat ederdi ve her seferinde "bulunamadı" dönerdi. Hangi
    /// kanalların aktığını ihbar sistemi söylüyor (``ihbarChannels``); bugün Instagram
    /// ve WhatsApp, Messenger değil.
    func ihbarApplies(to conversation: Conversation) -> Bool {
        ihbarAvailable && ihbarChannels.contains(conversation.chatChannel)
    }

    /// İhbar sisteminin hangi kanalların videolarını aldığını sorar ve gelen listeyle
    /// eldeki sayfaları yeniden boyar.
    ///
    /// NEDEN YENİDEN BOYAMA: ilk sayfa çoğu zaman bu cevaptan önce geliyor ve o an
    /// yalnızca Instagram videoları soruldu; WhatsApp videolarının düğmesi cevap
    /// gelince boyanmalı.
    func loadIhbarChannels() async {
        guard ihbarAvailable, let names = try? await ihbar.channels() else { return }
        ihbarChannels = IhbarAccount.channels(from: names)
        refreshIhbar(items)
    }

    // MARK: - API ile paylaşım ("Planla")

    /// Gezilen hesap ``PublishAccount`` listesinde mi. ``ihbarAvailable`` ile aynı nedenle burada
    /// bir kez veriliyor: hesap bu görünüm modelinin kimliği.
    let publishAvailable: Bool

    /// Sunucudaki hâl; nil = bu hesapta kapalı ya da henüz okunmadı.
    ///
    /// Düğme iki kapıdan geçiyor: hesap listede olmalı VE sunucu "açık" demeli. Yalnızca ilki
    /// yetseydi sunucu tarafı henüz dağıtılmamışken düğme her basışta hata verirdi.
    private(set) var publishState: PublishState?

    /// Planla düğmesi gösterilsin mi (Ayarlar'daki anahtar; tanıtım çekimi için kapatılabiliyor).
    var publishButtonShown: Bool {
        didSet { settings.publishButton = publishButtonShown }
    }

    var publishEnabled: Bool { publishState?.enabled == true }

    /// Sunucudan pencereyi ve sırayı yeniden okur. Kapalı hesapta ya da bu yolu bilmeyen sunucuda
    /// durum nil'e döner ve düğme kaybolur; ağ hatasında eldeki durum korunur.
    func refreshPublish() async {
        guard publishAvailable, PublishAccount.matches(settings.igUsername) else {
            publishState = nil
            return
        }
        do {
            publishState = try await repository.publishState(igId: igId)
        } catch is PublishDisabledError {
            publishState = nil
        } catch is UnauthorizedError {
            reportSessionLost()
        } catch {
            // Ağ yok: son bilinen hâl kalıyor.
        }
    }

    /// Pencereyi kaydeder; sunucunun reddi (``PublishFailedError``) çağırana gider.
    func savePublishWindow(_ window: PublishWindow) async throws {
        publishState = try await repository.savePublishWindow(igId: igId, window: window)
    }

    func removeFromPublishQueue(_ itemId: String) async throws {
        publishState = try await repository.removeFromPublishQueue(igId: igId, itemId: itemId)
    }

    func updatePublishCaption(_ itemId: String, caption: String) async throws {
        publishState = try await repository.updatePublishCaption(igId: igId, itemId: itemId, caption: caption)
    }

    /// Dışa aktarılmış videoyu açıklamasıyla sıraya ekler ve sıranın yeni hâlini tutar.
    func enqueueForPublish(video: URL, caption: String, conversation: Conversation) async throws -> PublishEnqueued {
        let result = try await repository.enqueueForPublish(
            igId: igId,
            video: video,
            caption: caption,
            salonId: conversation.salonId,
            clientId: conversation.clientId
        )
        publishState = result.state
        return result
    }

    private let repository = ServiceLocator.repository!
    private let ihbar = ServiceLocator.ihbarRepository!
    private let settings = ServiceLocator.settings!

    private var pending: (conversation: Conversation, job: Task<Void, Never>)?

    /// Deletes sent but not answered yet. A reload waits for them; see ``reloadFromTop()``.
    private var commitsInFlight = 0

    /// When the app last went to the background, or nil.
    private var backgroundedAt: Date?

    /// Bumped by every reload. The view watches it to put the pager back on the first page, which
    /// only the view can move (`scrollPosition` is its state).
    private(set) var reloadGeneration = 0
    private var lastSettledKey: String?
    private var nextOffset = 0
    private var committedDeletes = 0
    private var loadingMore = false

    init(igId: String) {
        self.igId = igId
        ihbarAvailable = IhbarAccount.matches(igId)
        publishAvailable = PublishAccount.matches(igId)
        publishButtonShown = ServiceLocator.settings!.publishButton
        blurFaces = settings.blurFaces
        blurPlates = settings.blurPlates
        watermark = settings.watermark
        watermarkStyle = settings.watermarkStyle
        subtitles = settings.subtitles
        subtitleStyle = settings.subtitleStyle
        titleStyle = settings.titleStyle
        exportVertical = settings.exportVertical
        verticalFill = settings.verticalFill
        censorAudio = settings.censorAudio
    }

    // MARK: - Paging

    func loadMore(initial: Bool = false) async {
        if initial {
            Task { await loadIhbarChannels() }
            Task { await refreshPublish() }
        }
        guard !loadingMore, initial || hasMore else { return }
        loadingMore = true
        defer {
            loadingMore = false
            loading = false
        }

        do {
            var warmupAttempt = 0
            while true {
                // Deleting shrinks the server-side index, so every committed delete shifts the
                // window down by one; without this correction we would skip conversations.
                let offset = max(nextOffset - committedDeletes, 0)
                let page = try await repository.loadPage(igId: igId, offset: offset, limit: Self.pageSize)
                let known = Set(items.map(\.key))
                let fresh = page.items.filter { !known.contains($0.key) && !$0.urls.isEmpty }
                items.append(contentsOf: fresh)
                // Still on the end page when the rescan finds more: the view moves there to the
                // first new video without a scroll, so nothing settles, and leaving this customer
                // later has to know it was here.
                if lastSettledKey == Self.endKey, let first = fresh.first {
                    lastSettledKey = first.key
                }
                // Sayfa geldiği anda, sahip oraya kaydırmadan önce boyanıyor:
                // düğmenin rengi videoyla birlikte hazır olmalı.
                refreshIhbar(fresh)
                hasMore = page.hasMore
                if let quota = page.quota { quotaReached = quota.reached }
                // The server count already reflects everything committed so far.
                remaining = page.total

                // A cold or stale video index answers the first request empty while the server
                // rebuilds it in the background. Without this retry the app shows "no
                // conversations" for a salon that has them, until it is relaunched.
                if initial, items.isEmpty, warmupAttempt < Self.indexWarmupRetries {
                    warmupAttempt += 1
                    try await Task.sleep(for: .milliseconds(Self.indexWarmupDelayMS))
                    continue // re-ask from the top; nextOffset stays 0 for a still-empty feed
                }

                nextOffset = page.nextOffset + committedDeletes
                if lastSettledKey == nil { lastSettledKey = items.first?.key }
                break
            }
        } catch is UnauthorizedError {
            sessionLost = true
        } catch {
            hasMore = false
        }
    }

    /// Akışın DÜZ sayfa listesi: her sayfa bir video.
    ///
    /// NEDEN TÜRETİLMİŞ (ikinci bir liste tutulmuyor): iki liste er geç ayrışır
    /// ve ayrıştıkları an sayfa sırası ile konuşma sırası birbirini tutmaz —
    /// yani yanlış müşteri silinir. Tek gerçek kaynak ``items``.
    var feed: [FeedPage] { buildFeed(items) }

    /// Geri alma penceresinde bekleyen kaydırma kararları.
    private(set) var pendingDecisions = DecisionLedger()

    /// Bekleyen kararların zamanlayıcıları; anahtar ``FeedPage/id``.
    private var decisionJobs: [String: Task<Void, Never>] = [:]

    // MARK: - Swipe-to-delete

    /// Dikey akış bir SAYFADA yerleştiğinde çalışıyor.
    ///
    /// Akış düzleşti: bir sayfa artık bir VİDEO. "Sayfa değişti" bu yüzden
    /// "müşteri değişti" demek değil ve kural bunu ayırt edemezse, sahip aynı
    /// müşterinin ikinci videosuna geçtiği anda o müşteri beş saniye sonra
    /// sessizce siliniyor. Ayrımı saf kural veriyor (ui/FeedPages.swift).
    func onPageSettled(pageID: String) {
        if pageID == Self.endPageID {
            onEndReached()
            return
        }
        guard let current = feed.first(where: { $0.id == pageID }) else { return }

        let action = onSettled(
            previousConversationKey: lastSettledKey,
            next: current,
            conversationKeys: items.map(\.key),
            pendingDeleteKey: pending?.conversation.key
        )
        lastSettledKey = current.conversationKey

        switch action {
        case .none:
            break
        case .cancelPendingDelete:
            cancelPending()
        case .queueDelete(let index):
            if items.indices.contains(index) { queueDelete(items[index]) }
        }

        // BU SAYFAYA GERİ DÖNMEK, KARARI DA GERİ ALIYOR. İkinci geri alma yolu
        // (çipe dokunmak) ekranın altında duruyor; bu ise sahibin zaten yaptığı
        // hareketin karşılığı: "bir bakayım" diye geri kaydırmak.
        if pendingDecisions[current.id] != nil { undoDecision(current.id) }

        maybeLoadMore(around: current.conversationKey)
    }

    /// The operator has gone past the last video. Android twin: `onEndReached` in
    /// GalleryViewModel.kt.
    ///
    /// LEAVING THE LAST CUSTOMER DELETES IT, like leaving any other. It used to be the one
    /// customer nothing came after, so it was never passed and never deleted: the oldest
    /// conversation sat at the end of the feed for days.
    ///
    /// The settled key becomes ``endKey``, never a conversation's key. Clearing it instead would
    /// let the next load set it to the first conversation, and moving on from here to a video the
    /// rescan found would then read as leaving that first conversation and delete it.
    ///
    /// Then the feed is read again from the top. Conversations that got a new message during the
    /// session move to the top of the server's index, above the point this feed has already paged
    /// past, so they were never fetched: the counter said four were left while the feed had
    /// ended. Anything already in the feed is skipped, so only those come back, at the end.
    private func onEndReached() {
        guard lastSettledKey != Self.endKey else { return }
        if let last = items.last, lastSettledKey == last.key { queueDelete(last) }
        lastSettledKey = Self.endKey
        // Set now rather than when the rescan starts, so the end page shows the spinner from the
        // first frame instead of flashing "all seen" first.
        hasMore = true
        Task {
            // A load still in flight would write its own offset after this reset.
            while loadingMore { try? await Task.sleep(for: .milliseconds(200)) }
            nextOffset = 0
            committedDeletes = 0
            hasMore = true
            await loadMore()
        }
    }

    private func maybeLoadMore(around key: String) {
        guard let index = items.firstIndex(where: { $0.key == key }) else { return }
        if index >= items.count - Self.prefetchDistance {
            Task { await loadMore() }
        }
    }

    /// Holds the deletion for ``undoWindow`` so swiping back cancels it. Deliberately silent: the
    /// swipe itself is the feedback, and a banner would only cover the action buttons.
    private func queueDelete(_ conversation: Conversation) {
        // Only one deletion can be undone at a time; a new one settles the previous immediately.
        commitPendingNow()
        let job = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.undoWindowSeconds))
            guard !Task.isCancelled, let self else { return }
            self.commitsInFlight += 1
            await self.commit(conversation)
        }
        pending = (conversation, job)
    }

    private func cancelPending() {
        pending?.job.cancel()
        pending = nil
    }

    /// Fires the queued deletion right away — used when leaving the screen or queueing another.
    func commitPendingNow() {
        guard let current = pending else { return }
        current.job.cancel()
        pending = nil
        // Raised here, not inside the task: a reload checking it before the task has started
        // would otherwise read the list while this delete is still to be sent.
        commitsInFlight += 1
        Task { await commit(current.conversation) }
    }

    /// The caller has already raised ``commitsInFlight``; this lowers it once the request is done.
    private func commit(_ conversation: Conversation) async {
        defer { commitsInFlight -= 1 }
        do {
            try await repository.deleteConversation(
                salonId: conversation.salonId,
                clientId: conversation.clientId,
                seenUntil: conversation.lastCustomerAt
            )
        } catch is UnauthorizedError {
            sessionLost = true
            return
        } catch is ConversationChangedError {
            // Müşteri bu liste yüklendikten sonra yeniden yazdı ve sunucu silmedi.
            //
            // NEDEN LİSTEDEN ÇIKARILIYOR: elimizdeki kopya yeni mesajı taşımıyor. Listede kalsaydı
            // akışın sonundaki yeniden tarama onu "zaten var" diye atlar ve yeni video bu oturumda
            // hiç görünmezdi; çıkarılınca o tarama müşteriyi yeni videolarıyla sona ekliyor.
            // Operatör tam o müşterideyse dokunulmuyor: izlediği sayfa altından kaymasın.
            toast = Strings.deleteRefusedNewMessage(conversation.displayName)
            if pending?.conversation.key == conversation.key { pending = nil }
            if lastSettledKey != conversation.key { items.removeAll { $0.key == conversation.key } }
            return
        } catch {
            // The conversation stays in the feed; the next swipe past it can try again.
            pending = nil
            return
        }

        if let index = items.firstIndex(where: { $0.key == conversation.key }) {
            items.remove(at: index)
            committedDeletes += 1
            remaining = max(remaining - 1, 0)
            // No index correction is needed here, unlike on Android: the pager is positioned by
            // conversation key, so removing one above the viewport leaves the visible one visible.
        }
        if pending?.conversation.key == conversation.key { pending = nil }
        if items.count <= Self.prefetchDistance { await loadMore() }
    }

    // MARK: - Back from the background

    /// The app went to the background: settle what is waiting, and note when.
    func leftForeground() {
        backgroundedAt = Date()
        commitPendingNow()
        // Bekleyen kaydırma kararları da anında gönderiliyor: kaydırıp ana
        // ekrana çıkmak kararı sessizce yutmamalı.
        commitDecisionsNow()
    }

    /// Back in the foreground: a list older than ``feedStaleAfterSeconds`` is read again.
    func returnedToForeground() {
        guard let since = backgroundedAt else { return }
        backgroundedAt = nil
        if isFeedStale(away: Date().timeIntervalSince(since)) { reloadFromTop() }
    }

    /// Plan değişti: Instagram planında gizlenen WhatsApp ve Messenger videoları ve hakkı aşan videolar
    /// artık geliyor. Akış baştan okunuyor.
    func onPlanChanged() {
        quotaReached = false
        reloadFromTop()
    }

    /// Reads the feed again as a fresh launch would. Why from the top: ``isFeedStale(away:)``.
    private func reloadFromTop() {
        commitPendingNow()
        Task {
            // Yoldaki bir silme bitmeden okunan liste, az önce silinen müşteriyi geri getirirdi;
            // yoldaki bir sayfa yüklemesi de kendi ofsetini bu sıfırlamanın üstüne yazardı.
            while loadingMore || commitsInFlight > 0 {
                try? await Task.sleep(for: .milliseconds(200))
            }
            items = []
            failures = [:]
            nextOffset = 0
            committedDeletes = 0
            lastSettledKey = nil
            hasMore = true
            loading = true
            reloadGeneration += 1
            await loadMore(initial: true)
        }
    }

    // MARK: - Kaydırma kararları (geri alma penceresi)

    /// Sağa/sola atışın kararı: üç saniye bekletilip sonra ağa çıkıyor.
    ///
    /// ─── NEDEN BEKLETİLİYOR ────────────────────────────────────────────────
    /// Sağa atış bir ihbarı emniyet birimine gönderiyor ve bu tam olarak geri
    /// alınamıyor: geri çekme, memura "bu ihbarı dikkate almayın" bildirimi
    /// gönderiyor. Kaydırma kararı hızlandırdığı kadar yanlış kararı da
    /// hızlandırıyor; üç saniyelik pencere parmağın kaydığı hâlleri ağa hiç
    /// çıkmadan yakalıyor.
    ///
    /// ─── NEDEN KONUŞMANIN ANLIK GÖRÜNTÜSÜ SAKLANIYOR ───────────────────────
    /// Karar beklerken sahip bir sonraki müşteriye geçebiliyor ve o hareket
    /// geride bıraktığı konuşmayı silme sırasına alıyor (beş saniye). Karar
    /// uygulanırken anahtarla aransaydı hiçbir şey bulunamaz ve karar sessizce
    /// kaybolurdu.
    func decide(_ conversation: Conversation, mediaIndex: Int, decision: SwipeOutcome) {
        // Kapı burada da duruyor: çizimi gizlemek bir görünüm kararı, bu istek
        // ise emniyete giden bir kayıt — çağıranın dikkatine bırakılamaz.
        guard ihbarApplies(to: conversation) else { return }

        let page = FeedPage(conversationKey: conversation.key, mediaIndex: mediaIndex)
        // Aynı sayfaya ikinci karar: öncekinin zamanlayıcısı iptal, yerine
        // yenisi. Sahip fikrini değiştirdiyse ağa yalnızca son kararı çıkmalı.
        decisionJobs.removeValue(forKey: page.id)?.cancel()
        pendingDecisions.put(
            QueuedDecision(page: page, conversation: conversation, decision: decision)
        )
        decisionJobs[page.id] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.decisionWindowSeconds))
            guard !Task.isCancelled else { return }
            await self?.fireDecision(page.id)
        }
    }

    /// Geri alma: çipe dokunmak ya da o sayfaya geri kaydırmak.
    func undoDecision(_ pageID: String) {
        guard let job = decisionJobs.removeValue(forKey: pageID) else { return }
        job.cancel()
        pendingDecisions.remove(pageID)
        toast = Strings.swipeUndone
    }

    /// Bekleyen kararları ANINDA gönderir — uygulamadan çıkılırken.
    ///
    /// ``commitPendingNow()`` ile aynı gerekçe: kaydırıp ana ekrana basmak,
    /// kararı sessizce yutmamalı.
    func commitDecisionsNow() {
        let waiting = pendingDecisions.all
        for job in decisionJobs.values { job.cancel() }
        decisionJobs.removeAll()
        pendingDecisions.clear()
        for queued in waiting { applyDecision(queued) }
    }

    private func fireDecision(_ pageID: String) {
        guard let queued = pendingDecisions[pageID] else { return }
        decisionJobs.removeValue(forKey: pageID)
        pendingDecisions.remove(pageID)
        applyDecision(queued)
    }

    private func applyDecision(_ queued: QueuedDecision) {
        switch queued.decision {
        case .report:
            markViolation(queued.conversation, mediaIndex: queued.page.mediaIndex)
        case .dismiss:
            markNotViolation(queued.conversation, mediaIndex: queued.page.mediaIndex)
        }
    }

    // MARK: - İhbar köprüsü

    /// Bir videonun düğmesinin bildiği her şey; hiç sorulmamışsa varsayılan.
    func ihbarMark(conversationKey: String, mediaIndex: Int) -> IhbarMark {
        ihbarMarks[Self.ihbarKey(conversationKey, mediaIndex)] ?? IhbarMark(phase: .unknown)
    }

    /// Bir sayfa dolusu videonun durumunu TEK istekte alır ve düğmeleri boyar.
    ///
    /// NEDEN VİDEO BAŞINA DEĞİL: sayfa başına beş konuşma ve her birinde birkaç
    /// video var. Video başına istek, her kaydırmada onlarca istek demek olurdu;
    /// mobil bağlantıda gözle görülür gecikme ve sunucudaki oran sınırının hiçbir
    /// iş yapmadan dolması.
    private func refreshIhbar(_ conversations: [Conversation]) {
        // Yanlış hesapta ağa TEK istek bile çıkmıyor. İhbar sunucusu bu hesabın
        // videolarını tanımadığı için elli öğelik sorgu yalnızca oran sınırını
        // doldurur, sonra da her düğmeye taşıyamayacağı bir hata metni yazardı.
        guard ihbarAvailable else { return }
        let targets: [(key: String, item: IhbarItem)] = conversations.filter(ihbarApplies(to:)).flatMap { conversation in
            conversation.urls.indices.map { index in
                (
                    key: Self.ihbarKey(conversation.key, index),
                    item: ihbarItem(for: conversation, mediaIndex: index)
                )
            }
        }
        guard !targets.isEmpty else { return }

        Task { [weak self] in
            guard let self else { return }
            for chunk in Self.chunked(targets, by: IhbarRepository.maxItems) {
                let answers: [IhbarStatusItem]
                do {
                    answers = try await ihbar.status(chunk.map { $0.item })
                } catch is UnauthorizedError {
                    sessionLost = true
                    return
                } catch let error as IhbarError {
                    // Sunucu isteği anladı ve reddetti (İhbar'a ulaşılamadı, anahtar kurulmamış,
                    // yetki yok). Yutmak, sahibin çalışmayan bir düğmeye basıp durmasına yol
                    // açardı — sebebi düğmede yazsın.
                    for target in chunk {
                        ihbarMarks[target.key] = IhbarMark(phase: .error, detail: error.message)
                    }
                    return
                } catch {
                    // Ağ yok ya da sunucu kapalı: düğmeler "bilinmiyor" kalıyor ve
                    // basılabilir olmayı sürdürüyor. İzlenen videonun üstüne hata
                    // koymak, kullanıcının yapabileceği bir şey olmadığı hâlde
                    // arıza duygusu yaratırdı.
                    return
                }
                // Yanıt istek sırasıyla dönüyor. Uzunluk tutmuyorsa HİÇBİR düğme
                // boyanmıyor: kayan bir liste yanlış videoyu yeşile çevirir ve bu,
                // fark edilmesi en zor hata türü.
                guard answers.count == chunk.count else { return }
                for (index, target) in chunk.enumerated() {
                    ihbarMarks[target.key] = answers[index].mark
                }
            }
        }
    }

    /// Sahibin dokunuşu: "bu görüntü gerçekten bir ihlal gösteriyor".
    ///
    /// Modelin asla veremeyeceği karar bu. Model ihlalin NE olduğunu çıkarıyor;
    /// buradaki dokunuş İHLAL OLDUĞUNU teyit ediyor.
    func markViolation(_ conversation: Conversation, mediaIndex: Int) {
        // Düğme yanlış hesapta zaten çizilmiyor; koruma burada da duruyor çünkü
        // onay tek yönlü bir eylem — kaydı emniyet birimine giden hatta sokuyor
        // ve tek bir görünüm koşulunun doğru yazılmış olmasına bırakılamaz.
        guard ihbarApplies(to: conversation) else { return }
        let key = Self.ihbarKey(conversation.key, mediaIndex)
        let current = ihbarMark(conversationKey: conversation.key, mediaIndex: mediaIndex)
        // Yeşile dönmüş ya da yolda olan düğmeye yeniden basılmaz. İkinci basış
        // sunucuda zararsız (teyit koşullu yazılıyor, dağıtım satırları tekil) ama
        // ekranda "yeniden deniyor" gibi görünürdü.
        //
        // .rejecting DE ENGELLİ: olumsuz istek yoldayken olumlu isteği de yola
        // çıkarmak, iki zıt yazmayı yarıştırmak demek. Kazananı ağ gecikmesi
        // belirlerdi ve "son dokunuş kazanır" kuralı, tam da sahibin fikrini
        // değiştirdiği anda yalan olurdu. Elenmiş kayda (.notViolation) basmak ise
        // SERBEST — fikir değiştirmenin yolu bu.
        //
        // SESSİZ YUTMA YOK ARTIK: düğme çağında yutulan dokunuşun geri bildirimi
        // düğmenin DEĞİŞMEYEN rengiydi; kaydırmada kart uçup gidiyor ve ekranda
        // hiçbir iz kalmıyor. Sahip kaydırmayı tekrarlıyor, olumsuz yönde
        // tekrarladığında ise memura geri çekme bildirimi çıkıyor.
        switch current.phase {
        case .busy, .rejecting:
            toast = Strings.ihbarInFlight
            return
        case .verified, .approved:
            toast = Strings.ihbarAlreadyReported
            return
        default:
            break
        }

        ihbarMarks[key] = IhbarMark(phase: .busy)
        let item = ihbarItem(for: conversation, mediaIndex: mediaIndex)
        Task { [weak self] in
            guard let self else { return }
            do {
                ihbarMarks[key] = try await ihbar.approve(item).mark
            } catch is UnauthorizedError {
                ihbarMarks[key] = IhbarMark(phase: .error)
                sessionLost = true
            } catch let error as IhbarError {
                ihbarMarks[key] = IhbarMark(phase: .error, detail: error.message)
            } catch {
                // Sebep sunucudan gelmedi; metni düğmenin kendisi koyuyor.
                ihbarMarks[key] = IhbarMark(phase: .error)
            }
        }
    }

    /// Sahibin olumsuz dokunuşu: "bu görüntü bir ihlal DEĞİL".
    ///
    /// İki şeyi birden durduruyor: kayıt memura gitmiyor ve o video için modele
    /// yeniden ödenmiyor. İkisi de yalnızca AÇIK bir dokunuşla oluyor —
    /// kaydırıp geçmek hiçbir anlama gelmiyor, çünkü bu galeri aynı zamanda Reels
    /// seçmek için geziliyor ve görülmemiş video yapay zekâ kontrolüne devam
    /// etmeli.
    ///
    /// KAYIT HENÜZ YOKKEN DE ÇALIŞIYOR: sunucu, ihbarı olmayan medyada dokunuşu
    /// medyaya çıpalayıp saklıyor (bkz. PendingHumanVerification deseni). Bu dalı
    /// istemcide kapatsaydık, çıkarımın gecikmeli koştuğu sistemde elemelerin
    /// ÇOĞU kaybolurdu — sahip videoyu izlediği anda basıyor, kayıt saatler sonra
    /// açılıyor.
    func markNotViolation(_ conversation: Conversation, mediaIndex: Int) {
        // Yatay eksen yanlış hesapta zaten atıl; koruma burada da duruyor çünkü
        // eleme, onaylanmış bir kaydı memurdan geri çektirebiliyor ve tek bir
        // görünüm koşulunun doğru yazılmış olmasına bırakılamaz.
        //
        // ARTIK SORU SORULMUYOR: onaylanmış kayda sola atış bir zamanlar onay
        // penceresi açıyordu, çünkü geri çekme memurlara ayrıca bildirim
        // gönderiyordu. O bildirim kaldırıldı; kayıt memurun panelinden sessizce
        // düşüyor. Geriye üç saniyelik geri alma çipi kaldı ve diğer her karar
        // gibi bu da ondan geçiyor.
        guard ihbarApplies(to: conversation) else { return }
        let key = Self.ihbarKey(conversation.key, mediaIndex)
        let current = ihbarMark(conversationKey: conversation.key, mediaIndex: mediaIndex)
        // Zaten elenmiş ya da yolda olan bir düğmeye yeniden basılmaz. Aynı
        // gerekçenin aynası: olumlu istek yoldayken (.busy) bu yol da kapalı.
        switch current.phase {
        case .busy, .rejecting:
            toast = Strings.ihbarInFlight
            return
        case .notViolation:
            toast = Strings.ihbarAlreadyDismissed
            return
        default:
            break
        }

        ihbarMarks[key] = IhbarMark(phase: .rejecting)
        let item = ihbarItem(for: conversation, mediaIndex: mediaIndex)
        Task { [weak self] in
            guard let self else { return }
            do {
                ihbarMarks[key] = try await ihbar.reject(item).mark
            } catch is UnauthorizedError {
                ihbarMarks[key] = IhbarMark(phase: .rejectError)
                sessionLost = true
            } catch let error as IhbarError {
                ihbarMarks[key] = IhbarMark(phase: .rejectError, detail: error.message)
            } catch {
                // Sebep sunucudan gelmedi; metni düğmenin kendisi koyuyor.
                ihbarMarks[key] = IhbarMark(phase: .rejectError)
            }
        }
    }

    /// Düğme anahtarı: konuşma + video sırası.
    ///
    /// Adres kullanılmıyor — bağlantı yenilemesi konuşmanın adreslerini
    /// değiştirebiliyor ve adrese bağlanan durum videodan sessizce kopardı;
    /// elle küfür işaretleri de aynı sebeple aynı anahtarı kullanıyor.
    private static func ihbarKey(_ conversationKey: String, _ mediaIndex: Int) -> String {
        "\(conversationKey)#\(mediaIndex)"
    }

    /// Sunucunun tek istekte kabul ettiğinden fazlasını sormamak için.
    private static func chunked<T>(_ items: [T], by size: Int) -> [[T]] {
        stride(from: 0, to: items.count, by: size).map {
            Array(items[$0..<min($0 + size, items.count)])
        }
    }

    // MARK: - Toggles

    func report(_ failure: PlaybackFailure, for proxyURL: String) {
        failures[proxyURL] = failure
    }

    /// Forgets a failure so the page can put the player back and give the video another go.
    func clearFailure(_ proxyURL: String) {
        failures.removeValue(forKey: proxyURL)
    }

    /// Asks the server for this conversation again, to get media links that still work.
    ///
    /// Instagram hands out short-lived links, and the server keeps them as Instagram sent them
    /// rather than renewing them, so this only helps when the conversation now carries a
    /// different link. Retrying the dead link itself would fail forever, which is why this is a
    /// different action from ``clearFailure(_:)``.
    ///
    /// Returns false when the conversation could not be found or the links came back unchanged;
    /// the caller leaves the expiry message up rather than pretending something happened.
    func refreshLinks(for conversation: Conversation) async -> Bool {
        guard let index = items.firstIndex(where: { $0.key == conversation.key }) else {
            return false
        }
        let fresh: Conversation?
        do {
            // Asked for from this conversation's own position, corrected for deletes the same way
            // the paging is; a page of five is wide enough to cover it landing a row either side.
            let offset = max(index - committedDeletes, 0)
            let page = try await repository.loadPage(
                igId: igId, offset: offset, limit: Self.pageSize
            )
            fresh = page.items.first { $0.key == conversation.key }
        } catch is UnauthorizedError {
            sessionLost = true
            return false
        } catch {
            return false
        }
        guard let fresh, !fresh.urls.isEmpty, fresh.urls != conversation.urls else { return false }

        // The old links are gone, and so is anything remembered about them failing.
        for url in conversation.urls {
            failures.removeValue(forKey: repository.proxyURL(url)?.absoluteString ?? url)
        }

        // ─── VİDEO SAYISI DEĞİŞTİYSE İŞARETLER KAYIYOR ───────────────────────
        //
        // Düz akışta her video bir sayfa; taze konuşma farklı sayıda video
        // taşıyorsa ondan SONRAKİ her sayfa kayar. Ayrıca hem ihbar işaretleri
        // hem elle küfür işaretleri SIRAYA çıpalı ("anahtar#sıra") — sayı
        // değiştiğinde o işaretler başka videoların üstünde görünürdü, ki bu
        // fark edilmesi en zor hata türü.
        let countChanged = fresh.urls.count != conversation.urls.count
        if countChanged {
            for mediaIndex in conversation.urls.indices {
                ihbarMarks.removeValue(forKey: Self.ihbarKey(conversation.key, mediaIndex))
            }
        }

        items[index] = fresh

        if countChanged { refreshIhbar([fresh]) }
        return true
    }

    func setBlurFaces(_ enabled: Bool) {
        settings.blurFaces = enabled
        blurFaces = enabled
    }

    func setBlurPlates(_ enabled: Bool) {
        settings.blurPlates = enabled
        blurPlates = enabled
    }

    func setWatermark(_ enabled: Bool) {
        settings.watermark = enabled
        watermark = enabled
    }

    func setWatermarkStyle(_ style: WatermarkStyle) {
        settings.watermarkStyle = style
        watermarkStyle = style
    }

    func setSubtitles(_ enabled: Bool) {
        settings.subtitles = enabled
        subtitles = enabled
    }

    func setSubtitleStyle(_ style: SubtitleStyle) {
        settings.subtitleStyle = style
        subtitleStyle = style
    }

    func setCensorAudio(_ enabled: Bool) {
        settings.censorAudio = enabled
        censorAudio = enabled
    }

    func setExportVertical(_ on: Bool) {
        settings.exportVertical = on
        exportVertical = on
    }

    func setVerticalFill(_ fill: VerticalFill) {
        settings.verticalFill = fill
        verticalFill = fill
    }

    /// `pageID` sayfasının videosuna başlık koyar; nil kaldırır. Biçim bir sonraki başlık için saklanıyor.
    func setTitle(_ title: VideoTitle?, for pageID: String) {
        titles[pageID] = title
        if let title {
            settings.titleStyle = title.style
            titleStyle = title.style
        }
    }

    /// What to burn in, or nil when the watermark is off. Drives preview and export alike.
    func activeWatermark() -> Watermark? {
        settings.activeWatermark()
    }

    /// What the export buttons should ask for, given how the toggles are set.
    func exportOptions(
        conversationKey: String? = nil,
        mediaIndex: Int = 0
    ) -> ExportOptions {
        ExportOptions(
            blurFaces: blurFaces,
            blurPlates: blurPlates,
            watermark: activeWatermark(),
            subtitles: settings.activeSubtitles(),
            title: conversationKey.flatMap { titles[FeedPage(conversationKey: $0, mediaIndex: mediaIndex).id] },
            speech: conversationKey.flatMap { key in items.first { $0.key == key } }.flatMap { conversation in
                conversation.urls.indices.contains(mediaIndex)
                    ? SpeechSource(mediaURL: conversation.urls[mediaIndex], salonId: conversation.salonId)
                    : nil
            },
            censorAudio: censorAudio,
            censorInsults: settings.censorInsults,
            vertical: settings.activeVertical()
        )
    }

    func reportSessionLost() {
        sessionLost = true
    }

    static let undoWindowSeconds: Double = 5

    /// The end page's id. Never a video page's, which is always "conversation#index".
    static let endPageID = "end-of-feed"

    /// What the end page settles as: matches no conversation, so the delete rule ignores it.
    private static let endKey = "\u{0}end-of-feed"

    /// Kaydırma kararının ağa çıkmadan önce beklediği süre.
    ///
    /// SİLME PENCERESİNDEN (5 sn) KISA, BİLEREK: karar, konuşmanın
    /// silinmesinden önce yola çıkıyor. Uzatmak sahibi bekletir, kısaltmak geri
    /// alma çipini okunamayacak kadar kısa ömürlü yapar.
    static let decisionWindowSeconds: Double = 3
    static let pageSize = 5
    static let prefetchDistance = 3
    /// Covers the server-side index rebuild, which the first request only triggers.
    static let indexWarmupRetries = 3
    static let indexWarmupDelayMS = 1_200
}
