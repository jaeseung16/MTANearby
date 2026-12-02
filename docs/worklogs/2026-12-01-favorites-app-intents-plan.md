# 2026-12-01: Plan for favorites and App Intents

Read NYCBusNearby's `CLAUDE.md`, `docs/plans/favorites.md`, `app-intents.md`, `icloud-sync.md`, the
2026-11-29 review, and its git history. Then read MTANearby's app, `ViewModel`, `ContentView`,
models, feed downloader, bundled GTFS data, Info.plist, and target settings.

## Result
- Wrote `docs/plans/favorites-and-app-intents.md`. Its steps are:
  - Step 0: cleanup
  - Step 1: station → routes data
  - Step 2: favorites store with App Group and iCloud KVS
  - Step 3: arrivals for any station
  - Step 4: UI
  - Step 5: App Intents
  - Step 6: later work
- Main differences from the bus app:
  - Favorites are parent stations (499).
  - Station names are searchable but 77 are shared, so routes are needed in subtitles.
  - Arrivals need a direction.
  - There's no Core Data import.
  - The watch target compiles `ViewModel.swift`.
- Found during the investigation:
  - A hard-coded, unused MTA API key in `MTAFeedConstant.swift` (public repo).
  - Dead REST/EC2 code and its ATS exception.
  - Inverted ATT logic in `MTANearByApp.init`: new users are never asked, and AdMob never starts.
  - `getAllData()` isn't safe to call twice at once.
- No code changed. Five decisions are open (end of the plan).

## Investigation: no trains after launching or returning to the app

### Checks
- All 8 MTA subway feeds return 200 without an API key, in 0.05–0.09 s (curl).
- Simulator (iPhone, iOS 26.2), location set to Bryant Park and already granted:
  - A cold launch downloaded all 8 feeds in 0.11–0.14 s.
  - The station list filled within a second.
- So the network and the parser work. The problem is when the app downloads and how it reports
  the result.

### Causes found in the code
1. The only automatic download is the `Task` in `ViewModel.init`. Nothing refreshes when the app
   becomes active: there's no `scenePhase` handling.
   - After the app has been in the background longer than `maxComing` (30 min), every arrival is
     in the past. `TrainsAtStopView.isValid` hides all of them, but the sidebar still lists the
     stations.
   - If iOS prewarms the app, `ViewModel.init` (and the download) may run long before the user
     opens it. This isn't confirmed yet.
2. `lastRefresh` is `@State Date()`. It's set when `ContentView` is created, not when a download
   finishes. So after a launch, the button stays disabled for 60 s however old or empty the data
   is, and "Refreshed:" shows the wrong time.
3. Failures are silent:
   - A failed feed returns an empty `MTAFeedWrapper`, but still increments `numberOfUpdatedFeed`.
     So `feedAvailable` is always true, and the "Can't access MTA feed" alert never appears.
   - The failure is only logged with `log`, with no subsystem or category.
4. `showProgress` starts false and only the Refresh button sets it. The download at launch shows
   no progress.
5. `getAllData()` clears all the data before downloading. A failed or overlapping download leaves
   nothing.
6. The sidebar lists any station with any arrival time, including past ones, so a station can be
   listed but empty when opened.
