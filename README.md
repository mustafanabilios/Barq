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
| `Barq/Resources` | browser page, assets, privacy manifest, `en`/`ar` strings |
| `android/` | the Android app. `engine/` is plain Java with no Android code in it, so it also runs in tests |
| `interop/` | transfers between the real Swift engine and the real Java engine, including cut connections |
| `project.yml` | XcodeGen spec. The Xcode project is generated in CI |

## CI

Reports and screenshots go to the `ci-logs` branch.

- `iphone` builds the app, runs the engine tests and takes screenshots of every screen.
- `android` builds the app and sends files through it on an emulator.
- `testflight` runs only from **Actions › testflight › Run workflow**. It uploads the iPhone app to TestFlight and publishes `barq.apk` as the latest GitHub release, which is where the "Get Barq on the Android" code in the iPhone app points.

These tests can't measure radio speed. That needs two real phones.

Repository secrets:

- iPhone: `DIST_P12_B64`, `P12_PASSWORD`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_PRIVATE_KEY`
- Android: `ANDROID_KEYSTORE_B64`, `ANDROID_KEYSTORE_PASSWORD`. Without them the APK still installs, but each new version needs the old one removed first.

## Before the App Store

- Publish the Android app on Google Play and change `AppLinks.androidApp` to that page.
- Don't use the word "AirDrop" in the name, subtitle, keywords or screenshots.
- Export compliance: `ITSAppUsesNonExemptEncryption = NO`.
