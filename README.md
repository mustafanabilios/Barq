# Barq (برق)

Fast file transfer between phones, in black and white. Two buttons: **Send** and **Receive**.

## How the phones connect

The two phones always talk to each other directly. Nothing goes through a router or the internet.

| Pair | Link | How it starts |
| --- | --- | --- |
| iPhone ↔ iPhone | Apple's peer‑to‑peer Wi‑Fi, or the shared network when that is the only route | One taps Send, the other taps Receive |
| iPhone ↔ Android | The Android makes its own 5 GHz Wi‑Fi network (Wi‑Fi Direct) and the iPhone joins it | The iPhone scans the code on the Android screen |
| iPhone ↔ any browser | A small HTTP server on the iPhone, over the shared network. Slower; only for when the Android app can't be installed | The other phone scans a code |

Peer‑to‑peer Wi‑Fi makes an iPhone's radio hop between channels, which ruins ordinary Wi‑Fi. So it is on only while someone is on the Send‑to or Receive screen between two iPhones, and always off for Android and browser transfers.

## Protocol (version 2)

The same protocol runs in Swift (`Barq/Core/WireProtocol.swift`) and in Java (`android/.../engine/Wire.java`). Change both together.

- One control connection for messages, and 4 data connections carrying 4 MB segments.
- Every segment is acknowledged once it is on disk. If the link drops, both sides reconnect and carry on from the missing segments.
- A connection that is silent for 9 seconds counts as dropped. Barq keeps trying for 60 seconds before it gives up.
- Transfers are not encrypted by Barq itself. The Android network has a fresh random password each time.

## Layout

| Path | What |
| --- | --- |
| `Barq/Core` | models, settings, file storage, networking helpers, wire protocol |
| `Barq/Engine` | nearby iPhones (`PeerService`), the Android link, send/receive sessions, `TransferCenter`, background work |
| `Barq/Web` | HTTP server for the browser fallback |
| `Barq/UI` | SwiftUI screens and the theme |
| `Barq/Resources` | browser page, assets, privacy manifest, strings in 12 languages |
| `android/` | the Android app. `engine/` is plain Java with no Android code in it, so it also runs in tests |
| `interop/` | transfers between the real Swift engine and the real Java engine, including cut connections |
| `project.yml` | XcodeGen spec. The Xcode project is generated in CI |

## CI

Reports and screenshots go to the `ci-logs` branch.

- `iphone` builds the app, runs the engine tests and takes screenshots of every screen.
- `android` builds the app and sends files through it on an emulator.
- `testflight` uploads the iPhone app to TestFlight and publishes `barq.apk`. It starts from **Actions › testflight › Run workflow**, or from a push: `git push -f origin HEAD:testflight` sends whatever HEAD is. Only a build of what is on `main` becomes the latest GitHub release, which is where https://mustafanabilios.github.io/Barq/android.html points; anything else is marked as a pre-release.

These tests can't measure radio speed. That needs two real phones.

Repository secrets:

- iPhone: `DIST_P12_B64`, `P12_PASSWORD`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_PRIVATE_KEY`
- Android: `ANDROID_KEYSTORE_B64`, `ANDROID_KEYSTORE_PASSWORD`. Without them the APK still installs, but each new version needs the old one removed first.

## App Store

- `store/listing.json` has the texts in 12 languages, `store/screenshots` the pictures and `store/review_notes.txt` the notes for the reviewer.
- Help and privacy for the app and the App Store page live on the website of all his apps: `https://mnapp.pages.dev/barq/support` and `/barq/privacy` (Arabic: `/ar/barq/…`), repository `website`.
- The computer page lives in the website repository (`public/barq/connect.*`). It is written from here: `python3 scripts/page.py site <folder of that repository>`.
- `store/event` is the App Store event. Push to branch `event` to fill it in; it goes to review with the version.
- `docs/` is Barq's older website. It still holds the Android download and the computer page, and answers versions up to 1.3. It needs GitHub Pages: Settings › Pages › Deploy from a branch › `main`, `/docs`.
- **Actions › appstore › Run workflow** fills in the App Store page from those files. It replaces the texts and screenshots of these 12 languages and never submits the app. It also starts from a push: `git push -f origin main:appstore`.
- `store/creative` has the header and search pictures; the `images` workflow puts them on the page.
- **Actions › check** lists what is still missing. **Actions › review** checks everything and sends the version to App Review; `git push -f origin main:review` does the same.
- `python3 scripts/appstore.py --check` checks Apple's length and size limits.
- The iPhone app doesn't link to the Android app. Only the browser page does, and only on an Android phone.
- Don't use the word "AirDrop" in the texts or pictures.

## Versions

Every version has its own branch, `release/1.2`, `release/1.3` and so on. `ROUTINE.md` says how a new one is made.
