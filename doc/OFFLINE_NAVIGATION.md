# Offline navigation for Flutter

[Back to the main README](../README.md#offline-navigation) · [Try the example](#try-the-example) · [Download regions](#download-regions) · [Request an offline route](#request-an-offline-route) · [Troubleshooting](#troubleshooting)

On Android and iOS, use **TomTom** or **TomTom Orbis** with `NBNavigation.offline` to prepare the trip.
The **routing network** lets the device calculate routes. **Map tiles** and
cached style resources let it display the map. Check both before disconnecting.

Online and offline requests use the same `NBNavigation.fetchRoute()` method.
Select `NavigationRouteMode.offlineOnly` to require local routing. Verify that
the response contains a route and reports `NavigationRouteSource.offline`.

## Try the example

Connect to Wi-Fi and launch the example from the repository root with a valid access key.

```sh
cd example
flutter pub get
flutter run --dart-define=ACCESS_KEY=YOUR_ACCESS_KEY
```

You can also run `flutter run` and enter the key on the home screen.

1. Open **Full Navigation Experience Example**. Under **Settings → Online & offline**,
   select **TomTom** or **TomTom Orbis** and tap **Apply**. MapTiler supports online use only.
2. Tap the download icon in the top bar or open **Offline maps management**
   from the home screen. In **Regions**, choose **United States** and search
   for **Lexington, Virginia** by region ID `6148`. Verify the name and
   boundary in the current catalog before selecting the region.
3. Tap **Download selected**. In **Downloads**, wait for both routing and map
   data to finish. Return to the map and let the selected style load while
   connected. Blue highlights show downloaded areas with available boundaries.
4. Select **Offline** above the map. Open **Edit stops → Import coordinates**,
   paste these two lines in latitude, longitude order and tap **Replace stops**.

   ```text
   37.7840,-79.4428
   37.7930,-79.4290
   ```

5. Tap **Get directions** and check for **offline** in the summary below the
   map. Tap **Preview** or **Simulate**. For GPS guidance, open **Navigation
   view style**, turn off **Simulate navigation**, apply the change and tap **Start**.
6. To test a disconnected restart, close the app, disconnect the device, and
   reopen the same installation. Repeat steps 4–5. Check the map, instructions
   and route source separately. Offline speech needs a locally available TTS voice.

For other trips, download all regions along the route and likely detours.
**Around Area** searches within 5–100 km of the map center. **Along Route**
uses an online car route to find regions without changing the routing policy.
Both search the selected country. When disconnected, enter coordinates or
long press the map. Place search and stop optimization require connectivity.
See the [example settings](../example/README.md#full-navigation) for truck
profiles, route alternatives and downloaded region highlights.

## Set up the SDK

Complete the [platform setup](../README.md#initialization) and review
[location permissions](../README.md#required-permissions). The Dart snippets
below can share one file. Call `initializeAccount` once before creating the map.
Start `prepareOffline` separately so the map can appear while the engine starts.
Await it before opening the download manager or requesting an offline route.

```dart
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

final offline = NBNavigation.offline;

Future<void> initializeAccount(String accessKey) async {
  await NBNavigation.initNextBillionWithTileServer(
    accessKey: accessKey,
    server: WellKnownTileServer.nbTomtom,
  );
}

Future<void> prepareOffline() async {
  await offline.configure(
    routeMode: NavigationRouteMode.offlineOnly,
    networkPolicy: OfflineDownloadNetworkPolicy.wifiOnly,
  );
  await offline.initialize();
}
```

Use the Navigation SDK to manage both datasets. Mixing these operations with
Maps Flutter's `RegionalOffline` manager can interfere with navigation downloads.
The native SDK manages storage and catalog caches. On iOS, Navigation 4.3.0 and
[Maps Flutter 4.1.0](https://pub.dev/packages/nb_maps_flutter/versions/4.1.0)
share the same iOS Maps 2.5.0 Swift package.

### Choose a routing policy

`configure()` affects subsequent route requests and rerouting across the
process. Keep the selected policy active during guidance. Read the current
values with `await offline.getConfiguration()` before temporarily changing them.

| Example | NavigationRouteMode | Behavior |
|---|---|---|
| Online | `onlineOnly` | Use the online provider. This is the SDK default. |
| Offline | `offlineOnly` | Require local data. A failed local request cannot fall back online. |
| Prefer online | `onlinePreferred` | Try online first and allow native fallback to local data. |
| Prefer offline | `offlinePreferred` | Try local data first and allow native fallback online. |
| Auto | `smart` | Let the native SDK choose the provider. |

`networkPolicy` controls **downloads**. Both platforms accept `wifiOnly` and
`anyNetwork`. Only Android accepts `unmetered`. Pass both settings when
calling `configure()` because omitted arguments use their defaults.

## Download regions

### Find a region while connected

Use full English country names or a code returned by `listCountries()`.
Synchronize the catalog before the first read. For multiple countries, use
`fetchRegionsForCountries(['bel', 'lux'])`. Display any catalog errors
alongside the usable rows.

```dart
Future<List<OfflineNavigationRegion>> loadRegions(String country) async {
  if (!await offline.isMapDownloadSupported()) {
    throw StateError('Switch to TomTom or TomTom Orbis before downloading regions.');
  }
  await offline.syncRegions(countries: [country]);
  final catalog = await offline.fetchRegions(country: country);
  for (final error in [
    catalog.routingError,
    catalog.mapError,
    catalog.installedMapError,
  ]) {
    if (error != null) debugPrint(error);
  }
  return catalog.regions;
}
```

Call `loadRegions('United States')` for the example trip. Match the user's
selection by `regionId`. Use `name` for display and `adminL1`, `adminL2`,
`adminL3`, `catalogName`, `adminLevel`, `adminType` and `source` for grouping
where available. Check `hasRouting`, `hasMapTiles`, `routingSizeBytes` and
`mapSizeBytes` before starting a download. Sizes can be unavailable.

### Track the download page

Open a session for the lifetime of the Flutter download page. Subscribe before
starting a transfer. The stream sends a snapshot followed by updates. Routing
counters count tiles and map counters count bytes. Invoke `download` from the
page's download button. Call `close` when the page closes, even if the host
Android activity or iOS view controller stays alive.

```dart
class DownloadPageSession {
  StreamSubscription<List<OfflineRegionProgress>>? _updates;
  String? _pageId;
  bool _closed = false;

  Future<void> open(void Function(List<OfflineRegionProgress>) onProgress) async {
    final id = await offline.beginDownloadPage();
    if (_closed) {
      await offline.endDownloadPage(id);
      return;
    }
    _pageId = id;
    _updates = offline.progress.listen(
      onProgress,
      onError: (Object error) => debugPrint('Download status unavailable: $error'),
    );
  }

  Future<OfflineRegionOperation> download(int regionId) async {
    try {
      return await offline.downloadRegion(regionId);
    } on OfflineRegionOperationException catch (error) {
      final result = error.outcome;
      debugPrint('Routing: ${result.routing.state.name}');
      debugPrint('Map: ${result.mapTiles.state.name}');
      rethrow;
    }
  }

  Future<void> close() async {
    _closed = true;
    final id = _pageId;
    _pageId = null;
    try {
      await _updates?.cancel();
    } finally {
      if (id != null) await offline.endDownloadPage(id);
    }
  }
}
```

Create one session per page and open it once. Closing the session releases
its listener and token. Active downloads continue under native SDK control.
Keep the app in the foreground during preparation and resume interrupted
downloads as needed. The plugin does not install an Android foreground
download service or guarantee persistent iOS background transfers.

Use the same positive 32-bit region ID for all controls.

| Operation | Effect |
|---|---|
| `downloadRegion(id)` | Request routing and map data. The map may still be queued when the call returns. |
| `pauseRegion(id)` / `resumeRegion(id)` | Pause or continue a transfer. |
| `cancelRegion(id)` | Stop pending work and retain persisted data. |
| `deleteRegion(id)` | Remove both datasets. Read back the local state after a partial failure. |

Each result contains independent `routing` and `mapTiles` acknowledgements.
Inspect `state` (`accepted`, `alreadyDone`, `alreadyInProgress`, `failed`,
`unknown`) and `nativeState`. See the example's
[download controller](../example/lib/offline_maps_controller.dart) for the
complete lifecycle, error handling and refresh logic.

### Check local data after a download or restart

After a cold start, run the same account and engine initialization. Skip catalog
discovery while disconnected. `syncRegions` and `fetchRegions` can use the network.
Use the progress snapshot for routing and local installation records for maps.

```dart
Future<({bool routing, bool mapTiles})> localStatus(int regionId) async {
  final rows = await offline.progress.first.timeout(const Duration(seconds: 15));
  final installed = await offline.listInstalledMapRegions();
  return (
    routing: rows.any((r) =>
        r.regionId == regionId && r.routing?.state == OfflineTaskState.completed),
    mapTiles: installed.any((r) => r.regionId == regionId && r.packagesComplete),
  );
}
```

For the sample, call `await localStatus(6148)`. A missing row means readiness
has not been confirmed. Continue observing updates while a transfer is active.
A completed operation, 100% transfer, or `downloadsComplete` alone cannot
confirm map display or coverage of the entire trip.

After installation, call `await offline.refreshMapResources()` to refresh
registered maps. Load the application's map style and inspect
`await offline.getPreviewStatus()`. Check `stylesReady` and any available
`previewBundleReady`, `spritesReady` and `tileJsonReady` values. Android exposes
only the cached style check. A null probe means unknown. For cached region
outlines, call `getRegionBoundary(id, fetchIfMissing: false)`.

## Request an offline route

After `prepareOffline()` and regional installation, call `fetchOfflineTrip()`.
This example requests a car route in Lexington. It checks both the returned
routes and the actual source, so a change to the global policy is visible.
See the [Full Navigation planner](../example/lib/full_navigation_example.dart)
for the same flow with interactive stops and a choice of providers.

```dart
Future<DirectionsRouteResponse> fetchOfflineTrip() async {
  final response = await NBNavigation.fetchRoute(RouteRequestParams(
    origin: const LatLng(37.7840, -79.4428),
    destination: const LatLng(37.7930, -79.4290),
    mode: ValidModes.car,
    option: SupportedOption.flexible,
    geometry: SupportedGeometry.polyline6,
    alternatives: false,
  ));
  if (response.directionsRoutes.isEmpty) {
    final code = response.errorDetails?['code'] ?? response.errorCode;
    throw StateError('Route failed ($code): ${response.message}');
  }
  if (response.routeSource != NavigationRouteSource.offline) {
    throw StateError('Expected an offline route, got ${response.routeSource}');
  }
  return response;
}
```

### Start full-screen guidance

After obtaining the required permissions, pass the original route and alternatives
to the launcher. This preserves native guidance, annotations and request options.
Use `await simulateOfflineTrip()` for the sample, or set `shouldSimulateRoute`
to `false` for GPS guidance. Android requires location permission even for
simulation. For an embedded view, see [embedded navigation](../README.md#launch-embedded-navigationview).

```dart
Future<void> simulateOfflineTrip() async {
  final response = await fetchOfflineTrip();
  final routes = response.directionsRoutes;
  await NBNavigation.startNavigation(NavigationLauncherConfig(
    route: routes.first,
    routes: routes,
    shouldSimulateRoute: true,
  ));
}
```

### Route options and limitations

- Decode route and step geometry using `route.effectiveGeometryPrecision`.
  Local routes can return `polyline6` even when `polyline` was requested.
- Both providers support `left_turn` and `right_turn` avoidances. Geofence IDs
  require online routing. Use `bbox:south,west,north,east` for offline exclusions.
- Set `alternatives: true` to request alternatives. The default upper bound is three.
- Offline trucks use the highest selected emission class and support
  `fuelType`, `honorRestrictions`, hazardous cargo and ADR tunnel restrictions.
  With Flexible truck routing, omit `tunnelRestrictionCode` to derive it from cargo
  or set a code such as `TunnelRestrictionCode.bd` for B|D. Cars with effective
  emission classes require online routing even under a mixed policy.
- Request `SupportedRoadInfo.toll` for segments and `tollDistance` for meters.
  Cost and toll locations require online routing. Offline routes support
  `hazard` and `fixedSpeedCamera`. Read `route.toll?.segments`, `route.hazards`
  and `route.fixedSpeedCameras`. An empty list means no matches. Null means
  unavailable or unrequested, including toll distance without segment coverage.
- Check `route.restrictionViolations` or `response.errorDetails?['restrictionViolations']`
  for service-reported restrictions. Cached routes and iOS fused reroutes
  preserve these fields and the request parameters.
- For curb arrivals, pass [one entry per stop after the origin](../README.md#fetch-routes).
- An online reroute returning HTTP 422 stops retries and offline fallback.
  An earlier offline data version mismatch can take priority. Check for
  `OFFLINE_DATA_VERSION_MISMATCH`, `ROUTE_NOT_POSSIBLE_UNDER_RESTRICTIONS`
  and `OFFLINE_EMISSION_CLASS` in route response error details.

### Upgrade road data and switch providers

The 1.12 engine requires compatible road data. Connect before the first trip
to resolve the current release and update regions marked `routingUpdateAvailable`.
An old boundary or installed map can remain visible while road data needs an
update. Check the installed data and run an offline-only route before disconnecting.

Choose the tile server before initialization if possible. To switch at runtime,
stop navigation and route requests, close download pages and pause active
downloads first. The switch changes the tile server for every map in the process.

```dart
final offline = NBNavigation.offline;
final engine = await offline.getDataEngineVersion();
await offline.switchOfflineDataSource(OfflineDataSource.tomTomOrbis);
final provider = await offline.getCurrentOfflineDataSource();
final countries = await offline.listCountries();
```

Each provider keeps its own downloads. Rebuild map overlays and reload regional
IDs and routes after switching. A failed initialization can leave the tile server
changed. Check the provider before retrying. Use the SDK defaults or a configuration
that matches the selected provider.

## Troubleshooting

| Symptom | What to check |
|---|---|
| The app returns an online route | Check `getConfiguration()`, the active tile server and `response.routeSource`. Use `offlineOnly` for a strict test. |
| The map appears but routing fails | Check routing progress for all regions along the trip. A healthy engine and two installed endpoint regions may still leave gaps. |
| Routing works but the map is blank | Check installed map packages, the active style and preview resources. A download-only session may not have loaded the style. |
| A transfer stalls | Check the download network policy, each subtask's state and error, and whether the app is in the foreground. |
| The first request after a restart fails | Await initialization and check local state. Use `healthCheck()` for engine, data and schema versions. |

For route failures inspect `response.errorDetails?['code']`, `errorCode` and
`message`. The SDK retains available HTTP statuses such as 401. Common codes
are `-1001` engine not initialized, `-1002` offline data not ready, `-1003`
data version mismatch, `-1004` invalid arguments, `-1005` timeout, `-1006`
interrupted, `-1007` network unavailable and `-1` other failures. An empty
result without an explicit error maps to `NO_ROUTES`.

Native management failures can throw `PlatformException`. A partial or combined
failure can throw its subtype `OfflineRegionOperationException`. Check
`outcome.routing` and `outcome.mapTiles` separately. On Android both can be
unknown even after one dataset changed. The exception's `progress`,
`installedMapRead` and `installedMap` are local observations. Missing observations
do not prove rollback. Recheck installed data before retrying a deletion.

### Change the data source

Use `initialize()` for the SDK default. To switch sources, close navigation
and all download pages, call `await offline.shutdown()`, then initialize with
one configuration. Use `OfflineDataConfiguration.latest(manifestUrl)` for
release discovery or `OfflineDataConfiguration.fixed(dataRootUrl: root,
ambientVersion: version)` to pin a compatible release. Pass the configuration
as `offline.initialize(configuration: configuration)`. The native SDK handles
caching, migration and fallback. Leave its local directories intact.
`shutdown()` tears down the engine process-wide and retains downloaded data.

## Device tests

See the [live planner test](../example/integration_test/full_navigation_live_test.dart)
and [example instructions](../example/README.md#testing-full-navigation) for a
real download, an offline-only request and simulated movement in an embedded
view. That test leaves connectivity enabled. Also verify disconnected restart,
missing coverage, partial failures, deviation and recovery on a test device.

Run the account-free native bridge smoke test from the repository root.

```sh
cd example
flutter test integration_test/offline_bridge_test.dart -d DEVICE_ID
```

### Physical devices

From the repository root, use the guarded runner for physical regression. It builds the target first,
runs that explicit binary, checks the test identity, and serializes Flutter
builds. Failed builds and output from a previously installed target are rejected.
The private JSON file must contain `ACCESS_KEY` and stay outside the repository.

```sh
cd example
FLUTTER_BIN=/path/to/flutter python3 test_driver/run_device_regression.py \
  --platform ios --device USB_UDID --config /absolute/private-test-config.json \
  --target integration_test/offline_bridge_test.dart \
  --expected 'new truck options survive a real route request'
```

Use `--platform android --mode profile` for Android AOT regression. Other targets
are `offline_download_device_test.dart` (real download/control/delete),
`offline_boundary_device_test.dart` (uncached/cached boundaries),
`offline_route_lab_device_test.dart` (cache/export and 100 valid navigation
sessions), `offline_demo_controls_device_test.dart` (data-source UI), and
`pr70_review_device_test.dart` (N1–N14). Supply the matching test title with
`--expected`. The route matrix accepts `--define REVIEW_ROUTE_ONLY=true` for
online-only checks.

For N13 geometry regression, run this from `example` with a connected device.
Android uses a separate `.pr70` application ID for this target. For an iPhone,
use `--platform ios` on a test device without an installed copy of the example.
`flutter drive` removes the app and its local data after the run.

```sh
python3 test_driver/run_device_regression.py \
  --platform android --mode profile --device DEVICE_ID \
  --config /absolute/private-test-config.json \
  --target integration_test/pr70_review_device_test.dart \
  --expected 'PR70 native contracts and North America route matrix' \
  --define REVIEW_CASES=N13-polyline,N13-polyline6 \
  --define REVIEW_PRECISION_VIEWS=true
```

N13 checks online and offline route sources, both endpoints (within 50 m),
and step geometry after a disk cache round trip. The view flag also draws
the cached offline `polyline` result and checks that the first simulated
navigation position is within 50 m of the route start. Android navigation
requires location permission. To test drawing without starting navigation,
replace `REVIEW_PRECISION_VIEWS=true` with `REVIEW_PRECISION_MAP=true`.
Keep the device online for the control requests and the Falls Church download.
The offline cases enforce `offlineOnly` and verify the SDK reports `offline`.

Route fixtures use the editor controller directly. Test keyboard input separately.
Memory samples distinguish Android PSS from iOS RSS and sampled weak references.
Object counts and RSS alone are not a complete leak or stability audit.

### Disconnected restart

Run the command for your platform from the repository root. Each runner installs
an AOT app once, then terminates and relaunches it for disconnected checks.

```sh
FLUTTER_BIN=/path/to/flutter bash ios/Tests/run_offline_acceptance.sh \
  USB_IPHONE_UDID /absolute/private-test-config.json
FLUTTER_BIN=/path/to/flutter python3 android/Tests/run_offline_cold_start.py \
  ANDROID_DEVICE_ID /absolute/private-test-config.json
```

The iOS XCTest controls system connectivity and GPS for full-screen and embedded
rerouting. Keep the device unlocked and allow system permission prompts. The
Android runner verifies system disconnection, different process IDs, all five
route policies, and cached-route native navigation. Test GPS deviation and
rerouting separately on Android. The runner temporarily grants location permission
and restores the earlier grants. Both runners restore network settings and
delete only their explicitly owned region. Android diagnostic options
`--keep-data-on-failure` and `--reuse-fixture` allow investigation without another
download. Finish with `--cleanup-only` and the same device and configuration. Results are
saved under `example/build/device-test-reports/`.

### iOS Simulator

After building the example for iOS Simulator in Debug, run native route and view
release checks from the repository root against an already booted simulator.
These checks require no key or downloads.

```sh
bash ios/Tests/run_simulator_tests.sh DEVICE_ID
```
