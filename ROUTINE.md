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

- **1.5 (round 2, 4 Jan 2027).** 1.4 was asked for between the rounds and is already with App Review, so this round makes branch `release/1.5` from `release/1.4` and does not send 1.4 again. If 1.4 isn't live yet, prepare 1.5 and send it once 1.4 is out.
- **What Mustafa wants next (31 Dec), after study and after asking him:** an App Clip, a transfer flow that is close to perfect, and more speed on every way without losing reliability. First notes, with what Apple forbids: `plans/1.5-ideas.md`. The round begins with a short proposal to him.
- **The App Store event** "Barq Comes to Your Computer" (`store/event`, `scripts/event.py`) starts on 3 Jan 15:00 UTC and ends on 3 Feb. If 1.4 isn't live by then, move the dates. Its link `barq://computer` needs build 15 or later.
- **Android downloads:** Mustafa has made android-114 (1.4) the public one. In it an old phone with only 2.4 GHz can't send to a newer Android. Fixed on `release/1.5`, test version after android-118. Once he has tried it, he makes that one public by hand.
- **A cable between two phones** is the only real answer to old phones (`plans/1.5-ideas.md`). First a test build that measures it, if he agrees.
- **Faster in the background.** From iPhone to Android it falls from 44 to 30 MB/s when Barq is left. Causes and measurements: `plans/1.4-background.md`. Needs his speed log.
- **Numbers that are still missing:** two real Androids (`plans/1.4-android.md`), and a computer over Wi-Fi and over the cable (`plans/1.4-computer.md`). Promise no speed before that.
- **How to test what 1.4 brought:** `droid.yml` for Android to Android (push to branch `droid`; `[real]` only the release build, `[gift]` only giving Barq to a phone without it), `[leave]` on `lab` for leaving Barq. `[android]` or `[iphone]` in the message of a push to `testflight` makes only that version.
- **Before April 2027:** Apple takes only apps built with the iOS 27 SDK from then on. The workflows pick `Xcode_26*`, so they need Xcode 27 on GitHub's Macs before that.

## Log

| Version | Date | What |
|---|---|---|
| 1.1 | Dec 2026 | First version on the App Store |
| 1.2 | 25 Dec 2026 | Travelling dots, lightning splash, first pages, speed notes; second send and lost files fixed. Sent to review |
| 1.3 | 25 Dec 2026 | Round 1. "All my photos": the whole library to a new phone, both ways with Android, resumes, nothing twice; What's New after an update; lost connections come back faster; an iPhone that starts over is no longer told "busy" by the Android; "Saving" instead of wrong Wi-Fi advice while the photo library is busy. TestFlight build 8, Android 109. Sent to review 27 Dec |
| 1.4 | 31 Dec 2026 | Between the rounds, asked for by Mustafa. A page of its own for computers, in one download, with whole folders both ways; transfers go on after leaving Barq (iOS 26) and wait 10 minutes for a lost phone instead of 1; Android to Android with one tap; giving Barq to an Android without internet; a rating asked for in the voice of the ads. TestFlight build 15, Android 114. Help, privacy and website links moved to mnapp.pages.dev, and the computer page too. With an App Store event about the computer. Sent to review 31 Dec (build 14, then again with build 15 and the event) |
