# Barq (برق)

Fast file transfer between phones, in black and white.

- **iPhone ↔ iPhone:** a direct link over Apple's peer‑to‑peer Wi‑Fi, found with Bonjour. You don't need a router or the internet. Four parallel TCP streams carry 8 MB segments, and any segment that gets lost is re‑sent.
- **iPhone ↔ Android, or any browser:** the iPhone runs a small HTTP server. The other phone scans a QR code and opens a web page that sends files (4 parallel uploads) and saves files (resumable downloads).
- **Turbo:** before a big transfer, Barq suggests leaving the Wi‑Fi network from Control Center. Wi‑Fi itself stays on, so the direct link gets the whole radio.
- Works on iOS 18 and later (iPhone XR and newer). On iOS 26 and later, a transfer keeps going in the background with a system progress banner.
- Received photos and videos go to Photos. Everything else goes to Files › On My iPhone › Barq › Received.

## Layout

| Path | What |
| --- | --- |
| `Barq/Core` | models, settings, file storage, networking helpers, wire protocol |
| `Barq/Engine` | discovery (`PeerService`), send/receive sessions, `TransferCenter`, background work |
| `Barq/Web` | HTTP server and its state for the Android/browser mode |
| `Barq/UI` | SwiftUI screens and the black & white theme |
| `Barq/Resources` | `index.html` (the browser client), assets, privacy manifest, `en`/`ar` strings |
| `project.yml` | XcodeGen spec. The Xcode project is generated in CI. |

## CI

- `build` runs on every push to `main`. It makes an unsigned simulator build, and its report is written to the `ci-logs` branch (`build.txt`).
- `testflight` runs from **Actions › testflight › Run workflow**. It:
  1. registers `com.mustafanabil.barq` if needed,
  2. creates the App Store provisioning profile through the App Store Connect API,
  3. picks the next build number,
  4. archives, exports and uploads to TestFlight.
  Its report goes to `ci-logs/testflight.txt`.

Required repository secrets (the same values as the other apps): `DIST_P12_B64`, `P12_PASSWORD`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_PRIVATE_KEY`.

The app record has to exist in App Store Connect with the bundle ID `com.mustafanabil.barq` before the first upload.

## App Review notes

- Don't use the words "AirDrop" or "download" in the app name, subtitle or keywords. Describe it as fast file transfer and sharing.
- Local network and Photos permissions are asked for in context. There's no account, no server and no analytics.
- Export compliance: the app doesn't use encryption (`ITSAppUsesNonExemptEncryption = NO`).
