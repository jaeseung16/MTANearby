# 2026-12-02: Step 0 cleanup (C1, C2, C3, G6)

Step 0 of `docs/plans/favorites-and-app-intents.md`. One commit per item. C3 is logged in
`2026-12-02-claude-md.md`.

## Fix: CRLF rows in the bundled GTFS files

- Found while writing the replacement test for C1. `stops.txt` and `routes.txt` end rows with
  CRLF, and `CSVDecoder` used `\n` only. The last column kept a trailing `\r`, so
  `MTAStop.parentStation` was `"101\r"`, not `"101"`.
- Nothing reads `parentStation` today, but Step 1 (station → routes) and Step 2 (favorites) will.
- `ViewModel.read(from:type:)` now sets `delimiters.row = .standard` (`\n` or `\r\n`).
- Separate commit, before C1, so the new test passes at every commit.

## C1: Remove the unused API key, the REST code, and the ATS exception

- Deleted `Model/Helper/MTAFeedConstant.swift`. Nothing used it: the hard-coded MTA API key,
  `httpHeaderForApiKey`, the HTTP constants, and `restUrlString` (the old EC2 relay server).
- Deleted `Model/REST/` (7 files) and the `init(from: RestDirection)` /
  `init(from: RestVehicleStatus)` initializers in `MTADirection` and `MTAVehicleStatus`.
  Removed their entries from the pbxproj (iOS, watch, and test targets).
- Removed the `NSAppTransportSecurity` exception for `*.amazonaws.com` from
  `MTANearby-Info.plist` and `WatchMTANearby-Watch-App-Info.plist`.
- The old test decoded `RestResponseWrapper`. Replaced it with `testBundledStopsDecode` and
  `testBundledRoutesDecode` (`@testable import MTANearby`): 499 stations, two platforms each,
  each platform's ID is its parent ID plus `N`/`S`.
- The test target's deployment target was iOS 16.2, which can't import the iOS 26 app module.
  Raised it to 26.0.
- `CLAUDE.md`: updated the test section and removed the REST notes. Also reverted my C3 change of
  the test simulator to `iPhone 17 Pro`: `iPhone 17 Pro` exists only for iOS 26.5, and
  `xcodebuild` picks `OS:latest` (27.2), where `iPhone 17` exists.
- iOS tests pass on the iPhone 17 simulator (iOS 27.2). The watch app builds.
- **Still to do (you):** revoke the key in the MTA developer portal. It stays in git history.

## C2: Request tracking authorization when the app is active

- Ported `AdsStarter` from NYCBusNearby (`b175f72`) unchanged, as `Protobuf/AdMob/AdsStarter.swift`
  (iOS target only).
  - The old check in `MTANearByApp.init` was inverted: it asked only when the status was **not**
    `.notDetermined`. New users were never asked, and `MobileAds.shared.start` never ran for them.
  - It also ran in `App.init`, before the app is active, when the prompt can't be shown.
- `ContentView` calls `adsStarter.appDidBecomeActive()` on `scenePhase == .active`
  (`initial: true`), and shows `BannerAd` only after `adsStarted`. Until then a clear 50 pt spacer
  keeps the layout from jumping.
- Removed the ATT code and the `AppTrackingTransparency`/`GoogleMobileAds` imports from
  `MTANearByApp`.
- Added `INFOPLIST_KEY_NSUserTrackingUsageDescription` (same text as the bus app) to both iOS
  build configurations. Without it, the ATT request crashes the app.
- The iOS app builds. The ATT prompt still needs a check on a device or a fresh simulator install.

## G6: Share a running feed download

- `getAllData()` cleared all three caches and then downloaded. A second call during a download
  (for example, the Refresh button right after launch) cleared the data under the first one.
- Now, as in the bus app's `getAllDataAsync()`:
  - `feedDownloadTask: Task<Bool, Never>?` holds the running download. A second caller awaits its
    result instead of starting another download.
  - `downloadAll()` (renamed from `downloadAll2()`) merges the feeds into new dictionaries and
    assigns them once, after all feeds finish. Readers never see half-cleared data.
  - `numberOfUpdatedFeed` is set once at the end, not once per feed. The iOS and watch
    `ContentView`s only check it for `== MTASubwayFeedURL.allCases.count` and then refresh the
    list, so they behave the same, with fewer list rebuilds.
- Not changed (it's the plan's "reliable refresh" work): a failed feed still counts as updated,
  its old data is dropped, and there's no `lastDownloadedAt` or refresh on activation yet.
- iOS tests pass (iPhone 17, iOS 27.2). The watch app builds.
