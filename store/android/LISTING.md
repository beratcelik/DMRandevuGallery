# Cheto Gallery — Google Play listing

Package: `ai.cheto.gallery` · Account: Lega Digital · Track: **Internal testing** (team only, for now)

## Store listing (Turkish)

**App name** (max 30): `Cheto Gallery`

**Short description** (max 80, now 71):
Instagram, Messenger ve WhatsApp'tan gelen videoları tek akışta incele.

**Full description** (max 4000):

Cheto Gallery, müşterilerinizin Instagram, Messenger ve WhatsApp mesajlarıyla gönderdiği videoları
tam ekran, tek bir akışta incelemenizi sağlar.

• Tek akış: yukarı kaydırın, sıradaki videoya ya da sıradaki müşteriye geçin.
• Kanal etiketi: Messenger ve WhatsApp'tan gelenler adın yanında işaretlenir.
• Yüz ve plaka bulanıklaştırma, filigran ve küfür filtresi (bip) ile dışa aktarın.
• Telefona kaydedin, Instagram Hikaye'ye gönderin ya da Reels için hazırlayın.
• Yapay zekâ ile video için haber metni (caption) üretin.

Instagram hesabınızla giriş yapın; WhatsApp ve Messenger'ı Ayarlar'dan bağlayın.

Cheto Gallery aylık abonelikle çalışır ve ilk kullanımda ücretsiz deneme süresi sunar. Abonelik Instagram hesabınıza bağlıdır; aynı hesapla hem iPhone'da hem Android'de geçerlidir.

Abonelik iptal edilmedikçe otomatik yenilenir; Google Play > Ödemeler ve abonelikler'den yönetilebilir. Kullanım koşulları: https://cheto.ai/terms

## Graphics (this folder)

| Play field | File |
| --- | --- |
| App icon, 512×512 | `icon-512.png` |
| Feature graphic, 1024×500 | `feature-graphic-1024x500.png` |
| Phone screenshots (8, 1080×2160) | `screenshots/01-akis.jpg` … `08-kanallar.jpg`, in that order |

The screenshots (2026-11-26) are the same eight frames as the App Store set (`../ios/screenshots/`),
laid out for 2:1, and the feature graphic is in the same style as gallery.cheto.ai. Each frame
is either a real app screen or a real export, never a mock-up:

- app screens (feed, subtitles while playing, watermark preview, caption sheet, Settings) from
  the review demo account, taken by the `StoreScreenshots` UI test;
- the face, plate and beep frames are the app's own exports of stock clips (`LandingClipsExport`),
  shown as an exported video, before and after.

Everything in them is stock footage, voice-over and made-up names. **No customer data is in them**
— keep it that way when they are redone. The layout is `../frames/store.html?i=1…8` rendered with
headless Chrome at the target size (`../frames/feature.html` at 1024×500); it reads the fonts from
the server repo's `public/fonts` and the inputs listed at the top of `../ios/LISTING.md`.

## Play Console checklist (internal testing)

1. *Create app* → name `Cheto Gallery`, default language Turkish, App, Free (the app is free to
   install; it sells a subscription).
   - *Monetize → Subscriptions*: three subscriptions, each with the auto-renewing base plans
     **`monthly`** and **`yearly`** and an offer of type **free trial, 7 days, new customers only**:
     - **`gallery_ig`** (Instagram): ₺599,99 / ₺5.999,99
     - **`gallery_all`** (Tüm kanallar): ₺999,99 / ₺9.999,99
     - **`gallery_pro`** (Cheto Profesyonel): ₺2.499,99 / ₺24.999,99 — above Play's TRY ceiling
       (about ₺10.000, unverified) this needs a price-limit increase request; leave the yearly pro
       plan inactive until then.
     The ids are already in the server's productTiers. Products can only be made after the first
     AAB with the Billing library has been uploaded (any track).
   - *Setup → API access*: a service account with *View financial data* and *Manage orders and
     subscriptions*; its JSON goes into the server's `GOOGLE_PLAY_SERVICE_ACCOUNT` (server `.env`
     only).
   - *Monetization setup → Real-time developer notifications*: a Pub/Sub topic with a push
     subscription to `https://cheto.ai/api/gallery/v1/billing/google/rtdn?token=<GOOGLE_PLAY_RTDN_TOKEN>`.
   - *Setup → License testing*: add the team's Google accounts so they can subscribe without being
     charged.
2. *Testing → Internal testing → Testers*: add a list with the team's Google account e-mails.
3. *Create new release* → accept **Play App Signing**, upload `app/build/outputs/bundle/release/app-release.aab`
   (build it with `./gradlew :app:bundleRelease`; it is signed with the upload key, see README).
4. Fill the declarations Play asks for before it lets a release roll out:
   - *App access*: login is required. Sign-in is with Instagram; for review there is a hidden demo
     login: *long-press the blue logo on the login screen* and enter the demo username/password
     (`GALLERY_DEMO_LOGIN_*`, username `galeri.demo` on the server) **for an account that holds no real customer data**. Put those
     instructions in the access notes.
   - *Data safety*: the app signs in with Instagram and sends the videos it shows to the Cheto
     server (cheto.ai, the same server as dmrandevu.com); it keeps a sign-in token on the device,
     never a password. Purchase history is collected (to tie the subscription to the Instagram
     account). Nothing is sold or shared for ads.
   - *Privacy policy URL*: `https://cheto.ai/privacy`
   - *Content rating*, *Target audience* (18+), *News app* (no), *Ads* (no).
5. Roll out. Testers install from the opt-in link shown under *Testers*.

Going to **production** later is a separate step: a new personal developer account needs a 14-day
closed test first; an organisation account does not. Check which one the Lega Digital account is.
