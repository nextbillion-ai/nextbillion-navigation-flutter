import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';
import 'package:nb_navigation_flutter_example/offline_diagnostics.dart';

import 'geometry_precision_checks.dart';

/// Real native SDK routing against the review's US coordinates. No mocked
/// responses. Only data newly downloaded by this run is eligible for deletion.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('PR70 native contracts and North America route matrix',
      (tester) async {
    const key = String.fromEnvironment('ACCESS_KEY');
    expect(key, isNotEmpty);
    const routeOnly = bool.fromEnvironment('REVIEW_ROUTE_ONLY');
    final offline = NBNavigation.offline;
    final rows = <Map<String, dynamic>>[];
    final owned = <int>{};
    final failures = <String>[];
    final latest = <int, OfflineRegionProgress>{};
    StreamSubscription<List<OfflineRegionProgress>>? progress;
    OfflineNavigationConfiguration? original;
    String? page;
    Future<void> record(
        String id, Future<Map<String, dynamic>> Function() action) async {
      debugPrint('NB_REVIEW starting $id');
      final watch = Stopwatch()..start();
      try {
        rows.add({
          'id': id,
          'passed': true,
          ...await action(),
          'elapsedMs': watch.elapsedMilliseconds
        });
      } catch (error, stack) {
        failures.add(id);
        rows.add({
          'id': id,
          'passed': false,
          'error': redactOfflineText(error.toString()),
          'stack': stack.toString(),
          'elapsedMs': watch.elapsedMilliseconds
        });
      }
      debugPrint('NB_REVIEW ${offlineDebugJson(rows.last)}');
      binding.reportData = {
        'platform': Platform.operatingSystem,
        'cases': rows,
        'failures': failures,
        'nativeLimitations': const <String>[]
      };
    }

    Future<void> configure(NavigationRouteMode mode) => offline.configure(
        routeMode: mode,
        networkPolicy: OfflineDownloadNetworkPolicy.anyNetwork);
    RouteRequestParams request(LatLng from, LatLng to) => RouteRequestParams(
        origin: from,
        destination: to,
        mode: ValidModes.car,
        option: SupportedOption.flexible);
    const falls = LatLng(38.8822, -77.1712),
        fallsEnd = LatLng(38.8860, -77.1560),
        whiteHouse = LatLng(38.8977, -77.0365);
    final scenarios = <String, RouteRequestParams>{
      'N1': request(falls, fallsEnd),
      'N2': request(
          const LatLng(37.7840, -79.4428), const LatLng(37.7930, -79.4290)),
      'N3': request(falls, whiteHouse),
      'N4': request(falls, whiteHouse)
        ..waypoints = [const LatLng(38.8814, -77.1097)],
      'N5': request(falls, whiteHouse)..routeType = RouteType.shortest,
      'N6': request(falls, whiteHouse)
        ..alternatives = true
        ..altCount = 3,
      'N7': request(falls, whiteHouse)..avoidType = ['highway'],
      'N8': request(
          const LatLng(38.9187, -77.2311), const LatLng(38.9586, -77.3570))
        ..avoidType = ['toll'],
      'N9-car': request(
          const LatLng(38.8964, -77.0717), const LatLng(38.8048, -77.0469)),
      'N9-truck': request(
          const LatLng(38.8964, -77.0717), const LatLng(38.8048, -77.0469))
        ..mode = ValidModes.truck,
      'N10-car': request(
          const LatLng(37.0230, -76.3420), const LatLng(36.9470, -76.2900)),
      'N10-hazmat': request(
          const LatLng(37.0230, -76.3420), const LatLng(36.9470, -76.2900))
        ..mode = ValidModes.truck
        ..hazmatType = [SupportedHazmatType.circumstantial],
      'N11': request(
          const LatLng(39.2580, -76.6300), const LatLng(39.2950, -76.5500)),
      'N12': request(
          const LatLng(37.2265, -76.7860), const LatLng(37.1300, -76.8300))
        ..avoidType = ['none'],
      'N13-polyline': request(falls, fallsEnd)
        ..geometry = SupportedGeometry.polyline,
      'N13-polyline6': request(falls, fallsEnd)
        ..geometry = SupportedGeometry.polyline6,
      'N14': request(falls, whiteHouse)
        ..language = 'es'
        ..unit = SupportedUnits.imperial,
    };
    const selected = String.fromEnvironment('REVIEW_CASES');
    if (selected.isNotEmpty) {
      final ids = selected.split(',').toSet();
      expect(scenarios.keys, containsAll(ids), reason: 'Unknown REVIEW_CASES');
      scenarios.removeWhere((id, _) => !ids.contains(id));
    }
    const views = bool.fromEnvironment('REVIEW_PRECISION_VIEWS');
    const drawMap = views || bool.fromEnvironment('REVIEW_PRECISION_MAP');
    if (drawMap) {
      expect(routeOnly, isFalse, reason: 'N13 views need an offline route');
      expect(scenarios, contains('N13-polyline'));
    }
    debugPrint(
        'NB_REVIEW suite revision 3, selected cases: ${scenarios.keys.join(",")}');
    final online = <String, DirectionsRouteResponse>{};
    DirectionsRoute? cachedPolyline;
    double meters(LatLng a, LatLng b) {
      final y = (a.latitude - b.latitude) * 111320;
      final x = (a.longitude - b.longitude) *
          111320 *
          math.cos(a.latitude * math.pi / 180);
      return math.sqrt(x * x + y * y);
    }

    Future<Map<String, dynamic>> route(
        String id, RouteRequestParams params, NavigationRouteMode mode,
        {bool expectFailure = false}) async {
      await configure(mode);
      final response = await NBNavigation.fetchRoute(params)
          .timeout(const Duration(seconds: 90));
      final data = <String, dynamic>{
        'mode': mode.name,
        'request': offlineDebugValue(params.toJson()),
        'source': response.routeSource?.name,
        'errorCode': response.errorCode,
        'message': response.message,
        'errorDetails': response.errorDetails,
        'count': response.directionsRoutes.length,
        'geometryPrecisions': response.directionsRoutes
            .map((r) => r.effectiveGeometryPrecision)
            .toList(),
        'endpointOffsetsMeters': <List<double>>[],
        'roadNames': response.directionsRoutes.isEmpty
            ? <String>[]
            : response.directionsRoutes.first.legs
                .expand((l) => l.steps ?? <RouteStep>[])
                .map((s) => s.name)
                .whereType<String>()
                .toSet()
                .toList(),
        'stepModes': response.directionsRoutes.isEmpty
            ? <String>[]
            : response.directionsRoutes.first.legs
                .expand((l) => l.steps ?? <RouteStep>[])
                .map((s) => s.toJson()['mode'])
                .whereType<String>()
                .toSet()
                .toList(),
        'distances': response.directionsRoutes.map((r) => r.distance).toList(),
        'legs': response.directionsRoutes.map((r) => r.legs.length).toList(),
        'steps': response.directionsRoutes
            .map((r) =>
                r.legs.fold<int>(0, (sum, l) => sum + (l.steps?.length ?? 0)))
            .toList(),
        'instructions': response.directionsRoutes.isEmpty
            ? []
            : response.directionsRoutes.first.legs
                .expand((l) => l.steps ?? <RouteStep>[])
                .map((s) => s.maneuver?.instruction)
                .whereType<String>()
                .take(4)
                .toList()
      };
      // Save the actual response before assertions.
      rows.add({'id': '$id-response', ...data});
      if (expectFailure) {
        expect(response.directionsRoutes, isEmpty);
        expect(response.errorCode, isNonZero);
      } else {
        expect(response.directionsRoutes, isNotEmpty, reason: jsonEncode(data));
        expect(
            response.routeSource,
            mode == NavigationRouteMode.offlineOnly
                ? NavigationRouteSource.offline
                : NavigationRouteSource.online);
        for (final value in response.directionsRoutes) {
          expect(value.distance, greaterThan(0));
          expect(value.duration, greaterThan(0));
          expect(value.routeOptions, isNotNull);
          final points =
              decode(value.geometry!, value.effectiveGeometryPrecision);
          expect(points.length, greaterThan(1));
          final offsets = [
            meters(points.first, params.origin),
            meters(points.last, params.destination)
          ];
          (data['endpointOffsetsMeters'] as List<List<double>>).add(offsets);
          // The review specifies the 50 m endpoint check for N1/N2; Hampton's
          // supplied coordinates snap about 100 m to the nearest routable road.
          if (id == 'N1' || id == 'N2' || id.startsWith('N13')) {
            expect(offsets, everyElement(lessThan(50)));
          }
          if (id.startsWith('N13')) {
            final offlineResult = mode == NavigationRouteMode.offlineOnly;
            final precision = offlineResult || id == 'N13-polyline6' ? 6 : 5;
            final cached = await checkN13Cache(value, precision, meters, data);
            if (offlineResult && id == 'N13-polyline') {
              cachedPolyline = cached;
            }
          }
          final restored = DirectionsRoute.fromJson(
              jsonDecode(jsonEncode(value)) as Map<String, dynamic>);
          expect(restored.geometry, value.geometry);
          expect(restored.legs.length, value.legs.length);
          expect(
              restored.legs.expand((l) => l.steps ?? <RouteStep>[]).fold<int>(
                  0, (n, s) => n + (s.voiceInstructions?.length ?? 0)),
              value.legs.expand((l) => l.steps ?? <RouteStep>[]).fold<int>(
                  0, (n, s) => n + (s.voiceInstructions?.length ?? 0)));
          expect(restored.toJson()['_nbFlutterGuidanceReady'],
              value.toJson()['_nbFlutterGuidanceReady']);
        }
        if (id.startsWith('N4')) {
          expect(response.directionsRoutes.first.legs.length, 2);
        }
        if (mode == NavigationRouteMode.onlineOnly) online[id] = response;
        if (mode == NavigationRouteMode.offlineOnly &&
            online[id] != null &&
            ['N1', 'N2'].contains(id)) {
          final ratio = response.directionsRoutes.first.distance! /
              online[id]!.directionsRoutes.first.distance!;
          expect(ratio, inInclusiveRange(0.8, 1.2));
        }
      }
      return data;
    }

    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: Text('PR70 device regression in progress'))));
    try {
      await NBNavigation.initNextBillionWithTileServer(
          accessKey: key, server: WellKnownTileServer.nbTomtom);
      original = await offline.getConfiguration();
      await record('D-RT-09-invalid-key', () async {
        await NBNavigation.initNextBillionWithTileServer(
            accessKey: 'invalid-pr70-test-key',
            server: WellKnownTileServer.nbTomtom);
        try {
          await configure(NavigationRouteMode.onlineOnly);
          final value = await NBNavigation.fetchRoute(request(falls, fallsEnd))
              .timeout(const Duration(seconds: 40));
          rows.add({
            'id': 'HTTP-response',
            'errorCode': value.errorCode,
            'message': value.message,
            'errorDetails': value.errorDetails
          });
          expect(value.errorCode, 401);
          return {'errorCode': value.errorCode};
        } finally {
          await NBNavigation.initNextBillionWithTileServer(
              accessKey: key, server: WellKnownTileServer.nbTomtom);
        }
      });
      for (final scenario in scenarios.entries) {
        await record(
            '${scenario.key}-online',
            () => route(
                scenario.key, scenario.value, NavigationRouteMode.onlineOnly));
      }
      if (!routeOnly) {
        debugPrint('NB_REVIEW initializing offline engine');
        await offline.initialize().timeout(const Duration(minutes: 2));
        page = await offline.beginDownloadPage();
        progress = offline.progress.listen((values) {
          for (final r in values) {
            if (owned.contains(r.regionId) &&
                latest[r.regionId]?.routing?.percent != r.routing?.percent) {
              debugPrint('NB_REVIEW region ${r.regionId} routing '
                  '${r.routing?.state.name} ${r.routing?.percent}%');
            }
            latest[r.regionId] = r;
          }
        });
        debugPrint('NB_REVIEW syncing US regions');
        await offline.syncRegions(
            countries: ['United States']).timeout(const Duration(minutes: 3));
        debugPrint('NB_REVIEW reading US regions');
        final catalog =
            await offline.fetchRegions().timeout(const Duration(minutes: 2));
        final local = await offline.listInstalledMapRegions();
        final protected = local.map((r) => r.regionId).toSet();
        rows.add({
          'id': 'catalog',
          'count': catalog.regions.length,
          'routingError': catalog.routingError,
          'mapError': catalog.mapError
        });
        if (scenarios.containsKey('N3')) {
          await record(
              'N3-incomplete-coverage',
              () => route('N3-missing', scenarios['N3']!,
                  NavigationRouteMode.offlineOnly,
                  expectFailure: true));
        }
        final fallsRegion =
            catalog.regions.firstWhere((r) => r.regionId == 6119);
        if (scenarios.containsKey('N1') &&
            !fallsRegion.routingInstalled &&
            !fallsRegion.routingPartial) {
          for (final mode in NavigationRouteMode.values) {
            await record(
                'missing-region-${mode.name}',
                () => route('N1-missing', scenarios['N1']!, mode,
                    expectFailure: mode == NavigationRouteMode.offlineOnly));
          }
        }
        List<int> regionsFor(String id) {
          if (id.startsWith('N9')) return [6085, 6080];
          if (id.startsWith('N10')) return [6134, 6164];
          if (id == 'N12') return [6142, 6198];
          if (id == 'N2') return [6148];
          if (id == 'N8') return [6117];
          if (id == 'N11') return [];
          if (id == 'N1' || id.startsWith('N13')) return [6119];
          return [6119, 6085, 3570];
        }

        final ids = scenarios.keys.expand(regionsFor).toSet();
        for (final id in ids) {
          await record('download-$id', () async {
            final region = catalog.regions.firstWhere((r) => r.regionId == id);
            bool hasWork(OfflineSubtaskProgress? task) =>
                task != null && task.state != OfflineTaskState.notStarted;
            if (region.routingInstalled ||
                hasWork(latest[id]?.routing) ||
                hasWork(latest[id]?.mapTiles) ||
                region.routingPartial ||
                protected.contains(id)) {
              return {'preservedExistingData': true};
            }
            owned.add(id);
            final value = await offline
                .downloadRegion(id)
                .timeout(const Duration(minutes: 25));
            expect(value.hasError, isFalse);
            return {
              'result': offlineDebugValue(value),
              'routingBytes': region.routingSizeBytes,
              'mapBytes': region.mapSizeBytes
            };
          });
        }
        for (final scenario in scenarios.entries) {
          await record(
              '${scenario.key}-offline',
              () => route(
                  scenario.key, scenario.value, NavigationRouteMode.offlineOnly,
                  expectFailure: scenario.key == 'N11'));
        }
        if (cachedPolyline != null && drawMap) {
          await record(
              'N13-cached-map', () => checkN13Map(tester, cachedPolyline!));
          if (views) {
            await record('N13-cached-navigation',
                () => checkN13Navigation(tester, cachedPolyline!, meters));
          }
        }
        for (final mode in scenarios.containsKey('N1')
            ? NavigationRouteMode.values
            : <NavigationRouteMode>[]) {
          await record('policy-${mode.name}', () async {
            await configure(mode);
            final value = await NBNavigation.fetchRoute(scenarios['N1']!)
                .timeout(const Duration(seconds: 90));
            expect(value.directionsRoutes, isNotEmpty);
            if (mode == NavigationRouteMode.offlineOnly ||
                mode == NavigationRouteMode.offlinePreferred) {
              expect(value.routeSource, NavigationRouteSource.offline);
            }
            if (mode == NavigationRouteMode.onlineOnly ||
                mode == NavigationRouteMode.onlinePreferred) {
              expect(value.routeSource, NavigationRouteSource.online);
            }
            return {'source': value.routeSource?.name};
          });
        }
      }
    } finally {
      await progress?.cancel();
      if (page != null) await offline.endDownloadPage(page);
      for (final id in owned) {
        await record(
            'cleanup-$id',
            () async => {
                  'result': offlineDebugValue(await offline
                      .deleteRegion(id)
                      .timeout(const Duration(seconds: 60)))
                });
      }
      if (!routeOnly) await offline.shutdown();
      if (original != null) {
        await offline.configure(
            routeMode: original.routeMode,
            networkPolicy: original.networkPolicy);
      }
      binding.reportData = {
        'platform': Platform.operatingSystem,
        'cases': rows,
        'failures': failures,
        'nativeLimitations': const <String>[]
      };
    }
    expect(failures, isEmpty, reason: 'See individual responses in reportData');
  }, timeout: const Timeout(Duration(minutes: 60)));
}
