# The 10-day routine

Every 10 days Barq gets a new version. Claude leads the product, Mustafa supervises. This page is what every round follows, and the log at the end says what each round did.

**Goal:** the fastest file transfer between iPhone and iPhone, and between iPhone and Android, and between Android and Android, so easy that a 10-year-old can use it alone. Black and white. Free, no account, no ads, no running costs.

## Branches

- `release/1.3`, `release/1.4` and so on: one branch per version, always made from the branch of the version before it. Nothing is deleted, so every version can be opened again.
- `main` is what is on the App Store, or with App Review.

## One round

1. **Look back.** Is the last version approved and live? Read what Mustafa wrote since then, above all speeds and problems on his real phones. Those come first.
2. **Branch.** `release/<next>` from the last release branch. Raise `MARKETING_VERSION` in `project.yml` and `versionName` in `android/app/build.gradle.kts`.
3. **Read the whole code** of the iPhone app, the Android app and the two engines. Fix what is wrong. A bug counts as fixed when a test failed before the fix and passes after it.
4. **Make what exists better:** speed, fewer taps, clearer words, smoother motion.
5. **One big feature.** Brainstorm widely, look at the best apps of this kind and at what their users complain about, and pick the one that solves a real problem. No small features dressed up as big ones. It must not add a third big button, a server or a monthly cost.
6. **What's New sheet** in the app (see below).
7. **Test.** `iphone`, `android`, `two-phones` and `pick` must pass. Single tests run faster on branches `lab` and `lab2` (tags in `lab.yml`): `[move]` moves a whole library between two iPhones and must say MOVE PASSED. When it hangs, `stuck.txt` and the samples next to it show who is waiting for whom: read them before blaming the simulator. Look at every changed screen, in Arabic too.
8. **TestFlight.** `git push -f origin HEAD:testflight`, then ask Apple that the build is VALID (`check`).
9. **App Store page.** `whatsNew` in `store/listing.json` in 12 languages, other texts if the feature needs it, a new screenshot if the feature deserves one, `store/review_notes.txt`.
10. **48 hours** for Mustafa to try it on real phones. Simulators have no radio, so this step finds what tests can't. Real problems are fixed first.
11. **Send to review**, unless he objected: `main` moves to the release branch, then `git push origin main:appstore`, look at the report, then `git push origin main:review`. It goes live by itself after approval. A new page can only be opened once the version before it is out.
12. **Android download.** The round makes a pre-release. Mustafa makes it the public one: edit the release on GitHub, untick *pre-release*, tick *latest*.
13. **Summary** to Mustafa in Arabic: what was wrong, what is better, the big feature and why, what could not be tested. Then a line in the log, and the next round is scheduled.

## What's New sheet

- Opens once, the first time Barq is opened after an update. Never on a new installation, and never on top of a transfer or a question.
- Title: What's New, with the version number. One row for each thing people will notice, in plain words.
- Small fixes share one row: "Polishing up the app to the perfect experience".
- Rewritten for every version, in all 12 languages. Can be opened again from Settings.
- iPhone: `Barq/UI/WhatsNewView.swift`. Android: `NewsPage` in `Ui.kt` and the `news_…` texts. `scripts/strings.py` stops the build when their version is not the version of the app.

## Never

- Secrets, keys or contact details in the repo or in the `ci-logs` branch. Both are public.
- Data collection, ads, accounts, or anything that costs money every month, without asking Mustafa.

## Next

- **1.4 (round 2, 4 Jan 2027): Barq on a computer.** Mustafa asked for it on 26 Dec 2026, so it is the big feature of that round. Plan and measurements: `plans/1.4-computer.md`.
- **1.4 for Android: Android to Android.** Mustafa asked for it on 29 Dec 2026. Plan: `plans/1.4-android.md`. Test it with `droid.yml` (two emulators, push to branch `droid`; `[real]` in the commit message tests only the release build by tapping on it, `[gift]` only giving Barq to a phone without it). `[android]` in the message of a push to `testflight` makes only the Android version, `[iphone]` only the iPhone version. Still missing: the speed on two real Androids.
- **1.4: files go on after you leave Barq.** Mustafa asked for it on 30 Dec 2026. Plan and causes: `plans/1.4-background.md`. Test it with `[leave]` on `lab`. Works on his iPhone; the speed in the background (30 instead of 44 MB/s to an Android) is for a later version.
- **1.4: asking for a rating** in the voice of the ads, after the first fast, the 10th and the 20th transfer. `plans/1.4-review.md`.
- **Before April 2027:** Apple takes only apps built with the iOS 27 SDK from then on. The workflows pick `Xcode_26*`, so they need Xcode 27 on GitHub's Macs before that.

## Log

| Version | Date | What |
|---|---|---|
| 1.1 | Dec 2026 | First version on the App Store |
| 1.2 | 25 Dec 2026 | Travelling dots, lightning splash, first pages, speed notes; second send and lost files fixed. Sent to review |
| 1.3 | 25 Dec 2026 | Round 1. "All my photos": the whole library to a new phone, both ways with Android, resumes, nothing twice; What's New after an update; lost connections come back faster; an iPhone that starts over is no longer told "busy" by the Android; "Saving" instead of wrong Wi-Fi advice while the photo library is busy. TestFlight build 8, Android 109. Sent to review 27 Dec |
