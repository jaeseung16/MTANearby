# Plan: Favorite stations and App Intents

Status: **Proposed** (2026-12-01). Nothing is implemented yet. The open decisions are listed at the end.

This plan copies the approach from NYCBusNearby (`docs/plans/favorites.md`, `app-intents.md`, and
`icloud-sync.md` in that repo, implemented 2026-11-10 to 2026-11-29). Much of that code can be
ported almost unchanged. This document covers what is different for the subway app.

## What carries over from NYCBusNearby

| Bus app piece | Port to MTANearby | Changes |
|---------------|-------------------|---------|
| `FavoriteStop` + `FavoriteStopsStore` (JSON string in UserDefaults) | `FavoriteStation` + `FavoriteStationsStore` | ID is the parent station ID (`101`, `A27`). Use the App Group from the start, so no migration step is needed. |
| `FavoritesCloudSync` (iCloud KVS, one key per favorite, merge with `favoriteSyncedIds`) | Same file, renamed types | None to the merge logic. |
| `ViewModel.updateFavorites(origin:_:)`, `refreshFavoriteSnapshots()`, `missingFavoriteIds` | Same | Stations load synchronously from the bundle, so there's no "stops loaded" step. |
| `buses(at:)` with a `Set` of stop IDs | `trains(at:)` | Strip the `N`/`S` suffix before the membership test. |
| Sidebar favorites filter, star toolbar button, swipe/rename/reorder, `ContentUnavailableView` | Same in `ContentView` / `TrainsAtStopView` | Row shows route bullets (`RouteLabel`) to tell apart stations with the same name. |
| `mapRegion(showing:)` + `.id(stop.id)` on maps | Same in `TrainsAtStopView` / `TripUpdatesView` | None. |
| `AppDependencyManager` registration, one `AppShortcutsProvider` | `MTAShortcuts` | None. |
| `ShowNearbyBusesIntent`, `ShowFavoritesIntent`, `requestedFavoritesOnly` | `ShowNearbyTrainsIntent`, `ShowFavoritesIntent` | None. |
| `BusStopEntity` / `BusStopQuery`, `OpenStopIntent`, `NextBusesAtStopIntent`, `BusArrival` | `StationEntity` / `StationQuery`, `OpenStationIntent`, `NextTrainsAtStationIntent`, `TrainArrival` | Name search works better here (see S2). Direction matters (S3). |
| `getAllDataAsync()` shares a running download, `ensureFreshFeed(maxAge:)` | Same in `ViewModel.getAllData()` | 8 subway feeds instead of 3 bus feeds. |
| `AdsStarter` (ATT + AdMob when the scene becomes active) | Same | Fixes C2 below. |

## Findings from the current code

### Subway-specific

| # | Finding | Consequence |
|---|---------|-------------|
| S1 | `stops.txt` has 499 parent stations (`location_type` 1) and 998 platforms (`101N`, `101S`). The sidebar lists parent stations. | A favorite is a parent station. Direction is a filter, not part of the favorite (decision 1). |
| S2 | Riders know station names and lines ("Bedford Av", "Times Sq"), unlike 6-digit bus stop codes. But 77 names are shared, e.g. "86 St" ×6, "Canal St" ×6, "23 St" ×5. | Name search is a usable way to pick a station in Shortcuts and Siri, as long as each result shows its lines. |
| S3 | `MTATrain.getDirection()` gives north/south. The trip update's last stop gives the destination. | `TrainArrival` should say "Uptown 1 to Van Cortlandt Park in 3 min", not just "1 in 3 min". |
| S4 | There is no station → routes table. `ViewModel.stopsByRoute` uses the first character of the stop ID, which is the line group, not the routes that stop there (e.g. `A27` is served by A/C/E). It's also a computed `static var`, so it's rebuilt every time it's read. | Generate a `station_routes.txt` from the static GTFS (`stop_times.txt` + `trips.txt`), as the bus app planned `stop_routes.txt`. It's needed for the entity subtitle and the row label. |
| S5 | Stations are read from the bundle into `static let mtaStops` (no Core Data, no import). | Simpler than the bus app: no `ensureStopsLoaded()`. Snapshots in favorites still protect against a future `stops.txt` update. |
| S6 | `ViewModel.swift` and all of `Model/` are compiled into the watch target as well. | New model/store files must also compile for watchOS (KVS and App Groups are available there). Watch UI for favorites is a later step (decision 3). |
| S7 | Alerts are parsed in `MTAFeedDownloader.getAlert` and then thrown away. | A "service alerts for a line" intent needs the alerts kept first. Later candidate, not in this plan. |

### Same as the bus app before its favorites work

| # | Finding | Consequence |
|---|---------|-------------|
| G1 | `trains(within:from:)` only builds arrivals for stations within `maxDistance`, and tests `stopIds.contains` on an `Array` in a triple loop. | Add `trains(at:)` with a `Set`. |
| G2 | `ContentView` hides the whole list when `trainsNearby.isEmpty`. | Favorites must show without nearby trains or a location fix. |
| G3 | `updateStopsAndTrainsNearby()` returns early without `viewModel.location`. The "no nearby subway stations" alert fires whenever none are nearby. | Compute favorites without a location. Don't show the alert when there are favorites. |
| G4 | `selectedStop` / `selectedTrain` are `@State` in `ContentView`. | Intents need `ViewModel.requestedStationId` and `requestedFavoritesOnly`. |
| G5 | `ViewModel` is a private `let` of the `App` struct. | Register it with `AppDependencyManager`. |
| G6 | `getAllData()` clears all dictionaries before downloading. A second call during a download empties the data under the first. | Share the in-flight `Task`, as in the bus app, before any background intent. |
| G7 | Maps start from `viewModel.region`, centered on the user. | A far-away favorite's marker is off screen. Use `mapRegion(showing:)`. |
| G8 | No entitlements file. | Add App Group `group.com.resonance.MTANearby` and iCloud KVS. |

### Cleanup to do first

| # | Finding | Action |
|---|---------|--------|
| C1 | `MTAFeedConstant.apiKey` is a hard-coded MTA API key in a public repo. It isn't used: subway feeds no longer need a key. `restUrlString` points at the old EC2 server; `Model/REST/*`, its test, and the `amazonaws.com` ATS exception are dead code. | Remove them (the bus app did the same in `7114142`). Revoke the key in the MTA developer portal, since it stays in git history. |
| C2 | `MTANearByApp.init` asks for tracking authorization only when the status is **not** `.notDetermined`, so new users are never asked and `MobileAds.shared.start` never runs for them. | Port `AdsStarter` from the bus app (`b175f72`). |
| C3 | No `CLAUDE.md` and no `docs/plans` or `docs/worklogs`. | Add them. |

## Steps

### Step 0: Cleanup (~0.5 day)
C1, C2, C3, and G6. One commit each. Build the iOS and watch targets.

### Step 1: Station routes data (~0.5 day)
- `scripts/update_gtfs.py`: download the subway GTFS, write `stops.txt`, `routes.txt`, and a new
  `station_routes.txt` (`parent_station`, `route_id`, ordered as on MTA signs).
- `ViewModel.routesByStationId: [String: [MTARouteId]]`, read once like `mtaStops`.
- Replace `stopsByRoute` with a `static let` built from that table.
- Show the route bullets in the sidebar rows.

### Step 2: Favorites model, store, and iCloud sync (~1 day)
- `Model/FavoriteStation.swift`: `id`, `name`, `latitude`, `longitude`, `nickname?`, `addedAt`,
  `displayName`, `normalizedNickname(_:)`, `refresh(from:)`. Port from `FavoriteStop`.
- `Model/FavoriteStationsStore.swift`: App Group suite, JSON string under `favoriteStations`,
  `favoriteStations.unreadable` on decode failure, `favoriteSyncedIds`.
- `Model/FavoritesCloudSync.swift`: port unchanged except for type names.
- `ViewModel` `// MARK: - Favorites` extension: `favoriteStations`, `isFavorite`, add, remove,
  toggle, move, rename, `updateFavorites(origin:_:)`, `mergeFavoritesFromCloud()`,
  `syncFavorites()`, `favoritesDidChange()` (empty until Step 5).
- Entitlements, then one signed build in Xcode to register the App Group and iCloud.
- Add the files to both targets (S6).

### Step 3: Arrivals for any station (~0.5 day)
- `trains(at stations: [MTAStop]) -> [MTAStop: [MTATrain]]`. `trains(within:from:)` calls it.
- `ContentView`: one `trainsByStation` dictionary for nearby stations plus favorites, computed
  without a location too (G1, G3).

### Step 4: Favorites UI (~1–1.5 days)
Same as the bus app's Step 3:
- a "Favorites" filter toggle (`@AppStorage("showFavoritesOnly")`)
- a star button in `TrainsAtStopView`'s toolbar
- swipe actions and a context menu on rows
- rename, reorder, and delete with the filter on
- "No longer served" for missing stations
- `ContentUnavailableView` when there are no favorites
- map centering (G7)
- remove the `trainsNearby.isEmpty` gate (G2)

### Step 5: App Intents (~2 days)
1. **Base:** register the view model with `AppDependencyManager` (G5). Add the `AppIntents/` group
   and `MTAShortcuts`.
2. **`ShowNearbyTrainsIntent`** and **`ShowFavoritesIntent`** (`.foreground`, no parameters): set
   `requestedFavoritesOnly`, and `ContentView.showRequestedList()` applies it.
3. **`StationEntity`** (`id` = parent station ID, title = `displayName`, subtitle = routes, plus
   the GTFS name when there's a nickname). **`StationQuery: EntityStringQuery`**:
   - `suggestedEntities()` returns the favorites.
   - `entities(matching:)` matches favorites first, then station names (S2), capped at 20.
4. **`OpenStationIntent`** (`.foreground`): sets `requestedStationId`.
5. **`NextTrainsAtStationIntent`** (`.background`):
   - `ensureFreshFeed(maxAge: 60)`, then `trains(at:)`.
   - Returns `[TrainArrival]` (a `TransientAppEntity` with route, direction, destination, arrival
     time, and minutes away), plus a dialog.
   - Optional parameters: `direction` (uptown/downtown) and `route`, for "next Q at 86 St".
   - Measure the 8-feed download first.
6. Call `MTAShortcuts.updateAppShortcutParameters()` at launch and in `favoritesDidChange()`.
7. That's 4 App Shortcuts out of the 10 allowed.

### Step 6: Later
- Watch: favorites list on the watch (KVS syncs to watchOS directly), then watch intents.
- Widget or Control for a favorite station (needs a widget extension; favorites are already in
  the App Group).
- Spotlight (`IndexedEntity`), and onscreen "this station" (`appEntityIdentifier`).
- Service alerts per line (S7).

Total: about 6–7 working days, plus TestFlight rounds after Step 4 and Step 5, as in the bus app.

## Decisions for you

1. **Favorite granularity:** a station (recommended), or a station + direction (platform `101N`)?
2. **iCloud sync in the first release:** yes (recommended, because the code already exists), or
   local only first?
3. **Watch app:** compile-only for now (recommended), or show favorites on the watch in this
   release?
4. **`station_routes.txt` from static GTFS (Step 1):** OK to add a generator script and refresh the
   bundled data?
5. **Cleanup (Step 0):** remove the unused API key and REST code, and revoke the key?

## Related fix: reliable refresh at launch and on activation

Do this together with Step 0, before Steps 2–5. Background intents need the same freshness logic.
The causes are in `docs/worklogs/2026-12-01-favorites-app-intents-plan.md`.

1. **`ViewModel` owns the download state:**
   - `isDownloading`
   - `lastDownloadedAt: Date?` (set only on success)
   - `failedFeeds: Set<MTASubwayFeedURL>`
   - `feedAvailable` = at least one feed succeeded

   A failed feed throws through the task group. It isn't counted as an update.
2. **Download into new dictionaries and swap them in at the end.** For a failed feed, keep its
   previous data. Share a download that is already running (G6).
3. **`refreshIfStale(maxAge: 60)`** runs on `scenePhase == .active` (cold start, prewarm, and
   resume). Remove the download from `ViewModel.init`.
4. **The Refresh button and the "Refreshed:" label use `lastDownloadedAt`.**
   - The button is enabled when the last download failed, when there's no data, or when the data
     is more than 60 s old.
   - The label shows the time of the last successful download.
5. **Show progress during any download.** Replace the blank list with a status:
   - "Finding your location…"
   - "Downloading…"
   - "Couldn't reach the MTA. Retry"
   - "No trains in the next N min"
6. **Apply `maxAgo`/`maxComing` in the sidebar** as well, so a listed station always has
   arrivals.
7. **Log with `Logger(subsystem:category:)`**, including whether the launch was a prewarm
   (`ProcessInfo.processInfo.environment["ActivePrewarm"] == "1"`). Then confirm the cause on a
   device with Console.
