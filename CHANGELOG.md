# Changelog

All notable changes to this project will be documented in this file.

## [4.1.0] - 2026-12-29

### Breaking Changes

- Remove `MapController.getTelemetryEnabled` and `MapController.setTelemetryEnabled`
  to match Maps Flutter 4.1.0. Remove calls to these methods before upgrading.

### Added

- Switch regional maps and routing data between TomTom and TomTom Orbis on
  Android and iOS with `NBNavigation.offline.switchOfflineDataSource`. Each
  provider keeps its own downloads. Use `getCurrentOfflineDataSource()` to
  check the active provider.
- Set `NavigationLauncherConfig.speedometerStyle` to `SpeedometerStyle.circle`
  (default) or `SpeedometerStyle.square` when starting full-screen or embedded
  navigation. Use `showSpeedometer` to control visibility independently.
- Add `RouteRequestParams.fuelType` and `tunnelRestrictionCode` for Flexible
  routing. Offline fuel selection and ADR tunnel codes apply to trucks.
- Request toll segments with `SupportedRoadInfo.toll` and read them from
  `DirectionsRoute.toll?.segments` alongside toll distance, costs and locations.
- Expose `DirectionsRouteResponse.skippedRouteIndices` for malformed routes
  and `DirectionsRoute.hasIncompleteRestrictions` for unreadable restrictions.

### Changed

- Upgrade Android Navigation and the example developer component to 3.3.0,
  iOS Navigation to 4.3.0 and Maps Flutter to 4.1.0 (Android Maps 3.5.0 and iOS Maps 2.5.0).
- Check the offline road data version with `getDataEngineVersion()`. The 1.12
  engine requires compatible road data. [Update affected regions](doc/OFFLINE_NAVIGATION.md#upgrade-road-data-and-switch-providers)
  before going offline.
- Support offline left and right turn avoidances and distinguish emission
  class errors from other routing restrictions.
- Update the examples with Orbis selection, truck restrictions, toll details
  and speedometer controls.

### Fixed

- Preserve per-route options, toll data and intersection details across route
  selection, caching and relaunch. Keep cleared avoidances from reappearing.
- Accept whole-number truck weights and dimensions encoded as doubles.
  Report malformed native responses as `INVALID_RESPONSE` and route decoding
  failures during rerouting through `onRerouteFailureCallback`.
- Refresh embedded navigation listeners on widget rebuilds. Handle missing
  or integer coordinates without losing the waypoint index.
- Reject invalid iOS map style URLs before starting navigation. On Android,
  ignore invalid toll coordinates and malformed alternatives, report invalid
  selected routes to Flutter, and apply arrival-only approaches consistently
  online and offline.
- Skip corrupt polylines without shifting route indices. Prevent stale draws
  and delayed route responses from updating cleared maps or disposed views.

## [4.0.0] - 2026-12-18

### Breaking Changes

- Require Flutter 3.41+, iOS 13+, and Kotlin 2.2.20+ for Android.
- Remove CocoaPods iOS integration, the plugin podspec, and the example's Pods configuration references. Version 4.0.0 and later support Swift Package Manager exclusively for this plugin's native dependencies.
- Replace `MapController.setStyleString` with `setStyleType(NBMapStyleType)`. Use `NBMap.styleString` for custom styles.
- `startNavigation` and `startPreviewNavigation` now propagate `PlatformException`. Await them inside `try/catch` to handle native launch failures.
- Missing/invalid intersection `in`/`out` indices serialize as `-1`. Check the index before accessing `bearings`. Invalid bearings are removed with corresponding entry/index remapping.

### Added

- Add `NBNavigation.offline` for regional catalogs, routing-network and map downloads, pause/resume/cancel/delete, installed data, progress subscriptions, region boundaries, health checks, display readiness, and download-page sessions. Both datasets are managed through the native Navigation SDK.
- Add `onlineOnly`, `offlineOnly`, `onlinePreferred`, `offlinePreferred`, and `smart` routing policies, shared by initial route requests and full-screen/embedded rerouting. The default remains `onlineOnly`.
- Expose the actual online/offline `routeSource` and structured `errorDetails` on route responses, plus independent routing/map operation results and native error details.
- Add `OfflineDataConfiguration.latest` / `.fixed`, `listCountries` for published countries, country-scoped sync, `fetchRegionsForCountries`, and region catalog metadata. Reject malformed data sources and empty country selections before starting native operations.
- Add axle count, emission classes, restriction policy, nine additional hazardous cargo classes and toll road-info selections. Preserve request options through native responses, caching and navigation relaunch.
- Expose typed route restriction violations and retain restriction details on native request errors. Serialize toll and restriction data for iOS fused reroutes without original response JSON.
- Read toll distance, estimated charges and toll locations through
  `DirectionsRoute.toll`. The **Truck Route & Tolls** example demonstrates
  these fields alongside truck route segments.
- Add `NBNavigationView.onNavigationError` to handle native initialization and progress-stream errors.
- Document setup, downloads, route requests and troubleshooting in the [offline navigation guide](doc/OFFLINE_NAVIGATION.md).

### Changed

- Align the Android plugin version with the Flutter package version, 4.0.0.
- Pin iOS Navigation to 4.2.0 through Swift Package Manager and Android Navigation to 3.2.0 from Maven Central. Remove the Android snapshot repository configuration.
- Use `nb_maps_flutter` 4.0.3 with iOS Maps 2.4.0 and Android Maps 3.4.2.
- Keep offline data discovery, cached release selection, migration and download controls in the native SDKs.

### Examples and testing

- Plan online and offline trips in **Full Navigation**. Edit stops, configure truck profiles and route options, compare alternatives, inspect tolls and restrictions, and launch full-screen guidance or simulation.
- Browse downloaded regions by hierarchy in **Offline Maps**. Select a country to sync, filter regions, monitor routing and map downloads separately, and manage installed data and download policies.
- Highlight downloaded regions by default on TomTom maps. Save the visibility preference and restore overlays after style changes. MapTiler is online only.
- Support runtime access-key entry, configurable offline data sources, bounded and redacted diagnostic history, navigation memory sampling and weak-reference lifecycle diagnostics.
- Add Offline Route Lab test tools for editable request JSON, presets, credential-free route caches, native result inspection and report export.
- Add native regression tests and guarded device tests for downloads, disconnected cold starts, offline map rendering, navigation rerouting and rapid map disposal.

### Fixed

#### Routes and navigation

- Decode offline routes and steps using `route.effectiveGeometryPrecision` when the returned geometry precision differs from the request.
- Honor `altCount` on iOS and return the effective alternative count in route options.
- Validate nonempty `approaches` when fetching routes. Supply one entry per
  intermediate waypoint and one for the destination. Android continues to
  accept legacy lists that include the origin. Other length mismatches now
  throw `ArgumentError` before the native request.
- Preserve skipped arrivals when reading route JSON. Null and empty string
  entries become `unrestricted`, and unknown values throw `FormatException`.
- Fix an iOS embedded-navigation exit crash by ending the complete native navigation session before releasing its controller.
- Release embedded lifecycle observers, channels, subscriptions, and services on disposal. Wait for progress-stream cancellation before native teardown.
- Preserve native route fields and guidance across Dart/native round trips, including iOS fused reroutes without original JSON, lane banners, sign images, fractional bearings, intersection indices, and road/exit/roundabout metadata.
- Validate malformed route-selection coordinates and skip empty or incomplete route geometry to prevent native crashes.
- Normalize offline management acknowledgements with `OfflineOperationState` and preserve `nativeState`. Both platforms throw `OfflineRegionOperationException` for partial/combined failures, exposing per-kind `outcome` where available and independent diagnostic observations. Missing children remain unknown.
- Preserve HTTP route failure status/message, use common negative bridge codes for offline failures, and report empty route lists as `NO_ROUTES` on both platforms.
- Keep unknown route fields attached to their original leg/step when applications replace or reorder route steps. Ignore null lane directions and invalid bearings safely.
- Treat the native unset truck-weight sentinel (`0`) as absent when importing route options, preventing successful truck routes from triggering a Dart assertion.
- Reject malformed iOS waypoint types, coordinate lengths, geometry formats, and cached root/step polylines before entering SDK code that could trap. Full-screen, preview, and embedded launch paths report invalid routes safely.
- Preserve `fast`/`flexible` routing options across native responses, cached routes, and relaunches. Translate each SDK's fast-provider sentinel in both directions and accept the legacy iOS `none` alias.
- Accept absent or null Android `roadInfo` while rejecting non-array values and non-string entries.
- Keep unknown banner, component, intersection, lane, and voice fields with their owning objects when lists are reordered or replaced. Expose sign-component `label`, synchronize `ref`/`reference` aliases, and preserve explicit clearing of modeled fields.
- Handle download-page disposal before Activity creation, finish Android failure diagnostics as soon as both probes complete, and include incomplete installed map packages in update availability.
- Prevent duplicate route-click listeners after style reloads and ignore delayed route-selection results after disposal.
- Forward embedded reroute failures and locations to Flutter when the native SDK sends them. Complete iOS navigation launch results.
- Load missing region boundary details on iOS while keeping local-only reads offline.
- Migrate the iOS example to the UIScene lifecycle, register plugins and channels after implicit engine initialization, and present native navigation from the Flutter engine's own view controller.
- Split iOS multi-value hazardous cargo descriptions using the SDK's current delimiter and retain full language/script/region identifiers.
- Adapt Android's structured `NavigationRouteException`, preserving HTTP status, message and restriction details.
- Keep unknown route-option fields with their owning options object. Clearing road information or replacing options no longer restores old metadata from the parent route.
- Prefer the failed subsystem's message when a combined download returns a non-error routing acknowledgement and a map failure.
- Reject nonfinite durations before native formatting and symbol rendering, preventing a Foundation exception on iOS.
- Deliver iOS embedded navigation readiness callbacks and fetch Android boundary metadata when the native missing-detail error precedes its fetch fallback.
- Dispose example data-source editor controllers after their dialog route is released and prevent duplicate saves.
- Make Android offline shutdown idempotent before engine registration, and expose bounded local-state observations after combined-operation failures without implying rollback.
- Refresh offline map resources after initialization, discard stale example route requests, and add a close action for modal iOS previews.
- Redact credentials in typed catalog errors and JSON diagnostics, and remove example logging of complete route request parameters.

#### Maps

- Update Maps Flutter to 4.0.3 to avoid an Android crash when a map is
  removed during a resize. Keep hybrid composition fallback enabled to use this fix.
- Prevent an Android crash when a duplicate GeoJSON source is rejected while an update is pending.
- Return `MAP_ERROR` for duplicate source IDs on Android and iOS while preserving the original source.
- Prevent an Android crash when a style reload or tile server switch removes a layer referenced by the location indicator.
- Notify each affected Android map once per loaded style after a global tile server change.

### Known Limitations

- Android Navigation 3.2.0 counts the origin when applying offline `approaches`. An arrivals-only list can apply a restriction one stop early.
- Full Navigation omits `left_turn`, `right_turn` and `geofence_id` from offline-only requests. Use online Flexible routing for these avoidances, emission classes, restriction policies and toll details.
- Android Navigation 3.2.0 can switch to a recalculated offline route in embedded navigation without delivering the reroute callbacks to Flutter.
- Native offline routing may ignore the shortest-route preference or lose language and unit settings during recovery rerouting.

## [3.4.1] - 2026-06-18
- Add `NBNavigation.setApiKeyHeaderName` to support set api key name into request header
- Update maps sdk and iOS navigation native SDK version 
- 
## [3.4.0] - 2026-05-26
- Migrated iOS integration to Swift Package Manager (SPM).
- Included tunnel mode dark theme support updates (from `feat/tunel_mode`, PR #66).

## [3.3.2] - 2026-05-07
- Speed limits display supported
  - Added `roadInfo` parameter to `RouteRequestParams` to support requesting road information (e.g., speed limits) from the API
  - Supported values: `SupportedRoadInfo.maxSpeed`, `SupportedRoadInfo.truckRoute`
  - Default value is `[SupportedRoadInfo.maxSpeed]` to enable speed limit data by default
  - Added `roadInfo` field to `DirectionsRoute` to preserve road information (including speed limits) through the Flutter-to-native data flow
  - Adapted Android and iOS native layers to correctly pass `roadInfo` parameter to the navigation SDK
- dissolved route line optimization

## [3.3.2-dev.4] - 2026-04-15
- Fix dissolved route line issue
- Fix speed shows 0 sometimes
- Add speed limit view display


## [3.3.1] - 2026-04-03
- Fix UA format issue on iOS maps SDK 

## [3.3.0] - 2026-03-25
- Api-key security enhancement supported with these changes : 
* Bump iOS navigation native SDK to **3.2.1**
* Bump Android navigation native SDK to **2.6.0**
* Bump `nb_maps_flutter` to **3.3.0**


## [3.2.1] - 2026-03-04
- Bump iOS Navigation SDK to 3.1.5to solve `ngl_interpolate:withCurveType:parameters:stops:` warning
- Bump to solve `NSPredicate: Use of NGL_MATCH as an NSExpression function is forbidden` warning
- 
## [3.2.0] - 2026-02-02
- Bump iOS Navigation SDK to 3.1.4, including support "gzip" into request header.
- Bump Android Navigation SDK to 2.5.0, including support "gzip" into request header.

## [3.1.2] - 2025-12-05
- Bump iOS Navigation SDK to 3.1.3, including a refactored off-route detection module.
- Bump Android Navigation SDK to 2.4.1, with refactored and optimized off-route detection.
## [3.1.1] - 2025-10-15
- Bump iOS Navigation SDK to **3.1.1**. This resolves a crash that occasionally occurs during rerouting

## [3.1.0] - 2025-09-30
### Changed
- **Android Native SDK**: Updated to 2.4.0 (from 2.3.1)
- **Build System**: Updated Android Gradle Plugin (AGP) to 8.6.0  
- **Dependencies**: Updated `nb_maps_flutter` to use Git branch `bump_to_3.2.0` (3.2.0)
- **Build Configuration**: Improved Gradle cache management and build reliability
- 
### ⚠️ BREAKING CHANGES
- Android **16kb** alignment support
- Update android **minSdkVersion** version from 21 to 23

## [3.0.1] - 2025-09-26
- Fixed `OnNavigationExitCallback` not called when navigation canceled
- 
## [3.0.0] - 2025-09-19 🚀

### ⚠️ BREAKING CHANGES

#### iOS Metal Migration
The iOS navigation native framework has been updated to version 3.0.0 with migration to Metal rendering.
- **Benefit**: Significantly improved rendering performance and modern graphics pipeline

#### Enum Naming Convention Changes
Multiple enums have been updated to follow lowercase naming conventions.

**MyLocationTrackingMode**:
- ⚠️ **Action Required**: Update your code to use lowercase enum values
- **Before**: `MyLocationTrackingMode.Tracking`, `MyLocationTrackingMode.TrackingCompass`, `MyLocationTrackingMode.TrackingGPS`
- **After**: `MyLocationTrackingMode.tracking`, `MyLocationTrackingMode.trackingCompass`, `MyLocationTrackingMode.trackingGPS`

**Map Style Types**:
- **New**: `NBMapStyleType.bright`, `NBMapStyleType.night` (replaces previous style string approach)
- **Usage**: Set via `styleType` property in `NBMap` widget instead of `styleString`

#### Android Performance Optimization
The Android navigation native framework has been updated to version 2.3.0 with major performance improvements.
- **Benefit**: Resolved stuttering issues on long-distance routes

### Added
- **Tile Server Switching**: Added support for switching between different tile servers dynamically
  - `NBNavigation.switchTileServer(server: WellKnownTileServer)`
  - Support for TomTom and MapTiler tile servers
- **Map Style Switching**: Added support for switching map styles at runtime
  - Light/Dark theme switching via `NextbillionMapController.setStyleString()`
  - Dynamic style updates without map recreation
- **Enhanced Example App**: Added interactive buttons in `FullNavigationExample` for:
  - Transportation mode switching (Car → Truck → Bike → Motorcycle)
  - Tile server switching with visual feedback
  - Map style switching with loading indicators

### Fixed
- **Route Request Serialization**: Fixed `avoid` parameter type inconsistency in `RouteRequestParams.toJson()`
  - Ensured both `avoidType` and legacy `avoid` parameters serialize to consistent string arrays
  - Added comprehensive unit tests for avoid parameter handling
- **Long Route Performance**: Resolved stuttering and performance issues on long-distance routes (Android)
- **Build Configuration**: Fixed JVM target compatibility issues between Java and Kotlin compilation

### Changed
- **iOS Native SDK**: Upgraded to 3.0.0 with Metal rendering support
  - **Migration to Metal**: Complete transition from OpenGL to Metal for improved performance
  - **Performance**: Significantly faster rendering and better memory management
  - **Compatibility**: Requires iOS 12.0+ (Metal-compatible devices)
- **Android Native SDK**: Upgraded to 2.4.0 with performance optimizations
  - **Long Route Performance**: Resolved stuttering and lag issues on long-distance routes
  - **Memory Optimization**: Improved memory usage during navigation
- **Dependencies**: Updated `nb_maps_flutter` to version 3.0.2
- **Build System**: Updated Android Gradle configuration for better compatibility
  - Android Gradle Plugin (AGP): Upgraded to 8.6.0
  - Kotlin: Upgraded to 1.9.24
  - Java compilation target: VERSION_11
  - Kotlin JVM target: '11'

### Improved
- **User Experience**: Enhanced visual feedback for all switching operations
- **Error Handling**: Improved error messages and user notifications
- **Code Quality**: Added comprehensive unit tests for route parameter serialization
- **Performance**: Significant performance improvements for long-distance navigation routes
- **Developer Experience**: Enhanced example app with multiple interactive features for testing

### Technical Details
- **iOS Rendering**: Complete migration from OpenGL ES to Metal for better performance and future-proofing
- **Android Optimization**: Optimized route calculation and rendering for long-distance routes (>100km)
- **Memory Management**: Improved memory usage patterns in both platforms
- **Testing Coverage**: Added 35+ unit tests for route parameter serialization and avoid field handling

### Migration Guide
For developers upgrading from 2.x to 3.0.0:

#### Required Code Changes
1. **MyLocationTrackingMode Enum**: Update enum value casing
   ```dart
   // Before (2.x)
   MyLocationTrackingMode.Tracking
   MyLocationTrackingMode.TrackingCompass
   MyLocationTrackingMode.TrackingGPS
   
   // After (3.0.0)
   MyLocationTrackingMode.tracking
   MyLocationTrackingMode.trackingCompass
   MyLocationTrackingMode.trackingGPS
   ```

2. **Map Style Configuration**: Update from string-based to enum-based styling
   ```dart
   // Before (2.x)
   NBMap(
     styleString: isLight ? NbMapStyles.LIGHT : NbMapStyles.DARK,
   )
   
   // After (3.0.0)
   NBMap(
     styleType: isLight ? NBMapStyleType.bright : NBMapStyleType.night,
   )
   ```

#### Platform Requirements
3. **iOS**: Ensure your minimum deployment target is iOS 12.0+ (Metal support required)
4. **Android**: No action required - performance improvements are automatic

#### Testing & Verification
5. **API Compatibility**: All other existing APIs remain compatible
6. **Performance Testing**: Verify navigation performance on your specific use cases
7. **Device Testing**: Test on older iOS devices to ensure Metal compatibility

## [2.7.0] - 2025-08-23

### Added
- Added `currentLegProgress` to `NavigationProgress`, enabling access to ETA for upcoming waypoints via `NBNavigationView.onProgressChange`

### Fixed
- Fixed `avoid` function now correctly handles both `RouteRequestParams.avoidType` and `RouteRequestParams.avoid`
- Fixed all lint issues detected by `flutter_lints`
- Fixed all lint issues checked by `flutter_lint`

### Changed
- Replaced deprecated `PreferenceManager.getDefaultSharedPreferences` with `context.getSharedPreferences` using "NAVIGATION_SHARE_PREFS"
- Upgraded `NextBillionNavigation` to version 2.5.0 — fixed all native SDK lint issues in this release
- Upgraded `ai.nextbillion:nb-navigation-android` from 2.1.0 to 2.2.0 — includes native SDK lint fixes
- Upgraded `nb_maps_flutter` to 2.2.0 — includes native SDK lint fixes

## [2.6.0] - 2025-03-14

### Added
- Added support for bike and motorcycle modes in route generation

### Changed
- Upgraded `nb_maps_flutter` to version 2.1.0 to fix error logs when retrieving image resources

## [2.5.0] - 2025-04-15

### Fixed
- Fixed build error on Flutter 3.29 and above

### Changed
- Upgraded `nb_maps_flutter` version to 2.0.0

## [2.4.0] - 2025-04-10

### Fixed
- Fixed build issue when Xcode upgraded to 16.3 or above

### Changed
- Upgraded iOS native SDK to 2.4.0

## [2.3.2] - 2025-04-10

### Fixed
- Fixed `NBNavigation.fetchRoute` route request error on iOS of the SDK version v2.3.1

## [2.3.1] - 2025-04-09

### Fixed
- Fixed crash issue when origin is very close to destination

### Changed
- Upgraded Android native SDK to 2.0.5

## [2.3.0+1] - 2025-03-13

### Added
- Added missing permission annotations for the Android platform in the README:
  ```xml
  <uses-permission android:name="android.permission.FOREGROUND_SERVICE_LOCATION"/>
  <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
  <uses-permission android:name="android.permission.INTERNET" />
  <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
  ```

## [2.3.0] - 2025-03-13

### Added
- Added support for custom map style on preview screen
- Added `NavigationMap.removeRouteSelectedListener` method to remove the route selection listener
- Added instrumentation enabled by default

### Fixed
- Fixed dissolved route progress not matching the primary route progress
- Fixed crash issue in simulation mode on iOS
- Fixed issue where dissolved route style doesn't work on Android when using `NBNavigationView`
- Fixed alternative route selection issue
- Fixed the issue where the wrong route was launched if the primary route was changed before starting navigation

### Changed
- Upgraded iOS native SDK to 2.3.0
- Refactored README documentation
- Updated iOS PLATFORM_VERSION to 12.0
- Bumped version to 2.3.0 to align with the nb_maps_flutter SDK
- Bumped minimum Flutter version to 3.24.1
- Bumped minimum Android version to 21
- Optimized the off-route detector on iOS
- Refactored `NavigationMap.addRouteSelectedListener`:
  - Removed the LatLng parameter
  - Changed the method to use an internal calculation mechanism instead

### Improved
- Added support for live traffic on the navigation screen

## [2.2.0] - 2025-02-07

### Added
- Added support for the 'avoid' parameter in route request options
- Added `RouteRequestParams.routeType` field in route request parameters (takes effect when `RouteRequestParams.option` is set as `SupportedOption.flexible`)

### Fixed
- Fixed Android navigation screen displaying incorrect route instead of the selected route
- Fixed puck icon jumpiness during rerouting
- Fixed incorrect U-turn display in "Then" step instructions

### Changed
- Updated Android navigation native framework to 1.5.0
- Increased network request timeout to 30 seconds
- Instrumentation enabled by default

## [2.1.0] - 2024-12-16

### Changed
- Adapted to Android Gradle Plugin 8.0 without using the AGP Upgrading Assistant
- Adapted to Android Kotlin Plugin 1.8.0+

## [2.0.0] - 2024-12-13

### ⚠️ BREAKING CHANGES

#### Bitcode Disabled
The iOS navigation native framework has been updated to version v2.1.0, and Bitcode support has been disabled. This change is breaking for projects that require Bitcode.
- ⚠️ **Action Required**: Ensure you update your project settings to account for the disabled Bitcode when integrating this framework version

#### Android Gradle Plugin 8.0+ Support
The Android navigation native framework has been updated to version v1.4.0 and now supports Android Gradle Plugin (AGP) 8.0+.
- ⚠️ **Action Required**: If your project is using AGP 8.0 or above, please upgrade to this version

### Added
- Added support for the 'allow' parameter in route request options
- Added `avoidType` field in route request parameters to accept a `List<String>` as its type, which enhances support for the 'avoid' parameter

### Changed
- Updated iOS navigation native framework to version v2.1.0
- Updated Android navigation native framework to version v1.4.0

## [1.0.1] - 2024-09-06

### Fixed
- Fixed crash issue occurring during navigation in tunnel mode on Android

### Changed
- Updated Android native framework to 1.3.10
- Disabled automatic theme switching in tunnel mode on Android

## [1.0.0] - 2024-09-05 🎉

### Added
- **Major Release**: First stable version of the NextBillion Navigation Flutter SDK

### Fixed
- **Primary Route Selection**: Fixed issue where the selected route was not being used as the primary route (default behavior was always using `routes.first`)
  ```dart
  // New implementation
  NavigationLauncherConfig config = NavigationLauncherConfig(route: selectedRoute, routes: routes);
  ```

### Changed
- Updated Android navigation native framework to 1.3.9
- Updated iOS navigation native framework to 1.6.1
- Upgraded dependency version of NBmaps.xcframework to 1.1.5

### Improved
- **Route Switching Optimization**: Simplified route switching handling by removing unnecessary list operations for better performance
  - **Previous**: When a route was selected, the code moved the selected route to the beginning of the list and redrew the routes
  - **New**: Simplified logic to just set `primaryIndex` to `selectedRouteIndex`
    ```dart
        navNextBillionMap.addRouteSelectedListener(coordinates, (selectedRouteIndex) {
           if (routes.isNotEmpty) {
             primaryIndex = selectedRouteIndex;
           }
        });
      ```

### Removed
- Removed NbmapDirections.xcframework from NbmapCoreNavigation and merged related classes into NbmapCoreNavigation

## [0.7.0] - 2024-07-23

### Added
- Added `showSpeedometer` property to `NavigationLauncherConfig` to support showing the speedometer on the navigation screen
- Added `NBNavigationView.onRerouteFailureCallback` callback to support listening to navigation reroute failure events
- Added `NBNavigationView.onRerouteAlongCallback` callback to support listening to navigation reroute along events

### Fixed
- Fixed speedometer view display issue on `NBNavigationView` for Android
- Fixed speedometer not shown on Android when using `NBNavigationView`
- Fixed `NBNavigationView.onArriveAtWaypoint` callback not triggered on iOS when arriving at waypoint

### Changed
- Updated Android navigation native framework to 1.3.6

## v0.6.4, July 17, 2024
* Fix [DirectionsRoute.fromJson] issue
  * Error: type 'Map<dynamic,dynamic>' is not a subtype of type 'Map<String,dynamic>' in type cast
* Add [NavNextBillionMap.drawIndependentRoutes] method to support drawing a list of independent routes on the map

## v0.6.3, July 11, 2024
* Updated the android navigation native framework to 1.3.5
  * Fix the speedometer format issue on the navigation screen
## v0.6.2, July 4, 2024
* Updated the iOS navigation native framework to 1.5.1
* Fix a iOS crash issue when on tap the  area outside the arrival dialog view
  * Error: [NbmapNavigation.ArrivedViewController handleDismissTapWithSender:]: unrecognized selector sent to instance
  * 
## v0.6.1, July 1, 2024
* Introduce NBNavigationView widget to support Embedding NavigationView in Flutter app
  * NBNavigationView({
    super.key,
    required this.navigationOptions,
    this.onNavigationViewReady,
    this.onProgressChange,
    this.onNavigationCancelling,
    this.onArriveAtWaypoint,
    this.onRerouteFromLocation,
    })
* Updated the android navigation native framework to 1.3.4
* Updated iOS navigation native framework to 1.5.0


## v0.5.4, June 4, 2024
* Updated dependencies to support new user-agent format in the network requests
  * Updated the nb_maps_flutter dependency to 0.4.2
  * Updated the android navigation native framework to 1.3.3 
  * Updated iOS navigation native framework from 1.3.3 to 1.4.8

## v0.5.3, June 5, 2024
* Updated the nb_maps_flutter dependency to 0.4.1
* Add avoid options
  * SupportedAvoid.uTurn
  * SupportedAvoid.sharpTurn
  * SupportedAvoid.serviceRoad

## v0.5.2, June 4, 2024
* Add route request params
  * hazmatType
  * approaches

## v0.5.1, May 29, 2024
* Updated the nb_maps_flutter dependency to 0.4.0
* Fix state error exception when the widget is disposed
* Error: This NextbillionMapController has already been disposed. This happens if flutter disposes a NBMap and you try to use its Controller afterwards.
  
## v0.5.0, May 28, 2024
* Added Unit Tests
* Supporting set user id (HTTP Request's User-Agent)
  * NBNavigation.setUserId(userId)
* Supporting get the current nbid
  * NBNavigation.getNBId()
  
## v0.4.5, May 16, 2024
* Configure the minimum flutter version to 3.3.0
* Fix the build error
  * Error: No named parameter with the name 'size'
  
## v0.4.3, May 15, 2024
* Configure the minimum flutter version to 3.22.0 and fix the build error
  * Error: No named parameter with the name 'size'

## v0.4.1, May 14, 2024
* Refactor the way to return route results from NBNavigation.fetchRoute()
  * Remove the route result callback from NBNavigation.fetchRoute()
  * Return the route result with `Future<DirectionsRouteResponse>`
* Refactor NavNextbillionMap constructor
  * Remove the unnecessary await from constructor 
  * Use factory to initialize NavNextbillionMap constructor

## v0.4.0, May 10, 2024
* Update the android navigation native framework to 1.3.0
* Update nb_maps_flutter dependency to 0.3.5

## v0.3.6, May 8, 2024
* Update nb_maps_flutter dependency to 0.3.4
* Remove unnecessary await in the NavNextbillionMap

## v0.3.4, Apr 24, 2024
* Update nb_maps_flutter dependency to 0.3.1

## v0.3.3, Apr 10, 2024
* Remove the restriction on the initialization timing of the NavNextBillionMap object


## v0.3.2, Apr 9, 2024
* Update the android navigation native framework to 1.2.5
* Update iOS navigation native framework from 1.3.3


## v0.3.1, Dec 11, 2023
* Update the android navigation native framework to 1.2.0
* Update iOS navigation native framework from 1.2.12
* Add avoid none option in route request params
  * SupportedAvoid.none to avoid noting during the route.


## v0.3.0, Nov 28, 2023
* Update the android navigation native framework to 1.1.8
* Update nb_maps_flutter Plugin to 0.3.0


## v0.2.1, Nov 8, 2023
* Update the android navigation native framework to 1.1.5
* Update iOS navigation native framework from 1.2.11
* Support previewing navigation processes based on a given route
  * NBNavigation.startPreviewNavigation(route)
* Support to specify the callback that will be executed when user exit navigation
  * NBNavigation.setOnNavigationExitCallback(callback)


## v0.2.0, Sept 26, 2023
* Update the android navigation native framework to 1.0.7
* Update iOS navigation native framework from 1.2.6
* Update nb_maps_flutter dependency to 0.2.0
* Change the route request params geometryType to geometry
  * routeRequestParams.geometry = SupportedGeometry.polyline6
* Support animate map camera into bounds with route points
  *  var latLngBounds = LatLngBounds.fromMultiLatLng(multiPoints);
     controller?.animateCamera(CameraUpdate.newLatLngBounds(latLngBounds, top: 50, left: 50, right: 50, bottom: 50));


## v0.1.8, Sept 15, 2023
* Update nb_maps_flutter dependency from 0.1.5 to 0.1.6
* Update the route wayPoint label style


## v0.1.7, Sep 05, 2023
* Update the android navigation native framework from 1.0.5 to 1.0.6
* Update iOS navigation native framework from 1.2.1 to 1.2.3
  * Fix voice spoken issue
  * Fix lane voice instructions issue
* Refactor the way to custom navigation style (iOS)
* Fix sometimes destination icon missing issue (Android)


## v0.1.6, August 17, 2023
* Update nb_maps_flutter dependency from 0.1.1 to 0.1.5
* Update the android navigation native framework from 1.0.0 to 1.0.5
* Update iOS navigation native framework from 1.1.5 to 1.2.1
* Update the default map style
* Support to custom the routing baseUri


## v0.1.5, August 03, 2023
* Update the location coordinate type in RouteRequestParams
* Complete the route result module
* Update iOS framework


## v0.1.4, July 24, 2023
* Fix Navigation Reroute issue
* Add permissions annotation


## [0.1.0] - 2023-07-19 🚀

### Added
- **Initial Release**: NextBillion Navigation Flutter SDK
- **Maps Plugin**: Core mapping functionality
- **Route Fetching**: Support for fetching routes with `RouteRequestParams`
- **Route Visualization**: Support for drawing route lines on MapView
- **Alternative Routes**: 
  - Toggle alternative line visibility
  - Toggle route duration symbol visibility
- **Navigation Launch**: Launch navigation with given route
  - Single route support
  - Multiple routes support (including alternative routes)
  - Theme modes: system (default), light, dark
  - Location layer render mode: default `LocationLayerRenderMode.GPS`
  - Dissolved route line: enabled by default

### Customization Features
- **Route Line Appearance**:
  - Route line shield color
  - Alternative route line shield color
  - Route width and color
  - Alternative route color
  - Route origin marker image
  - Route destination marker image
- **Navigation View Appearance**: Customizable navigation view styling
