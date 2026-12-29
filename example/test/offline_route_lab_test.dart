import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';
import 'package:nb_navigation_flutter_example/offline_route_lab.dart';
import 'package:nb_navigation_flutter_example/offline_test_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('all presets survive public route serialization', () {
    for (final id in [for (var i = 1; i <= 14; i++) 'N$i', 'Truck fields']) {
      final route = RouteRequestParams.fromJson(offlineRoutePreset(id));
      final restored = RouteRequestParams.fromJson(
          jsonDecode(jsonEncode(route.toJson())) as Map<String, dynamic>);
      expect(mapEqualsDeep(restored.toJson(), route.toJson()), isTrue,
          reason: id);
    }
    expect(
        RouteRequestParams.fromJson(offlineRoutePreset('Truck fields'))
            .truckAxleCount,
        2);
    expect(RouteRequestParams.fromJson(offlineRoutePreset('N14')).unit,
        SupportedUnits.imperial);
  });

  test('truck editor validates fuel and ADR wire codes', () {
    final input = offlineRoutePreset('Truck fields');
    final params = parseOfflineRouteRequest(jsonEncode(input));
    expect(params.fuelType, SupportedFuelType.diesel);
    expect(params.tunnelRestrictionCode, TunnelRestrictionCode.bd);
    for (final name in ['fuelType', 'tunnelRestrictionCode']) {
      expect(
          () =>
              parseOfflineRouteRequest(jsonEncode({...input, name: 'invalid'})),
          throwsFormatException);
    }
  });

  test('editor preserves skipped approaches and rejects unknown sides', () {
    final input = offlineRoutePreset('N4');
    input['approaches'] = [null, 'curb'];
    expect(parseOfflineRouteRequest(jsonEncode(input)).approaches,
        [SupportedApproaches.unrestricted, SupportedApproaches.curb]);
    input['approaches'] = ['bad', 'curb'];
    expect(() => parseOfflineRouteRequest(jsonEncode(input)),
        throwsFormatException);
  });

  test('cache removes nested credentials without changing geometry or options',
      () {
    final safe = OfflineTestStore.withoutCredentials({
      'geometry': 'abc',
      'routeOptions': {
        'key': 'secret',
        'honorRestrictions': false,
        'baseUrl':
            'https://user:password@example.com/route?key=secret&option=flexible'
      },
      'legs': [
        {'token': 'secret', 'distance': 12.5}
      ],
    }) as Map;
    final text = jsonEncode(safe);
    expect(text, isNot(contains('secret')));
    expect(text, isNot(contains('password')));
    expect(safe['geometry'], 'abc');
    expect((safe['routeOptions'] as Map)['honorRestrictions'], false);
    expect((safe['routeOptions'] as Map)['baseUrl'],
        'https://example.com/route?option=flexible');
  });

  test('source configuration rejects malformed URLs and versions', () {
    expect(OfflineTestStore.configurationFromJson({'kind': 'default'}), isNull);
    expect(() => OfflineTestStore.configurationFromJson({'kind': 'other'}),
        throwsFormatException);
    expect(
        () => OfflineTestStore.configurationFromJson(
            {'kind': 'latest', 'latestUrl': 'file:///tmp/latest.json'}),
        throwsArgumentError);
    expect(
        () => OfflineTestStore.configurationFromJson({
              'kind': 'fixed',
              'dataRootUrl': 'https://example.com/data/',
              'ambientVersion': '../bad'
            }),
        throwsArgumentError);
  });

  test('editor rejects lossy numeric, boolean and coordinate conversions', () {
    for (final changed in <Map<String, dynamic>>[
      {'truckAxleCount': 2.5},
      {'truckAxleCount': true},
      {'honorRestrictions': 1},
      {'mode': 'unknown'},
      {
        'origin': [181, 25]
      },
      {
        'destination': [20, 95]
      },
      {
        'waypoints': [
          [20]
        ]
      },
      {
        'emissionClasses': ['euro6', true]
      },
      {
        'truckSize': [180.5, 200, 450]
      },
    ]) {
      expect(
          () => parseOfflineRouteRequest(
              jsonEncode({...offlineRoutePreset('N1'), ...changed})),
          throwsFormatException);
    }
    expect(
        parseOfflineRouteRequest(jsonEncode(offlineRoutePreset('Truck fields')))
            .truckAxleCount,
        2);
  });

  test('app-private cache persists across independent store instances',
      () async {
    final directory =
        await Directory.systemTemp.createTemp('route-cache-test-');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
        OfflineTestStore.channel, (_) async => directory.path);
    addTearDown(() async {
      messenger.setMockMethodCallHandler(OfflineTestStore.channel, null);
      await directory.delete(recursive: true);
    });
    final store = OfflineTestStore();
    expect(await store.read('route-cache'), isNull);
    await store
        .write('route-cache', {'schema': 1, 'savedPid': 123, 'routes': []});
    expect((await OfflineTestStore().read('route-cache'))!['savedPid'], 123);
    await expectLater(store.read('../secret'), throwsArgumentError);
    await store.remove('route-cache');
    expect(await store.read('route-cache'), isNull);
  });

  testWidgets('route lab opens without a map, engine, or permission request',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: OfflineRouteLab()));
    expect(find.textContaining('Current process ID:'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Calculate Route'), 250,
        scrollable: find
            .descendant(
                of: find.byType(ListView), matching: find.byType(Scrollable))
            .first);
    expect(find.text('Calculate Route'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
