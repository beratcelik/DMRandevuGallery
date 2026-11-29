# Cheto Gallery — iOS

The iPhone client, feature-for-feature with the Android one: the same feed of customer videos from
Instagram, Messenger and WhatsApp, the same export filters (faces, plates, watermark, subtitles,
swearing), the
same playback controls, and the same rule that nothing leaves the app unprotected once a filter is
on. Channels, and which of them the İhbar swipe works on (a list the server sends), are described in
the top-level README.

```
open ios/DMRandevuGaleri.xcodeproj
```

Requires Xcode 26 with the Metal toolchain (`xcodebuild -downloadComponent MetalToolchain`).
Deployment target iOS 18.

## Building it on another Mac

```sh
git clone https://github.com/beratcelik/DMRandevuGallery.git
open DMRandevuGallery/ios/DMRandevuGaleri.xcodeproj
```

Then, in Signing & Capabilities, **set your own team and change the bundle identifier**.
`ai.cheto.gallery` is registered to the team that builds this (`HAZ2FMYWDT`), and Apple will not
let a second team claim the same identifier — automatic signing fails with no useful explanation
until you do. Anything unique works, e.g. `com.<you>.dmrandevugaleri`.

A free Apple ID is enough to run it on your own phone; the profile lasts seven days and the
first launch needs the certificate trusted once under Settings → General → VPN & Device
Management.

The Core ML models are committed and need nothing.

## Release build (App Store)

The App Store app is `ai.cheto.gallery` on team `HAZ2FMYWDT`. Raise `CURRENT_PROJECT_VERSION`
for every upload (App Store Connect refuses a repeat), then archive and upload:

```sh
xcodebuild archive -project ios/DMRandevuGaleri.xcodeproj -scheme DMRandevuGaleri \
  -configuration Release -destination 'generic/platform=iOS' \
  -archivePath build/Cheto.xcarchive -allowProvisioningUpdates
xcodebuild -exportArchive -archivePath build/Cheto.xcarchive \
  -exportOptionsPlist ExportOptions.plist -exportPath build -allowProvisioningUpdates
```

with an `ExportOptions.plist` of `method` = `app-store-connect`, `destination` = `upload`,
`teamID` = `HAZ2FMYWDT`. Xcode Organizer's Distribute App does the same. Xcode must be signed in
to that team's Apple ID.

`Info.plist` declares the HTTPS-only encryption answer, and `PrivacyInfo.xcprivacy` declares the
required-reason APIs; App Store Connect refuses an upload that calls one without a reason, so
add it there when new code reads `UserDefaults`, file dates, disk space or boot time. Store
texts, the privacy answers and the App Review caveats (a reviewer's swipe deletes customers) are
in `store/ios/`.

## How it maps to the Android build

Nearly all of it is a direct port — `BlurTimeline`, `RegionScanner`, `Downloader`, `PlayerManager`
and the view models keep their Android structure, names and reasoning. Where the platform forced a
different answer:

| Android | iOS | Why |
| --- | --- | --- |
| ML Kit face detection | Vision `VNDetectFaceRectanglesRequest` | Built in, so the plate model is the only weight the app ships. |
| ONNX Runtime + `plate-detector.onnx` | Core ML `PlateDetector416.mlpackage` | Same weights (see below), and Core ML reaches the Neural Engine. |
| media3 `Transformer` + GLSL shader | `AVAssetExportSession` + a Metal Core Image kernel | The kernel is a line-for-line port of the fragment shader. |
| ExoPlayer `setVideoEffects` | `AVPlayerItem.videoComposition` | Both let the watermark preview run through the very code the export uses. |
| MediaStore | `PHPhotoLibrary`, album "DMRandevu" | |
| `ADD_TO_STORY` intent | `instagram-stories://` + pasteboard | Reels is unreachable on both platforms without Meta's approval, so both save to the library and open Instagram. |
| Custom Tab + `intent://` return, `singleTask` activity | `ASWebAuthenticationSession` (`webAuthenticationSession`) | The session hands the `ai.cheto.gallery://` callback straight back; Android has no equivalent, so the server returns through an intent link and the activity picks it up in `onNewIntent`. |
| Bearer header from an OkHttp interceptor | Token as the `cheto_gallery` cookie (Keychain is the source) | URLSession has no interceptor and Apple advises against setting `Authorization` on the session; AVFoundation only takes cookies. The cookie is scoped to the server's host, so it never reaches a CDN. |
| Play Billing (`PlayBilling`), server acknowledges | StoreKit 2 (`StoreBilling`), app finishes the transaction after the server verified it | Same rule both ways: nothing is settled on the phone before the server has tied the purchase to the Instagram account. |
| `SubscriptionOffers` picks the trial offer | `isEligibleForIntroOffer` | Play only returns offers the person may use; StoreKit says so itself. |

Two behaviours differ on purpose and are worth knowing:

- **Audio is re-encoded.** Android transmuxes it. `AVAssetExportSession`'s presets give no
  passthrough option; at these presets the loss is inaudible and Instagram re-encodes on upload
  anyway.
- **No page-index correction after a delete.** The vertical pager is positioned by page id
  (`conversationKey#mediaIndex`), so removing a conversation above the viewport leaves the visible
  page where it is. The Android build has to step its pager back by the deleted conversation's
  page count by hand.
- **The decision swipe is a paging ScrollView, not a DragGesture.** A `DragGesture` on this
  surface was tried once and reverted: it claimed every vertical swipe and the feed stopped
  scrolling. The horizontal axis instead carries three panes — report, video, dismiss — using the
  same construct that has paged inside the vertical feed all along, so SwiftUI arbitrates the two
  axes itself. Android uses a horizontal pointer-input detector, which has no SwiftUI equivalent.

## The plate model

`Resources/PlateDetector416.mlpackage` is
`morsetechlab/yolov11-license-plate-detection` (nano), converted to Core ML from the same `.pt`
whose ONNX export the Android app ships — the shipped `plate-detector.onnx` is byte-identical to
the published `license-plate-finetune-v1n.onnx`, so both platforms run the same weights.

The conversion was checked against the ONNX on a real frame: outputs agree to 6e-4, and both find
the same ten anchors above the 0.15 confidence floor at each input size.

**The model is AGPL-3.0, which travels with anything it is shipped in.**

One fixed size, 416, the quick one. A 640 copy shipped for a "thorough" setting behind a long press
on the plate toggle; on the Android reference clip 416 scanned in 47 s against 78 s, the owner found
the quick pass does the job, and the setting and the 10 MB second model went.

## Tests

```
xcodebuild test -project ios/DMRandevuGaleri.xcodeproj -scheme DMRandevuGaleri \
  -destination 'platform=iOS,id=<device>'
```

Three suites:

- **`BlurTimelineTests`, `CMTimeIntegersTests`** — pure logic, run anywhere.
- **`VideoExportTests`** — measures what the export actually does to a real clip. Needs one: put a
  `sample.mp4` in the host app's Documents directory, or set `DMRANDEVU_SAMPLE_VIDEO`. Use a clip
  with both a visible face and a visible plate. The face case runs on a device only, because
  Vision's face detector answers "could not create inference context" in the simulator. The
  subtitle cases swap the server for a fixed word list and run anywhere, as do the title cases.
- **`DMRandevuGaleriUITests`** — drives the real app: the header and the right-edge filter rail, every toggle, tap
  to pause, press to run fast, the scrubber, vertical paging and the caption sheet. Needs a signed-in
  app (or `DMRANDEVU_USER` / `DMRANDEVU_PASS` for the review demo account, entered through the
  hidden login behind a long press on the logo) and skips otherwise. `SettingsUITests`,
  `PublishUITests` and `TitleUITests` run only against a local stand-in server
  (`DMRANDEVU_MOCK_SERVER`, passed to the app as `-debug_server`).
  Swiping forward past a customer queues their deletion, exactly as it does in use.

Run the UI tests in the simulator unless the phone is unlocked and awake — device UI automation
fails to start on a locked screen. The photo-library case skips in the simulator, which refuses the
permission however it is granted.
