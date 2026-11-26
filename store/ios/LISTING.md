# Cheto Gallery — App Store listing

Bundle id: `ai.cheto.gallery` · Team: `HAZ2FMYWDT` (Apple ID info@lega.digital, enrolled as an
**individual**, so the store shows the seller as "Sitki Berat Celik", not Lega Digital) · SKU:
`cheto-gallery-ios` · App Store Connect app created 2026-10-28.

## Store listing (Turkish)

**Name** (max 30): `Cheto Gallery`

**Subtitle** (max 30, now 28): `Müşteri videoları tek akışta`

**Promotional text** (max 170, can change without a review):
Instagram, Messenger ve WhatsApp'tan gelen müşteri videolarını tek akışta inceleyin; yüz ve plakayı
bulanıklaştırıp dışa aktarın.

**Keywords** (max 100, comma-separated, no spaces):
`video,galeri,instagram,whatsapp,messenger,dm,reels,hikaye,bulanıklaştırma,plaka,filigran,salon`

**Description** (max 4000):

Cheto Gallery, müşterilerinizin Instagram, Messenger ve WhatsApp mesajlarıyla gönderdiği videoları
tam ekran, tek bir akışta incelemenizi sağlar.

• Tek akış: yukarı kaydırın, sıradaki videoya ya da sıradaki müşteriye geçin.
• Kanal etiketi: Messenger ve WhatsApp'tan gelenler adın yanında işaretlenir.
• Yüz ve plaka bulanıklaştırma, filigran ve küfür filtresi (bip) ile dışa aktarın.
• Telefona kaydedin, Instagram Hikaye'ye gönderin ya da Reels için hazırlayın.
• Yapay zekâ ile video için haber metni (caption) üretin.

Instagram hesabınızla giriş yapın; WhatsApp ve Messenger'ı Ayarlar'dan bağlayın.

Cheto Gallery aylık abonelikle çalışır ve ilk kullanımda ücretsiz deneme süresi sunar. Abonelik Instagram hesabınıza bağlıdır; aynı hesapla hem iPhone'da hem Android'de geçerlidir.

Abonelik iptal edilmedikçe otomatik yenilenir; Ayarlar > Apple Kimliği > Abonelikler'den yönetilebilir. Kullanım koşulları: https://cheto.ai/terms · Gizlilik: https://cheto.ai/privacy

**Support URL**: `https://cheto.ai` · **Privacy policy URL**: `https://cheto.ai/privacy`
(cheto.ai is the same server as dmrandevu.com; both pages answer 200, and the privacy page
carries the contact address). The app always talks to `https://cheto.ai`; there is no server
field any more. **Terms of use (EULA) URL**: `https://cheto.ai/terms`; it has to be in the
description (above) or set as a custom EULA, because the app sells an auto-renewable subscription.

**Category**: Photo & Video (primary), Business (secondary). **Price**: Free to download, with
the auto-renewable subscription below.

## In-app purchase: the monthly subscription

- *Subscriptions* → group `Cheto Gallery`, six products with an introductory offer **Free trial,
  1 week** each, levels from the top: pro, all, ig.
  - `ai.cheto.gallery.pro.monthly` ₺2.499,99 · `ai.cheto.gallery.pro.yearly` ₺24.999,99 (Cheto Profesyonel)
  - `ai.cheto.gallery.all.monthly` ₺999,99 · `ai.cheto.gallery.all.yearly` ₺9.999,99 (Tüm kanallar)
  - `ai.cheto.gallery.ig.monthly` ₺599,99 · `ai.cheto.gallery.ig.yearly` ₺5.999,99 (Instagram, 100 videos a month)
  All ids are already in the server's productTiers. The pro plan's description must say it is the
  Cheto Profesyonel membership (the assistant answers DMs) and that the assistant is set up in the
  Cheto portal; the app shows its on/off state in Ayarlar. A later price rise above
  ₺300 a month (₺3.000 a year) needs existing subscribers' consent, so raise in small steps.
- *Users and Access → Integrations → In-App Purchase*: make a key; its key id, the issuer id and the
  `.p8` contents go into the server's `APPLE_IAP_KEY_ID`, `APPLE_IAP_ISSUER_ID` and
  `APPLE_IAP_PRIVATE_KEY` (server `.env` only, never a tracked file).
- *App Information → App Store Server Notifications*: production and sandbox URL
  `https://cheto.ai/api/gallery/v1/billing/apple/notifications` (version 2).
- The subscription is submitted together with the first build that sells it, and needs its own
  review screenshot (the paywall).

**Copyright**: `2026 Sitki Berat Celik`

## Screenshots

The one required slot is **iPhone with Dynamic Island (medium display)**: 6.1" or 6.3", portrait
1179×2556 or 1206×2622, 3 to 10 of them. App Store Connect uses that set for every other iPhone
size. (The 6.9" slot is optional now.)

The set to upload (2026-11-26) is in this repository, eight frames in order:

- `screenshots/6.3/01-akis.jpg` … `08-kanallar.jpg`, 1206×2622, for the required slot;
- `screenshots/6.9/…`, 1320×2868, the same frames for the optional 6.9" slot.

They replace the four uploaded on 2026-10-28, which showed copied real `trafik_cezasi` videos and
were never in the repository. These are all stock footage, voice-over and made-up demo names, so
they can be. Each frame is a real app screen or a real export, never a mock-up:

| # | Frame | Source |
| --- | --- | --- |
| 1 | Akış | app screen, demo account, first video (`StoreScreenshots`) |
| 2 | Yüz | the app's export of a stock street clip, before/after (`LandingClipsExport`) |
| 3 | Plaka | the app's export of a stock traffic clip, before/after |
| 4 | Altyazı | app screen, subtitles while playing |
| 5 | Küfür bipi | the app's export with the beep, plus the measured beep window |
| 6 | Filigran | app screen, watermark preview |
| 7 | Açıklama | app screen, a caption the server really wrote from a demo DM conversation and the video (İstanbul/Kadıköy) |
| 8 | Kanallar | app screen, Settings |

To redo them: run `StoreScreenshots` in the iPhone 17 Pro Max simulator (status bar overridden to
9:41) and `LandingClipsExport` on an emulator, put the screens and stills next to
`../frames/store.html` under the names it reads (`app-feed.png`, `app-subtitles.png`,
`app-watermark.png`, `app-caption.png`, `app-settings.png`, `face-split.jpg`, `plate-split.jpg`,
`censor-after.jpg`), render `store.html?i=1…8` with headless Chrome at 1320×2868 and scale to
1206×2622 with `sips -z 2622 1206`.

## App Privacy (App Store Connect → App Privacy)

Matches `ios/DMRandevuGaleri/PrivacyInfo.xcprivacy`:

- Data collected: **Identifiers → User ID** (the Cheto account the person signs in with), linked to
  the user, used for **App Functionality** only, not for tracking.
- Nothing else is collected from the user. The videos and names the feed shows are the salon's
  customers' messages, fetched from the salon's own server; the app adds nothing to them.
- No tracking, no ads, no third-party SDK.

## Age rating

Answer the questionnaire truthfully. The feed shows customers' videos unmoderated, including
traffic fights (`trafik_kavgasi`), so expect a high rating (Play was set to 18+).

## Export compliance

`ITSAppUsesNonExemptEncryption = NO` is in `Info.plist` (HTTPS only), so App Store Connect does
not ask on each build.

## App Review: sign-in

The app signs in with Instagram only, and a reviewer cannot be expected to own an Instagram
business account. A **hidden demo login** exists for them: a long press on the logo on the login
screen opens a username/password dialog (server: `POST /api/gallery/v1/auth/password`, enabled by
`GALLERY_DEMO_LOGIN_*`, username `galeri.demo`). The demo account is entitled without a purchase, so the reviewer reaches the
feed; they can still open the paywall's purchase sheet in the sandbox. **Never give them a real
account.** The reviewer will swipe through the feed, and:

- moving to another customer **deletes** the customer left behind from the server, five seconds
  later, so a reviewer on a real account erases real conversations;
- on `trafik_cezasi`, a right swipe **reports the video to real officers**.

The review account must therefore be a gallery-only admin (made on `/admin/admins`) whose only
Instagram account is a demo one holding generated videos and made-up names, never
`trafik_cezasi`. Because each review run deletes what it swipes past, the demo conversations
need to be put back before every submission, or the next reviewer finds an empty feed and rejects
the app for having no content. Say so in the review notes, in English:

> The app normally signs in with Instagram. For review, long-press the blue logo on the login
> screen and enter the demo username and password below. The feed shows videos that a business's customers sent it
> over Instagram, Messenger and WhatsApp. Swipe up for the next video. Moving past a customer's
> last video removes that customer from the list (this is the intended workflow: reviewed
> conversations are cleared). The account holds demo data only.

## Checklist

1. **Accept the updated Apple Developer Program License Agreement** (developer.apple.com/account).
   Until then App Store Connect will not take new submissions. The deadline shown was 2026-10-29.
2. Build: `1.1 (3)` (server default `https://cheto.ai`) is the one attached; `1.1 (2)` was
   uploaded first, the same day. `1.2 (4)` (the İhbar swipe on WhatsApp videos too) is archived,
   not uploaded: it goes up once 1.1 is out of review. It is 1.2, not 1.1, because App Store
   Connect refuses a new build of a version it has already approved. For the next one raise `CURRENT_PROJECT_VERSION` in the
   project (App Store Connect refuses a repeat), then Product → Archive → Distribute App → App
   Store Connect, or the `xcodebuild` lines in `ios/README.md`.
3. **TestFlight** (team only, like Play's internal testing): add the team as App Store Connect users
   (Users and Access), then TestFlight → Internal Testing → add them. No review is needed.
4. **App Store**: fill the listing above, add screenshots, App Privacy, age rating, pricing and
   availability. For the EU, either give trader status (Digital Services Act) or leave the EU out
   of availability. Add the demo account and notes under App Review Information, pick the
   build, then submit. Run `scripts/seed-review-demo.js` on the server (DMRandevu repo) first.
