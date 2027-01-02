# Changelog

All notable changes to Nisab are documented in this file. Each section is a TestFlight build or a NisabBridge release, newest first. A heading is `<version>.<build>`: `## 0.1.1` is version 0.1, build 1. Builds made before this repository was public have no tag here. A heading that starts with NisabBridge is a version of the Mac helper alone.

## 1.1.0.20
- Lock Screen widgets can show up to three providers as rings. Choose them in the widget's settings; the first is the outer ring.
- Continue following from the Lock Screen: near the end of its eight hours, the card shows a Continue button that starts a new eight hours without opening Nisab.
- The Dynamic Island settings page is easier to read at the largest text sizes.
- Setup hints now spell NisabBridge the same way in every language.

## 1.1.0.19
- Choose how Nisab looks. Settings has a new Appearance section, where the Theme page shows each theme before you pick it: Classic, Ink, Midnight, Paper, Terminal, Aurora, Sand, Violet and Solarized.
- A theme changes the app, its widgets, the Lock Screen card and the colors in the Dynamic Island. Tinted, clear and Lock Screen widgets keep the system's colors. Midnight is dark only. Classic is the look you had, and stays chosen until you change it.
- The Dynamic Island page moved to the Appearance section.
- When iOS ends a Live Activity, Nisab notices, and the Follow button no longer says that you are still following.
- The Live Activity's card is drawn faster, most of all with four or five providers.
- With Increase Contrast on, light colors that were hard to read are darker.

## 1.0.18
- The Live Activity shows the 5-hour and the weekly limit of each provider together, on the Lock Screen and in the Dynamic Island. When the weekly limit is used up, it says so. A provider with one limit keeps one number.
- A new page in Settings and in the Follow sheet lets you choose what the Live Activity shows: the 5-hour limit, the weekly limit or both, numbers or rings in the small view, and the layout. A preview shows each choice, and Reset to defaults brings the original look back.
- When you follow one provider, you can choose what appears beside its usage in the Dynamic Island. The choice for old readings moved to this page.
- A limit that is used up is always shown, even if you chose the other one.
- Opening Nisab starts a fresh Live Activity when the current one is at least an hour old, or when iOS ended it after eight hours. You don't have to tap Start Following again. Your providers, settings and planned returns stay as they are.
- Nisab doesn't start it again after you tap Stop or swipe it away. If Nisab didn't run between the eight hours and the moment iOS removed the Live Activity, tap Follow, then Start Following.
- A short sign-in error from iCloud no longer stops following.
- After a restart, Nisab no longer crashes if iOS opens it before you unlock the device for the first time. It waits for the unlock.
- The date under the budget and the counts under the token chart stay on one line with the word they belong to.
- When a session crosses midnight, the hours under its pace chart are no longer cut off.
- With the largest text sizes, long choices in the Follow sheet are shown in full.

## 1.0.17
- Follow up to five providers in a Live Activity on the Lock Screen and in the Dynamic Island. It shows how much you have used, when it resets and when the numbers were read. Tap Follow on Limits to choose the providers and their order.
- When a session you follow should be back, Nisab tells you at that moment, with a notification, a Live Activity or both. Your Mac's later alert for the same reset then arrives without a sound. At first, Nisab only does this for a session that reached your lowest alert level; you can choose every reset instead. It stays silent in quiet hours, when reset alerts or the provider's alerts are off, and when the weekly limit is used up.
- In the Follow sheet, choose how and when Nisab announces a return, and what the small view shows when the numbers are old.
- Numbers update when you open Nisab. In between they can update with your alerts or on their own, but iOS decides when. The Follow sheet says what limits this, for example when alerts are off.
- iOS ends a Live Activity after some hours. Open Nisab, tap Follow, then tap Start Following to start it again.
- With "Live Activity" only, the return can go unannounced if you turn Live Activities off, or remove the waiting one, and don't open Nisab before the reset.
- An alert can now also refresh your numbers while Nisab isn't open, when iOS allows it.
- After you change the iCloud account on your device, alerts for the new account arrive without restarting Nisab.
- A saved reading with a time more than five minutes in the future no longer keeps newer numbers from showing.

## 1.0.16
- On iPhone Duo, Nisab fills the inner screen. When the phone is half open, Limits, Alerts and Cost split at the fold instead of running across it.
- Folding or opening iPhone Duo keeps the provider you chose, your place in its details, and what you typed in the calendar form.
- Money, token counts and credits follow the number format of Nisab's language, also in the share image. English is unchanged. The budget field also accepts an amount copied from the screen.
- The page dots sit under the provider's name, so they no longer cover the details.
- In Spanish, French and Brazilian Portuguese, a dot separates the time of the last update from the name of the Mac.
- If the share sheet is open in Limits when the layout changes between one and two columns, it closes. Tap Share to open it again.
- This build is made with Xcode 27.3.
- When NisabBridge can't move to Applications, its message now names NisabBridge instead of Nisab. This reaches the Mac with the next version of NisabBridge.

## NisabBridge 1.0
- NisabBridge is available in French, Turkish, German, Brazilian Portuguese, Japanese and Simplified Chinese. NisabBridge 0.1.14 can update itself to this version.
- When an update needs a newer macOS, the English message no longer says “macOS” twice.
- “Add an iPhone or iPad…” is off while NisabBridge restarts to update, because its window could hold up the restart.

## 1.0.15
- The first version for the App Store. The last build before this one was 13.
- Nisab, its widgets and its alerts are available in Spanish, French, Turkish, German, Brazilian Portuguese, Japanese and Simplified Chinese on iPhone and iPad.
- The sample data is fully in Nisab's language, including the names of the plan, the Mac and the account.
- In a narrow iPad window, Limits and Alerts show one screen at a time. The list and the details sit side by side only when both have enough room.
- Resizing the iPad window keeps your place in Limits, Alerts and Cost, and an open calendar form stays open with what you typed.
- The round Lock Screen widget keeps its text inside the ring on iPhones that show it at a smaller size.
- With the largest text sizes, provider names, alert settings and past alerts use the full width.
- With the largest text sizes, limit names, pace, recent windows, the token chart and Sync Now wrap instead of being cut off or broken in the middle of a word.
- The dates and hours under the pace charts are no longer cut off.
- The 30-day cost chart writes its numbers with a decimal point in every language, like the amounts beside it.
- In Chinese and Japanese, budget and extra usage amounts are no longer split between “$” and the number.
- After you delete your iCloud data, an alert sent before that no longer sets a reset reminder.
- NisabBridge stays at 0.1.14. French, Turkish, German, Brazilian Portuguese, Japanese and Simplified Chinese come to it with its next version.

## 0.1.14
- NisabBridge can update itself. It looks for a new version about once a day, and downloads it only after you agree. You can turn the daily check off in its settings. Version 0.1.13 and older can't do this, so install NisabBridge 0.1.14 by hand once.
- When an update is ready, choose Restart to Update to install it and reopen NisabBridge. It is also installed when you quit NisabBridge.
- NisabBridge has a switch that hides its Dock icon.
- Nisab, its widgets, its alerts and NisabBridge are available in Spanish.

## 0.1.13
- Sync Now on the Limits tab asks your Mac for new numbers from your iPhone or iPad, while the Mac is awake and online. It needs NisabBridge 0.1.13.
- When the Mac doesn't answer or takes too long, Sync Now stops waiting and says so.
- Settings can delete your Nisab data from iCloud, for all your devices. Quit NisabBridge and delete Nisab on your other devices first, or they can upload again.
- NisabBridge lists the iPhones and iPads that opened Nisab, and has a switch that stops them from asking the Mac to sync.
- NisabBridge is available in Arabic.
- Settings has links to the privacy policy and support.
- You can share an image of the sample data. It is marked as a sample.

## 0.1.12
- The first build made from the public repository. The app works the same as in build 11.

## 0.1.11
- An extra large iPad widget shows up to six providers, with more of each provider's limits and its pace.

## 0.1.10
- Nisab and its widgets are available in Arabic.
- Nisab runs on iPad, with your providers beside their details and a two-column Cost tab. The widgets work there too.
- Alerts arrive in Arabic when Nisab is in Arabic.
- A limit reset credit no longer shows as expired in its last minute.

## 0.1.9
- Alerts follow the length of each limit. Limits of a day or less, such as the 5-hour ones in Antigravity, alert when you pass a threshold and when they reset. Longer limits alert about pace.
- Antigravity shows each limit once, in its own colour. Its widget shows the Gemini 5-hour and weekly limits.
- The Credits card shows a readable date when a credit balance resets.

## 0.1.8
- Nisab asks to send notifications once your first reading arrives, not only when you open the Alerts tab.
- The Alerts tab says when alerts can't reach the iPhone, with a button to try again.

## 0.1.7
- When the Mac can't read a provider, its card keeps the last good numbers, marked with when they were read, and a short message says what to fix on the Mac. Details shows the full error.
- The Cost tab has a Today range: today's spend or tokens, compared with yesterday.
- Sync Now on the Mac helper reads cost too, so a fixed cost error clears right away.

## 0.1.6
- The Cost tab offers 180 days when more than 90 days of history are synced.
- The share image covers the range you picked in the Cost tab and says which one, or the first day of data when there is less.

## 0.1.5
- The Cost tab shows 7, 30 or 90 days, in money or in tokens, and remembers your choice. Touch the chart to see one day.
- The Cost tab shows tokens by type, and a breakdown by model or by day.
- A large home screen widget shows up to six providers.
- The Credits card can add a calendar reminder before an unused limit reset credit expires.

## 0.1.4
- Widgets for the home screen and the Lock Screen show your session and weekly limits. Tap a provider to open it in the app.
- Demo mode: try the app with sample data before you connect a Mac. It never touches your own data.
- A new setup checklist shows live progress while the iPhone waits for the Mac, with a button that sends the download link to your Mac. The link works from the first public release of the helper.
- The out-of-date message shows the date when the last reading is from an earlier day.
- The widget clears the old numbers when you sign out of iCloud or switch accounts.
- Clearing the local cache can no longer be undone by a refresh that was already running.

## 0.1.3
- New Cost tab: 30-day total, today's spend, top driver and hourly cost history, published by the Mac about once an hour.
- New Alerts tab: weekly pace, runs-out-before-reset and session threshold alerts arrive as notifications from the Mac, with a history grouped by day and thresholds you set on the iPhone.
- Settings shows the Mac's CodexBar version and whether Nisab can read it; Limits shows a banner when a CodexBar update breaks part of the data.
- Share button on the Limits and Cost screens makes a usage snapshot image with no account details.
- Provider detail shows a pace chart for each limit window against an even pace, and a Credits card with reset credits and balances.
- Monthly budget: set an amount in Settings and the Cost tab shows progress and projected spend.
- Token heatmap of daily activity over the past year.
- Quiet hours for alerts, with start and end times you set on the iPhone.
- The iPhone reminds you of a session reset itself when the Mac is asleep and can't send the alert.

## 0.1.2
- One provider failing in CodexBar, such as an expired sign-in, no longer stops the others from updating; the failed provider shows its error on its card.
- CodexBar errors reported as structured messages now show their text instead of "No usage data".
- Limits without a reset time or window length now show without a countdown instead of failing to load.
- The Mac reports an error when CodexBar returns no providers, instead of publishing an empty list.
- Error cards no longer write empty history points that hid the hour's real usage.
- The Mac's sync error status is shortened to 200 characters and has email addresses removed before it reaches the Mac status record or the Mac's log.
- Old history is pruned in batches of 400 so large clean-ups no longer fail.
- The provider detail screen shows the out-of-date banner, and out-of-date cards and details are dimmed.
- The Limits screen refreshes every minute while it is open.
- A provider card shows the session pace when the weekly pace is missing, so Claude's card shows its pace again.
- When the Mac runs a newer Nisab Bridge, the iPhone asks you to update Nisab and still shows when the Mac was last seen.
- The Mac syncs every five minutes measured from the start of each sync, instead of drifting later by the length of each sync.

## 0.1.1
- Added the Nisab Bridge Mac helper, which reads your CodexBar usage and publishes it to iCloud every five minutes.
- Added the Limits screen, showing each provider's session and weekly limits with pace, and a banner when the Mac's data is out of date.
- Added the provider detail screen, with swiping between providers.
- Added the Settings tab, showing iCloud and Mac status, with a button to clear the local cache.
