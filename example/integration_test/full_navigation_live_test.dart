import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';
import 'package:nb_navigation_flutter_example/full_navigation/settings.dart';
import 'package:nb_navigation_flutter_example/full_navigation/trip_map.dart';
import 'package:nb_navigation_flutter_example/full_navigation_example.dart';
import 'package:nb_navigation_flutter_example/offline_test_store.dart';

/// Keep device preferences intact while using the real SDK, map and UI.
class _Session extends OfflineTestStore {
  final settings = NavigationSettings()
    ..mode = NavigationRouteMode.onlineOnly
    ..network = OfflineDownloadNetworkPolicy.wifiOnly
    ..alternatives = 0
    ..units = 'metric';
  @override
  Future<Map<String, dynamic>?> read(String name) async =>
      name == NavigationSettings.file ? settings.toJson() : null;
  @override
  Future<String> write(String name, Map<String, dynamic> value) async => name;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const key = String.fromEnvironment('ACCESS_KEY');
  testWidgets(
      'Full Navigation routes online, downloads Lexington and supplies an offline simulation route',
      (tester) async {
    const id = 6148;
    const country = 'United States';
    final offline = NBNavigation.offline;
    await NBNavigation.initNextBillionWithTileServer(
        accessKey: key, server: WellKnownTileServer.nbTomtom);
    final previous = await offline.getConfiguration();
    String? page;
    bool owns = false;
    final session = _Session();
    Future<void> waitFor(String stage, FutureOr<bool> Function() done,
        {int seconds = 60}) async {
      final watch = Stopwatch()..start();
      while (!await done()) {
        if (watch.elapsed.inSeconds > seconds) {
          fail('Timed out waiting for $stage');
        }
        await tester.pump(const Duration(milliseconds: 300));
      }
      debugPrint('FULL_NAV $stage passed');
    }

    Future<bool> installed() async => (await offline.listInstalledMapRegions())
        .any((r) => r.regionId == id && r.packagesComplete);
    TripMap map() => tester.widget<TripMap>(find.byType(TripMap));
    Future<void> route(String source) async {
      await waitFor(
          '$source response',
          () =>
              find.textContaining('$source · 2 stops').evaluate().isNotEmpty ||
              find.text('Retry').evaluate().isNotEmpty);
      if (find.text('Retry').evaluate().isNotEmpty) {
        final tile =
            tester.widget<ListTile>(find.widgetWithText(ListTile, 'Retry'));
        final error = (tile.title as Text).data ?? '';
        fail('$source route failed: ${error.replaceAll(key, "[redacted]")}');
      }
      expect(find.textContaining('$source · 2 stops'), findsOneWidget);
      final selected = map().routes[map().index];
      expect(selected.geometry, isNotEmpty);
      expect(selected.distance, greaterThan(100));
      expect(selected.legs, isNotEmpty);
      debugPrint(
          'FULL_NAV $source meters=${selected.distance} legs=${selected.legs.length}');
    }

    try {
      await tester
          .pumpWidget(MaterialApp(home: FullNavigationExample(store: session)));
      await waitFor(
          'planner ready',
          () =>
              find.text('Online').evaluate().isNotEmpty &&
              find.byType(LinearProgressIndicator).evaluate().isEmpty);
      final picker = tester.widget<NBMap>(find.byType(NBMap)).onMapLongClick!;
      picker(const Point<double>(0, 0), const LatLng(37.7840, -79.4428));
      await tester.pump(const Duration(milliseconds: 300));
      picker(const Point<double>(0, 0), const LatLng(37.7930, -79.4290));
      await route('online');
      await waitFor("engine ready", () => map().offlineReady);
      page = await offline.beginDownloadPage();
      await offline.syncRegions(
          countries: [country]).timeout(const Duration(minutes: 2));
      debugPrint("FULL_NAV sync complete");
      final catalog = await offline
          .fetchRegions(country: country)
          .timeout(const Duration(minutes: 2));
      final region = catalog.regions.singleWhere((r) => r.regionId == id);
      expect(region.name, contains('Lexington'));
      final bytes = (region.routingSizeBytes ?? 0) + (region.mapSizeBytes ?? 0);
      debugPrint('FULL_NAV region=${region.name} bytes=$bytes');
      if (!region.routingInstalled || !await installed()) {
        final progress =
            await offline.progress.first.timeout(const Duration(seconds: 20));
        expect(region.hasRouting && region.hasMapTiles, isTrue);
        expect(bytes, inInclusiveRange(1, 150 * 1024 * 1024));
        expect(region.routingInstalled || region.routingPartial, isFalse,
            reason: 'Preserve existing routing data');
        expect(
            (await offline.listInstalledMapRegions())
                .any((r) => r.regionId == id),
            isFalse,
            reason: 'Preserve existing maps');
        expect(
            progress.where((r) =>
                r.regionId == id &&
                r.overallState != OfflineTaskState.notStarted),
            isEmpty,
            reason: 'Preserve existing tasks');
        owns = true;
        final operation = await offline
            .downloadRegion(id)
            .timeout(const Duration(minutes: 10));
        expect(operation.hasError, isFalse,
            reason:
                'routing=${operation.routing.state.name} maps=${operation.mapTiles.state.name}');
      }
      await waitFor('map installation', installed, seconds: 180);
      await offline.refreshMapResources();
      await offline.endDownloadPage(page);
      page = null;
      await tester.tap(find.text('Online'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('Offline').last);
      await waitFor(
          'offline policy',
          () async =>
              (await offline.getConfiguration()).routeMode ==
              NavigationRouteMode.offlineOnly);
      await route('offline');
      for (final mode in [ValidModes.truck, ValidModes.motorcycle]) {
        final truck = mode == ValidModes.truck;
        final result = await NBNavigation.fetchRoute(RouteRequestParams(
          origin: const LatLng(37.7840, -79.4428),
          destination: const LatLng(37.7930, -79.4290),
          mode: mode,
          geometry: SupportedGeometry.polyline6,
          avoidType: const ['left_turn', 'right_turn'],
          approaches: const [SupportedApproaches.curb],
          fuelType: truck ? SupportedFuelType.diesel : null,
          tunnelRestrictionCode: truck ? TunnelRestrictionCode.bd : null,
          emissionClasses: truck ? const [SupportedEmissionClass.euro6] : null,
          honorRestrictions: truck ? true : null,
          roadInfo: const [
            SupportedRoadInfo.toll,
            SupportedRoadInfo.tollDistance,
            SupportedRoadInfo.hazard,
            SupportedRoadInfo.fixedSpeedCamera,
          ],
        ));
        expect(result.routeSource, NavigationRouteSource.offline,
            reason: '${mode.name} error ${result.errorCode}');
        final cached =
            DirectionsRoute.fromJson(result.directionsRoutes.first.toJson());
        expect(cached.hazards, isNotNull);
        expect(cached.fixedSpeedCameras, isNotNull);
        expect(cached.toll?.segments, isNotNull);
        if (truck) {
          expect(cached.routeOptions!.fuelType, SupportedFuelType.diesel);
          expect(cached.routeOptions!.tunnelRestrictionCode,
              TunnelRestrictionCode.bd);
        }
        debugPrint('FULL_NAV offline ${mode.name} and road events passed');
      }
      expect(find.text('Embedded'), findsNothing);
      expect(find.text('Simulate'), findsOneWidget);

      // Only the embedded SDK view exposes progress to Dart. Exercise it in a
      // test-only route so the planner stays mounted with its offline policy.
      if (defaultTargetPlatform == TargetPlatform.android) {
        const permissions =
            MethodChannel('nb_navigation_flutter_example/permissions');
        expect(
            await permissions.invokeMethod<bool>('requestLocationPermission'),
            isTrue);
      }
      final trip = map();
      final options = trip.settings.launch(trip.routes, trip.index);
      expect(options.shouldSimulateRoute, isTrue);
      num? remaining;
      final navigator = Navigator.of(tester.element(find.byType(TripMap)));
      unawaited(navigator.push<void>(MaterialPageRoute(
        builder: (_) => Scaffold(
            body: NBNavigationView(
          navigationOptions: options,
          onProgressChange: (progress) =>
              remaining = progress?.distanceRemaining,
        )),
      )));
      await waitFor('navigation progress', () => remaining != null);
      final initial = remaining!;
      await waitFor(
          'simulated movement', () => (remaining ?? initial) < initial);
      navigator.pop();
      await tester.pump(const Duration(seconds: 1));
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      try {
        if (owns) {
          final deletion = await offline
              .deleteRegion(id)
              .timeout(const Duration(seconds: 90));
          expect(deletion.hasError, isFalse);
          await waitFor(
              'cleanup',
              () async => !(await offline.listInstalledMapRegions())
                  .any((r) => r.regionId == id));
        }
      } finally {
        if (page != null) await offline.endDownloadPage(page);
        await offline.configure(
            routeMode: previous.routeMode,
            networkPolicy: previous.networkPolicy);
      }
    }
  }, skip: key.isEmpty, timeout: const Timeout(Duration(minutes: 20)));
}
