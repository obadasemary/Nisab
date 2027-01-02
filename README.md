# Nisab

See your Codex, Claude and Cursor usage limits on your iPhone and iPad, and get an alert before they run out.

Nisab has two parts: an app for iPhone and iPad, and a small Mac helper called NisabBridge. The helper reads the numbers that [CodexBar](https://github.com/steipete/CodexBar) already collects on your Mac and saves them to your own iCloud. The app reads them from there.

**[Download Nisab on the App Store](https://apps.apple.com/app/id6832955864)**

The name: ***Nisab*** **(نِصَابٌ)** is the threshold at which a rule starts to apply.

## What you get

- **Limits:** session and weekly limits for each provider, with reset times and pace.
- **Sync Now:** ask your Mac for new numbers from your iPhone or iPad, while the Mac is awake and online. It needs a NisabBridge version later than 0.1.12.
- **Cost:** today, or up to 180 days, in money or tokens, with a monthly budget and a token heatmap.
- **Alerts:** notifications for weekly pace, running out before a reset, and session limits, with quiet hours.
- **Widgets:** your limits on the home screen and the Lock Screen, where up to three providers can be shown as rings.
- **Following:** up to five providers in a Live Activity on the Lock Screen and in the Dynamic Island, with their usage, reset times and the time of the last reading. The numbers update with your alerts, when you open Nisab, and in between if iOS allows it. iOS ends a Live Activity after eight hours, so opening Nisab starts a fresh one. In the last two hours the Lock Screen card can also show a Continue button, which starts a fresh one without opening Nisab. Nisab can also tell you when a session should be back.
- **Demo mode:** try the app with sample data before you set anything up.
- **Share:** a usage image with no account details in it.
- **Customise:** choose in Settings which limits the Live Activity shows, and how.
- **Languages:** the app, its widgets, its alerts and NisabBridge are in English, Arabic, Spanish, French, Turkish, German, Brazilian Portuguese, Japanese and Simplified Chinese. NisabBridge needs version 0.1.13 for Arabic, 0.1.14 for Spanish and 1.0 for French, Turkish, German, Brazilian Portuguese, Japanese and Simplified Chinese.

<img src="docs/images/limits.png" width="260" alt="The Limits screen in Nisab, with sample data">

## Install

You need:

- An iPhone on iOS 26 or an iPad on iPadOS 26, or later.
- A Mac on macOS 15 or later.
- The same iCloud account on all of them. That is the whole pairing: no codes and no separate account.
- Codex on the Mac, signed in. The setup finishes when Nisab reads your Codex limits. You can add Claude, Cursor and others afterwards.

### 1. On your Mac

1. Download [NisabBridge.dmg](https://github.com/obadasemary/Nisab/releases/latest/download/NisabBridge.dmg) and open it.
2. Drag **NisabBridge** onto the **Applications** folder.
3. Open NisabBridge from Applications. If macOS asks whether to open an app downloaded from the internet, click **Open**.
4. Follow the steps in the window:
   - **iCloud:** sign in with the account your iPhone or iPad uses.
   - **CodexBar:** click **Install CodexBar** if you don't have it. Nisab downloads the original app from its own GitHub page and checks its signature. If you already have CodexBar, Nisab uses it and changes nothing.
   - **Codex:** open Codex and sign in, if you haven't yet.

When every step has a green tick, you can close the window. NisabBridge stays in the menu bar and opens when you log in.

To see Claude, Cursor or another provider, turn it on in CodexBar's settings. It shows up in Nisab at the next sync.

### 2. On your iPhone or iPad

1. Install [Nisab from the App Store](https://apps.apple.com/app/id6832955864). It's free.
2. Open Nisab and wait for the three steps on the first screen to turn green. **Try with sample data** shows the app before a Mac is connected.

To try new versions early, install [TestFlight](https://apps.apple.com/app/testflight/id899247664), Apple's app for beta versions, and join the [public beta](https://testflight.apple.com/join/DggdUnhn). Places are limited.

You can also [build the app yourself](CONTRIBUTING.md#running-the-apps-with-your-own-team), which needs a paid Apple Developer account. In that case build NisabBridge too: an app you built can't read data from the NisabBridge in the download.

### Updates

From version 0.1.14, NisabBridge looks for a new version about once a day and asks before it downloads it. It installs the update when you choose **Restart to Update**, and then reopens by itself, or when you quit NisabBridge. To check now, choose **Check for Updates…** in its menu. You can turn the daily check off in **Settings…**.

Version 0.1.13 and older can't update themselves. Download the new version once from the [release page](https://github.com/obadasemary/Nisab/releases/latest), choose **Quit Nisab Bridge** in the menu, drag the new copy to Applications, click **Replace** and open it. CodexBar updates itself.

### Something isn't working

- **The numbers are old.** The Mac has to be awake and online for new numbers to arrive. When it is asleep, the app shows the last numbers and marks them as out of date. While the Mac is awake, tap **Sync Now** at the top of Limits, or click **Sync Now** in the NisabBridge menu. If the button isn't in the app, look at **Sync from this device** in the app's Settings.
- **The app doesn't find the Mac.** Check that both devices use the same iCloud account.
- **One provider shows an error.** Open CodexBar on the Mac and check that provider there first.

Still stuck? [Open an issue](https://github.com/obadasemary/Nisab/issues/new/choose) and say what you see. Before you attach a screenshot, hide your email address: the app shows the account of each provider. Problems in CodexBar itself belong in [its own project](https://github.com/steipete/CodexBar/issues).

To report a security problem, see [SECURITY.md](SECURITY.md).

## What is synced, and where it goes

There is no Nisab server. Everything is kept in the private CloudKit database of your own iCloud account, which the developer cannot read.

| Synced to your iCloud | Details |
| --- | --- |
| Limits | What CodexBar reports for each provider: percentages, reset times, plan, credits, and the account email and organization |
| Limits history | Percentages and reset times, kept for about 30 days |
| Cost | Spend and tokens by day and by model. Project names and folder paths are removed first |
| Alerts | The alerts that were sent, and your alert settings |
| Mac status | Your Mac's name, app versions, the last sync time and the last error, with email addresses removed |
| Devices | iPhone or iPad, app and system version, and when Nisab was last opened, plus the last sync request |

- NisabBridge does not ask for or store your provider passwords. CodexBar handles those sign-ins.
- Nisab has no analytics and no ads.
- Apart from iCloud, NisabBridge contacts only GitHub: to install CodexBar when you click, and to check for its own updates about once a day, which you can turn off. CodexBar itself contacts your providers.

## How it works

```
CodexBar CLI  →  NisabBridge (Mac)  →  your iCloud (CloudKit)  →  Nisab (iPhone, iPad)
```

| Folder | What is in it |
| --- | --- |
| `Packages/NisabCore` | Shared Swift package: decoding, alert rules, cost maths, CloudKit records |
| `NisabBridge` | The Mac helper: runs the CodexBar CLI and publishes the results |
| `Nisab` | The iPhone and iPad app |
| `NisabWidgets` | The home screen and Lock Screen widgets |
| `NisabNotificationService` | Rewrites each alert in Nisab's language before it shows |
| `Shared` | Code used by both the app and the widgets |
| `CloudKit` | The CloudKit schema and how to deploy it |
| `Scripts` | The helper's release build, the release tag check, the string catalog and translation checks, and the app icon |

Usage syncs every five minutes and cost about once an hour. Alerts are evaluated on the Mac and written to CloudKit, which sends the push.

## Build from source

You need Xcode 26.3 or later. No Apple account is needed to run the tests or to try the app in the Simulator with sample data:

```sh
git clone https://github.com/obadasemary/Nisab.git
cd Nisab/Packages/NisabCore
xcodebuild test -scheme NisabCore -destination 'platform=macOS' -quiet
```

[CONTRIBUTING.md](CONTRIBUTING.md) has the rest: the Simulator, the Mac helper, and running both with your own Apple Developer team. Fixes and ideas are welcome.

## Credits and licence

Nisab reads its numbers from the original [CodexBar](https://github.com/steipete/CodexBar) by Peter Steinberger, and does not include or change it. Nisab is a separate project and is not affiliated with CodexBar, OpenAI, Anthropic or Cursor.

Released under the [MIT License](LICENSE). NisabBridge uses [Sparkle](https://github.com/sparkle-project/Sparkle) to update itself. Its licence is in [ThirdPartyLicenses.txt](NisabBridge/ThirdPartyLicenses.txt), which is also inside the app.
