import SwiftUI

struct GalleryView: View {

    let igId: String
    let onSessionLost: () -> Void

    @State private var model: GalleryViewModel
    @State private var playerManager: PlayerManager?
    /// Ekrandaki SAYFA kimliği ("konuşma#sıra").
    ///
    /// Eskiden konuşma anahtarıydı: akış düzleşti ve bir sayfa artık bir VİDEO,
    /// çünkü yatay eksen karara ayrıldı (sağa at = ihbar, sola at = ihlal değil).
    @State private var currentPageID: String?

    /// Read once the window exists; the controls sit inside these while the video ignores them.
    @State private var insets = EdgeInsets()

    /// Tanıtım kurulum başına bir kez. Karar AÇILIŞTA bir kez okunuyor: her yeniden
    /// çizimde ayarları okumak, "Anladım"a basıldıktan sonra aynı karede bayrağın
    /// yazılmasıyla okunması arasında yarış açardı.
    @State private var showTour = ServiceLocator.settings.tourShownBuild != tourRevision

    /// Ayarlar sayfası açık mı. Durumu burada, çünkü sayfalar yeniden kuruluyor.
    @State private var showSettings = false

    @Environment(\.scenePhase) private var scenePhase

    init(igId: String, onSessionLost: @escaping () -> Void) {
        self.igId = igId
        self.onSessionLost = onSessionLost
        _model = State(initialValue: GalleryViewModel(igId: igId))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if model.loading && model.items.isEmpty {
                ProgressView().tint(.white)
            } else if model.items.isEmpty && model.quotaReached {
                QuotaReachedView { model.upgradeTier = .channels }
            } else if model.items.isEmpty {
                Text(Strings.emptyGallery)
                    .foregroundStyle(.white)
            } else if let playerManager {
                pager(playerManager)
            }

            ToastView(message: $model.toast)
                .padding(.bottom, insets.bottom)

            // ─── AYARLAR DÜĞMESİ ────────────────────────────────────────────
            //
            // SAYFANIN İÇİNDE DEĞİL, akışın üstünde: boş bir galeride ve "hepsini gördün"
            // sayfasında da durmalı, yoksa videosu olmayan bir hesaptan çıkış yolu kalmazdı.
            // Sağ üstte, sıradaki müşteri sayısının yanında (o sayı bu düğmeye yer bırakıyor).
            VStack {
                HStack {
                    Spacer()
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 20))
                            .foregroundStyle(.white.opacity(0.8))
                            .frame(width: 44, height: 44)
                            .contentShape(.rect)
                    }
                    .accessibilityLabel(Strings.settings)
                    .accessibilityIdentifier("settingsButton")
                }
                .padding(.top, insets.top)
                .padding(.trailing, 4)
                Spacer()
            }

            // ─── AKIŞ TANITIMI ──────────────────────────────────────────────
            //
            // BURADA, sayfanın içinde değil: sayfalar ForEach içinde her biri için
            // yeniden kuruluyor ve orada duran bir tanıtım her videoda bir kez
            // çizilirdi. ZStack'in SON çocuğu olduğu için akışın tamamının üstünde.
            //
            // AKIŞ GELDİKTEN SONRA: boş bir ekranın üstünde hareketleri anlatmak,
            // anlatılan şeyin arkasında hiçbir şey yokken anlatmak olurdu. Bir de
            // ihbar hesabı olup olmadığı ancak hesap yüklendikten sonra belli.
            if showTour && !model.items.isEmpty {
                OrientationOverlay(ihbarEnabled: model.ihbarAvailable) {
                    ServiceLocator.settings.tourShownBuild = tourRevision
                    showTour = false
                }
            }
        }
        .ignoresSafeArea()
        .sheet(isPresented: $showSettings) {
            SettingsView(
                watermarkOn: model.watermark,
                watermarkStyle: model.watermarkStyle,
                onWatermarkStyle: { model.setWatermarkStyle($0) },
                loadPreviewFrame: { [playerManager] in
                    guard let video = playerManager?.visibleVideo() else { return nil }
                    return await PreviewFrame.grab(from: video.asset, at: video.time)
                },
                subtitlesOn: model.subtitles,
                subtitleStyle: model.subtitleStyle,
                onSubtitleStyle: { model.setSubtitleStyle($0) },
                verticalOn: model.exportVertical,
                verticalFill: model.verticalFill,
                onVertical: { model.setExportVertical($0) },
                onVerticalFill: { model.setVerticalFill($0) },
                publishModel: model.publishAvailable ? model : nil,
                onUpgrade: { tier in
                    // İki sayfa aynı anda açılamıyor: Ayarlar kapanırken plan sayfası açılmazdı.
                    showSettings = false
                    Task {
                        try? await Task.sleep(for: .milliseconds(450))
                        model.upgradeTier = tier
                    }
                },
                onLoggedOut: {
                    showSettings = false
                    // Bekleyen bir silme ya da karar çıkış anında düşerse güvenli yönde kaybolur:
                    // konuşma silinmez, ihbar gönderilmez. Oturum zaten kapalı.
                    model.reportSessionLost()
                },
                onSessionLost: {
                    showSettings = false
                    model.reportSessionLost()
                }
            )
            // Tam yükseklik: hesap, kanallar ve önizlemeler yarım yüksekliğe sığmıyor.
            .presentationDetents([.large])
        }
        .environment(\.chromeInsets, insets)
        .task {
            insets = ScreenInsets.current
            if playerManager == nil { playerManager = makePlayerManager() }
            await model.loadMore(initial: true)
        }
        .onChange(of: model.feed.first?.id) { _, first in
            // The very first page has arrived; put the pager on it so the settle handler has a
            // key to compare against.
            if currentPageID == nil { currentPageID = first }
        }
        .onChange(of: model.reloadGeneration) { _, _ in
            // The feed is being read again from the top (see isFeedStale): forget the old page so
            // the first one of the new list is put under the pager as it arrives, just above.
            currentPageID = nil
        }
        .onChange(of: ServiceLocator.account.notice) { _, notice in
            // Hesaptan gelen cümle (tarayıcıdan dönen kanal bağlama sonucu) galerinin bildiriminde.
            guard let notice else { return }
            model.toast = notice
            ServiceLocator.account.notice = nil
        }
        .onChange(of: ServiceLocator.account.me?.subscription.tier) { _, _ in
            // Plan değişti: gizlenen kanallar ve hakkı aşan videolar artık geliyor.
            model.onPlanChanged()
        }
        .sheet(item: $model.upgradeTier) { tier in
            UpgradeSheet(account: ServiceLocator.account, initialTier: tier)
        }
        .onChange(of: model.sessionLost) { _, lost in
            guard lost else { return }
            // Hesap /me ile doğruluyor; oturum gerçekten bittiyse bu ekran kapanıyor ve oynatıcılar
            // onDisappear'da bırakılıyor. Bitmediyse galeri olduğu gibi kalıyor ve bir sonraki 401
            // yeniden sorabiliyor.
            model.sessionCheckStarted()
            onSessionLost()
        }
        .onChange(of: model.watermark) { _, _ in
            // Preview the watermark on the players themselves, so what plays here is what gets
            // exported.
            playerManager?.setWatermark(model.activeWatermark())
        }
        .onChange(of: model.watermarkStyle) { _, _ in
            // Ayarlar'da seçilen renk ve yer, sayfa açıkken arkadaki videoda hemen görünsün.
            playerManager?.setWatermark(model.activeWatermark())
        }
        .onChange(of: scenePhase) { _, phase in
            // ─── CAPTION'I GERİ KOY ─────────────────────────────────────────────
            //
            // Reels'e devredilen caption Instagram'a kadar gidemiyor: videoyu besteciye
            // taşıyan şey panonun kendisi ve Instagram onu tükettikten sonra panoda ne
            // kaldığı bizim elimizde değil. Öğenin içine koymak da, devirden sonra
            // gecikmeli yazmak da denendi; ikisi de yetmedi.
            //
            // Buradan sonrası garanti: uygulama ÖNE geldiğinde panoya yazmak her zaman
            // çalışıyor. Operatör Reels'te yapıştıramazsa uygulamaya bir saniyeliğine
            // dönüyor, caption panoya geri konuyor ve söyleniyor.
            if phase == .active {
                if InstagramSharing.restoreCaptionOnReturn() != nil {
                    model.toast = Strings.captionRestored
                }
                // A long absence leaves a stale list behind; it is read again (see isFeedStale).
                model.returnedToForeground()
                return
            }

            // Leaving the app settles the pending deletion — otherwise a swipe followed by a home
            // press would silently keep the conversation the operator meant to discard.
            if phase == .background {
                // Also notes the time, which only a real trip to the background should do:
                // pulling down Notification Centre is `.inactive` too.
                model.leftForeground()
            } else {
                model.commitPendingNow()
                // Bekleyen kaydırma kararları da anında gönderiliyor: kaydırıp ana
                // ekrana çıkmak kararı sessizce yutmamalı.
                model.commitDecisionsNow()
            }
            playerManager?.pauseAll()
        }
        .onDisappear { playerManager?.releaseAll() }
    }

    private func pager(_ playerManager: PlayerManager) -> some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: 0) {
                ForEach(model.feed) { page in
                    if let conversation = model.items.first(
                        where: { $0.key == page.conversationKey }
                    ) {
                        VideoPageView(
                            conversation: conversation,
                            page: page,
                            isActivePage: currentPageID == page.id,
                            isNextPage: nextPageID == page.id,
                            playerManager: playerManager,
                            model: model,
                            onAdvance: { advance(from: page) }
                        )
                        .containerRelativeFrame([.horizontal, .vertical])
                        .id(page.id)
                    }
                }

                // SON VİDEODAN SONRA "hepsini gördün" sayfası. Olmadığında akış son videoda
                // duruyordu ve operatör bitip bitmediğini anlamak için boşuna kaydırıyordu.
                EndOfFeedPage(
                    isActivePage: currentPageID == GalleryViewModel.endPageID,
                    stillLoading: model.loading || model.hasMore,
                    quotaReached: model.quotaReached,
                    onUpgrade: { model.upgradeTier = .channels },
                    playerManager: playerManager,
                    onNeedMore: { await model.loadMore() }
                )
                .containerRelativeFrame([.horizontal, .vertical])
                .id(GalleryViewModel.endPageID)
            }
            .scrollTargetLayout()
        }
        // Yeni müşteriler son sayfadayken gelirse ilk yeni videoya geçiliyor. Konum kimlikle
        // tutulduğu için, yoksa görünüm "son" sayfayı izler ve yeni videoların hepsinin üstünden
        // atlardı. Android bunu son sayfanın anahtarını sırası yaparak çözüyor.
        .onChange(of: model.feed.count) { oldCount, newCount in
            guard currentPageID == GalleryViewModel.endPageID, newCount > oldCount,
                  model.feed.indices.contains(oldCount) else { return }
            currentPageID = model.feed[oldCount].id
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $currentPageID)
        .scrollIndicators(.hidden)
        // Only a settled page counts. Reacting to the position as it changes would read a swipe
        // the operator dragged halfway and let go of as a page they left, and delete a customer
        // they never meant to pass.
        .onScrollPhaseChange { _, phase in
            guard phase == .idle, let currentPageID else { return }
            model.onPageSettled(pageID: currentPageID)
        }
    }

    /// Ekrandakinden sonraki SAYFA — ön belleğe alınmaya değer olan.
    ///
    /// Düz akışta bu çoğu zaman AYNI müşterinin bir sonraki videosu; eskiden
    /// her zaman bir sonraki müşteriydi.
    private var nextPageID: String? {
        guard let currentPageID,
              let index = model.feed.firstIndex(where: { $0.id == currentPageID }),
              model.feed.indices.contains(index + 1) else { return nil }
        return model.feed[index + 1].id
    }

    /// Karar verildikten sonra bir sonraki videoya geçiş; son videodan sonra
    /// "hepsini gördün" sayfasına.
    private func advance(from page: FeedPage) {
        guard let index = model.feed.firstIndex(of: page) else { return }
        let next = model.feed.indices.contains(index + 1) ? model.feed[index + 1].id : GalleryViewModel.endPageID
        withAnimation(.easeOut(duration: 0.25)) {
            currentPageID = next
        }
    }


    private func makePlayerManager() -> PlayerManager {
        let manager = PlayerManager(
            cookies: { ServiceLocator.repository.sessionCookies() },
            onError: { url, failure in
                switch failure {
                case .sessionLost: model.reportSessionLost()
                case .linkDead, .transient: model.report(failure, for: url)
                }
            }
        )
        manager.setWatermark(model.activeWatermark())
        return manager
    }
}

/// Instagram planının bu ayki video hakkı doldu: yeni videolar sunucuda bekliyor, gösterilmiyor. Hak
/// gelecek ay yenileniyor; hemen görmek için Tüm kanallar planı. Android ikizi: `QuotaReached`.
private struct QuotaReachedView: View {
    let onUpgrade: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Text(Strings.quotaReachedTitle)
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
            Text(Strings.quotaReachedBody(ServiceLocator.account.me?.subscription.quota?.limit ?? 100))
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))
            Button(Strings.planUpgrade, action: onUpgrade)
                .buttonStyle(.borderedProminent)
                .padding(.top, 12)
                .accessibilityIdentifier("quotaUpgrade")
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 32)
    }
}

/// A message over the video that takes itself away again. Android twin: `ToastHost` in
/// InAppToast.kt, which copies this look. Android draws its own for the same reason iOS has to:
/// the system toast there carries the app's icon.
struct ToastView: View {

    @Binding var message: String?

    var body: some View {
        VStack {
            Spacer()
            if let message {
                Text(message)
                    .font(.callout)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(.black.opacity(0.82), in: .rect(cornerRadius: 12))
                    .padding(.horizontal, 32)
                    .padding(.bottom, 120)
                    .transition(.opacity)
                    .task(id: message) {
                        try? await Task.sleep(for: .seconds(3))
                        guard !Task.isCancelled else { return }
                        self.message = nil
                    }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: message)
        .allowsHitTesting(false)
    }
}

/// The page after the last video.
///
/// While the server may still have more customers it only shows a spinner, and keeps asking for
/// them. Saying "all seen" and then having new videos appear under it would be wrong. When
/// nothing more is coming, it says so.
///
/// It keeps asking rather than asking once because a batch can arrive with nothing new in it
/// (customers the app already holds) while the server still says there is more. A single request
/// would then leave the spinner up for good. ``GalleryViewModel/loadMore(initial:)`` ignores calls
/// while one is in flight, so repeating it is harmless.
///
/// Pauses every player on arrival. No video page is active here, so none of them would pause
/// itself, and the last video would keep playing behind this page. Android twin: `EndOfFeedPage`
/// in GalleryScreen.kt.
private struct EndOfFeedPage: View {
    let isActivePage: Bool
    let stillLoading: Bool
    let quotaReached: Bool
    let onUpgrade: () -> Void
    let playerManager: PlayerManager
    let onNeedMore: () async -> Void

    var body: some View {
        ZStack {
            Color.black
            if stillLoading {
                ProgressView().tint(.white)
            } else if quotaReached {
                QuotaReachedView(onUpgrade: onUpgrade)
            } else {
                VStack(spacing: 0) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 56))
                        .foregroundStyle(.white.opacity(0.85))
                    Text(Strings.allSeen)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.top, 16)
                    Text(Strings.endOfFeed)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.6))
                        .padding(.top, 6)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
                .accessibilityIdentifier("endOfFeed")
            }
        }
        .onChange(of: isActivePage, initial: true) { _, active in
            if active { playerManager.pauseAll() }
        }
        .task(id: isActivePage && stillLoading) {
            while isActivePage && stillLoading && !Task.isCancelled {
                await onNeedMore()
                try? await Task.sleep(for: Self.moreRetry)
            }
        }
    }

    /// How often the page asks again while the server still says there is more.
    private static let moreRetry = Duration.milliseconds(1_500)
}
