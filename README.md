# Cheto Gallery

Android client for the DMRandevu media gallery: a full-screen feed of the videos customers
sent in over Instagram DM, Facebook Messenger and WhatsApp, for triaging them into Stories and
Reels. One account's feed mixes all three; a Messenger or WhatsApp conversation is marked with a
small label beside the name, and only Instagram names carry an @.

One flat vertical feed: every page is a video. Swiping up moves to the next video and, past a
customer's last one, to the next customer. There is no delete button — **moving forward past a
customer deletes the one you left**, after a five-second grace period in which swiping back
cancels it. Deleting only clears the conversation from the server's Redis; the DM itself and
its media are untouched, on whichever app it arrived.

A delete only goes through if the customer has not written since the phone loaded them: it
carries `seenUntil`, the time of the customer's last message as the phone received it
(`lastCustomerAt` on each gallery item). If they wrote again in the meantime, the server keeps
the conversation (409), the app says "… yeni mesaj gönderdi — silinmedi", and the customer comes
back at the end of the feed with what they sent. The phone's list can be hours old — two phones
clear the same account, or one sat in the background overnight — and without this, moving past a
customer on it erased videos nobody had seen. For the same reason, coming back to the app after
**10 minutes or more** in the background reads the feed again from the top, as a fresh launch
does; a shorter trip (posting a Reel) keeps your place. Against a server too old to send
`lastCustomerAt`, deletes are unconditional, as before.

The İhbar calls (status, approve, dismiss) go to the signed-in DMRandevu session at
`/admin/ihbar/…`, which forwards them to the Trafik İhbar server with a device token held on that
server (`IHBAR_DEVICE_TOKEN`). The phone carries no İhbar address and no token. Every other account
and channel keeps download, Story, Reels, caption, face and plate blur, the watermark, subtitles and
the swearing filter; only the swipe and the status chip are İhbar's. There is deliberately no
"dismiss all": a video is marked "not a violation" one at a time.

The horizontal axis is the decision (on the `trafik_cezasi` account only, and only for videos
from a channel the İhbar server ingests): **swipe right to report the video as a traffic violation,
swipe left to dismiss it**. The app asks which channels those are when the feed opens
(`GET /admin/ihbar/kanallar`, answered by İhbar through the DMRandevu session; today Instagram and
WhatsApp, which DMRandevu forwards to İhbar). If that answer does not come, only Instagram swipes,
as before. A video from any other channel (Messenger today) has no record there to approve; on
those the card does not move. The list lives on the server so that a new channel opens without a
store release. The request is held for
three seconds behind an undo chip, and swiping back onto the page cancels it too. Dismissing a
video that belongs to a multi-video report removes only that video; the report stays up with the
rest of its evidence. Dismissing one that was already approved retracts it from the officers it
reached, and rides the same three-second window as any other dismiss — nothing asks first,
because retraction sends the officers no notice of its own; the record simply stops being
visible to them.

Per video: save to the phone gallery, hand straight to Instagram Stories, prepare for Reels,
or generate an AI caption.

The watermark is switched on and off with its button on the filter rail; how it looks is picked
once, in Settings. Four colours — a dark band with white text (the original), black on yellow,
black on white, and white text with a shadow and no band — and three places: drifting around the
frame (the default), fixed at the top just below the Reels header, or large and faint in the
centre. Drifting stays the default because a fixed watermark is one crop away from gone. The
choice is stored as `watermark_look` / `watermark_placement`, with the same values on both
platforms; an unknown or missing value falls back to the original look, so an update changes
nothing until someone picks. The player shows the chosen style through the same overlay the
export uses, and `WatermarkLayout` (`WatermarkStyle.kt` / `WatermarkStyle.swift`) holds the
placement maths both share.

Settings covers the video, so the watermark section opens with a preview of its own: a still of
the video on screen, at the moment it was paused on, with the label drawn over it as the export
would draw it — the same label image, size and place, drifting at its real pace when drifting is
picked. The still is read from the source rather than from the screen, because with the
watermark on the screen already carries the old label. Until it arrives, or if it cannot be read,
the preview sits on a plain gradient.

## Planla (API publishing)

On the `trafik_cezasi` account only, the action row has a fifth button, **Planla**. It exports the
video with the filters that are on, generates the Reels caption as the Reels button does, and
uploads both to the server, which puts the video in a queue. The server then publishes the queue
to Instagram as Reels, one at a time and back to back, inside the window set in **Settings →
Otomatik paylaşım**: the days of the week and an hour range (Turkish time, end hour excluded). The
next video starts as soon as the last one is published; there used to be an "İki paylaşım arası"
setting, which the owner had removed (the server still sends `intervalMinutes` for Gallery 1.2,
and ignores it). There is no posting limit of our own; Instagram's own 24-hour publishing limit
makes a video wait in the queue rather than fail. The toast says the video's place in the queue
and its expected time. Settings lists what is waiting and what failed (published videos leave the
list), takes a waiting video back ("Sıradan çıkar"), and shows a video's whole caption: while it
is still waiting, the caption can be changed there ("Açıklamayı düzenle",
`PATCH /admin/gallery-publish/queue/:id`).

If the caption cannot be generated the video is **not** queued: unlike the Reels hand-off, nobody
looks at it again before it goes out.

Why only that account: publishing through the API needs Meta's `instagram_business_content_publish`
permission. Until Meta grants it through App Review, only accounts with a role on the Meta app can
hold it, and today that is `trafik_cezasi`. The account list is in two places that must agree:
`PublishAccount` (`PublishAccount.kt` / `PublishAccount.swift`) hides the button and the Settings
section elsewhere, and the server's `GALLERY_PUBLISH_IG_IDS` refuses everyone else. The button also
needs the server to answer `GET /admin/gallery-publish` with `enabled`, so it stays hidden against
a server without the feature. When the account's token lacks the permission, Settings says so in
red and the queue waits; the token is replaced from the Meta dashboard, not from the app.

"Planla düğmesini göster" in the same section hides the button (for filming the promo video)
without stopping the queue. The server side is DMRandevu `routes/galleryPublishRoutes.js`,
`utils/galleryPublishJob.js` and `utils/publishWindow.js`.

## Server

The app is a client for DMRandevu at **`https://cheto.ai`**, always: the address is not asked
for anywhere. It has no backend of its own and stores nothing but its sign-in token and the
person's choices. Sign-in, the account and the subscription go through `/api/gallery/v1`
(server: `routes/galleryAppRoutes.js`); the gallery itself still uses `/admin/media-gallery-page`,
`/admin/media-proxy`, `/admin/generate-caption`, `/admin/transcribe`,
`DELETE /admin/conversation/:salonId/:clientId` and, on the publishing account,
`/admin/gallery-publish` (window, upload, queue). The server turns the app's token into a scope
of exactly one Instagram account for those routes; every other admin route answers 403.

Videos are never fetched from Meta's CDNs directly; they stream through the server's
media proxy, which checks the token and handles range requests.

The app treats every video address as opaque and hands it to the proxy as it came. Instagram and
Messenger addresses are CDN urls. A WhatsApp video has none — the webhook delivers a media id whose
download needs the business's token — so the server names it `wa-media://{salonId}/{mediaId}` and
the proxy resolves it through Graph on each request. Meta keeps an inbound media id downloadable
for **7 days**, so a WhatsApp video older than that is not in the feed at all (an Instagram link
can die sooner; that still shows as an expired link). Each item's `channel`
(`instagram` / `facebook` / `whatsapp`) decides the header and, with the İhbar channel list above,
the decision axis; against a server
too old to send it, the app reads the `fb:` / `wa:` prefix of the client id instead.

### Signing in: Instagram only

The login screen has one button, **Instagram ile giriş yap**, the same Instagram Login the Cheto
business app uses. There is no server address, username or password field.

1. The app makes a PKCE verifier (`data/Pkce`), keeps it on disk (`SessionStore`; Android may kill
   the process while the browser is open) and sends its challenge to `POST /auth/start`.
2. The returned Instagram authorization page opens in a browser tab (Custom Tab on Android,
   `ASWebAuthenticationSession` on iOS). A web view would not do: Meta refuses its login inside
   one, and it would not have the person's Instagram session.
3. After Instagram the server sends the tab back to `ai.cheto.gallery://auth?code=…`
   (`data/DeepLinks`); the app trades the code and the verifier for a token at `POST /auth/token`.
   The code alone is useless to any other app that catches it.

The token is sent as `Authorization: Bearer` to cheto.ai only (never to a CDN), on Android by
the OkHttp interceptor in `ServiceLocator`. A 401 does not sign out by itself: the app asks `/me`
first and returns to the login screen only when that is refused too (a CDN's refusal relayed by
the media proxy once signed people out over one unplayable video). A network failure keeps the
session (the "Sunucuya ulaşılamadı" screen).

A first Instagram sign-in creates a **gallery-only** account on the server: the chatbot,
comment replies and booking are off and locked (`chatbotAllowed: false`), and incoming
Instagram, WhatsApp and Messenger messages are only recorded for the gallery. The chatbot will be
opened later together with Cheto.

**Review demo login:** store reviewers cannot open an Instagram business account, so a long press
on the logo opens a username/password dialog. The Gallery has its own demo sign-in,
**`galeri.demo`** (`GALLERY_DEMO_LOGIN_*` on the server; the password is only with the owner and in
the store review forms), which opens a demo account of made-up followers' dash-cam clips on the
all-channels plan, so a reviewer can also try the pro plan's purchase in the sandbox. Nobody else
sees the dialog.

### Subscription

The app sells **three plans** (`PlanTier`), each monthly or yearly with a **7-day free trial**:

| Plan | What it opens | Monthly | Yearly (10 months) |
| --- | --- | --- | --- |
| Instagram (`ig`) | Instagram videos only, **100 a month** | ₺599,99 | ₺5.999,99 |
| Tüm kanallar (`channels`) | Instagram, WhatsApp and Messenger videos | ₺999,99 | ₺9.999,99 |
| Cheto Profesyonel (`pro`) | all of it plus the Cheto assistant | ₺2.499,99 | ₺24.999,99 |

On Play these are the subscriptions `gallery_ig`, `gallery_all` and `gallery_pro`, each with the
base plans `monthly` and `yearly`; on the App Store `ai.cheto.gallery.{ig,all,pro}.{monthly,yearly}`
in one subscription group (levels pro > all > ig, so App Store handles up- and downgrades). Prices
live in the store consoles; the paywall shows what the store returns and works out the yearly
discount and per-month figure itself (`SubscriptionOffers.savingsPercent`, iOS `SubscriptionPlans`).

- **Instagram plan:** the server gives the feed Instagram conversations only and counts each video
  the first time it reaches the app in a calendar month (`utils/galleryQuota`, keyed by
  conversation and send time so a renewed CDN link is not counted twice). Past 100 the page says
  `quota.reached` and the feed ends on "Bu ayın video hakkı doldu" with an upgrade button.
  WhatsApp and Messenger rows in Kanallar are locked behind "Yükselt"; the server refuses their
  connect pages too.
- **Cheto Profesyonel is one membership.** Bought in the Gallery app it counts as Cheto
  membership everywhere (the assistant, the portal, the business app: `BillingManager.getEntitlement`
  asks `galleryBilling.storeProFor`), and a Cheto Profesyonel or Premium paid on the web opens the
  Gallery's pro plan with no store purchase. The app then sells nothing (`PlanTier.canBuyHere`), as
  it does not when the subscription was bought in the other store.
- **The plans are sold on the web too** (owner, 2026-11-25): customers the owner finds himself sign
  up on **gallery.cheto.ai** (until that name points at the server, `cheto.ai/gallery`) and pay
  through Cheto's own checkout, so no store commission is paid on them; people who find the app in
  a store keep buying there. The web prices are ₺599 / ₺999 a month (yearly ten months), Cheto
  Profesyonel at its cheto.ai price. A web sign-up gets **7 days of Tüm kanallar** once per
  Instagram account, with no card. The server reports a web plan or trial as `source: "web"` with
  its own `tier`, `autoRenew: false` (renewed by hand on the web), and `trial: true` during the
  trial. The app sells nothing over it, and the paywall says where it came from without naming the
  web address (`PlanTier.elsewhere`): the stores forbid steering to another way to pay from inside
  the app. The server will not sell a Gallery plan over a paid Cheto plan, which it would replace.
- **The assistant** shows in Ayarlar as on or off. Without the pro plan, "Cheto Profesyonel'e geç"
  opens the plan sheet on pro; with it, "Asistanı kur ve aç" opens the portal's settings in the
  browser.
- On Play a plan change replaces the running subscription (`SubscriptionUpdateParams`): up or to
  yearly at once, down at the end of the period. The subscription belongs to the **Instagram
account**, not the phone or the store account: the server verifies every purchase with Google or
Apple (`POST /billing/google`, `/billing/apple`), binds it to that account, and answers the
gallery routes with **402** when it has lapsed. So a subscription bought on an iPhone opens the
Android app too, and the server stops collecting new videos for an account without one.

- `AccountGate` (pure, tested on both platforms) decides the screen: login, paywall or gallery.
  The decision is the server's `subscription.entitled`; managed accounts (ours, such as
  `trafik_cezasi`) and the review demo are always entitled.
- The phone never acknowledges a Play purchase itself: the server does, after binding it. A paid
  but unverified purchase (app killed, no network) is shown to the server again, silently, every
  time the paywall opens, because Play refunds an unacknowledged purchase after three days.
- The purchase carries the account's tag (`obfuscatedAccountId` on Play, `appAccountToken` on
  iOS); the server refuses a purchase made for another Instagram account.
- The paywall shows the price, the period, the trial (only when the store offers it to this
  person: `SubscriptionOffers`), the auto-renewal terms, restore, the terms of use
  (`https://cheto.ai/terms`) and the privacy policy, as both stores require.

### Settings

The gear in the top-right corner opens **Settings**: the Instagram account and the subscription
(with "Aboneliği yönet" for Play), **Kanallar**, the watermark and subtitle styles, 9:16 export, sign out, the
privacy policy and terms (`https://cheto.ai/privacy`, `https://cheto.ai/terms`, the same pages
as the store listings; Play and the App Store both require them to be reachable from inside the
app), and the version.

**Kanallar** connects WhatsApp and Messenger. Those are Meta's own pages (Embedded Signup,
Facebook Login), so the server opens a one-time web session (`POST /web-session`) and the page
opens in a browser tab; when it is done the server returns to `ai.cheto.gallery://return?msg=…`,
the app shows the message and re-reads the account. Instagram can be reconnected the same way
when its token expires.

Signing out revokes the token on the server and clears everything of the previous person
(loaded conversations included), so the next sign-in, as anyone, starts clean. The subscription
stays with the Instagram account.

## Build

Needs the Android SDK (compileSdk 36) and JDK 17+. `gradle.properties` pins the JDK path to
the one Android Studio ships on macOS — change it for other machines.

```sh
./gradlew assembleDebug
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

### Release build (Google Play)

Package `ai.cheto.gallery`. The release is signed with an **upload key that is not in the
repository**: Gradle reads `~/.cheto-signing/keystore.properties` (keystore path, alias and
passwords) and, without that file, simply builds the release unsigned. Back that folder up — with
Play App Signing a lost upload key can be reset through Play support, but it is a detour.

```sh
./gradlew :app:bundleRelease     # app/build/outputs/bundle/release/app-release.aab
```

Raise `versionCode` in `app/build.gradle.kts` for every upload; Play refuses a repeat. Store
texts and graphics, and the Console checklist, are in `store/android/`.

A **debug** build can be pointed at a server on the development machine (release builds always
use cheto.ai). Forward the port over USB and pass the address once; an empty value goes back to
cheto.ai, and changing it signs out:

```sh
adb reverse tcp:3111 tcp:3111
adb shell am start -n ai.cheto.gallery/com.dmrandevu.gallery.MainActivity --es server http://127.0.0.1:3111
adb shell "am start -n ai.cheto.gallery/com.dmrandevu.gallery.MainActivity --es server ''"   # back to cheto.ai
```

## Notes

Reels opens its composer directly, and getting there was **not** a Meta approval. "Sharing to
Reels" stopped being a closed programme in October 2023: it is self-serve, has no App Review
submission, requests no permissions and needs neither Business Verification nor a Play Store
listing. What it does need is a Meta App ID belonging to this app, riding on the intent as
`com.instagram.platform.extra.APPLICATION_ID`, with that Meta app switched to **Live** mode.

The app's ID is `1059486250258693`, in `InstagramSharing.META_APP_ID` (Android) and
`InstagramSharing.metaAppID` (iOS). Before it, the code carried `685976850839286` — a public
sample from Meta's own documentation, registered to nobody here — which is why Instagram used to
answer a hand-off with a message of its own about the app not being supported or verified. That
ID rides on **both** the Stories and the Reels hand-off.

Two things gate it, and neither is visible from inside this app:

- **The Meta app must be Live**, not in Development mode. In Development only accounts holding a
  role on the app clear the gate, so testing with your own Instagram account proves nothing. Test
  with a phone signed into an account with **no role** on the app.
- **Leave Google Play Package Name empty** in the Meta dashboard unless the build is actually
  public on Play. Meta's compliance crawler fails an unreachable one and can degrade the app.

Both Reels buttons — the one in the bottom bar and "Reels olarak paylaş" in the caption sheet —
export the video, put the generated caption on the clipboard and then open the composer. The
bottom-bar one **also drops a copy in the phone gallery** on the way, without exporting twice.

That copy is the recovery path, because a refused App ID **cannot be detected from here**.
`openReelComposer` returns false only when Instagram does not answer the intent at all; a
rejection happens inside the composer, after the hand-off has already succeeded. Without the
gallery copy the operator would be left with an error dialog and nothing to pick.

`REELS_COMPOSER_ENABLED` / `reelsComposerEnabled` gates the caption sheet's button only. The
bottom-bar button always tries the composer and falls back to opening Instagram plain, where the
video is waiting in the gallery.

No Instagram hand-off accepts a caption on any surface, the Reels composer included, which is
why the caption is generated first and travels via the clipboard — Instagram is only opened once
there is something to paste.

Stories has no ID-free path at all, which is why it was the button that showed Instagram's
complaint first. No Instagram share intent accepts a caption on any surface, which is why
captions travel via the clipboard.

The video must also be within Instagram's envelope: 1080p, 3 to 60 seconds, H.264/H.265 in
MP4/MOV/WebM, and on iOS no larger than 50 MB.

## Orientation

The first launch of an install shows a full-screen tour of the gestures and the buttons,
dismissed with "Anladım". The flag is the **tour revision** it was last shown for
(`tour_shown_build`, the same key string on both platforms), not a plain boolean: changing
`TOUR_REVISION` (Android) / `tourRevision` (iOS) when the gestures change shows it once more.
It is deliberately not the app version, which Play makes us raise for every upload; it stays at
`"1.0+1"`, the value phones stored when it was still the version, so updating the app does not
bring the tour back.

The tour drops the swipe-left / swipe-right rows on accounts where the decision axis is inert,
because teaching a gesture that does nothing is worse than teaching nothing.

## Altyazı (subtitles)

A fifth filter: the speech is written over the video while it plays, and burned into the export.
Off by default; the toggle is the subtitles icon on the filter rail, and Settings picks one of
three looks, previewed over a still of the video on screen:

- **Klasik** — white with a black outline, low in the frame, up to two lines.
- **Kutulu** — white on a translucent dark box, same place.
- **Kelime kelime** — large, a few words at a time, a little below the middle, the word being said
  in yellow (Reels style).

How it works, and why:

- **Transcribed on the server, not the phone.** The apps first ran whisper themselves. The small
  model wrote "suzu ki svift" for "Suzuki Swift" on a real clip and missed most of a noisy dashcam
  one; medium heard them but would take about four minutes for a 30-second video on an iPhone 11,
  which rules out showing subtitles while the video plays. The phone now copies the audio track out
  of the video (about 1 MB a minute, no re-encode on Android) and posts it to
  `POST /admin/transcribe?salonId=…`; the server answers with `{ words: [{ text, startMs, endMs }] }`.
- **ElevenLabs Scribe on the server.** With `ELEVENLABS_API_KEY` set the server uses Scribe v2; on
  a 32-second argument at a car window it wrote every sentence right, punctuated, in 1.3 s —
  including one both whisper models missed — and times every word itself. Without the key it falls
  back to OpenAI `whisper-1` (the one OpenAI model with word timings, announced to shut down on
  2027-02-26). The code is `src/api/speechTranscription.js` in the DMRandevu server.
- **One transcript per video, shared.** `Transcripts` keeps the words by the video's URL: the
  export waits for the same request or takes the finished result, so the operator never waits twice
  and the server never pays twice. A failed request is not kept; the "Altyazı alınamadı" note on the
  video retries on tap. The request outlives a swipe away, so coming back finds the subtitles ready.
  Waiting is silent: there is no "hazırlanıyor" note, the subtitles simply appear when the words
  arrive (the owner did not want a background job in front of every video's first seconds).
- **Asked for at the fifth second, once.** A video's speech is requested by itself only after it has
  played for 5 seconds (`SpeechPrefetch`, paused time not counted): the operator decides in the first
  three seconds whether a video is worth sharing, and two more are the time to act. Asking the moment
  a video appears paid ElevenLabs (and the caption model) for every video swiped past in two
  seconds. Anything the operator asks for directly does not wait: turning subtitles on for that
  video, opening the caption sheet, downloading or sharing.
- **The caption hears the video too.** At the same fifth second the caption is written in the
  background (`Captions`), and `POST /admin/generate-caption` carries the transcript next to the
  follower's message: people in the video often say what happened while the message only says
  "look at this car". When the sheet opens the caption is usually there already; if not, it waits for
  the same request. The server writes it for any kind of page from the DM conversation (both sides)
  and the speech only, answers in JSON and checks it before it leaves (`utils/captionCheck.js` in
  the DMRandevu server): talk to the operator, a placeholder or an empty location line is asked for
  again once with the reasons and refused if it is still not ready to post. A caption regenerated with the operator's own sentence is never cached and also
  gets the speech. A failed transcription does not stop the caption; it is then written from the
  message alone.
- **Playback draws, export burns, same pixels.** While playing, the subtitle is drawn over the
  player by `SubtitleRenderer` at the video's own size and placed by `SubtitleLayout` inside the
  video's on-screen rectangle; the export burns the same image at the same place. It is drawn over
  the player rather than run through the player's effect pipeline (as the watermark is) because
  subtitles arrive mid-playback, and installing an effect then would stop and restart the video.
- **Beeped words are masked.** With the swearing filter on, any word the lexicon flags is written
  as its first letter and stars ("s********"); in the export, any word a beep touches too.
- **Silence stays silent.** whisper writes "[MÜZİK ÇALIYOR]", "(alkış)", speaker-change dashes and,
  on Turkish audio with no speech, its training-data signature "Altyazı M.K."; none of it reaches
  the picture.
- **Placement clears Reels' chrome.** The bottom quarter of a Reel is covered by the account name,
  caption and audio line, so the classic and boxed subtitles sit with their bottom edge above it.
  Long cues are split into two even lines by `SubtitleCues.displayText`, in shared code, so both
  platforms break in the same place.
- **No speech means no subtitles, not a failure.** A clip with nothing to say is exported with the
  other filters as usual. A transcription that fails fails the export like any other filter.

## 9:16 export

Settings has "Her zaman 9:16 dışa aktar", off by default. Off, every video leaves the app in its own
format. On, a video that is already 9:16 is left exactly as it is (no re-encode when nothing else is
asked for), and any other video is centred, uncropped, in a 9:16 frame whose empty part is black,
white or the video itself blurred and darkened (`vertical_fill`: `siyah`, `beyaz`, `bulanik`). The
choice is stored as `export_vertical` / `vertical_fill` and read at export time, so it applies to
download, Story, Reels, the caption sheet's share and Planla alike. Settings previews it over a still
of the video on screen.

- **Never cropped, never enlarged.** A landscape, square or 4:5 video spans the frame's width with
  bars above and below; one taller than 9:16 (a phone screen recording) spans its height with bars at
  the sides. The frame is at most 1080 wide; the video is only ever scaled down. `VerticalFrame`
  holds the sizes, tested on both platforms; anything within 1 % of 9:16 counts as 9:16.
- **The frame comes after the picture, the title after the frame.** Face and plate mosaics,
  subtitles and the watermark are burned into the video's own picture first, exactly as the player
  shows them; the frame then adds the fill around it. When the frame leaves bars above and below the
  video (landscape, square, 4:5), the title is burned last, into the frame, and by itself it sits in
  the bar just above the video (see "Başlık"). A video taller than 9:16 gets bars at the sides, and
  its title stays on the picture.
- **One pass.** Android draws it in a GL effect (`VerticalFrameEffect`): inside the video's rectangle
  the source, outside it a flat colour or the source scaled to cover the frame and blurred with a 9×9
  Gaussian kernel. iOS does the same in the Core Image pipeline with `CIGaussianBlur` at the same
  sigma and sets the composition's render size to the frame.

## Başlık (title)

A headline the operator writes for one video, shown over its first four seconds with an
eye-catching entrance and burned into the export (download, Story, Reels, the caption sheet's
share and Planla alike). The "T" button on the filter rail opens a sheet with the text, four styles
and a preview of the chosen one playing in a loop over a still of the video. The button is bright
while the video has a title; the same sheet edits and removes it.

- **Köşeli** — the owner's example, a Reels news page: a thick red bar on the left, each line in its
  own white box with black heavy type. The bar opens from its middle and the boxes slide out from
  behind it, slowing down; because the boxes cover the bar's right part, it reads as a "[".
- **Fosforlu** — yellow boxes, black type; each line opens left to right like a highlighter, one
  after another.
- **Patlama** — no boxes, large white type with a black outline; the words pop in one by one,
  overshoot and settle.
- **Flaş** — centred red boxes, white type; the block slams down from 1.5× size, flashes white on
  impact and shakes for a moment.

How it works, and why:

- **One title per video, in memory.** Titles are kept by page id (`conversationKey#mediaIndex`) in
  `GalleryViewModel.titles` and do not carry over to the next video, because a headline describes
  one video. They are not stored: a title is written just before sharing, and an old one silently
  coming back on the same video the next day would be worse than losing it. The last style used is
  stored (`title_style`, ids `koseli`/`fosforlu`/`patlama`/`flas` on both platforms) and comes up
  selected next time.
- **Four seconds, from the start.** The example's headline left after about three seconds; the
  title is the hook, and once the viewer knows what they are watching it gets out of the picture.
  It runs on the video's own clock, so a looping video shows it again, as Instagram will.
  `TitleMotion` holds every timing and easing, tested on both platforms.
- **The operator's line breaks are kept.** "Sonunda Kaynakçılar / Öğrenci çocukları da / İsyan
  ettirdi!" is broken where it was typed; longer lines wrap at word boundaries (`TitleText`, shared
  rules with the measuring left to each platform), and anything over four lines, or a word wider
  than the frame, shrinks the type down to 60 %. Letter case is left as typed (a Turkish "i" is the
  writer's business).
- **It finds its own place, or goes where it is dragged.** By default the title sits just under the
  Reels header (12 % from the top), below a watermark fixed at the top. With 9:16 export on and a
  video that leaves a bar above it, the title moves into that bar, resting on the video's top edge,
  if it fits (`TitleLayout.autoTop`); the owner wanted it on the black, not on the picture. The
  player draws it there too, in the black above the video. The sheet's preview shows the same frame,
  and the title can be dragged there with a finger; the place is kept with the title as fractions of
  the frame (`TitlePosition`), clamped so it never leaves the frame, and "Konumu sıfırla" goes back
  to automatic. Dragging happens only in the preview, never on the playing video, where a sideways
  swipe reports a violation and a vertical one changes customer.
- **Playback draws, export burns, same pixels.** As with subtitles, `TitleRenderer` draws the title
  at the video's own size over the player while it plays and into the export (`TitleOverlay`),
  placed by `TitleLayout`: just under the Reels header (12 % from the top), or below the watermark
  when it is fixed at the top, since the watermark is burned over everything. Text is drawn from the
  glyphs' merged outlines: the system fonts are variable and their glyphs overlap, so stroking the
  text directly drew black lines inside Patlama's letters.

## Küfür filtresi (profanity beep)

A fourth export filter: Turkish swearing is replaced with a beep, while the background sound keeps
playing underneath. Off by default; the toggle is the speaker icon on the filter rail down the right
edge, and it only switches the filter on and off. There used to be a by-hand mode (hold the toggle,
then mark the swearing on the scrubber with a hold-to-mark button); Scribe catches the swearing well
enough that the owner had it removed, together with the scrubber that stayed up while the filter was
on.

How it works, and why it is built this way:

- **The swearing is found in the server's transcript.** The same words the subtitles use
  (`media/speech/Transcripts`, ElevenLabs Scribe behind `/admin/transcribe`) go through
  `ProfanityLexicon`, which still decides what counts. Until November 2026 the phone listened
  itself, with whisper.cpp: base and small models, separate passes for words and for timings
  (whisper would not give good words and good times at once), a 0.75× pass, Needleman–Wunsch
  alignment between them and a second pass around each hit to place it. It took about 75 s for a
  35 s clip on a Galaxy S22+, needed 320 MB of models, and even so small wrote "Ama ne kodumu" for
  the operator's "Amına kodumun" while base timed it 700 ms early. Scribe wrote it as said, timed to
  within 160 ms, in a second and a half. That code is in the git history before the commit that
  removed it.
- **The beep is padded by what was measured.** Scribe starts "Amına" at 30.84 s; cutting the audio
  by hand finds the phrase from 30.68 s (the opening consonant). Each word gets 200 ms either side
  and 350 ms after it (`CensorWindows.SPEECH_PAD_US`, `RESIDUAL_ALLOWANCE_US`), which beeps
  30.64–32.07 s on that clip: the whole 1.1 s phrase in 1.43 s.
- **No transcript, no export.** A transcription that fails fails the export; the filter never
  quietly hands over a video it did not listen to.
- **Separation is windowed.** Only the censor windows go through the UVR model, so the cost is
  proportional to how much swearing there is rather than to the length of the video.

Measured on the 35 s clip: the whole export (separation and encode included) takes 33 s on a Redmi
Note 10 Pro and 12 s on an iPhone 11.

The separation model is the only download: UVR-MDX-NET-Voc_FT (67 MB) comes down on Android the
first time the filter is switched on, into `filesDir/censor-models`, checked by size and SHA-256;
the whisper models older versions left there are deleted. iOS ships it as `VocalSeparator.mlpackage`
and deletes the old speech models at start.

**Vocal separation model: UVR-MDX-NET-Voc_FT, by the Ultimate Vocal Remover project
(Anjok07 and aufr33), MIT with attribution requested.**

### Tests

Unit tests run anywhere. The device tests need clips pushed by hand, since they are customers'
videos and are not committed:

```
adb push clip_with_swearing.mp4 /data/local/tmp/censor_test.mp4
adb push clip_without.mp4       /data/local/tmp/censor_clean.mp4
```

`CensorAudioExportTest` feeds the clips' Scribe transcripts (fixed in the test, so no network) and
asserts the beep covers the swearing, that 1 kHz dominates inside the
window and not outside, and that a clip with speech but no swearing is left completely untouched.

`SubtitleExportTest` swaps the server for a fixed word list and checks the subtitles are in the
picture where `SubtitleLayout` says, and that "kelime kelime" paints the word being said yellow.

`VerticalExportTest` frames a landscape clip (push any 16:9 clip as
`/sdcard/Android/data/ai.cheto.gallery/files/landscape_test.mp4`) in black, white and blur and checks
the frame is 1080×1920 with the bars in that fill, that a title stays on the picture, and that an
already vertical clip is not re-encoded. On iOS the same cases are in `VideoExportTests`, with the
clip given as `DMRANDEVU_LANDSCAPE_VIDEO`.

`TitleExportTest` exports each title style over `WatermarkExportTest`'s sample clip and checks the
style's colour is in the title band at 2 s and gone at 4.6 s. It leaves the four exports in the
app's folder (`adb pull /sdcard/Android/data/ai.cheto.gallery/files/titles/`) for a look at the
effects frame by frame.

`LandingClipsExport` is not a check but the source of gallery.cheto.ai's demonstrations: it runs
the five stock clips (`/data/local/tmp/landing/`, see the class comment) through the real export, one
filter each, and leaves the results in the app's own folder to pull. The page and the store images
show those files, so what they promise is what the app does. Run it one method at a time on an
emulator with room to spare; on a 2 GB emulator the first run after an install sometimes loses the
process.

`StoreScreenshots` (iOS UI test, iPhone 17 Pro Max) takes the app screens for the store images from
the review demo account by taps alone. It moves once, from "1/2" to "2/2" of the same follower, and
stops if the follower changes. The images themselves are in `store/` (see the two `LISTING.md`).

An export test that fails with "Export produced no file" on the emulator is usually the emulator's
disk: under about 500 MB free, Android empties apps' cache directories, and that is where exports
are written. Free some room before suspecting the code.
