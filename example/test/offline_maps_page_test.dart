import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';
import 'package:nb_navigation_flutter_example/offline_maps_page.dart';
import 'package:nb_navigation_flutter_example/offline_region_map.dart';
import 'package:nb_navigation_flutter_example/offline_test_store.dart';

class _Store extends OfflineTestStore {
  final values = <String, Map<String, dynamic>>{};
  @override
  Future<Map<String, dynamic>?> read(String name) async => values[name];
  @override
  Future<String> write(String name, Map<String, dynamic> value) async {
    values[name] = value;
    return name;
  }
}

class _Map extends Fake implements NextbillionMapController {
  @override
  CameraPosition get cameraPosition =>
      const CameraPosition(target: LatLng(30, -97), zoom: 8);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const methods = MethodChannel('test/maps');
  const events = EventChannel('test/maps-events');
  const discovery = MethodChannel('example/offline_discovery');
  const navigation = MethodChannel('nb_navigation_flutter');
  final calls = <MethodCall>[];
  late _Store store;
  bool offline = false;

  setUp(() {
    store = _Store();
    offline = false;
    calls.clear();
    messenger.setMockMethodCallHandler(
        MethodChannel(events.name), (_) async => null);
    messenger.setMockMethodCallHandler(
        navigation, (_) async => 'https://api.nextbillion.io');
    messenger.setMockMethodCallHandler(discovery, (call) async {
      calls.add(call);
      return {
        'regions': [
          {'regionId': 12, 'name': 'B'},
          {'regionId': 12, 'name': 'duplicate'},
        ],
      };
    });
    messenger.setMockMethodCallHandler(methods, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'getConfiguration':
          return {'routeMode': 'offlineOnly', 'networkPolicy': 'wifiOnly'};
        case 'isMapDownloadSupported':
          return true;
        case 'listInstalledMapRegions':
          return [
            {'regionId': 21, 'name': 'Saved map', 'packagesComplete': true}
          ];
        case 'listCountries':
          if (offline) throw PlatformException(code: 'NO_NETWORK');
          return {
            'countries': [
              {'code': 'usa', 'iso2': 'US', 'name': 'United States'},
              {'code': 'bel', 'iso2': 'BE', 'name': 'Belgium'},
            ]
          };
        case 'fetchRegions':
          return {
            'regions': [
              for (final id in [11, 12])
                {
                  'regionId': id,
                  'name': id == 11 ? 'Travis' : 'Williamson',
                  'adminL1': 'Texas',
                  'country': 'United States',
                  'hasRouting': true,
                  'routingUpdateAvailable': id == 11,
                  'hasMapTiles': true,
                  'mapSizeBytes': 2048
                },
            ]
          };
        case 'downloadRegion':
          return {
            'regionId': call.arguments['regionId'],
            'routing': {'state': 'accepted'},
            'mapTiles': {'state': 'accepted'}
          };
        case 'getRegionBoundary':
          return '{"type":"Polygon","coordinates":[[[0,0],[1,0],[0,1],[0,0]]]}';
      }
      return null;
    });
  });
  tearDown(() {
    for (final channel in [
      methods,
      discovery,
      navigation,
      MethodChannel(events.name)
    ]) {
      messenger.setMockMethodCallHandler(channel, null);
    }
  });
  Future<void> mount(WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.pumpWidget(MaterialApp(
        home: OfflineMapsPage(
            offline: OfflineNavigation.withChannels(methods, events),
            store: store)));
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    debugDefaultTargetPlatformOverride = null;
    expect(calls.where((c) => c.method == 'endDownloadPage').single.arguments,
        calls.where((c) => c.method == 'beginDownloadPage').single.arguments);
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final target = find.text(label).last;
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets(
      'selects grouped regions, batches IDs and preserves routing policy',
      (tester) async {
    await mount(tester);
    await tap(tester, 'Wi-Fi only');
    await tap(tester, 'Wi-Fi or mobile data');
    expect(calls.singleWhere((c) => c.method == 'configure').arguments,
        {'routeMode': 'offlineOnly', 'networkPolicy': 'anyNetwork'});
    await tap(tester, 'Texas');
    expect(find.textContaining('Update available'), findsOneWidget);
    for (final name in ['Travis', 'Williamson']) {
      final box = find.descendant(
          of: find.widgetWithText(ListTile, name),
          matching: find.byType(Checkbox));
      await tester.ensureVisible(box);
      await tester.tap(box);
      await tester.pumpAndSettle();
    }
    await tap(tester, 'Download selected (2)');
    expect(
        calls
            .where((c) => c.method == 'downloadRegion')
            .map((c) => c.arguments['regionId']),
        [11, 12]);
    await close(tester);
  });
  testWidgets(
      'local downloads and boundary preview work if catalog is unavailable',
      (tester) async {
    offline = true;
    await mount(tester);
    await tap(tester, 'Downloads');
    expect(find.text('Map · Downloaded'), findsOneWidget);
    await tap(tester, 'Saved map');
    expect(find.byType(OfflineRegionMap), findsOneWidget);
    expect(calls.singleWhere((c) => c.method == 'getRegionBoundary').arguments,
        {'regionId': 21, 'fetchIfMissing': false});
    await close(tester);
  });
  testWidgets(
      'area uses camera center, radius in meters and unique catalog results',
      (tester) async {
    await mount(tester);
    await tap(tester, 'Around Area');
    tester.widget<NBMap>(find.byType(NBMap)).onMapCreated!(_Map());
    await tap(tester, 'Find regions in this area');
    expect(
        calls.singleWhere((c) => c.method == 'offline/regionsAround').arguments,
        {
          'country': 'United States',
          'latitude': 30.0,
          'longitude': -97.0,
          'radiusMeters': 25000.0
        });
    expect(find.text('Regions found (1)'), findsOneWidget);
    await tap(tester, 'Williamson');
    await tap(tester, 'Download selected (1)');
    expect(
        calls
            .singleWhere((c) => c.method == 'downloadRegion')
            .arguments['regionId'],
        12);
    await close(tester);
  });
  testWidgets('changing country reloads the catalog and clears selected IDs',
      (tester) async {
    await mount(tester);
    await tap(tester, 'Texas');
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    expect(find.text('Download selected (1)'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tap(tester, 'Belgium');
    expect(find.text('Download selected (1)'), findsNothing);
    expect(store.values['maps-country'], {'code': 'bel'});
    expect(calls.lastWhere((c) => c.method == 'fetchRegions').arguments,
        {'country': 'bel'});
    await close(tester);
  });

  testWidgets('region search fits a small phone with the keyboard open',
      (tester) async {
    await mount(tester);
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.resetViewInsets);
    await tester.enterText(find.byType(TextField), 'Travis');
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final result = find.widgetWithText(ListTile, 'Travis');
    await tester.ensureVisible(result);
    await tester.pumpAndSettle();
    expect(result.hitTestable(), findsOneWidget);
    await close(tester);
  });

  testWidgets('along route sends longitude first and requests polyline6',
      (tester) async {
    await mount(tester);
    await tap(tester, 'Along Route');
    for (final entry in {
      'Choose origin': '30, -97',
      'Choose destination': '31, -98'
    }.entries) {
      expect(find.text(entry.key), findsOneWidget);
      await tap(tester, entry.key);
      await tester.enterText(find.byType(TextField).last, entry.value);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, entry.value));
      await tester.pumpAndSettle();
    }
    await tap(tester, 'Get route and find regions');
    final args = calls
        .singleWhere((c) => c.method == 'offline/regionsAlongRoute')
        .arguments;
    final request = jsonDecode(args['request'] as String);
    expect(request['origin'], [-97, 30]);
    expect(request['destination'], [-98, 31]);
    expect(request['geometry'], 'polyline6');
    expect(find.text('Regions found (1)'), findsOneWidget);
    expect(calls.where((c) => c.method == 'configure'), isEmpty);
    await close(tester);
  });
}
