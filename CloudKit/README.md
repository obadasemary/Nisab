# CloudKit schema and helper setup

`nisab.ckdb` is the CloudKit schema. You only need this page to run the apps with your own Apple Developer team, or to release Nisab. The commands use two variables: set them to your own team and container. With `NISAB_ID_PREFIX = com.example`, the container is `iCloud.com.example.Nisab`.

```sh
TEAM_ID=ABCDE12345
CONTAINER=iCloud.com.example.Nisab
```

The released apps use `iCloud.com.SamuraiStudios.Nisab`, which only the maintainer's team can manage. All records live in the private database, default zone:

| Record type | Record name | Indexes |
| --- | --- | --- |
| `Snapshot` | `snapshot-latest` | `___recordID` queryable |
| `Heartbeat` | `heartbeat` | `___recordID` queryable |
| `CostHistory` | `cost-<provider>` | `___recordID` queryable |
| `SnapshotHistory` | one per provider and capture | `___recordID` queryable, `provider` queryable, `capturedAt` queryable and sortable |
| `Alert` | `alert-<key>` | `___recordID` queryable, `firedAt` queryable and sortable |
| `AlertSettings` | `alert-settings` | `___recordID` queryable |
| `AlertState` | `state-<key>` | `___recordID` queryable, `firedAt` queryable |
| `RemoteRequest` | `remote-request-sync` | `___recordID` queryable |
| `RemoteMac` | `remote-mac-<id>` | `___recordID` queryable, `updatedAt` queryable |
| `RemoteDevice` | `remote-device-<id>` | `___recordID` queryable, `updatedAt` queryable |

## Management token (once per machine)

1. CloudKit Console → your container → Settings → Tokens & Keys → create a management token.
2. Run `xcrun cktool save-token --type management` and paste the token when asked. It is stored in the Keychain; never commit it.
3. `query-records` on the private database may also need a user token: `xcrun cktool save-token --type user`, pasting a user token from the same Console page.
4. Check it: `xcrun cktool export-schema --team-id "$TEAM_ID" --container-id "$CONTAINER" --environment development` prints the current schema.

## Import into Development

Development creates record types on first save, so a helper that already ran may have left types behind. Export first; if a type exists with different field types, reset the Development environment in CloudKit Console before importing.

```sh
xcrun cktool validate-schema --team-id "$TEAM_ID" --container-id "$CONTAINER" --environment development --file CloudKit/nisab.ckdb
xcrun cktool import-schema --team-id "$TEAM_ID" --container-id "$CONTAINER" --environment development --file CloudKit/nisab.ckdb
```

## Deploy to Production

TestFlight and Release builds use Production.

Do steps 1 and 2 again whenever `AlertSubscription.make()` changes, before you ship the build. Production may refuse a subscription it has not seen. A device that has the older one then keeps getting English alerts, and the app shows no warning.

1. Register the alert subscription in Development first: run a Debug build of the iPhone app, signed in to iCloud, and allow notifications. Until the subscription is deployed, Production refuses it with `attempting to create a subscription in a production container`, and no alert reaches a TestFlight device. Before you deploy a changed subscription, make sure that Development saved it: Console on the Mac, with the iPhone selected, shows no `Could not save the alert subscription` from Nisab. If only the older one is there, the app shows no warning.
2. In CloudKit Console: the container → Schema → Deploy Schema Changes… → Production. The review list and `export-schema` do not show subscriptions: deploy even when the list is empty.
3. Confirm the record types:

```sh
xcrun cktool export-schema --team-id "$TEAM_ID" --container-id "$CONTAINER" --environment production
```

The output lists `Snapshot`, `Heartbeat`, `CostHistory`, `SnapshotHistory`, `Alert`, `AlertSettings`, `AlertState`, `RemoteRequest`, `RemoteMac` and `RemoteDevice`. The normal sync works without the last three, but remote access does not.

4. Open the TestFlight app and its Alerts tab. "Alerts can’t reach this device yet" means the subscription was not saved. No warning does not prove that a changed subscription was saved, because an older one also hides the warning. An alert that arrives in Arabic in the TestFlight app, with Nisab in Arabic, proves it.

Release builds write to Production (`ICLOUD_ENVIRONMENT = Production` in `project.pbxproj`), and Production rejects fields it does not know. When a change adds a field, import the schema into Development and deploy it to Production before you ship the build that writes the field. Debug builds use Development, which adds fields on first save.

Update the helper before or together with the iPhone app. An older helper ignores settings it does not know, such as quiet hours.

### Send a test alert in Development

This creates an `Alert` record, so a Debug build of the app gets a push. It needs the user token from step 3 of [Management token](#management-token-once-per-machine). Set `firedAt` to the current time in UTC.

```sh
xcrun cktool create-record --team-id "$TEAM_ID" --container-id "$CONTAINER" --environment development \
  --database-type private --record-type Alert --fields-json '{
    "provider": {"type": "stringType", "value": "codex"},
    "kind": {"type": "stringType", "value": "weekly.deficit"},
    "threshold": {"type": "doubleType", "value": 5},
    "firedAt": {"type": "timestampType", "value": "2026-12-24T10:00:00Z"},
    "title": {"type": "stringType", "value": "Codex weekly"},
    "body": {"type": "stringType", "value": "7% ahead of pace — runs out in 2d 3h"}}'
```

The record gets a random name, which the alert history accepts. If `cktool` says that the session has expired, save a new user token. To test the whole path from the Mac, run a Debug build of NisabBridge, which writes to Development, and set **Pace deficit** in the app to its lowest setting, 1 point. An alert comes only when a weekly limit is that far ahead of pace.

## Install the Mac helper as a Login Item

Only Release builds register a Login Item. A Debug build run from Xcode syncs to Development while it is open and never adds itself to the Login Items, so it cannot end up running next to the installed helper.

1. Get the DMG from the Releases page, or build your own with `Scripts/build_bridge.sh` (it needs a Developer ID certificate and [your team](../CONTRIBUTING.md#running-the-apps-with-your-own-team)). Copy `NisabBridge.app` from the DMG to `/Applications`, replacing any older copy.
2. `open /Applications/NisabBridge.app` once. It registers with `SMAppService.mainApp` and starts syncing to Production; `sfltool dumpbtm | grep -i nisab` shows the Login Item.
3. The status window (open the app again) shows "Login item: Enabled". A Debug build shows "Not registered by Debug builds" there.
4. Within six minutes the latest snapshot is in CloudKit (use `--environment development` for a Debug run):

```sh
xcrun cktool query-records --team-id "$TEAM_ID" --container-id "$CONTAINER" --environment production --database-type private --zone-name _defaultZone --record-type Snapshot
```

Logs: `log show --predicate 'subsystem == "com.SamuraiStudios.NisabBridge" OR subsystem == "com.SamuraiStudios.NisabCore"' --last 10m --style compact`.

If a Keychain or cookie prompt appears, or `Heartbeat.lastError` mentions Keychain, cookies or login, the CLI cannot read provider credentials from the Login Item context; the fallback is reading CodexBar's `widget-snapshot.json`.
