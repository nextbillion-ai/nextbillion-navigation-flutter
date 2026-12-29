import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const methods = MethodChannel('review/offline');
  const routes = MethodChannel('review/routes');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final offline = OfflineNavigation.withChannels(
      methods, const EventChannel('review/events'));
  final navigation = NBNavigationMethodChannel()..setMethodChannel(routes);
  final params = RouteRequestParams(
      origin: const LatLng(38.8822, -77.1712),
      destination: const LatLng(38.886, -77.156));

  tearDown(() {
    messenger.setMockMethodCallHandler(methods, null);
    messenger.setMockMethodCallHandler(routes, null);
  });

  test('D-OP-05 native pause acknowledgements have the same public state', () {
    for (final raw in [
      'PAUSE_REQUESTED',
      'PAUSED',
      'pausedUser',
      'downloading',
      'COMPLETE',
      'ENQUEUED'
    ]) {
      final value =
          OfflineSubtaskResult.fromMap({'state': raw, 'errorCode': 0});
      expect(value.state.toString().split('.').last, 'accepted', reason: raw);
    }
  });

  test('D-OP-06 iOS partial failure throws the same exception type as Android',
      () async {
    messenger.setMockMethodCallHandler(
        methods,
        (_) async => {
              'regionId': 6119,
              'routing': {'state': 'FAILED', 'errorCode': 7},
              'mapTiles': {'state': 'idle', 'errorCode': 0},
            });
    await expectLater(offline.deleteRegion(6119),
        throwsA(isA<OfflineRegionOperationException>()));
  });

  test('D-OP-04 absent operation children remain unknown', () {
    final value = OfflineRegionOperation.fromMap({'regionId': 6119});
    expect(value.routing.state.toString().split('.').last, 'unknown');
    expect(value.mapTiles.hasError, isFalse);
  });

  test('D-RT-08 an empty route result is an explicit failure', () async {
    messenger.setMockMethodCallHandler(
        routes, (_) async => {'routeResult': <String>[]});
    final value = await navigation.fetchRoute(params);
    expect(value.directionsRoutes, isEmpty);
    expect(value.errorCode, -1);
    expect(value.errorDetails?['code'], 'NO_ROUTES');
  });

  test('D-JS-11 null bearings do not crash or shift intersection indices', () {
    final value = Intersection.fromJson({
      'bearings': [0.5, null, 180.25],
      'entry': [true, false, true],
      'in': 2,
      'out': 1
    });
    expect(value.bearings, [0.5, 180.25]);
    expect(value.entry, [true, true]);
    expect(value.toJson()['intersection_in'], 1);
    expect(value.toJson()['intersection_out'], -1);
  });

  test('D-JS-13 invalid lane directions are ignored', () {
    expect(
        Component.fromJson({
          'directions': ['left', null, 42, 'straight']
        }).directions,
        ['left', 'straight']);
  });

  Map<String, dynamic> routeJson() => {
        'routeOptions': params.toJson(),
        'geometry': 'route',
        '_nbFlutterGuidanceReady': true,
        'legs': [
          {
            'steps': [
              {
                'geometry': 'first',
                'destinations': 'Old town',
                'mode': 'ferry'
              },
              {'geometry': 'second', 'ref': 'Old road'},
            ]
          }
        ],
      };

  test('D-JS-04 replacing steps cannot import old guidance fields', () {
    final route = DirectionsRoute.fromJson(routeJson());
    route.legs.single.steps = [
      RouteStep.fromJson({'geometry': 'replacement'})
    ];
    final step =
        (((route.toJson()['legs'] as List).single as Map)['steps'] as List)
            .single as Map;
    expect(step.containsKey('destinations'), isFalse);
    expect(step.containsKey('mode'), isFalse);
  });

  test('D-JS-04 reordering steps keeps annotations with their step', () {
    final route = DirectionsRoute.fromJson(routeJson());
    route.legs.single.steps = route.legs.single.steps!.reversed.toList();
    final steps =
        ((route.toJson()['legs'] as List).single as Map)['steps'] as List;
    expect((steps.first as Map)['ref'], 'Old road');
    expect((steps.first as Map).containsKey('destinations'), isFalse);
    expect((steps.last as Map)['mode'], 'ferry');
  });

  test('D-CFG-01 default configuration and D-CFG-02/03 complete matrix',
      () async {
    Map? sent;
    messenger.setMockMethodCallHandler(methods, (call) async {
      if (call.method == 'configure') sent = call.arguments as Map;
      return call.method == 'getConfiguration' ? sent : null;
    });
    await offline.configure();
    expect(sent, {'routeMode': 'onlineOnly', 'networkPolicy': 'wifiOnly'});
    for (final mode in NavigationRouteMode.values) {
      for (final policy in OfflineDownloadNetworkPolicy.values) {
        await offline.configure(routeMode: mode, networkPolicy: policy);
        expect(sent, {'routeMode': mode.name, 'networkPolicy': policy.name});
        final parsed = await offline.getConfiguration();
        expect(parsed.routeMode, mode);
        expect(parsed.networkPolicy, policy);
      }
    }
  });

  test('D-CFG-04/05 strict configuration failures remain explicit', () {
    expect(
        () => OfflineNavigationConfiguration.fromMap(
            {'routeMode': 'SMART', 'networkPolicy': 'wifiOnly'}),
        throwsArgumentError);
    expect(() => OfflineNavigationConfiguration.fromMap({'routeMode': 'smart'}),
        throwsA(isA<TypeError>()));
  });

  for (final state in OfflineTaskState.values) {
    test('D-ST-01/02 progress state ${state.name}', () {
      expect(
          OfflineSubtaskProgress.fromMap({'state': state.name.toUpperCase()})
              .state,
          state);
    });
  }
  test('D-ST-03/04 unknown progress vocabulary remains observable', () {
    for (final raw in [
      null,
      '',
      'NEW_NATIVE_STATE',
      'downloading',
      'complete'
    ]) {
      final value = OfflineSubtaskProgress.fromMap({'state': raw});
      expect(value.state, OfflineTaskState.unknown);
      expect(value.nativeState, raw ?? 'UNKNOWN');
    }
  });

  test('D-PG-01 through 10 progress boundaries and Int64 counters', () {
    for (final pair in [
      [-5, 0],
      [0, 0],
      [55.7, 55],
      [100, 100],
      [200, 100]
    ]) {
      expect(OfflineSubtaskProgress.fromMap({'percent': pair[0]}).percent,
          pair[1]);
    }
    expect(OfflineSubtaskProgress.fromMap({}).percent, 0);
    expect(() => OfflineSubtaskProgress.fromMap({'percent': '55'}),
        throwsA(isA<TypeError>()));
    for (final count in [null, 0, 5000000000, 1.0e10]) {
      final value =
          OfflineSubtaskProgress.fromMap({'downloaded': count, 'total': count});
      expect(value.total, count?.toInt());
      expect(value.downloaded, value.total);
    }
    final empty = OfflineRegionProgress.fromMap({'regionId': 0x7fffffff});
    expect(empty.regionId, 0x7fffffff);
    expect(empty.downloadsComplete, isFalse);
    expect(
        empty.updatedAt, DateTime.fromMillisecondsSinceEpoch(0, isUtc: true));
    for (final raw in ['COMPLETED', 'RUNNING', null]) {
      final value = OfflineRegionProgress.fromMap({
        'updatedAtMs': 1720000000123,
        'routing': <Object?, Object?>{'state': 'COMPLETED'},
        'mapTiles': raw == null ? null : {'state': raw, 'percent': 100}
      });
      expect(value.downloadsComplete, raw == 'COMPLETED');
      expect(value.updatedAt.isUtc, isTrue);
    }
  });

  test('D-RG/IN/PV region defaults, errors and strict preview booleans',
      () async {
    final row = OfflineNavigationRegion.fromMap(
        {'regionId': 6119, 'hasRouting': 1, 'hasMapTiles': 'true'});
    expect(row.name, '6119');
    expect(
        row.hasRouting ||
            row.hasMapTiles ||
            row.routingInstalled ||
            row.routingPartial ||
            row.routingUpdateAvailable ||
            row.mapUpdateAvailable,
        isFalse);
    expect(row.routingTilesDone + row.routingTilesTotal, 0);
    for (final key in ['routingError', 'mapError', 'installedMapError']) {
      final value = OfflineNavigationRegions.fromMap({key: 'Unavailable'});
      expect([value.routingError, value.mapError, value.installedMapError],
          contains('Unavailable'));
      expect(() => value.regions.add(row), throwsUnsupportedError);
    }
    final installed = OfflineInstalledMapRegion.fromMap({'regionId': 6119});
    expect(installed.totalBytes + installed.packageCount, 0);
    messenger.setMockMethodCallHandler(methods, (_) async => null);
    expect(await offline.listInstalledMapRegions(), isEmpty);
    final preview = OfflineMapPreviewStatus.fromMap({
      'stylesReady': true,
      'previewBundleReady': false,
      'spritesReady': true,
      'tileJsonReady': false
    });
    expect(preview.previewBundleReady, isFalse);
    expect(preview.spritesReady, isTrue);
    expect(() => OfflineMapPreviewStatus.fromMap({'previewBundleReady': 1}),
        throwsA(isA<TypeError>()));
  });

  test('D-ID-02 boundary region IDs and D-RG-07 country whitespace', () async {
    messenger.setMockMethodCallHandler(methods, (call) async {
      if (call.method == 'fetchRegions') {
        expect(call.arguments, {'country': 'United States'});
        return {};
      }
      final id = (call.arguments as Map)['regionId'];
      expect([1, 0x7fffffff], contains(id));
      return {'regionId': id, 'routing': {}, 'mapTiles': {}};
    });
    await offline.fetchRegions(country: ' United States ');
    await offline.deleteRegion(1);
    await offline.deleteRegion(0x7fffffff);
  });

  test('D-RG-01/04 and D-IN-01 preserve every native field', () {
    final row = OfflineNavigationRegion.fromMap({
      'regionId': 6119,
      'name': 'Falls Church',
      'country': 'United States',
      'adminL1': 'Virginia',
      'adminL2': 'County',
      'adminL3': 'City',
      'hasRouting': true,
      'hasMapTiles': true,
      'routingSizeBytes': 5000000000,
      'mapSizeBytes': 6000000000,
      'routingVersion': 'r1',
      'mapVersion': 'm1',
      'routingInstalled': true,
      'routingPartial': true,
      'routingUpdateAvailable': true,
      'mapUpdateAvailable': true,
      'routingTilesDone': 20,
      'routingTilesTotal': 30,
    });
    expect([
      row.regionId,
      row.name,
      row.country,
      row.adminL1,
      row.adminL2,
      row.adminL3
    ], [
      6119,
      'Falls Church',
      'United States',
      'Virginia',
      'County',
      'City'
    ]);
    expect([
      row.hasRouting,
      row.hasMapTiles,
      row.routingInstalled,
      row.routingPartial,
      row.routingUpdateAvailable,
      row.mapUpdateAvailable
    ], everyElement(isTrue));
    expect([
      row.routingSizeBytes,
      row.mapSizeBytes,
      row.routingVersion,
      row.mapVersion,
      row.routingTilesDone,
      row.routingTilesTotal
    ], [
      5000000000,
      6000000000,
      'r1',
      'm1',
      20,
      30
    ]);
    final installed = OfflineInstalledMapRegion.fromMap({
      'regionId': 6119,
      'name': 'Falls Church',
      'totalBytes': 6000000000,
      'packageCount': 3,
      'version': 'm1',
      'packagesComplete': true
    });
    expect([
      installed.regionId,
      installed.name,
      installed.totalBytes,
      installed.packageCount,
      installed.version,
      installed.packagesComplete
    ], [
      6119,
      'Falls Church',
      6000000000,
      3,
      'm1',
      true
    ]);
  });

  test(
      'D-OP-01/02/03 raw errors, unknown acknowledgements and immutable details',
      () {
    for (final code in [null, 0, -4, 4.0]) {
      final value = OfflineSubtaskResult.fromMap(
          {'state': 'NEW_STATE', 'errorCode': code, 'tilesDone': 5});
      expect(value.hasError, code != null && code != 0);
      expect(value.nativeState, 'NEW_STATE');
      expect(value.details['tilesDone'], 5);
      expect(() => value.details['tilesDone'] = 6, throwsUnsupportedError);
    }
    expect(OfflineSubtaskResult.fromMap({'state': 'FAILED'}).hasError, isTrue);
    expect(
        OfflineSubtaskResult.fromMap({'state': 'ALREADY_IN_PROGRESS'})
            .state
            .name,
        'alreadyInProgress');
    expect(
        OfflineSubtaskResult.fromMap({'state': 'ALREADY_DOWNLOADED'})
            .state
            .name,
        'alreadyDone');
  });

  test(
      'D-EX-04 sparse observed installation uses defaults without inventing acknowledgements',
      () async {
    messenger.setMockMethodCallHandler(
        methods,
        (_) async => throw PlatformException(code: 'INTERNAL_ERROR', details: {
              'partialOperation': {
                'regionId': 6119,
                'installedMap': {'regionId': 6119},
                'installedMapRead': true
              }
            }));
    try {
      await offline.deleteRegion(6119);
      fail('Expected exception');
    } on OfflineRegionOperationException catch (error) {
      expect(error.installedMap!.totalBytes, 0);
      expect(error.installedMap!.packagesComplete, isFalse);
      expect(error.outcome.routing.state.name, 'unknown');
      expect(error.progress, isNull);
    }
  });

  test('D-RT-04/05/06 response-level and route-level options', () async {
    for (final responseOptions in [true, false]) {
      final json = routeJson();
      if (responseOptions) json.remove('routeOptions');
      messenger.setMockMethodCallHandler(
          routes,
          (_) async => {
                'routeResult': [jsonEncode(json)],
                if (responseOptions) 'routeOptions': params.toJson()
              });
      final value = await navigation.fetchRoute(params);
      expect(value.directionsRoutes.single.routeOptions!.origin, params.origin);
    }
    final missing = routeJson()..remove('routeOptions');
    messenger.setMockMethodCallHandler(
        routes,
        (_) async => {
              'routeResult': [jsonEncode(missing)]
            });
    final invalid = await navigation.fetchRoute(params);
    expect(invalid.directionsRoutes, isEmpty);
    expect(invalid.skippedRouteIndices, [0]);
    expect(invalid.errorDetails?['code'], 'INVALID_ROUTES');
  });

  test('D-JS-03/04/05/06 leg replacement, deep copies and explicit nulls', () {
    final route = DirectionsRoute.fromJson(routeJson());
    route.legs.single.steps!.first.roadShield = null;
    final output = route.toJson();
    expect(output['_nbFlutterGuidanceReady'], isTrue);
    final steps = ((output['legs'] as List).single as Map)['steps'] as List;
    expect((steps.first as Map)['road_shield_type'], isNull);
    (steps.first as Map)['destinations'] = 'Mutated';
    expect(
        ((((route.toJson()['legs'] as List).single as Map)['steps'] as List)
            .first as Map)['destinations'],
        'Old town');
    route.legs = [
      Leg.fromJson({
        'steps': [
          {'geometry': 'new'}
        ]
      })
    ];
    expect(
        ((((route.toJson()['legs'] as List).single as Map)['steps'] as List)
                .first as Map)
            .containsKey('destinations'),
        isFalse);
  });

  test('D-JS-14 unknown congestion preserves the segment index', () {
    final json = routeJson()..['congestion'] = [0, 1, 2, 3, 4];
    expect(DirectionsRoute.fromJson(json).congestion!.length, 5);
    json['congestion'] = [null, 3];
    expect(DirectionsRoute.fromJson(json).congestion,
        [CongestionLevel.unknown, CongestionLevel.heavy]);
  });

  test('native unset truck weight does not invalidate a successful route', () {
    final json = params.toJson()
      ..['mode'] = 'truck'
      ..['truckWeight'] = 0
      ..['truckSize'] = [];
    expect(RouteRequestParams.fromJson(json).truckWeight, isNull);
    expect(RouteRequestParams.fromJson(json).truckSize, isNull);
    json['truckWeight'] = 12000;
    expect(RouteRequestParams.fromJson(json).truckWeight, 12000);
  });

  test('D-RT-01/02/03/07/09 source, payload and HTTP error preservation',
      () async {
    for (final source in ['online', 'offline', 'OFFLINE', null]) {
      messenger.setMockMethodCallHandler(
          routes,
          (_) async => jsonEncode({
                'routeResult': [],
                'routeSource': source,
                'errorCode': 401,
                'message': 'Invalid key',
                'errorDetails': {'code': 'HTTP_ERROR'}
              }));
      final value = await navigation.fetchRoute(params);
      expect(value.errorCode, 401);
      expect(value.errorDetails?['code'], 'HTTP_ERROR');
      expect(value.routeSource?.name,
          ['online', 'offline'].contains(source) ? source : null);
    }
    for (final invalid in [null, 42]) {
      messenger.setMockMethodCallHandler(routes, (_) async => invalid);
      final value = await navigation.fetchRoute(params);
      expect(value.directionsRoutes, isEmpty);
      expect(value.errorCode, -1);
      expect(value.errorDetails?['code'], 'INVALID_RESPONSE');
    }
  });
}
