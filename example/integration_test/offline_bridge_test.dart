import 'dart:io';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';
import 'package:nb_navigation_flutter_example/offline_download_manager.dart';

/// Exercises real platform registration and policy conversion without an API
/// key or downloading data. Device download/reroute acceptance uses the demo.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('offline data version is available before initialization',
      (tester) async {
    expect(await NBNavigation.offline.getDataEngineVersion(), '1.12');
  });

  testWidgets('iOS route request conversion rejects malformed types',
      (tester) async {
    final channel = NBNavigationMethodChannelsFactory.nbNavigationChannel;
    for (final changed in <Map<String, Object?>>[
      {'origin': <Object>[]},
      {
        'destination': [1]
      },
      {
        'origin': [true, 0]
      },
      {
        'waypoints': ['invalid']
      },
      {
        'waypoints': [
          [1]
        ]
      },
      {'waypoints': 'invalid'},
      {'geometry': 'unknown'},
      {'geometry': true},
      {'truckAxleCount': true},
      {'truckAxleCount': 6.5},
      {'honorRestrictions': 1},
      {
        'emissionClasses': ['euro6', true]
      },
    ]) {
      final result = await channel.invokeMapMethod<String, dynamic>(
          'route/fetchRoute',
          jsonEncode({
            'origin': [-120.2, 38.5],
            'destination': [-120.95, 40.7],
            ...changed,
          }));
      expect(result?['errorCode'], -1004);
      expect((result?['errorDetails'] as Map?)?['code'], 'INVALID_ARGUMENT');
    }
  }, skip: !Platform.isIOS);

  testWidgets(
      'iOS cached root and step polylines fail safely in every launch path',
      (tester) async {
    for (final invalidRoot in [true, false]) {
      final route = DirectionsRoute.fromJson({
        'routeOptions': {
          'origin': [-120.2, 38.5],
          'destination': [-120.95, 40.7],
          'geometry': 'polyline',
          'option': 'fast',
        },
        'geometry': invalidRoot ? '_' : '_p~iF~ps|U_ulLnnqC',
        'legs': [
          {
            'steps': [
              {'geometry': '_'}
            ]
          },
        ],
      });
      final config = NavigationLauncherConfig(route: route, routes: [route]);
      for (final launch in <Future<void> Function()>[
        () => NBNavigation.startNavigation(config),
        () => NBNavigation.startPreviewNavigation(route),
      ]) {
        await expectLater(
            launch(),
            throwsA(isA<PlatformException>().having(
              (e) => e.code,
              'code',
              'INVALID_ARGUMENT',
            )));
      }
      final errors = <Object>[];
      await tester.pumpWidget(MaterialApp(
          home: NBNavigationView(
        navigationOptions: config,
        onNavigationError: errors.add,
      )));
      for (var i = 0; i < 40 && errors.isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(errors, hasLength(1));
      expect(
          errors.single,
          isA<PlatformException>().having(
            (e) => e.code,
            'code',
            'INVALID_ARGUMENT',
          ));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  }, skip: !Platform.isIOS);

  testWidgets('native route selection rejects malformed geometry safely',
      (tester) async {
    final channel = NBNavigationMethodChannelsFactory.nbNavigationChannel;
    for (final args in <Map<String, Object>>[
      {'clickPoint': <double>[], 'coordinates': <Object>[]},
      {
        'clickPoint': [38.5, -120.2],
        'coordinates': [
          [
            [38.5]
          ]
        ]
      },
      {
        'clickPoint': [double.nan, -120.2],
        'coordinates': <Object>[]
      },
    ]) {
      await expectLater(
          channel.invokeMethod<int>('route/findSelectedRouteIndex', args),
          throwsA(isA<PlatformException>()
              .having((e) => e.code, 'code', 'INVALID_ARGUMENT')));
    }
    expect(
        await channel.invokeMethod<int>('route/findSelectedRouteIndex', {
          'clickPoint': [38.5, -120.2],
          'coordinates': [
            [],
            [
              [38.5, -120.2]
            ],
            [
              [38.5, -120.2],
              [38.51, -120.21]
            ]
          ],
        }),
        2);
  });

  testWidgets(
      'offline native bridge validates account and owns its configuration',
      (tester) async {
    final offline = NBNavigation.offline;
    final original = await offline.getConfiguration();
    try {
      for (final mode in NavigationRouteMode.values) {
        for (final policy in OfflineDownloadNetworkPolicy.values) {
          final before = await offline.getConfiguration();
          if (Platform.isIOS &&
              policy == OfflineDownloadNetworkPolicy.unmetered) {
            await expectLater(
                offline.configure(routeMode: mode, networkPolicy: policy),
                throwsA(isA<PlatformException>().having(
                    (e) => e.code, 'code', 'UNSUPPORTED_NETWORK_POLICY')));
            final after = await offline.getConfiguration();
            expect(after.routeMode, before.routeMode);
            expect(after.networkPolicy, before.networkPolicy);
          } else {
            await offline.configure(routeMode: mode, networkPolicy: policy);
            final configuration = await offline.getConfiguration();
            expect(configuration.routeMode, mode);
            expect(configuration.networkPolicy, policy);
          }
        }
      }
      for (final args in [
        <String, String>{},
        {'routeMode': 'SMART', 'networkPolicy': 'wifiOnly'},
        {'routeMode': 'smart', 'networkPolicy': 'unknown'}
      ]) {
        await expectLater(
            const MethodChannel('nb_navigation_flutter/offline')
                .invokeMethod<void>('configure', args),
            throwsA(isA<PlatformException>()
                .having((e) => e.code, 'code', 'INVALID_ARGUMENT')));
      }
      await offline.configure(
          networkPolicy: OfflineDownloadNetworkPolicy.wifiOnly);
      expect((await offline.getConfiguration()).networkPolicy,
          OfflineDownloadNetworkPolicy.wifiOnly);
      expect(await offline.isMapDownloadSupported(), isFalse);
      await expectLater(
          offline.initialize(),
          throwsA(isA<PlatformException>()
              .having((error) => error.code, 'code', 'NOT_INITIALIZED')));
      await offline.configure(routeMode: NavigationRouteMode.offlineOnly);
      final response = await NBNavigation.fetchRoute(RouteRequestParams(
        origin: const LatLng(35.2271, -80.8431),
        destination: const LatLng(35.2300, -80.8400),
      )).timeout(const Duration(seconds: 10));
      expect(response.directionsRoutes, isEmpty);
      expect(response.errorCode, -1001);
      expect(response.errorDetails?['code'], 'ENGINE_NOT_INITIALIZED');
      await offline.endDownloadPage('expired-page');
      await expectLater(
          const MethodChannel('nb_navigation_flutter/offline')
              .invokeMethod<void>('unknownMethod'),
          throwsA(isA<MissingPluginException>()));
    } finally {
      await offline.configure(
          routeMode: original.routeMode, networkPolicy: original.networkPolicy);
    }
  });

  testWidgets('all offline data methods reject missing account without hanging',
      (tester) async {
    final offline = NBNavigation.offline;
    final guarded = <String, Future<void> Function()>{
      'currentProvider': () async {
        await offline.getCurrentOfflineDataSource();
      },
      'switchProvider': () =>
          offline.switchOfflineDataSource(OfflineDataSource.tomTomOrbis),
      'syncRegions': () => offline.syncRegions(),
      'syncRegions.force': () => offline.syncRegions(force: true),
      'listCountries': () async {
        await offline.listCountries();
      },
      'fetchRegionsForCountries': () async {
        await offline.fetchRegionsForCountries(['bel']);
      },
      'fetchRegions': () async {
        await offline.fetchRegions();
      },
      'listInstalledMapRegions': () async {
        await offline.listInstalledMapRegions();
      },
      'downloadRegion': () async {
        await offline.downloadRegion(42);
      },
      'pauseRegion': () async {
        await offline.pauseRegion(42);
      },
      'resumeRegion': () async {
        await offline.resumeRegion(42);
      },
      'cancelRegion': () async {
        await offline.cancelRegion(42);
      },
      'deleteRegion': () async {
        await offline.deleteRegion(42);
      },
      'getPreviewStatus': () async {
        await offline.getPreviewStatus();
      },
      'healthCheck': () async {
        await offline.healthCheck();
      },
      'getRegionBoundary.local': () async {
        await offline.getRegionBoundary(42, fetchIfMissing: false);
      },
      'getRegionBoundary.fetch': () async {
        await offline.getRegionBoundary(42);
      },
      'beginDownloadPage': () async {
        await offline.beginDownloadPage();
      },
      'refreshMapResources': offline.refreshMapResources,
    };
    for (final entry in guarded.entries) {
      await expectLater(
          entry.value().timeout(const Duration(seconds: 10)),
          throwsA(isA<PlatformException>()
              .having((error) => error.code, entry.key, 'NOT_INITIALIZED')));
      debugPrint('NB_DEVICE_CHECK ${entry.key}: missing-account guard passed');
    }
    final observer = offline.progress.listen((_) {});
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await observer.cancel();
    await offline.endDownloadPage('stale-owner');
    await offline.shutdown().timeout(const Duration(seconds: 10));
    debugPrint(
        'NB_DEVICE_CHECK progress.subscribe/cancel, endDownloadPage, shutdown: completed');
  });

  testWidgets('platform-specific network policy retains its exact meaning',
      (tester) async {
    final offline = NBNavigation.offline;
    final original = await offline.getConfiguration();
    try {
      for (final policy in OfflineDownloadNetworkPolicy.values) {
        if (Platform.isIOS &&
            policy == OfflineDownloadNetworkPolicy.unmetered) {
          await expectLater(
              offline.configure(networkPolicy: policy),
              throwsA(isA<PlatformException>().having(
                  (e) => e.code, 'code', 'UNSUPPORTED_NETWORK_POLICY')));
        } else {
          await offline.configure(
              routeMode: NavigationRouteMode.smart, networkPolicy: policy);
          expect((await offline.getConfiguration()).networkPolicy, policy);
        }
      }
    } finally {
      await offline.configure(
          routeMode: original.routeMode, networkPolicy: original.networkPolicy);
    }
  });

  testWidgets(
      'download manager and diagnostics render safely without an account',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: OfflineDownloadManager()));
    await tester.pumpAndSettle();
    expect(find.text(OfflineDownloadManager.title), findsOneWidget);
    expect(find.textContaining('Initialization failed'), findsWidgets);
    await tester.ensureVisible(find.text('Diagnostics'));
    await tester.tap(find.text('Diagnostics'));
    await tester.pumpAndSettle();
    expect(find.text('Offline API and Runtime Status'), findsOneWidget);
    final read = find.widgetWithText(OutlinedButton, 'Read Configuration');
    await tester.ensureVisible(read);
    await tester.tap(read);
    await tester.pumpAndSettle();
    expect(find.text('Current Configuration'), findsOneWidget);
    await tester.tap(find.text('Close').last);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('initialized native ID guards and partial failure contract',
      (tester) async {
    const key = String.fromEnvironment('ACCESS_KEY');
    final offline = NBNavigation.offline;
    const channel = MethodChannel('nb_navigation_flutter/offline');
    await NBNavigation.initNextBillionWithTileServer(
        accessKey: key, server: WellKnownTileServer.nbTomtom);
    await offline.initialize();
    try {
      for (final id in [true, 5.5, 0, -1, 0x80000000, '5', double.nan]) {
        await expectLater(
            channel.invokeMethod<dynamic>(
                'getRegionBoundary', {'regionId': id, 'fetchIfMissing': false}),
            throwsA(isA<PlatformException>()
                .having((e) => e.code, 'code', 'INVALID_ARGUMENT')));
      }
      for (final id in [1, 5.0, 0x7fffffff]) {
        try {
          await channel.invokeMethod<dynamic>(
              'getRegionBoundary', {'regionId': id, 'fetchIfMissing': false});
        } on PlatformException catch (error) {
          // Unknown catalog IDs can be rejected later by the SDK; the bridge's
          // numeric validation must accept these integral, in-range numbers.
          expect(error.message, isNot(contains('regionId must be')));
        }
      }
      // This catalog-external ID cannot affect any installed user's region.
      // iOS exposes child failures; Android's combined failure stays unknown.
      await expectLater(
          offline.pauseRegion(0x7fffffff).timeout(const Duration(seconds: 10)),
          throwsA(isA<OfflineRegionOperationException>()
              .having((e) => e.operation, 'operation', 'pauseRegion')));
    } finally {
      await offline.shutdown();
    }
  }, skip: const String.fromEnvironment('ACCESS_KEY').isEmpty);

  testWidgets('navigation switches offline providers and reloads catalogs',
      (tester) async {
    final offline = NBNavigation.offline;
    await offline.initialize();
    final original = await offline.getCurrentOfflineDataSource();
    try {
      for (final source in [
        OfflineDataSource.tomTomOrbis,
        OfflineDataSource.tomTom
      ]) {
        await offline
            .switchOfflineDataSource(source)
            .timeout(const Duration(seconds: 90));
        expect(await offline.getCurrentOfflineDataSource(), source);
        expect(await offline.isMapDownloadSupported(), isTrue);
        expect((await offline.listCountries()).countries, isNotEmpty);
      }
    } finally {
      if (await offline.getCurrentOfflineDataSource() != original) {
        await offline.switchOfflineDataSource(original);
      }
      await offline.shutdown();
    }
  },
      skip: const String.fromEnvironment('ACCESS_KEY').isEmpty,
      timeout: const Timeout(Duration(minutes: 5)));

  testWidgets(
      'published countries, scoped catalogs and explicit data source work on device',
      (tester) async {
    final offline = NBNavigation.offline;
    const channel = MethodChannel('nb_navigation_flutter/offline');
    for (final invalid in <Map<String, Object>>[
      {'latestUrl': true},
      {'latestUrl': '/relative'},
      {'dataRootUrl': 'https://example.test/release'},
      {
        'latestUrl': 'https://example.test/latest.json',
        'ambientVersion': '1.0.1'
      },
    ]) {
      await expectLater(
          channel.invokeMethod<void>('initialize', invalid),
          throwsA(isA<PlatformException>()
              .having((error) => error.code, 'code', 'INVALID_ARGUMENT')));
    }
    await offline.initialize(
        configuration: OfflineDataConfiguration.latest(
            'https://nb-oregon-cdn.nextbillion.io/navigation/latest.json'));
    try {
      for (final invalid in <Object>[
        [],
        [true],
        ['bel', ''],
        'bel'
      ]) {
        await expectLater(
            channel.invokeMethod<void>('syncRegions', {'countries': invalid}),
            throwsA(isA<PlatformException>()
                .having((error) => error.code, 'code', 'INVALID_ARGUMENT')));
      }
      final installedBefore = await offline.listInstalledMapRegions();
      final catalog =
          await offline.listCountries().timeout(const Duration(seconds: 60));
      expect(catalog.countries, isNotEmpty);
      final country = catalog.countries.firstWhere(
          (country) => country.code == 'bel',
          orElse: () => catalog.countries.first);
      await offline.syncRegions(
          countries: [country.code]).timeout(const Duration(seconds: 90));
      final regions = await offline.fetchRegionsForCountries(
          [country.code]).timeout(const Duration(seconds: 60));
      expect(regions.regions.where((region) => region.hasRouting), isNotEmpty);
      final installedAfter = await offline.listInstalledMapRegions();
      expect(installedAfter.map((region) => region.regionId).toSet(),
          containsAll(installedBefore.map((region) => region.regionId)));
      debugPrint(
          'NB_DEVICE_CHECK published countries=${catalog.countries.length}; selected=${country.code}; regions=${regions.regions.length}; routingError=${regions.routingError}; mapError=${regions.mapError}');
    } finally {
      await offline.shutdown();
    }
  }, skip: const String.fromEnvironment('ACCESS_KEY').isEmpty);

  testWidgets(
      'new truck options survive a real route request and cached route decoding',
      (tester) async {
    final offline = NBNavigation.offline;
    final original = await offline.getConfiguration();
    try {
      await offline.configure(routeMode: NavigationRouteMode.onlineOnly);
      final response = await NBNavigation.fetchRoute(RouteRequestParams(
        origin: const LatLng(35.2271, -80.8431),
        destination: const LatLng(35.2300, -80.8400),
        mode: ValidModes.truck,
        option: SupportedOption.flexible,
        geometry: SupportedGeometry.polyline6,
        truckSize: [180, 200, 450],
        truckWeight: 3500,
        truckAxleCount: 2,
        fuelType: SupportedFuelType.diesel,
        tunnelRestrictionCode: TunnelRestrictionCode.bd,
        emissionClasses: [
          SupportedEmissionClass.euro5,
          SupportedEmissionClass.euro6
        ],
        honorRestrictions: false,
        hazmatType: [SupportedHazmatType.gas, SupportedHazmatType.toxic],
        roadInfo: [
          SupportedRoadInfo.maxSpeed,
          SupportedRoadInfo.tollDistance,
          SupportedRoadInfo.tollCost,
          SupportedRoadInfo.tollInfo
        ],
      )).timeout(const Duration(seconds: 60));
      expect(response.directionsRoutes, isNotEmpty,
          reason: '${response.errorCode}: ${response.message}');
      final restored =
          DirectionsRoute.fromJson(response.directionsRoutes.first.toJson());
      expect(restored.routeOptions!.truckAxleCount, 2);
      expect(restored.routeOptions!.fuelType, SupportedFuelType.diesel);
      expect(restored.routeOptions!.tunnelRestrictionCode,
          TunnelRestrictionCode.bd);
      expect(restored.routeOptions!.emissionClasses,
          [SupportedEmissionClass.euro5, SupportedEmissionClass.euro6]);
      expect(restored.routeOptions!.honorRestrictions, isFalse);
      expect(restored.routeOptions!.hazmatType!.toSet(),
          {SupportedHazmatType.gas, SupportedHazmatType.toxic});
      expect(
          restored.routeOptions!.roadInfo,
          containsAll([
            SupportedRoadInfo.tollDistance,
            SupportedRoadInfo.tollCost,
            SupportedRoadInfo.tollInfo
          ]));
      debugPrint(
          'NB_DEVICE_CHECK real truck request and cached new options passed');
    } finally {
      await offline.configure(
          routeMode: original.routeMode, networkPolicy: original.networkPolicy);
    }
  }, skip: const String.fromEnvironment('ACCESS_KEY').isEmpty);
}
