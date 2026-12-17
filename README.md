# Nextbillion Navigation Flutter

[![codecov](https://codecov.io/github/nextbillion-ai/nextbillion-navigation-flutter/graph/badge.svg?token=70S2KSAQ8Q)](https://codecov.io/github/nextbillion-ai/nextbillion-navigation-flutter)

## License

This project is licensed under the BSD 3-Clause "New" or "Revised" License - see the [LICENSE](LICENSE) file for details.

### Third-Party Licenses

This project includes third-party components with their own licenses. See the [NOTICE](NOTICE) file for details.

## Instroduction
![IMG_0378](https://github.com/nextbillion-ai/nb-navigation-flutter/assets/100656364/870d9039-cea0-453e-a06c-adaada65cc8e)

## Prerequisites
* Access Key
* Android minSdkVersion 23+
* Android Kotlin 2.2.20+
* iOS 13+
* Flutter 3.41+
* Swift Package Manager for iOS
## Initialization
### Add Dependency
Add the following dependency to your project pubspec.yaml file to use the NB Navigation Flutter Plugin add the dependency to the pubspec.yaml (change the version to actual version that you want to use):
```
dependencies:
  nb_navigation_flutter: {version}
```
### Configure the iOS and Android project
#### iOS
Starting with version 4.0.0, iOS integration uses **Swift Package Manager (SPM) only**. CocoaPods integration and the plugin podspec have been removed. Enable SPM in the host application's `pubspec.yaml`:

```yaml
flutter:
  config:
    enable-swift-package-manager: true
```

Run `flutter pub get`, then build the iOS app. Flutter generates the Swift package
integration and resolves this plugin through `ios/nb_navigation_flutter/Package.swift`,
including its native Navigation and Maps dependencies.

When migrating an existing app, remove manually added NextBillion Navigation/Maps
pods from its Podfile and duplicate SDK framework references from Xcode before
rebuilding. CocoaPods settings needed by other Flutter plugins can remain; this
plugin and `nb_maps_flutter` are resolved through SPM.

The plugin uses iOS Navigation **4.2.0** from the
[official iOS distribution](https://github.com/nextbillion-ai/navigation-ios-distribution/releases/tag/4.2.0).

The iOS example uses the UIScene lifecycle. Existing host apps with a custom
AppDelegate should follow Flutter's [UIScene migration guide](https://docs.flutter.dev/release/breaking-changes/uiscenedelegate):
register plugins and method channels in `didInitializeImplicitFlutterEngine`,
configure the scene manifest, and set up windows in a `FlutterSceneDelegate`
subclass. See `example/ios/Runner/AppDelegate.swift` and `SceneDelegate.swift`.

* In the build settings, locate "**Build Libraries for Distribution**" and ensure it is set to "**No**".
  <img width="1061" src="https://github.com/nextbillion-ai/nb-navigation-flutter/assets/100656364/641c31b7-3d9a-4337-b5e5-f7808cd0c737">
#### Android
The example resolves Android Navigation **3.2.0** and Android Maps **3.4.2**
from Maven Central. Maps Flutter **4.0.2** supplies the Maps dependency.
[Maven Central release](https://repo.maven.apache.org/maven2/ai/nextbillion/nb-navigation-android/3.2.0/)

* Important :If you want to use the NavigationView, you need to to make the `MainActivity` extend `FlutterFragmentActivity` instead of `FlutterActivity` in the Android project.
  ```
  import io.flutter.embedding.android.FlutterFragmentActivity
  
  class MainActivity: FlutterFragmentActivity() {
  
  }
  ```
### Import the Package and Initialize the SDK
Import the navigation plugin in your code
```
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';
```  
Configure the NB Maps Token at the beginning of your app: 
```
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

class _NavigationDemoState extends State<NavigationDemo> {
  @override
  void initState() {
    super.initState();
    NextBillion.initNextBillion(YOUR_ACCESS_KEY);
  }
}
```

### Offline navigation

`NBNavigation.offline` adapts the native Navigation SDK's regional routing-network
and map-tile APIs. Do not also call Maps Flutter's `RegionalOffline.configure` or
download/control APIs for this navigation flow. Native SDKs own storage locations,
download queues, catalog caching, and routing fallback.

Initialize the account normally and create your map immediately. Start offline
setup asynchronously; map creation must not wait for catalog downloads or preview
resources. MapTiler (`WellKnownTileServer.nbMapTiler`) is online only. Use
TomTom (`WellKnownTileServer.nbTomtom`) for map downloads and offline navigation.

```dart
final offline = NBNavigation.offline;
await offline.configure(
  routeMode: NavigationRouteMode.offlineOnly,
  networkPolicy: OfflineDownloadNetworkPolicy.wifiOnly,
);
await offline.initialize();

// Online preparation: country names are full English names, not ISO codes.
await offline.syncRegions();
final catalog = await offline.fetchRegions(country: 'United States');
final pageId = await offline.beginDownloadPage();
final subscription = offline.progress.listen((regions) {
  // Each row contains independent routing and mapTiles states/errors.
});
final operation = await offline.downloadRegion(catalog.regions.first.regionId);
// Inspect operation.routing and operation.mapTiles; the map may remain queued.

// In the Flutter route's cleanup, including when the host Activity stays alive:
await subscription.cancel();
await offline.endDownloadPage(pageId);
```

All five management methods share the same contract on iOS and Android:
`state` is an `OfflineOperationState` (`accepted`, `alreadyDone`,
`alreadyInProgress`, `failed`, `unknown`); `nativeState` retains the SDK value.
An acknowledgement is independent of download completion and coverage.
`refreshMapResources` refreshes registered native map resources; it does not
create a map or guarantee a cached style bundle. A fresh download-only session
may report preview resources not ready. Load the application's map style and
check `getPreviewStatus` separately before relying on offline display.
Catch `OfflineRegionOperationException` for partial or combined failures:

```dart
try {
  await offline.deleteRegion(regionId);
} on OfflineRegionOperationException catch (error) {
  final routing = error.outcome.routing;
  final map = error.outcome.mapTiles;
  // Android's combined SDK failure can leave both acknowledgements unknown.
  // error.progress and error.installedMap are observations, not acknowledgements.
  print('${routing.state.name}: ${routing.nativeState}');
  print('${map.state.name}: ${map.message}');
}
```

Route failures retain available HTTP status codes (for example 401) in
`errorCode`. Common negative codes are `-1001` engine not initialized,
`-1002` offline data not ready, `-1003` data version mismatch, `-1004` invalid
arguments, `-1005` timeout, `-1006` interrupted, `-1007` network unavailable,
and `-1` other failures/no routes. `errorDetails.code` identifies the category;
native codes and diagnostic details remain in `errorDetails`. An empty route
list without an explicit error is normalized to `NO_ROUTES`.

Route requests support all thirteen `SupportedHazmatType` values, `truckAxleCount`,
`emissionClasses` (`euro0` through `euro9`), `honorRestrictions`, and toll selections
in `SupportedRoadInfo`. Axle count is separate from the three truck dimensions.
The native SDK decides which options a provider supports: emission classes and
the restriction policy are online Flexible API settings and are omitted offline.
Offline cargo classes use the native engine's cargo-to-map-tag mapping.
Offline routes can return `polyline6` even when the request specifies `polyline`.
Use `route.effectiveGeometryPrecision` to decode both route and step geometry.
Read toll data through `route.toll` or the original `route.roadInfo` map.
Service restriction records are available through `route.restrictionViolations`
or `response.errorDetails['restrictionViolations']` on failure. Cached routes and
iOS fused reroutes preserve these fields and the request parameters.

Read published countries before selecting a download catalog:

```dart
final catalog = await offline.listCountries();
final country = catalog.countries.first;
await offline.syncRegions(countries: [country.code]);
final regions = await offline.fetchRegions(country: country.code);
// Or request several countries, retaining separate native catalog errors:
final combined = await offline.fetchRegionsForCountries(['bel', 'lux']);
```

`initialize()` keeps the native SDK's default data source. To select one explicitly,
initialize after shutdown with one of these configurations:

```dart
await offline.initialize(configuration: OfflineDataConfiguration.latest(
  'https://nb-oregon-cdn.nextbillion.io/navigation/latest.json',
));
// Alternatively, use OfflineDataConfiguration.fixed(
//   dataRootUrl: 'https://nb-oregon-cdn.nextbillion.io/navigation/20261111',
//   ambientVersion: '1.0.1',
// ). Never combine a latest URL with a fixed release/version.
```

Discovery caching, release adoption, existing-download migration and fallback
remain owned by the selected native SDK. A new data source requires shutdown and
reinitialization. Do not rewrite or delete existing local download directories.
Region `name` is a display label; `catalogName`, `adminLevel`, `adminType`, and
`source` retain published metadata without assuming every country has counties.

iOS Navigation 4.2.0 and [Maps Flutter 4.0.2](https://pub.dev/packages/nb_maps_flutter/versions/4.0.2)
share one Swift package for iOS Maps 2.4.0.

Use `pauseRegion`, `resumeRegion`, `cancelRegion`, and `deleteRegion` with the same
catalog ID. IDs must be positive 32-bit integers because native map catalogs have
that limit. Cancellation retains persisted data. Deletion is not transactional;
inspect both child results and reread installed data after a partial failure.
An operation's completed Future or a transfer percentage of 100 is not proof that
both datasets are installed or that map display resources are ready.

For a disconnected cold start, call `initialize`, subscribe to `progress` to
restore routing status from the native local catalog, and call
`listInstalledMapRegions` for local map records. These do not fetch an online
catalog. `fetchRegions` can access the network and preserves separate
`routingError`, `mapError`, and `installedMapError` fields alongside usable rows.
`getPreviewStatus` reports independent display resource probes. Android's native
Navigation facade exposes only the cached-style probe; unavailable bundle,
sprite, and TileJSON probes are null, not inferred as ready.

The default route mode remains `onlineOnly`. Choose `offlineOnly`,
`onlinePreferred`, `offlinePreferred`, or `smart` with `configure` to change
process-wide initial routing and rerouting policy. `getConfiguration` reads that
policy. `NBNavigation.fetchRoute` returns `routeSource` from the actual native
request. Both full-screen and embedded navigation use the native hybrid provider.
Keep the original `DirectionsRoute` when launching navigation so native guidance,
annotations, and request options survive the Dart round trip.
The additional `unmetered` download policy is Android-only; iOS explicitly rejects
it. Routing progress counters are tiles, while map progress counters are bytes.

Native operation errors use `PlatformException` with structured native details;
management responses also retain per-subsystem error codes. Offline initial-route
failures retain the existing `DirectionsRouteResponse` error contract and include
`errorDetails`. The routing and map SDKs can fail independently. A healthy engine
or installed endpoint regions do not guarantee full coverage of a journey.

Android's combined native operations can throw after changing one subsystem.
These failures are exposed as `OfflineRegionOperationException` (also a
`PlatformException`). Its `progress`, `installedMapRead`, and `installedMap`
describe bounded, local observations after the error. Missing observations mean
unknown state; they do not establish rollback or acknowledge either action's
success. The download manager displays this distinction and refreshes local data.

Download page tokens and progress subscriptions have independent lifetimes.
Release only your own token/subscription; this does not cancel SDK downloads or
stop other listeners. `shutdown` is process-level teardown and should be called
only after navigation and download pages are closed. This plugin does not install
an Android foreground download service or promise persistent iOS background
downloads. Downloads should be exercised in the foreground and resumed as needed.

Open **Offline maps management** from the example home screen or the download
button on **Full Navigation**. Choose a country in **Regions**, expand an
area or search by name or ID, then tap a region to preview its boundary or
select multiple regions to download. **Around Area** searches within 5–100 km
of the map center. **Along Route** uses an online car route for discovery
without changing the navigation routing mode. Both searches use the country
selected in **Regions**. **Downloads** shows map and routing progress separately.
Only **Your location** asks for location permission on the management screen.

Open **Full Navigation Experience Example** to plan a trip. Choose a start
and destination by searching, entering coordinates or long pressing the map.
**Edit stops** supports adding and reordering waypoints, curb arrivals,
coordinate import and online stop optimization. Set the route mode to
**Offline** after downloading the regions for the trip. **Auto**, **Online**,
**Prefer online** and **Prefer offline** are also available. The result shows
the actual route source. Choose a route before starting guidance.

Open **Settings** for request parameters, truck profiles, navigation display,
download policy, regional coverage, offline data sources and diagnostics.
See the [example guide](example/README.md#full-navigation) for details.

Launch the example with a valid key:

```sh
cd example
flutter run --dart-define=ACCESS_KEY=YOUR_ACCESS_KEY
```

**Full Navigation** supports route preview and native full-screen navigation.
For embedded guidance, open **Launch Embedded NavigationView**.
Acceptance should include: online preparation, disconnected restart, offline map
display and routing, deviation/rerouting, missing regional data, partial failures,
and recovery when connectivity returns. Offline speech also depends on an
available device TTS voice. Run the account-free native bridge smoke test with:

```sh
cd example
flutter test integration_test/offline_bridge_test.dart -d <device-id>
```

For physical regression, use the guarded runner. It builds the target first,
runs that explicit binary, checks the test identity, and serializes Flutter
builds. Failed builds and output from a previously installed target are rejected.
The private JSON file must contain `ACCESS_KEY` and stay outside the repository.

```sh
cd example
FLUTTER_BIN=/path/to/flutter python3 test_driver/run_device_regression.py \
  --platform ios --device <usb-udid> --config /absolute/private-test-config.json \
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
  --platform android --mode profile --device <device-id> \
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

Route fixtures are populated through the real editor controller to avoid
on-device test keyboard-client changes; this does not certify every IME.
Memory samples distinguish Android PSS from iOS RSS and sampled weak references.
Object counts and RSS alone are not a complete leak or stability audit.

The independent-process runners install an AOT app once, then terminate and
relaunch it without reinstalling between preparation and disconnected checks:

```sh
FLUTTER_BIN=/path/to/flutter bash ios/Tests/run_offline_acceptance.sh \
  <usb-iphone-udid> /absolute/private-test-config.json
FLUTTER_BIN=/path/to/flutter python3 android/Tests/run_offline_cold_start.py \
  <android-device-id> /absolute/private-test-config.json
```

The iOS XCTest controls system connectivity and GPS for full-screen and embedded
rerouting. Keep the device unlocked and allow system permission prompts. The
Android runner verifies system disconnection, different process IDs, all five
route policies, and cached-route native navigation; it does not certify real
GPS deviation/rerouting. It temporarily grants the test app's location permission
and restores the earlier grants. Both runners restore network settings and
delete only their explicitly owned region. Android diagnostic options
`--keep-data-on-failure` and `--reuse-fixture` allow investigation without another
download; finish with `--cleanup-only` and the same device/config. Results are
saved under `example/build/device-test-reports/`.

After building the example for iOS Simulator in Debug, run native route and view
release checks from the repository root against an already booted simulator,
without a key or downloads:

```sh
bash ios/Tests/run_simulator_tests.sh <device-id>
```

### Required Permissions
You need to grant location permission in order to use the location component of the NB Navigation Flutter Plugin, declare the permission for both platforms:

#### Android
Add the following permissions to the manifest:
```
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
<uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
<uses-permission android:name="android.permission.ACCESS_BACKGROUND_LOCATION" />
<uses-permission android:name="android.permission.FOREGROUND_SERVICE_LOCATION"/> 
<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
<uses-permission android:name="android.permission.INTERNET" />
```

##### Requesting Location Runtime Permissions (Foreground and Background) in Android 6.0 and Above

For Android 6.0 (API 23) and above, you need to dynamically request permissions. Below is how to request location permissions using the `permission_handler` , including foreground and background permissions:
```
import 'package:permission_handler/permission_handler.dart';

Future<void> checkAndRequestLocationPermissions() async {
  // Request foreground location permission
  PermissionStatus status = await Permission.location.request();
  
  if (status.isGranted) {
    // If foreground location permission is granted, further request background location permission
    // This permission is needed for Android 10 and above, if you need to continue updating navigation data when the app goes to the background
    PermissionStatus backgroundStatus = await Permission.locationAlways.request();

    if (!backgroundStatus.isGranted) {
      // If background location permission is denied, notify the user and exit
      print("Background location permission is required.");
      return;
    }
  } else {
    // If foreground location permission is denied, notify the user
    print("Foreground location permission is required.");
    return;
  }
}
```
##### Requesting Notification Runtime Permission in Android 13 and Above
For Android 13 (API 33) and above, you need to dynamically request notification permissions if you want to show notifications while the app is in the background:

```
Future<void> checkAndRequestNotificationPermission() async {
  // Check notification permission status
  PermissionStatus status = await Permission.notification.status;

  if (!status.isGranted) {
    // Request notification permission
    status = await Permission.notification.request();
    if (status.isGranted) {
      print("Notification permission granted.");
    } else {
      print("Notification permission denied.");
    }
  } else {
    print("Notification permission already granted.");
  }
}
```

#### iOS
Add the following to the Runner/Info.plist to explain why you need access to the location data:
```
<key>NSLocationAlwaysAndWhenInUseUsageDescription</key>  
  <string>[Your explanation here]</string>
<key>NSLocationWhenInUseUsageDescription</key>  
  <string>[Your explanation here]</string> 
```

## Usage
### NB Maps
If you need to use Maps related functions, for example: Display a Map widget, please refer to NB [Flutter Maps Plugin](https://pub.dev/packages/nb_maps_flutter)

### Observe and Tracking User Location
* Add the callback onUserLocationUpdated(UserLocation location)
* Animate camera to user location within `onStyleLoadedCallback`
```
void _onMapCreated(NextbillionMapController controller) {
    this.controller = controller;
  }

_onUserLocationUpdate(UserLocation location) {
    currentLocation = location;
  }

_onStyleLoadedCallback() {
    if (currentLocation != null) {
      controller?.animateCamera(CameraUpdate.newLatLngZoom(currentLocation!.position, 14), duration: Duration(milliseconds: 400));
    }
  }

NBMap(
     onMapCreated: _onMapCreated,
     onStyleLoadedCallback: _onStyleLoadedCallback,
     initialCameraPosition: const CameraPosition(
            target: LatLng(0, 0),
            zoom: 14.0,
          ),
     trackCameraPosition: true,
     myLocationEnabled: true,
     myLocationTrackingMode: MyLocationTrackingMode.tracking,
     onUserLocationUpdated: _onUserLocationUpdate,
)
```
### Fetch Routes
You can request routes with RouteRequestParams using NBNavigation, for the supported params, please refer to [Navigation API](https://docs.nextbillion.ai/docs/navigation/api/navigation)
 
* Create RouteRequestParams
```
RouteRequestParams requestParams = RouteRequestParams(
      origin: origin,
      destination: dest,
      // waypoints: [waypoint1, waypoint2],
      // language: 'en',
      // alternatives: true,
      // overview: ValidOverview.simplified,
      // avoid: [SupportedAvoid.toll, SupportedAvoid.ferry],
      // option: SupportedOption.flexible,
      // unit: SupportedUnits.imperial,
      // mode: ValidModes.car,
      // geometry: SupportedGeometry.polyline,
    );
```
* Set arrival sides (optional)

Omit `approaches` or pass `null` or `[]` to leave every stop unrestricted,
even when the route has multiple waypoints. Otherwise, supply one entry per
intermediate waypoint in order and one for the destination. Exclude the
origin. For a direct trip, `[SupportedApproaches.curb]` requests arrival on
the local driving side at the destination.

```dart
final request = RouteRequestParams(
  origin: origin,
  waypoints: [waypoint1, waypoint2],
  destination: dest,
  approaches: [
    SupportedApproaches.curb,          // waypoint1
    SupportedApproaches.unrestricted,  // waypoint2
    SupportedApproaches.curb,          // destination
  ],
);
```

`NBNavigation.fetchRoute` rejects mismatched lengths with `ArgumentError`.
Android also accepts an existing list that includes the origin and passes
it through unchanged. Android SDK 3.2.0 indexes offline approaches from
the origin, so an arrival-only list can apply a restriction one stop early
when routing offline. Flutter does not add or remove entries when switching
route sources.

When importing JSON, `null` or `""` inside the list means `unrestricted` at
that position. Unknown entries throw `FormatException`.

* Fetch routes
Fetch route with requestParams using NBNavigation.fetchRoute(), and obtain the route result from `Future<DirectionsRouteResponse>`.
  ```
  DirectionsRouteResponse routeResponse = await NBNavigation.fetchRoute(requestParams);
  ```


* Draw routes

  After getting the routes, you can draw routes on the map view using `NavNextBillionMap`, If you need to use Maps related functions, for example: Display a Map widget, please refer to NB [Flutter Maps Plugin](https://pub.dev/packages/nb_maps_flutter)

  Create `NavNextBillionMap` with `NextbillionMapController` in NBMap widget's `onStyleLoadedCallback` callback:
  ```
  void _onMapCreated(NextbillionMapController controller) {
      this.controller = controller;
  }
  
  void _onStyleLoaded() {
      if (controller != null) async {
        navNextBillionMap = await NavNextBillionMap.create(controller!);
      }
    }
  ```

* Draw routes
  ```
  navNextBillionMap.drawRoute(routes);
  ```

* Fit Map camera to route points
  ```
  void fitCameraToBounds(List<DirectionsRoute> routes) {
      List<LatLng> multiPoints = [];
      for (var route in routes) {
         var routePoints = decode(route.geometry ?? '', route.effectiveGeometryPrecision);
         multiPoints.addAll(routePoints);
      }
      if (multiPoints.isNotEmpty) {
        var latLngBounds = LatLngBounds.fromMultiLatLng(multiPoints);
        controller?.animateCamera(CameraUpdate.newLatLngBounds(latLngBounds, top: 50, left: 50, right: 50, bottom: 50));
      }
    }
  ```

* Clear routes
  ```
   navNextBillionMap.clearRoute();
  ```

* Toggle Alternative route visibility
  ```
   navNextBillionMap.toggleAlternativeVisibilityWith(visible);
  ```

* Toggle RouteDurationSymbol visibility
  ```
   navNextBillionMap.toggleDurationSymbolVisibilityWith(visible);
  ```

### Truck routes and tolls

Open **Truck Route & Tolls** in the example app to select the road information
to request. Use online Flexible routing for toll details. Each returned route
has its own estimate and list of toll locations.

```dart
final response = await NBNavigation.fetchRoute(RouteRequestParams(
  origin: const LatLng(40.7357, -74.1724),
  destination: const LatLng(40.4862, -74.4518),
  mode: ValidModes.truck,
  option: SupportedOption.flexible,
  truckAxleCount: 2,
  truckWeight: 3500,
  roadInfo: const [
    SupportedRoadInfo.truckRoute,
    SupportedRoadInfo.tollDistance,
    SupportedRoadInfo.tollCost,
    SupportedRoadInfo.tollInfo,
  ],
));

for (final route in response.directionsRoutes) {
  final toll = route.toll;
  final meters = toll?.tollDistance;
  final minimum = toll?.tollCost?.minimumTollCost;
  final maximum = toll?.tollCost?.maximumTollCost;
  final currency = toll?.tollCost?.currency;
  final locations = toll?.tollInfo;
  final truckSegments = route.roadInfo?['truck_route'];
}
```

Missing toll fields remain null. A reported zero and an empty list are
preserved. Each `TollInfo` provides a name, latitude and longitude when
available. Coordinates may represent a toll zone. Cached routes continue
to store the original fields under `road_info`.

## Start navigation
We provide two ways to start navigation: `NavigationLauncherConfig` and `NBNavigationView` to launch the navigation UI.
### Start navigation with `NavigationLauncherConfig`
`NavigationLauncherConfig` is a configuration class that provides the necessary settings for launching the navigation UI. You can customize the navigation experience by setting the route, theme mode, and other options.

#### NavigationLauncherConfig constructor
```
NavigationLauncherConfig({
    required this.route,
    required this.routes,
    this.themeMode = NavigationThemeMode.system,
    this.shouldSimulateRoute = false,
    this.enableDissolvedRouteLine = true,
    this.navigationMapStyleUrl = NbNavigationStyles.nbMapCustomMapLightStyle,
    this.useCustomNavigationStyle = false,
    this.locationLayerRenderMode = LocationLayerRenderMode.GPS,
    this.showArriveDialog = true,
  });
```
#### Parameters
* route: The selected route for directions
* routes: A list of available routes
* themeMode: The theme mode for navigation UI, default value is system
  * system: following system mode
  * light
  * dark
* locationLayerRenderMode: The rendering mode for the location layer, default value is LocationLayerRenderMode.GPS
* shouldSimulateRoute:  Whether to simulate the route during navigation, default value is false
* enableDissolvedRouteLine: Whether to enable the dissolved route line during navigation, default value is true
* navigationMapStyleUrl:  The map style URL for navigation UI. If you don't have access to the TomTom map style, you need to set the value as `NbNavigationStyles.nbMapCustomMapLightStyle` or `NbNavigationStyles.nbMapCustomMapDarkStyle`.
* useCustomNavigationStyle: Whether to use custom navigation style, default value is false
* locationLayerRenderMode: The rendering mode for the location layer, default value is LocationLayerRenderMode.GPS
* showArriveDialog: Whether to show the arrive dialog when arriving at the destination, default value is true, only available for NavigationLauncherConfig

#### Example Usage
```
NavigationLauncherConfig config = NavigationLauncherConfig(route: routes.first, routes: routes, shouldSimulateRoute: true);

NBNavigation.startNavigation(config);
```

### Launch Embedded NavigationView
`NBNavigationView` is a customizable navigation view widget designed to provide seamless navigation experiences in your Flutter application. It offers various configuration options to cater to different navigation requirements, such as theme modes, location layer render modes, and custom styles.

#### NBNavigationView constructor
  ```
  const NBNavigationView({
    super.key,
    required this.navigationOptions,
    this.onNavigationViewReady,
    this.onProgressChange,
    this.onNavigationCancelling,
    this.onArriveAtWaypoint,
    this.onRerouteFromLocation,
    this.onNavigationError,
  });
  ```
#### Parameters

By utilizing the *NavigationLauncherConfig* class, you can customize the navigation experience to meet your specific needs, from theme settings to location layer modes and custom styles. 
* navigationOptions (required): This parameter provides the necessary configuration for the navigation view.
* onNavigationViewReady: A callback that is triggered when the navigation view is ready.
* onProgressChange: A callback that is triggered when there is a change in the navigation progress.
* onNavigationCancelling: A callback that is triggered when navigation is being canceled.
* onArriveAtWaypoint: A callback that is triggered when arriving at a waypoint.
* onRerouteFromLocation: A callback that is triggered when rerouting from a specific location.
* onNavigationError: Receives native view initialization or progress-stream errors, including `PlatformException` with code `INVALID_ARGUMENT` for an invalid cached iOS route. If omitted, errors go to Flutter's normal error handler.
  
### Example Usage
```
NBNavigationView(
  navigationOptions: NavigationLauncherConfig(
    route: selectedRoute,
    routes: allRoutes,
    themeMode: NavigationThemeMode.system,
  ),
  onNavigationViewReady: (controller) {
    // Handle navigation view ready
  },
  onProgressChange: (progress) {
    // Handle progress change
  },
  onNavigationCancelling: () {
    // Handle navigation canceling
  },
  onArriveAtWaypoint: (waypoint) {
    // Handle arriving at waypoint
  },
  onRerouteFromLocation: (location) {
    // Handle rerouting from location
  },
  onNavigationError: (error) {
    // Show an initialization or progress error to the user.
  },
);
```

## UI Components
You can customize the styles of Navigation View

### Android
Add Custom style named `CustomNavigationViewLight` in your android project styles.xml with `parent = "NavigationViewLight"`
```
<style name="CustomNavigationViewLight" parent="NavigationViewLight">
//customize your navigation style
<item name="navViewBannerBackground">@color/color</item>
<item name="navViewBannerPrimaryText">@color/color</item>
...
</style>


<style name="CustomNavigationViewDark" parent="NavigationViewDark">
<item name="navViewBannerBackground">@color/colorAccent</item>

</style>
```

### iOS
Import nb_navigation_flutter in the AppDelegate of  your ios project, customize the Navigation View Style by extending `DayStyle` and `NightStyle`
```
import nb_navigation_flutter

@UIApplicationMain
@objc class AppDelegate: FlutterAppDelegate {
    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        GeneratedPluginRegistrant.register(with: self)
        customStyle()
        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }
    
     func customStyle() {
        NavStyleManager.customDayStyle = CustomDayStyle()
        NavStyleManager.customNightStyle = CustomNightStyle()
    }
}
```
```
import NbmapNavigation

class CustomDayStyle: DayStyle {
    required init() {
        super.init()
    }
    
    override func apply() {
        super.apply()
        ArrivalTimeLabel.appearance().font = UIFont.systemFont(ofSize: 18, weight: .medium).adjustedFont
        ArrivalTimeLabel.appearance().normalTextColor = #color
        BottomBannerContentView.appearance().backgroundColor = #color
    }
}

class CustomNightStyle: NightStyle {
    required init() {
        super.init()
    }
    
    override func apply() {
        super.apply()
        NavigationMapView.appearance().trafficUnknownColor = UIColor.green
    }
}
```

## Running the example code
Please refer to the [RUN_EXAMPLE_CODE.md](https://github.com/nextbillion-ai/nb-navigation-flutter/blob/main/doc/RUN_EXAMPLE_CODE.md)


