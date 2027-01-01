# Contributing to Nisab

Thanks for helping. For a bug or a small fix, open a pull request. For a larger change, open an issue first so we can agree on the approach.

## Set up

You need Xcode 26.3 or later and [SwiftLint](https://github.com/realm/SwiftLint). None of the commands in this section needs an Apple Developer account.

Most of the logic lives in the `NisabCore` package:

```sh
(cd Packages/NisabCore && xcodebuild test -scheme NisabCore -destination 'platform=macOS' -quiet)
swiftlint lint --strict
```

Use `xcodebuild` for these tests. Plain `swift test` does not compile the string catalog, so one test stops it.

Text the Mac helper sends to iCloud must be the same English on every Mac. GitHub also runs those tests as an Arabic Mac:

```sh
(cd Packages/NisabCore && xcodebuild test -scheme NisabCore -destination 'platform=macOS' \
  -testLanguage ar -testRegion SA -only-testing:NisabCoreTests/WireTextTests -quiet)
```

Visible text lives in string catalogs (`.xcstrings`). After you change it, run `Scripts/sync_strings.sh`. Then commit the catalogs with your change.

New text also needs every language Nisab has, today Arabic, Spanish, French, Turkish, German, Brazilian Portuguese, Japanese and Simplified Chinese. Write it in the catalog and mark it `needs_review`. Counts need all the plural forms of the language: six in Arabic, three in Spanish, in French and in Brazilian Portuguese, two in Turkish and in German, one in Japanese and in Simplified Chinese. Then check it:

```sh
python3 Scripts/translations.py check --allow-unreviewed
```

On GitHub the same check stays red until the maintainer has approved the new text with `python3 Scripts/translations.py approve <language>`. `python3 Scripts/translations.py page <language> --out <file>` writes a page with every text beside the English, to read before that. The check reads only the mark in the catalog. It does not prove who read the text.

Run the app's tests in the Simulator:

```sh
xcodebuild test -project Nisab.xcodeproj -scheme Nisab \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=
```

The app's Arabic tests are skipped in that run. Run them with the app in Arabic:

```sh
xcodebuild test -project Nisab.xcodeproj -scheme Nisab \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -testLanguage ar -testRegion EG -only-testing:NisabTests/ArabicAppTests \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=
```

Nisab runs on iPad too. If you change a screen, run the same tests on an iPad Simulator, for example with `name=iPad mini (A17 Pro)`.

The `NisabUITests` scheme takes pictures of every tab with sample data, in English and Arabic and at the largest text size. On iPhone Duo it also folds and opens the phone. It needs Xcode 27.3, and folding needs the iOS 27.3 Simulator, so it is not part of the `Nisab` scheme. The maintainer runs it on iPhone Duo, iPhone 18 Pro and iPad mini by starting the Xcode 27 workflow by hand.

Use any iPhone Simulator with iOS 26 or later that you have. Keep the three signing settings: they sign the app for this Mac only. With `CODE_SIGNING_ALLOWED=NO` the app builds, but it crashes when it opens because it has no iCloud entitlement.

The same build runs in the Simulator. Tap **Try with sample data** to see every screen without a Mac or an iCloud account.

Compile the Mac helper:

```sh
xcodebuild build -project Nisab.xcodeproj -scheme NisabBridge \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
```

This only checks that it compiles. To run the helper, sign it with your own team as described below.

## Adding a language

Open an issue first. These steps use Italian, `it`. Use the code that the string catalogs use, with the script or region if the language needs one, such as `pt-BR` or `zh-Hans`. In the project file, a code with a hyphen needs quotes. Nisab saves and compares the whole code.

1. Add the language to `LANGUAGES` in `Scripts/translations.py`, with its plural forms from [CLDR](https://www.unicode.org/cldr/charts/latest/supplemental/language_plural_rules.html) and a number that uses each form.
2. Add `it` to `knownRegions` in `Nisab.xcodeproj/project.pbxproj` and to `CFBundleLocalizations` in `NisabNotificationService/Info.plist`. Without the second one, alerts stay in English.
3. Translate the six catalogs and mark the text `needs_review`. `python3 Scripts/translations.py check --allow-unreviewed` lists what is missing. Use Apple's own words for system screens, such as Full Disk Access. Provider, model, plan and product names stay as they are.
4. Run the package tests and the app tests. They cover every language in the catalogs without a new test: alerts, counts, dates, percentages, the round widget and the English text sent to iCloud.
5. Look at every tab, the setup, the widgets and the share image in the new language, on an iPhone and an iPad, also at the largest text size. The widget and share image tests write pictures of every size:

   ```sh
   TEST_RUNNER_NISAB_WIDGET_SAMPLE_DIR=/tmp/widgets TEST_RUNNER_NISAB_SHARE_SAMPLE_DIR=/tmp/share \
     xcodebuild test -project Nisab.xcodeproj -scheme Nisab \
     -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -testLanguage it -testRegion IT \
     '-only-testing:NisabTests/WidgetImageTests/writesSamplesWhenAsked()' \
     '-only-testing:NisabTests/ShareImageTests/writesSampleWhenAsked()' \
     CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=
   ```
6. Add the language to the README and the changelog.

## Running the apps with your own team

Real syncing between a Mac and an iPhone or iPad uses CloudKit and push notifications, which need a paid Apple Developer account. The IDs in this repository belong to the maintainer's team, so use your own:

1. Create `Config/Signing.local.xcconfig` with your team ID and a prefix that you own:

   ```
   DEVELOPMENT_TEAM = ABCDE12345
   NISAB_ID_PREFIX = com.example
   ```

   Every bundle ID, the app group `group.com.example.Nisab` and the iCloud container `iCloud.com.example.Nisab` come from these two lines. Git ignores the file. Do not change the team or the bundle IDs in Xcode, because Xcode writes them to the project file.
2. Check what a target will use:

   ```sh
   xcodebuild -project Nisab.xcodeproj -target Nisab -showBuildSettings \
     | grep -E ' (DEVELOPMENT_TEAM|PRODUCT_BUNDLE_IDENTIFIER|NISAB_[A-Z_]+) ='
   ```
3. Build both apps from Xcode once, signed in to your Apple account, so that Xcode registers the IDs, the app group and the container for your team.
4. Import the schema into your container. See [CloudKit/README.md](CloudKit/README.md).

Run both apps as Debug builds, so both use the Development environment. `Scripts/build_bridge.sh` also uses your team and IDs.

The apps read the container and the app group from their Info.plist. If one is missing or not valid, the app stops when it needs the ID and names the key, instead of using another container.

If you cannot test something on a real iPhone or iPad, say so in the pull request and the maintainer will.

## Pull requests

- Add or update tests for any change in behaviour.
- Keep the tests passing and SwiftLint clean. On every pull request, GitHub uses Xcode 27.3 to run the package tests, SwiftLint and the app tests in English and Arabic on iPhone 18 Pro and iPhone Duo with iOS 27.2. It builds the Mac helper with the maintainer's IDs and with made-up ones, and makes Release archives of both apps without signing them. It also runs `Scripts/test_release_scripts.sh`, which checks the scripts for iPhone releases in a temporary repository. One job uses Xcode 26.3 to run the app tests on iOS 26.2, so the app has to compile with both. The translation check runs too. It does not run the iPad tests or `NisabUITests`.
- Write a commit message that says what changed and why.
- Say in the pull request if you change the CloudKit schema. It has to be deployed before a release.
- Nisab reads the official CodexBar. Please do not add a fork of it or a copy of its binary.

## Releasing the iPhone app

For the maintainer. A `v<version>.<build>` tag is a pre-release: a build for testing in TestFlight. Pushing one archives the iPhone app with Xcode 27.3, uploads it to TestFlight and adds a pre-release on GitHub, through `.github/workflows/release.yml`. Nothing here sends a build to App Review. That happens by hand in App Store Connect, and the build becomes a release only [after Apple has approved it](#after-apple-approves-a-build). Builds are made when they are needed, not on a schedule.

The Mac helper is built locally, as described [below](#releasing-nisabbridge), and its releases use `bridge-v` tags. The download link in the app opens the latest GitHub release, so only a helper release may be marked as latest. `Scripts/github_release.sh` keeps it that way, so use the workflows and not GitHub's release page for an iPhone build.

### Choosing the version and build

- The build number goes up with every upload. Use the next number that no tag has, on any branch.
- The version stays the same until Apple approves it for the App Store. From then on TestFlight takes only a higher version, so raise `MARKETING_VERSION` too, for example from 0.1 to 0.1.1 or 0.2.

### Making a test build

1. In a pull request, raise `CURRENT_PROJECT_VERSION` and add the build's section to `CHANGELOG.md`. That section becomes the text of the GitHub pre-release.
2. After the merge, tag that commit on `main` and push the tag. For version 0.1, build 10:

   ```sh
   git tag -a v0.1.10 -m "Nisab 0.1 (10)" <commit>
   Scripts/check_release_tag.sh v0.1.10
   git push origin v0.1.10
   ```
3. Approve the waiting **TestFlight pre-release** run in the Actions tab. The upload doesn't start before that.

The workflow stops before archiving if the tag is lightweight, is not on `main` or on a [release branch](#fixing-an-earlier-build), does not match the version and build of the `Nisab` target, has no section in `CHANGELOG.md`, or holds translated text that is missing or not approved yet. To retry a tag, re-run the failed job, or start a new run from the tag itself, because the environment refuses runs that start from a branch: `gh workflow run release.yml --ref v0.1.10 -f tag=v0.1.10`. App Store Connect rejects a build number it already has, so if only the GitHub job failed, re-run only that job.

### After Apple approves a build

Turn its pre-release into the App Store release. This changes only the GitHub entry and doesn't contact Apple:

```sh
gh workflow run github-release.yml -f tag=v0.1.10 -f stage=app-store
```

If a build in TestFlight has no pre-release on GitHub, run the same workflow with `stage=testflight` first. To see what either step would do, run `Scripts/github_release.sh app-store v0.1.10 --dry-run` on your Mac. If the workflow says that the latest release is not NisabBridge, run the command it shows at once, because the helper's download link is broken until then.

### Fixing an earlier build

When an earlier build needs a fix and `main` already has other changes, release the fix from a branch that starts at that build's tag:

1. Push the branch: `git push origin 'v0.1.10^{commit}:refs/heads/release/0.1'`.
2. Open a pull request against `release/0.1` with the fix, the next free build number and its changelog section. Wait for the checks. Don't merge `main` into this branch.
3. After the merge, run `git fetch origin` and tag the commit on `release/0.1`. Run `Scripts/check_release_tag.sh` from an up-to-date `main`, because the branch has the script as it was at the earlier tag. Then push the tag and approve the run as above.
4. The run uses the workflow file of the tagged commit. If that file is too old to add the GitHub pre-release, add it with `stage=testflight` as above.
5. Bring the fix and its changelog section to `main` in another pull request. The next build from `main` needs a higher build number than the fix.

### The signing environment

The workflow runs in the `testflight` environment, which accepts only `v*` tags and needs the maintainer's approval for each run. These secrets are stored in that environment, not in the repository. Without them, as in a fork, the workflow stops at its first step:

| Secret | Value |
| --- | --- |
| `ASC_KEY_ID`, `ASC_ISSUER_ID` | The IDs of an App Store Connect team API key with the Admin role, which cloud signing needs |
| `ASC_KEY_P8` | The full text of that key's `AuthKey_<id>.p8` file |
| `DEV_CERT_P12_BASE64` | An Apple Development certificate with its private key, exported as a password-protected `.p12` and encoded with `base64` |
| `DEV_CERT_PASSWORD` | The password of that `.p12` |

## Releasing NisabBridge

For the maintainer. NisabBridge updates itself with [Sparkle](https://sparkle-project.org). It reads a signed appcast from the `updates` branch, and downloads the DMG from the GitHub release. The updater is off in Debug builds, while `NISAB_UPDATE_KEY` is empty, and in a build with another bundle ID that still uses the maintainer's feed. Those builds only open the release page. To give your own copy updates, set `NISAB_UPDATE_FEED` and `NISAB_UPDATE_KEY` in `Config/Signing.local.xcconfig`, and run the release script with `NISAB_DOWNLOAD_PREFIX` set to the address of the folder that will hold your DMG, ending in `/`.

1. In a pull request, raise both `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` of the `NisabBridge` target. Sparkle compares the build number, so it must go up every time.
2. After the merge, run `Scripts/build_bridge.sh` on that commit. It needs a Developer ID Application certificate, the `nisab-notary` profile, and the update key in the login keychain. It makes `build/NisabBridge.dmg` and `build/appcast.xml`, and stops if a signature, an entitlement or the build number is wrong.
3. Publish a GitHub release tagged `bridge-v<version>` with the DMG, and mark it as latest. Version 0.1.13 and older look for that tag and a `.dmg` file.
4. Download the DMG from the release page and check that it opens.
5. Copy `build/appcast.xml` to the `updates` branch as `appcast.xml`, without changing it, and push. Macs are offered the version from then on. To stop offering it, push the previous appcast again.

The private update key never goes in the repository or on GitHub. If you change the Sparkle settings, the Sparkle version or these scripts, run:

```sh
Scripts/test_update_security.sh
```

It uses a small stand-in app, a local server and throwaway keys. It checks that a good update installs, and that a wrong key, a changed DMG, a changed appcast, another app's appcast and an update for a newer macOS are all refused. It also checks that no request carries a cookie.

## Test data

Never commit real account data. Fixtures use `user@example.com`, `/Users/example/` and made-up numbers. If you capture CodexBar output, replace emails, account IDs, project names, paths, costs and token counts first.
