# nb_navigation_flutter_example

Demonstrates how to use the nb_navigation_flutter plugin.

## Getting Started
Run the example project to see how to use the plugin.
* Option1 : Run with the following command:
```shell
flutter run --dart-define=ACCESS_KEY=your_access_key
```
* Option2: Start without a build-time key and enter it on the home screen. The
  runtime entry is obscured and is not saved to files or diagnostic history.

### iOS integration

The example uses Swift Package Manager exclusively. SPM is already enabled in
`pubspec.yaml`; run `flutter pub get` from the example directory before building
or opening `ios/Runner.xcworkspace`. Native dependencies are declared in the
plugin's `ios/nb_navigation_flutter/Package.swift`.

## Full Navigation

Open **Full Navigation Experience Example**. Search for a starting place,
enter a latitude and longitude, long press the map or use **My location**.
Select a destination to calculate a route. Manual stops work without GPS
permission. **Edit stops** lets you insert, remove, drag, reverse or import
stops. Paste one latitude, longitude pair per line. The curb button applies
to a single arrival. **Optimize online** requires at least two intermediate
stops and a car, taxi or truck.

Choose a route mode and vehicle above the map. **Auto** uses the SDK's smart
policy. **Offline** needs downloaded data covering the trip and disables
online place search and optimization. The result shows the actual source.
Tap an alternative on the map or select its duration. Under **Route options**
→ **Road information**, select the toll fields for online Flexible routing.
The summary below the map shows the selected route’s returned toll estimate,
tolled distance and location count. Tap the toll row to see the names and
coordinates of any reported locations. Open **Details & steps**
for restrictions, road information, tolls and instructions. Choose **Preview**
to inspect the route or **Simulate** to open native full-screen navigation.
For full-screen GPS guidance, turn off **Simulate navigation** under
**Navigation view style** and tap **Start**. Android requires location
permission when starting guidance, including simulation. Planning routes and
previewing them work without this permission.

On TomTom and TomTom Orbis, downloaded regions with local boundary data are highlighted in
blue by default. Tap the map icon between **Map style** and **My location**
to hide or show them. This also updates **Online & offline** →
**Show downloaded regions** and saves your choice.

Open **Settings** and select **Apply** to save changes locally.

- **Route options** controls Fast or Flexible routing, shortest or fastest
  routes, alternatives, access, borders, avoidances, departure, emissions,
  restriction policies, road information and geometry. Settings that require
  online Flexible routing are omitted from offline-only requests.
- **Vehicle dimensions** contains default truck routing, saved truck profiles,
  dimensions, weight, axles, hazardous materials and preferred truck types.
- **Online & offline** controls the tile server, route mode, download network
  and region overlays. MapTiler is online only. Select TomTom or TomTom Orbis to download
  maps and navigate offline. Switching back to TomTom restores the selected
  route mode. Changing the offline
  data source requires confirming an engine restart and interrupts downloads.
- Configure distance units, instruction language, navigation theme, map
  appearance and route lines. Android also provides the native navigation
  style, route line and developer screens.
- **Developer options** shows request results, redacted in-memory call history
  and offline diagnostics. Optional CSV recording saves navigation and
  location data on the device. **API settings** changes the SDK key and
  endpoints for the current session. Use only trusted HTTPS endpoints.

## Offline maps management

Open **Offline maps management** from the home screen or the download button
on **Full Navigation**. Choose a country in **Regions**. Expand a group,
tap a region to preview its boundary, or check several regions to download.
**Around Area** uses the map center and radius. **Along Route** requests an
online car route between the selected places. Both tabs search the selected
country using the example's native `example/offline_discovery` channel.
Enter a place name or a `latitude, longitude` pair, choose a point on the map,
or grant location permission to use **Your location**.
Use **Downloads** to monitor map and routing data or manage an existing download.

## Testing Full Navigation

See the [Full Navigation regression cases](FULL_NAVIGATION_TEST_CASES.md)
for setup, test data, platform-specific checks and expected results.

Run the planner tests without credentials. The device test applies the
offline policy, submits a multi-stop request through the real native bridge
and checks the expected missing-engine response before initialization.

```sh
flutter test test/full_navigation_test.dart
flutter test integration_test/full_navigation_device_test.dart -d <device-id>
```

To exercise the real planner, use a Wi-Fi connection and an ignored local
configuration file with a valid `ACCESS_KEY`. The live test requests a route
in Lexington, Virginia, installs region 6148 if absent, switches to
`offlineOnly` and checks the remaining distance using a test-only embedded
view. The planner uses native full-screen guidance, whose progress is not
exposed to Dart.
On Android, allow location access when prompted. The test skips without a key,
leaves existing complete downloads intact and refuses to replace a partial
download. The test does not change device connectivity.

```sh
flutter test integration_test/full_navigation_live_test.dart \
  --dart-define-from-file=offline_test_config.local.json -d <device-id>
```

## Physical-device acceptance

The account-free suite calls the actual native bridge, checks every data method's
missing-account protection, platform-specific policy behavior, shutdown, and the
real manager's error/diagnostic UI:

```sh
flutter drive --driver=test_driver/integration_test.dart \
  --target=integration_test/offline_bridge_test.dart --no-dds -d <physical-device-id>
```

For real downloads, copy `offline_test_config.example.json` to
`offline_test_config.local.json` (ignored by Git) and fill in a valid `ACCESS_KEY`.
Optionally select a fresh region with `OFFLINE_TEST_REGION_ID`; zero selects a
small region supporting both datasets within `OFFLINE_TEST_MAX_BYTES`.
`OFFLINE_TEST_MIN_ROUTING_BYTES` defaults to 20 MiB so pause/resume/cancel can
reach an active transfer before a small or cached routing download completes.

```sh
flutter drive --driver=test_driver/integration_test.dart \
  --target=integration_test/offline_download_device_test.dart \
  --dart-define-from-file=offline_test_config.local.json \
  --device-connection attached --no-dds -d <physical-device-id>
```

This suite requires successful catalog/boundary requests, an active task before
pause/resume/cancel, complete routing and map installation, local restoration
after engine shutdown/reinitialization, and actual deletion of its test region.
It excludes installed/partial/active regions so it never deliberately deletes
pre-existing user data. Cleanup is bounded and failures are recorded.

The driver writes `build/integration_response_data.json`, including per-method
parameters, responses, timings, failure stage, and cleanup outcomes even on a
failure. A successful engine reinitialization test is distinct from a process
restart or a physically disconnected network test; those flags remain false
until separately exercised.

## Device verification — 2026-11-05

| Device | Coverage | Result |
| --- | --- | --- |
| USB iPhone, iOS 26.6.1 | 19 offline methods plus progress subscription/cancellation; 51 recorded calls | Passed |
| Same USB iPhone | Missing-account guards, policies, manager/diagnostic UI, malformed route geometry | 5 cases passed |
| Samsung SM-E5260, Android 13 | Same native bridge suite | 5 cases passed |
| Local regression | Plugin library and widgets / example | 250 passed, 0 skipped / 11 passed |

The latest strict USB acceptance used a fresh Lexington, Virginia region (6148). It checked
real routing activity before pause and cancel, required successful routing/map
control results, completed both installations, restored local state after engine
shutdown/reinitialization, and deleted the test region. Cleanup reported no
errors. The run also exposed and verified fixes for iOS 4.1.4 boundary-detail
loading and Android shutdown before engine registration.

Per-method parameters, results, timings and cleanup outcomes are in
`build/device-test-reports/ios-usb-download-lifecycle-final.json`; the concise
summary is `build/device-test-reports/summary.json`. These build artifacts are
ignored by Git. Physical network disconnection, OS process cold starts, and
deviation/rerouting were not exercised by this download-management suite.
Those scenarios passed the separate navigation acceptance below. Detailed review,
coverage and remaining limits are in [the test report](TEST_REPORT_2026-11-05.md).

### Disconnected navigation and cold process launch

`ios/Tests/run_offline_acceptance.sh <USB-iPhone-UDID> <absolute-private-config-path>`
runs the separate `OfflineNavigationAcceptance` Xcode UI-test scheme. It uses an
AOT build so XCTest can terminate and launch the same installed application
without a Flutter debugger or a reinstall. Keep the phone unlocked and let the
test finish so its teardown can restore the original Wi-Fi and airplane states.
Use a device with its system language set to English for permission-alert checks.

The test downloads a fresh region, switches airplane mode on and Wi-Fi off,
verifies network unreachability, calculates an offline route, and checks actual
base-map features. It then terminates the OS process, relaunches without
reinstalling, and repeats the offline checks. System GPS input follows a real
road detour; full-screen and embedded navigation must both produce a real SDK
reroute with changed geometry and an offline source. Embedded navigation must
also deliver the Dart reroute callback. This covers system location input on a
physical phone; it does not replace an outdoor driving test.

The example-only native probes are enabled by the UI-test environment and
compilation condition. Launch phases invoke the same Dart actions as the test
page; the probes never supply routes or fake callbacks.
The runner stores per-process calls, results and screenshots under
`build/device-test-reports`. Only the fresh test region is deleted. On failure,
its persisted ownership record allows cleanup on a subsequent run.

