import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';
import 'package:nb_navigation_flutter_example/full_navigation/settings.dart';
import 'package:nb_navigation_flutter_example/full_navigation/settings_page.dart';
import 'package:nb_navigation_flutter_example/full_navigation/stops.dart';
import 'package:nb_navigation_flutter_example/full_navigation_example.dart';
import 'package:nb_navigation_flutter_example/main.dart';
import 'package:nb_navigation_flutter_example/offline_maps_page.dart';
import 'package:nb_navigation_flutter_example/offline_test_store.dart';

class _Store extends OfflineTestStore {
  Map<String, dynamic>? saved;
  @override
  Future<Map<String, dynamic>?> read(String name) async =>
      name == NavigationSettings.file ? saved : null;
  @override
  Future<String> write(String name, Map<String, dynamic> value) async {
    expect(name, NavigationSettings.file);
    saved = jsonDecode(jsonEncode(value));
    return name;
  }
}

void main() {
  test('invalid saved switches and selection cannot break navigation', () {
    final settings = NavigationSettings({
      'flags': {'speedometer': 1, 'arrival': 0, 'fast': 'unknown'},
      'speedometerStyle': 1,
      'profiles': [],
      'profileIndex': 0,
      'lineScale': 100,
      'alternatives': -1,
      'units': false,
    });
    expect(settings.enabled('speedometer'), isTrue);
    expect(settings.enabled('arrival'), isFalse);
    expect(settings.enabled('fast'), isFalse);
    expect(settings.speedometerStyle, SpeedometerStyle.circle);
    expect(settings.profileIndex, isNull);
    expect(settings.profile, isNull);
    expect(settings.lineScale, 0.7);
    expect(settings.alternatives, 2);
    expect(settings.units, 'auto');
    expect(NavigationSettings({'flags': []}).enabled('speedometer'), isTrue);
  });

  test('saved vehicle dimensions are validated before editing', () {
    final settings = NavigationSettings({
      'profiles': [
        {
          'name': 'Box',
          'size': [380.0, 250, 1000],
          'weight': 3500.0
        }
      ],
      'profileIndex': 0,
    });
    expect(settings.profile?.size, [380, 250, 1000]);
    settings.profiles.clear();
    expect(settings.profile, isNull);
    for (final size in [
      [380, 250],
      [380, 250, null],
      [380, 250, 1000.5],
      [380, 250, 5001]
    ]) {
      expect(() => TruckProfile.fromJson({'name': 'Box', 'size': size}),
          throwsFormatException);
    }
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  final stops = parseStops('40,-74;41,-74|42,-73\n43,-72');
  const locale = Locale('en', 'US');
  test('optimization keeps every stop, endpoints and approach alignment', () {
    final original = [...stops]..[1] = stops[1].withCurb(true);
    List<Stop> order(List<int> ids) => optimizedStops(original, [
          for (final i in ids) {'location_index': i}
        ]);
    final s = NavigationSettings();
    expect(s.request(stops, locale).approaches, isNull);
    final params = s.request(order([0, 2, 1, 3]), locale);
    expect(params.waypoints, [stops[2].point, stops[1].point]);
    expect(params.toJson()['approaches'],
        ['unrestricted', 'curb', 'unrestricted']);
    for (final ids in [
      [0, 1, 3],
      [0, 1, 1, 3],
      [1, 0, 2, 3],
      [0, 4, 1, 3]
    ]) {
      expect(() => order(ids), throwsFormatException);
    }
    for (final invalid in ['0,0', 'NaN,0;2,2', '91,22;3,4', '2,-181;3,4']) {
      expect(() => parseStops(invalid), throwsFormatException);
    }
  });

  test('vehicle overrides survive disk encoding and switching to a taxi', () {
    final s = NavigationSettings()
      ..vehicle = Vehicle.truck
      ..profileIndex = 0;
    s.defaults.axleCount = 4;
    s.profiles.add(TruckProfile('Box',
        size: [350, 250, 1200],
        weight: 12500,
        routing: TruckOptions()
          ..axleCount = 5
          ..axleLoad = 2.5
          ..prefer = true
          ..types.add(SupportedTruckType.rigidTruck)
          ..cargo.add(SupportedHazmatType.flammableLiquid)));
    s.roadInfo.addAll(SupportedRoadInfo.values);
    final copy = NavigationSettings(jsonDecode(jsonEncode(s.toJson())));
    final params = copy.request(stops, locale).toJson();
    expect(params['truckSize'], [350, 250, 1200]);
    expect(params['truckWeight'], 12500);
    expect(params['truckAxleCount'], 5);
    expect(params['truckAxleLoad'], 2.5);
    expect(params['prefer'], 'truck_route');
    expect(params['truckType'], ['rigid_truck']);
    expect(params['hazmatType'], ['flammable_liquid']);
    expect(
        params['roadInfo'],
        containsAll(
            ['truck_route', 'toll_distance', 'toll_cost', 'toll_info']));
    copy.profileIndex = null;
    expect(copy.request(stops, locale).truckAxleCount, 4);
    copy.vehicle = Vehicle.taxi;
    final taxi = copy.request(stops, locale);
    expect(taxi.mode, ValidModes.car);
    expect(taxi.allow, 'taxi');
    expect(taxi.truckAxleCount, isNull);
    expect(taxi.roadInfo, isNot(contains(SupportedRoadInfo.truckRoute)));
  });

  test(
      'offline, fast and shortest filter unsupported parameters without erasing selections',
      () {
    final s = NavigationSettings()
      ..geometry = SupportedGeometry.polyline
      ..mode = NavigationRouteMode.offlineOnly;
    s.flags['honor'] = true;
    s.avoid.addAll(['toll', 'uturn']);
    s.emissions.add(SupportedEmissionClass.euro5);
    s.roadInfo.add(SupportedRoadInfo.tollCost);
    var params = s.request(stops, locale);
    expect(params.geometry, SupportedGeometry.polyline6);
    expect(params.roadInfo, [SupportedRoadInfo.maxSpeed]);
    expect(params.honorRestrictions, true);
    expect(params.emissionClasses, isNull);
    expect(params.unit, SupportedUnits.imperial);
    s.flags['mapTiler'] = true;
    expect(s.source, NavigationRouteMode.onlineOnly);
    s.flags['fast'] = true;
    params = s.request(stops, locale);
    expect(params.option, SupportedOption.fast);
    expect(params.avoidType, ['toll']);
    expect(params.geometry, SupportedGeometry.polyline);
    expect(params.crossBorder, isNull);
    s.flags['fast'] = false;
    s.flags['shortest'] = true;
    params = s.request(stops, locale);
    expect(params.routeType, RouteType.shortest);
    expect(params.avoidType, isNull);
    expect(params.honorRestrictions, true);
    expect(params.emissionClasses, [SupportedEmissionClass.euro5]);
    expect(params.roadInfo, contains(SupportedRoadInfo.tollCost));
    expect(ApiSettings.validate('https://example.com'), isNull);
    expect(ApiSettings.validate('https://example.com?key=value'), isNotNull);
    expect(ApiSettings.validate('http://example.com'), isNotNull);
  });

  test(
      'offline truck filters by provider and preserves fuel and tunnel selections',
      () {
    final settings = NavigationSettings()
      ..vehicle = Vehicle.truck
      ..mode = NavigationRouteMode.offlineOnly;
    settings.truck.fuel = SupportedFuelType.lng;
    settings.truck.tunnel = TunnelRestrictionCode.bd;
    settings.emissions.add(SupportedEmissionClass.euro6);
    settings.flags['honor'] = true;
    settings.roadInfo.addAll(SupportedRoadInfo.values);
    final saved = NavigationSettings(settings.toJson());
    final request = saved.request(stops, locale);
    expect(request.fuelType, SupportedFuelType.lng);
    expect(request.tunnelRestrictionCode, TunnelRestrictionCode.bd);
    expect(request.honorRestrictions, true);
    expect(request.emissionClasses, [SupportedEmissionClass.euro6]);
    expect(
        request.roadInfo,
        unorderedEquals([
          SupportedRoadInfo.maxSpeed,
          SupportedRoadInfo.truckRoute,
          SupportedRoadInfo.toll,
          SupportedRoadInfo.tollDistance,
        ]));
    saved.mode = NavigationRouteMode.onlineOnly;
    expect(saved.request(stops, locale).roadInfo,
        unorderedEquals(SupportedRoadInfo.values));
    saved.vehicle = Vehicle.car;
    expect(saved.request(stops, locale).tunnelRestrictionCode, isNull);
  });

  test('old road information preferences drop unpublished options', () {
    final settings = NavigationSettings({
      'roadInfo': ['hazard', 'toll', 'fixedSpeedCamera', 'maxSpeed'],
    });
    expect(
        settings.toJson()['roadInfo'], unorderedEquals(['maxSpeed', 'toll']));
    for (final mode in NavigationRouteMode.values) {
      settings.mode = mode;
      expect(settings.request(stops, locale).toJson()['roadInfo'],
          unorderedEquals(['max_speed', 'toll']));
    }
  });

  test('avoidances follow the effective route mode without losing preferences',
      () {
    const onlineOnly = ['geofence_id:QA_1', 'geofence_id:QA-2'];
    const shared = [
      'left_turn',
      'right_turn',
      'toll',
      'uturn',
      'sharp_turn',
      'service_road',
      'tunnel',
      'bbox:0,0,1,1'
    ];
    final s = NavigationSettings()..avoid.addAll([...onlineOnly, ...shared]);
    List? sent() => s.request(stops, locale).toJson()['avoid'] as List?;
    for (final mode in NavigationRouteMode.values) {
      s.mode = mode;
      expect(
          sent(),
          mode == NavigationRouteMode.offlineOnly
              ? shared
              : [...onlineOnly, ...shared],
          reason: mode.name);
    }
    s.mode = NavigationRouteMode.offlineOnly;
    s.avoid.removeAll(shared);
    expect(sent(), isNull);
    s.flags['mapTiler'] = true;
    expect(sent(), onlineOnly);
    s.flags['fast'] = true;
    expect(sent(), isNull);
    s.flags['fast'] = false;
    s.flags['shortest'] = true;
    expect(sent(), isNull);
    expect(s.toJson()['avoid'], onlineOnly);
  });

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const offline = MethodChannel('nb_navigation_flutter/offline');
  const events = MethodChannel('nb_navigation_flutter/offline/events');
  const nav = MethodChannel('nb_navigation_flutter');
  const maps = MethodChannel('plugins.flutter.io/nextbillion_init');
  late _Store store;
  const native = MethodChannel('example/navigation_settings');
  final logs = <String>[];
  final requests = <Map>[];
  final responses = <Completer<Map>>[];
  final policies = <Map>[];
  final actions = <MethodCall>[];

  Future<void> mount(WidgetTester tester, {bool menu = false}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    store = _Store();
    requests.clear();
    logs.clear();
    messenger.setMockMethodCallHandler(native, (call) async {
      logs.add(call.method);
      return call.method == 'startLog' ? true : null;
    });
    responses.clear();
    policies.clear();
    actions.clear();
    messenger.setMockMethodCallHandler(events, (_) async => null);
    messenger.setMockMethodCallHandler(
        maps,
        (call) async =>
            call.method == 'nextbillion/switch_tile_server' ? true : null);
    messenger.setMockMethodCallHandler(offline, (call) async {
      if (call.method == 'configure') policies.add(call.arguments);
      return switch (call.method) {
        'getConfiguration' => {
            'routeMode': 'onlineOnly',
            'networkPolicy': 'wifiOnly'
          },
        'getCurrentOfflineDataSource' => 'tomTom',
        'listInstalledMapRegions' => [],
        'isMapDownloadSupported' => true,
        _ => null,
      };
    });
    messenger.setMockMethodCallHandler(nav, (call) async {
      if (call.method == 'route/fetchRoute') {
        requests.add(jsonDecode(call.arguments));
        final pending = Completer<Map>();
        responses.add(pending);
        return pending.future;
      }
      actions.add(call);
      return null;
    });
    addTearDown(() {
      for (final c in [nav, maps, offline, events, native]) {
        messenger.setMockMethodCallHandler(c, null);
      }
    });
    await tester.pumpWidget(MaterialApp(
        home: menu
            ? const NavigationDemo()
            : FullNavigationExample(store: store)));
    await tester.pumpAndSettle();
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    debugDefaultTargetPlatformOverride = null;
    expect(tester.takeException(), isNull);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets(
      'home keeps maps and tolls and removes the three legacy destinations',
      (tester) async {
    await mount(tester, menu: true);
    if (find.byType(TextField).evaluate().isNotEmpty) {
      await tester.enterText(find.byType(TextField), 'test-only');
      await tap(tester, find.text('Initialize and Open Examples'));
    }
    expect(find.text(FullNavigationExample.title), findsOneWidget);
    expect(find.text(OfflineMapsPage.title), findsOneWidget);
    expect(find.text('Truck Route & Tolls'), findsOneWidget);
    for (final name in [
      'Offline Downloads',
      'Offline Route Lab',
      'Offline Navigation'
    ]) {
      expect(find.text(name), findsNothing);
    }
    await finish(tester);
  });

  testWidgets(
      'offline route ignores stale responses, previews and simulates selected alternative',
      (tester) async {
    await mount(tester);
    await tap(tester, find.text('Auto'));
    await tap(tester, find.text('Offline'));
    expect(policies.last['routeMode'], 'offlineOnly');
    expect(store.saved!['mode'], 'offlineOnly');
    await tap(tester, find.text('Choose start'));
    await tester.enterText(find.byType(TextField), 'Some address');
    await tester.pumpAndSettle();
    expect(find.textContaining('Offline mode.'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    void point(int i) => tester
        .widget<NBMap>(find.byType(NBMap))
        .onMapLongClick!(const Point<double>(0, 0), stops[i].point);
    point(0);
    point(1);
    await tester.pump();
    point(2);
    await tester.pump();
    await tester.tap(find.byTooltip('Hide downloaded regions'));
    await tester.pump();
    expect(requests, hasLength(2));
    expect(requests.last['destination'], [-73, 42]);
    expect(requests.last['geometry'], 'polyline6');
    responses.first.complete({'message': 'stale'});
    await tester.pump();
    expect(find.text('stale'), findsNothing);
    responses.last.complete({
      'routeSource': 'offline',
      'routeOptions': requests.last,
      'routeResult': [
        for (final n in [1, 2])
          jsonEncode({
            'geometry': 'encoded$n',
            'legs': [],
            'distance': 1200 * n,
            'duration': 60 * n
          })
      ]
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('offline · 2 stops'), findsOneWidget);
    expect(find.text('Embedded'), findsNothing);
    await tap(tester, find.text('2 · 2 min'));
    await tap(tester, find.byTooltip('Show downloaded regions'));
    await tap(tester, find.byTooltip('Map style'));
    await tap(tester, find.text('night'));
    expect(requests, hasLength(2));
    expect(tester.widget<NBMap>(find.byType(NBMap)).styleType,
        NBMapStyleType.night);
    await tap(tester, find.text('Preview'));
    expect(jsonDecode(actions.last.arguments['route'])['geometry'], 'encoded2');
    await tap(tester, find.text('Simulate'));
    expect(actions.last.method, 'navigation/startNavigation');
    expect(
        actions.last.arguments['launcherConfig']['shouldSimulateRoute'], true);
    expect(
        jsonDecode(
            actions.last.arguments['launcherConfig']['route'])['geometry'],
        'encoded2');
    await tap(tester, find.text('Details & steps'));
    expect(find.text('Route details'), findsOneWidget);
    await finish(tester);
    expect(policies.last['routeMode'], 'onlineOnly');
  });

  testWidgets('toll summary follows the selected route and opens its locations',
      (tester) async {
    await mount(tester);
    await tap(tester, find.byTooltip('Settings'));
    await tap(tester, find.text('Route options'));
    for (final label in ['toll distance', 'toll cost', 'toll info']) {
      await tap(tester, find.text(label));
    }
    await tap(tester, find.text('Apply'));
    for (final stop in stops.take(2)) {
      tester.widget<NBMap>(find.byType(NBMap)).onMapLongClick!(
          const Point<double>(0, 0), stop.point);
    }
    await tester.pump();
    expect(requests.single['roadInfo'],
        containsAll(['toll_cost', 'toll_distance', 'toll_info']));
    responses.single.complete({
      'routeSource': 'online',
      'routeOptions': requests.single,
      'routeResult': [
        jsonEncode({
          'geometry': 'primary',
          'duration': 3000,
          'road_info': {
            'toll_distance': 31186,
            'toll_cost': {
              'minimum_toll_cost': 7.95,
              'maximum_toll_cost': 9.05,
              'currency': 'USD',
            },
            'toll_info': [
              {'name': 'North Gate', 'latitude': 40.5, 'longitude': -74.3},
              {'name': 'South Gate'},
            ],
          },
        }),
        jsonEncode({
          'geometry': 'alternative',
          'duration': 3300,
          'road_info': {'toll_distance': 0, 'toll_info': []},
        }),
        jsonEncode({'geometry': 'unknown', 'duration': 3600}),
      ]
    });
    await tester.pumpAndSettle();
    final tolls = find.textContaining('Tolls ·');
    expect(find.textContaining('7.95 – 9.05 USD'), findsOneWidget);
    expect(
        find.textContaining(requests.single['unit'] == 'imperial'
            ? '19.4 mi · 2 locations'
            : '31.2 km · 2 locations'),
        findsOneWidget);
    await tap(tester, tolls);
    expect(find.text('North Gate'), findsOneWidget);
    expect(find.text('40.5, -74.3'), findsOneWidget);
    expect(find.text('South Gate'), findsOneWidget);
    Navigator.of(tester.element(find.text('South Gate'))).pop();
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(320, 568);
    await tester.pumpAndSettle();
    await tap(tester, find.text('2 · 55 min'));
    expect(find.textContaining('0 locations'), findsOneWidget);
    expect(find.textContaining('USD'), findsNothing);
    await tap(tester, find.text('3 · 1 h 0 min'));
    expect(tolls, findsNothing);
    await tap(tester, find.text('1 · 50 min'));
    await tap(tester, find.text('Simulate'));
    expect(actions.last.method, 'navigation/startNavigation');
    await tap(tester, find.byTooltip('Clear trip'));
    expect(tolls, findsNothing);
    await finish(tester);
  });

  testWidgets(
      'settings apply to the request after importing and reversing stops',
      (tester) async {
    await mount(tester);
    await tap(tester, find.byTooltip('Settings'));
    await tap(tester, find.text('Route options'));
    await tap(tester, find.text('Honor restrictions'));
    await tap(tester, find.text('toll info'));
    await tap(tester, find.text('Apply'));
    await tap(tester, find.byTooltip('Edit stops'));
    await tap(tester, find.byTooltip('Import coordinates'));
    await tester.enterText(find.byType(TextField), '40,-74\n41,-74\n42,-73');
    await tap(tester, find.text('Replace stops'));
    await tap(tester, find.byTooltip('Curb arrival').first);
    await tap(tester, find.byTooltip('Reverse trip'));
    await tester.tap(find.text('Get directions'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(requests.single['origin'], [-73, 42]);
    expect(requests.single['honorRestrictions'], true);
    expect(requests.single['roadInfo'], contains('toll_info'));
    expect(requests.single['approaches'], ['curb', 'unrestricted']);
    responses.single.complete({'message': 'No road'});
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('compact portrait and landscape retain the selected toll route',
      (tester) async {
    await mount(tester);
    for (final stop in stops.take(2)) {
      tester.widget<NBMap>(find.byType(NBMap)).onMapLongClick!(
          const Point<double>(0, 0), stop.point);
    }
    await tester.pump();
    responses.single.complete({
      'routeSource': 'online',
      'routeOptions': requests.single,
      'routeResult': [
        for (final n in [1, 2])
          jsonEncode({
            'geometry': 'route$n',
            'duration': n * 60,
            'distance': n * 1000,
            'road_info': {
              'toll_cost': {'minimum_toll_cost': n * 3.5, 'currency': 'USD'}
            }
          })
      ]
    });
    await tester.pumpAndSettle();
    await tap(tester, find.text('2 · 2 min'));
    for (final size in [const Size(320, 568), const Size(844, 390)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.widget<ChoiceChip>(find.byType(ChoiceChip).last).selected,
          isTrue);
      expect(find.textContaining('7 USD'), findsOneWidget);
      if (size.width > size.height) {
        expect(tester.getRect(find.byType(NBMap)).left,
            greaterThan(tester.getRect(find.text('Preview')).right));
      }
      await tap(tester, find.byTooltip('Map style'));
      await tap(tester, find.text('night'));
      await tap(tester, find.text('Preview'));
      expect(jsonDecode(actions.last.arguments['route'])['geometry'], 'route2');
      await tap(tester, find.text('Simulate'));
      expect(
          jsonDecode(
              actions.last.arguments['launcherConfig']['route'])['geometry'],
          'route2');
      expect(requests, hasLength(1));
    }
    await finish(tester);
  });

  testWidgets('offline diagnostic errors redact credentials', (tester) async {
    await mount(tester);
    await tap(tester, find.byTooltip('Settings'));
    await tap(tester, find.text('Developer options'));
    messenger.setMockMethodCallHandler(offline, (call) async {
      if (call.method == 'getConfiguration') {
        return {'routeMode': 'onlineOnly', 'networkPolicy': 'wifiOnly'};
      }
      if (call.method == 'getPreviewStatus') {
        throw PlatformException(
            code: 'PREVIEW', message: 'failed key=TEST_SECRET');
      }
      return null;
    });
    await tap(tester, find.text('Offline diagnostics'));
    final text =
        tester.widget<SelectableText>(find.byType(SelectableText)).data!;
    expect(text, contains('PREVIEW'));
    expect(text, isNot(contains('TEST_SECRET')));
    await finish(tester);
  });

  testWidgets(
      'switching Orbis uses Navigation and persists the selected provider',
      (tester) async {
    await mount(tester);
    final providers = <String>[];
    messenger.setMockMethodCallHandler(offline, (call) async {
      if (call.method == 'switchOfflineDataSource') {
        providers.add((call.arguments as Map)['source'] as String);
      }
      if (call.method == 'listInstalledMapRegions') return [];
      return null;
    });
    for (final name in ['TomTom Orbis', 'TomTom']) {
      await tap(tester, find.byTooltip('Settings'));
      await tap(tester, find.text('Online & offline'));
      await tap(tester, find.byType(DropdownButton<WellKnownTileServer>));
      await tap(tester, find.text(name).last);
      await tap(tester, find.text('Apply'));
      expect(NavigationSettings(store.saved!).enabled('orbis'),
          name == 'TomTom Orbis');
    }
    expect(providers, ['tomTomOrbis', 'tomTom']);
    await finish(tester);
  });

  testWidgets('provider initialization failure reflects the actual tile server',
      (tester) async {
    await mount(tester);
    messenger.setMockMethodCallHandler(offline, (call) async {
      if (call.method == 'switchOfflineDataSource') {
        throw PlatformException(code: 'OFFLINE_DATA_NOT_READY');
      }
      if (call.method == 'getCurrentOfflineDataSource') return 'tomTomOrbis';
      return null;
    });
    await tap(tester, find.byTooltip('Settings'));
    await tap(tester, find.text('Online & offline'));
    await tap(tester, find.byType(DropdownButton<WellKnownTileServer>));
    await tap(tester, find.text('TomTom Orbis').last);
    await tap(tester, find.text('Apply'));
    await tap(tester, find.byTooltip('Settings'));
    expect(find.textContaining('· TomTom Orbis'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('an incompatible route dataset prompts a road network update',
      (tester) async {
    await mount(tester);
    for (final stop in stops.take(2)) {
      tester.widget<NBMap>(find.byType(NBMap)).onMapLongClick!(
          const Point<double>(0, 0), stop.point);
      await tester.pump();
    }
    responses.last.complete({
      'errorCode': -1003,
      'errorDetails': {'code': 'OFFLINE_DATA_VERSION_MISMATCH'},
      'routeResult': <String>[],
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('Update the road network'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('downloaded regions default on and share the saved setting',
      (tester) async {
    await mount(tester);
    final hide = find.byTooltip('Hide downloaded regions');
    final show = find.byTooltip('Show downloaded regions');
    expect(find.byIcon(Icons.map), findsOneWidget);
    final configurations = policies.length;
    await tap(tester, hide);
    expect(find.byIcon(Icons.map_outlined), findsOneWidget);
    expect(store.saved!['flags']['showRegions'], false);
    expect(policies, hasLength(configurations));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester
        .pumpWidget(MaterialApp(home: FullNavigationExample(store: store)));
    await tester.pumpAndSettle();
    expect(show, findsOneWidget);
    await tap(tester, find.byTooltip('Settings'));
    await tap(tester, find.text('Online & offline'));
    final toggle =
        find.widgetWithText(SwitchListTile, 'Show downloaded regions');
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    await tap(tester, toggle);
    await tap(tester, find.text('Apply'));
    expect(hide, findsOneWidget);
    expect(store.saved!['flags']['showRegions'], true);
    await tap(tester, find.byTooltip('Settings'));
    await tap(tester, find.text('Online & offline'));
    await tap(tester, find.byType(DropdownButton<WellKnownTileServer>));
    await tap(tester, find.text('MapTiler (online only)').last);
    await tap(tester, find.text('Apply'));
    expect(show, findsNothing);
    expect(hide, findsNothing);
    await finish(tester);
  });

  testWidgets('MapTiler explains online-only use and preserves the TomTom mode',
      (tester) async {
    await mount(tester);
    tester.view.physicalSize = const Size(320, 568);
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Settings'));
    await tap(tester, find.text('Online & offline'));
    final tileServer = find.byType(DropdownButton<WellKnownTileServer>);
    final routeMode = find.byType(DropdownButton<NavigationRouteMode>);
    await tap(tester, routeMode);
    await tap(tester, find.text('Offline').last);
    await tap(tester, tileServer);
    await tap(tester, find.text('MapTiler (online only)').last);
    expect(find.text('Online · MapTiler'), findsOneWidget);
    expect(
        find.text('MapTiler requires an internet connection.'), findsOneWidget);
    expect(find.text('Switch to TomTom to download maps and navigate offline.'),
        findsOneWidget);
    expect(routeMode, findsNothing);
    expect(find.text('Downloads'), findsNothing);
    await tap(tester, tileServer);
    await tap(tester, find.text('TomTom').last);
    expect(find.text('Offline · TomTom'), findsOneWidget);
    expect(
        find.text('MapTiler requires an internet connection.'), findsNothing);
    expect(routeMode, findsOneWidget);
    expect(find.text('Downloads'), findsOneWidget);
    await finish(tester);
  });

  testWidgets(
      'settings link to offline maps and vehicle input validates bounds',
      (tester) async {
    await mount(tester);
    await tap(tester, find.text('Options'));
    await tap(tester, find.text('Vehicle dimensions'));
    await tap(tester, find.text('Add truck'));
    await tester.enterText(find.byType(TextFormField).first, 'Truck A');
    await tester.enterText(find.byType(TextFormField).at(1), '1050');
    await tap(tester, find.text('Save'));
    expect(find.text('Enter 1 – 1000'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(1), '');
    await tap(tester, find.text('Save'));
    await tap(tester, find.text('Online & offline'));
    await tap(tester, find.text(OfflineMapsPage.title));
    expect(find.byType(OfflineMapsPage), findsOneWidget);
    expect(store.saved!['vehicle'], 'truck');
    await finish(tester);
  });

  testWidgets('API key is session-only and CSV recording stops on exit',
      (tester) async {
    await mount(tester);
    await tap(tester, find.byTooltip('Settings'));
    await tap(tester, find.text('API settings'));
    await tester.enterText(find.byType(TextFormField).first, 'session-secret');
    await tap(tester, find.text('Done'));
    await tap(tester, find.text('Developer options'));
    await tap(tester, find.text('Record navigation CSV'));
    await tap(tester, find.text('Apply'));
    expect(jsonEncode(store.saved), isNot(contains('session-secret')));
    for (final stop in stops.take(2)) {
      tester.widget<NBMap>(find.byType(NBMap)).onMapLongClick!(
          const Point<double>(0, 0), stop.point);
    }
    await tester.pump();
    expect(requests.single['baseUrl'], 'https://api.nextbillion.io');
    expect(jsonEncode(requests.single), isNot(contains('session-secret')));
    responses.single.complete({
      'routeSource': 'online',
      'routeOptions': requests.single,
      'routeResult': [
        jsonEncode({'geometry': 'encoded', 'legs': []})
      ]
    });
    await tester.pumpAndSettle();
    await tap(tester, find.text('Simulate'));
    expect(logs, ['startLog']);
    await finish(tester);
    expect(logs, ['startLog', 'stopLog']);
  });

  testWidgets(
      'custom avoidances reject malformed boxes and preserve valid entries',
      (tester) async {
    await mount(tester);
    await tap(tester, find.byTooltip('Settings'));
    await tap(tester, find.text('Route options'));
    await tap(tester, find.text('Advanced routing'));
    final field = find.byType(TextFormField).last;
    for (final value in [
      'bbox:0,0,bad,1,1',
      'bbox:0,0,1,1,',
      'bbox:0,0,NaN,1',
      'bbox:0,0,Infinity,1',
      'bbox:3,2,1,0',
      'bbox:0,0,91,1',
      'geofence_id:',
    ]) {
      await tester.enterText(field, value);
      await tap(tester, find.text('Done'));
      expect(find.text('Invalid box or geofence'), findsOneWidget,
          reason: value);
      expect(find.text(value), findsOneWidget);
    }
    const valid = 'bbox:37.76,-79.47,37.77,-79.46\ngeofence_id:QA_1';
    await tester.enterText(field, valid);
    await tap(tester, find.text('Done'));
    await tap(tester, find.text('Apply'));
    expect(store.saved!['avoid'], containsAll(valid.split('\n')));
    await finish(tester);
  });

  testWidgets('offline editing supports turns and preserves online geofences',
      (tester) async {
    await mount(tester);
    await tap(tester, find.byTooltip('Settings'));
    await tap(tester, find.text('Route options'));
    await tap(tester, find.text('left turn'));
    await tap(tester, find.text('right turn'));
    await tap(tester, find.text('Advanced routing'));
    final field = find.byType(TextFormField).last;
    await tester.enterText(field, 'bbox:0,0,1,1\ngeofence_id:QA_1');
    await tap(tester, find.text('Done'));
    await tap(tester, find.text('Apply'));
    await tap(tester, find.byTooltip('Route mode'));
    await tap(tester, find.text('Offline').last);
    await tap(tester, find.byTooltip('Settings'));
    await tap(tester, find.text('Route options'));
    expect(find.text('left turn'), findsOneWidget);
    expect(find.text('right turn'), findsOneWidget);
    expect(find.text('tunnel'), findsOneWidget);
    expect(find.textContaining('only to online routes'), findsOneWidget);
    await tap(tester, find.text('Advanced routing'));
    expect(find.text('bbox:0,0,1,1'), findsOneWidget);
    await tester.enterText(field, 'geofence_id:NEW');
    await tap(tester, find.text('Done'));
    expect(find.text('Geofence IDs require online routing'), findsOneWidget);
    await tester.enterText(field, 'bbox:1,1,2,2');
    await tap(tester, find.text('Done'));
    await tap(tester, find.text('Apply'));
    final saved = NavigationSettings(store.saved!);
    expect(saved.request(stops, locale).avoidType,
        unorderedEquals(['left_turn', 'right_turn', 'bbox:1,1,2,2']));
    saved.mode = NavigationRouteMode.onlineOnly;
    expect(
        saved.request(stops, locale).avoidType,
        unorderedEquals(
            ['left_turn', 'right_turn', 'geofence_id:QA_1', 'bbox:1,1,2,2']));
    await finish(tester);
  });

  testWidgets('mixed routing accepts turns for both providers', (tester) async {
    await mount(tester);
    await tap(tester, find.byTooltip('Settings'));
    await tap(tester, find.text('Route options'));
    await tap(tester, find.text('left turn'));
    await tap(tester, find.text('Apply'));
    void point(int i) => tester
        .widget<NBMap>(find.byType(NBMap))
        .onMapLongClick!(const Point<double>(0, 0), stops[i].point);
    point(0);
    for (final source in ['offline', 'online']) {
      point(source == 'offline' ? 1 : 2);
      await tester.pump();
      expect(requests.last['avoid'], ['left_turn']);
      responses.last.complete({
        'routeSource': source,
        'routeOptions': requests.last,
        'routeResult': [
          jsonEncode({'geometry': 'encoded', 'legs': []})
        ]
      });
      await tester.pumpAndSettle();
      expect(find.textContaining('Offline routes ignore'), findsNothing);
    }
    await finish(tester);
  });

  testWidgets('canceling settings preserves the current request preferences',
      (tester) async {
    await mount(tester);
    await tap(tester, find.byTooltip('Settings'));
    await tap(tester, find.text('Route options'));
    await tap(tester, find.text('Fast API'));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(store.saved, isNull);
    await tap(tester, find.byTooltip('Settings'));
    expect(find.text('Flexible · Fastest'), findsOneWidget);
    await finish(tester);
  });

  test('speedometer preference defaults to circle and survives hiding', () {
    final routes = [DirectionsRoute(legs: [])];
    for (final saved in [
      {},
      {'speedometerStyle': 'future'}
    ]) {
      final config = NavigationSettings(saved).launch(routes, 0);
      expect(config.toJson()['speedometerStyle'], 'circle');
      expect(config.showSpeedometer, isTrue);
    }
    final settings = NavigationSettings()
      ..speedometerStyle = SpeedometerStyle.square;
    settings.flags['speedometer'] = false;
    final restored = NavigationSettings(settings.toJson());
    final config = restored.launch(routes, 0);
    expect(config.showSpeedometer, isFalse);
    expect(config.toJson()['speedometerStyle'], 'square');
    restored.flags['speedometer'] = true;
    expect(
        restored.launch(routes, 0).speedometerStyle, SpeedometerStyle.square);
  });

  testWidgets('Start opens native full-screen GPS guidance for an online route',
      (tester) async {
    await mount(tester);
    const permissions =
        MethodChannel('nb_navigation_flutter_example/permissions');
    messenger.setMockMethodCallHandler(permissions, (call) async => true);
    addTearDown(() => messenger.setMockMethodCallHandler(permissions, null));
    await tap(tester, find.text('Auto'));
    await tap(tester, find.text('Online'));
    await tap(tester, find.byTooltip('Settings'));
    await tap(tester, find.text('Navigation view style'));
    await tap(tester, find.text('Simulate navigation'));
    await tap(tester, find.text('Circle'));
    await tap(tester, find.text('Square').last);
    await tap(tester, find.text('Speedometer'));
    expect(find.text('Speedometer style'), findsNothing);
    await tap(tester, find.text('Speedometer'));
    expect(find.text('Square'), findsOneWidget);
    await tap(tester, find.text('Apply'));
    expect(store.saved!['speedometerStyle'], 'square');
    for (final stop in stops.take(2)) {
      tester.widget<NBMap>(find.byType(NBMap)).onMapLongClick!(
          const Point<double>(0, 0), stop.point);
    }
    await tester.pump();
    responses.single.complete({
      'routeSource': 'online',
      'routeOptions': requests.single,
      'routeResult': [
        jsonEncode({'geometry': 'encoded', 'legs': []})
      ]
    });
    await tester.pumpAndSettle();
    expect(find.text('Embedded'), findsNothing);
    await tap(tester, find.text('Start'));
    expect(actions.last.method, 'navigation/startNavigation');
    expect(
        actions.last.arguments['launcherConfig']['shouldSimulateRoute'], false);
    expect(
        actions.last.arguments['launcherConfig']['speedometerStyle'], 'square');
    expect(actions.last.arguments['launcherConfig']['showSpeedometer'], true);
    expect(find.byType(NBNavigationView), findsNothing);
    await finish(tester);
  });

  testWidgets(
      'Android simulation waits for location permission, but planning does not',
      (tester) async {
    await mount(tester);
    const permissions =
        MethodChannel('nb_navigation_flutter_example/permissions');
    var allowed = false;
    var checks = 0;
    messenger.setMockMethodCallHandler(permissions, (call) async {
      expect(call.method, 'requestLocationPermission');
      checks++;
      return allowed;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(permissions, null));
    for (final stop in stops.take(2)) {
      tester.widget<NBMap>(find.byType(NBMap)).onMapLongClick!(
          const Point<double>(0, 0), stop.point);
    }
    await tester.pump();
    responses.single.complete({
      'routeSource': 'online',
      'routeOptions': requests.single,
      'routeResult': [
        jsonEncode({'geometry': 'encoded', 'legs': []})
      ]
    });
    await tester.pumpAndSettle();
    expect(checks, 0);
    Future<void> launch() async {
      // Keep the test map on its desktop stub while dispatching an Android action.
      final button = tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Simulate'));
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        button.onPressed!();
      } finally {
        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      }
      await tester.pumpAndSettle();
    }

    await launch();
    expect(checks, 1);
    expect(actions.where((call) => call.method == 'navigation/startNavigation'),
        isEmpty);
    expect(find.text('Allow location access to start navigation.'),
        findsOneWidget);
    allowed = true;
    await launch();
    expect(checks, 2);
    expect(actions.last.method, 'navigation/startNavigation');
    expect(
        actions.last.arguments['launcherConfig']['shouldSimulateRoute'], true);
    await finish(tester);
  });
}
