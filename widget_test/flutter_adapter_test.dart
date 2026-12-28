import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

class _TestNavigationView extends MethodChannelNavigationView {
  late OnPlatformViewCreatedCallback create;

  @override
  Widget buildView(Map<String, dynamic> creationParams,
      OnPlatformViewCreatedCallback onPlatformViewCreated) {
    create = onPlatformViewCreated;
    return const SizedBox();
  }

  @override
  Stream<NavigationProgress?>? navProgressListener;

  @override
  Future<void> stopNavigation() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const codec = StandardMethodCodec();
  final original = NBNavigationViewPlatform.createInstance;
  late _TestNavigationView view;
  const channel = 'flutter_nb_navigation/121';
  setUp(() {
    view = _TestNavigationView();
    NBNavigationViewPlatform.createInstance = () => view;
  });
  tearDown(() {
    NBNavigationViewPlatform.createInstance = original;
    view.dispose();
  });
  Future<void> send(String name, dynamic args) async {
    ByteData? response;
    await messenger.handlePlatformMessage(
        channel, codec.encodeMethodCall(MethodCall(name, args)), (reply) {
      response = reply;
    });
    if (response != null) codec.decodeEnvelope(response!);
  }

  final params = {
    'origin': [-77.1, 38.8],
    'destination': [-77.2, 38.9],
    'mode': 'truck',
    'option': 'flexible',
    'fuelType': 'diesel',
    'emissionClasses': ['euro6'],
    'tunnelRestrictionCode': 'B|D',
    'honorRestrictions': true,
    'roadInfo': ['toll', 'hazard', 'fixed_speed_camera'],
    'avoid': ['left_turn', 'right_turn'],
    'approaches': ['curb']
  };
  final route = {
    'routeOptions': params,
    'legs': [],
    'geometry_precision': 6,
    'road_info': {
      'toll': [
        {'offset': 2, 'length': 3, 'value': 'hgv'}
      ],
      'hazard': [
        {'offset': 3, 'latitude': 1, 'longitude': 2.5, 'value': 'curve'}
      ],
      'fixed_speed_camera': []
    },
    'restriction_violations': [
      {'type': 'height', 'limit': 3.9, 'vehicle_value': 4.2}
    ]
  };
  for (final string in [true, false]) {
    test('reroute event to cache and relaunch string=$string', () async {
      await view.initPlatform(121);
      DirectionsRoute? result;
      view.setOnRerouteAlongCallback((r) => result = r);
      await send('onRerouteAlong', string ? jsonEncode(route) : route);
      final cfg =
          NavigationLauncherConfig(route: result!, routes: [result!]).toJson();
      final cached = DirectionsRoute.fromJson(
          jsonDecode(cfg['route'] as String) as Map<String, dynamic>);
      final p = cached.routeOptions!;
      expect(p.fuelType, SupportedFuelType.diesel);
      expect(p.tunnelRestrictionCode, TunnelRestrictionCode.bd);
      expect(p.honorRestrictions, true);
      expect(p.emissionClasses, [SupportedEmissionClass.euro6]);
      expect(p.avoidType, ['left_turn', 'right_turn']);
      expect(p.approaches, [SupportedApproaches.curb]);
      expect(cached.hazards!.single.value, 'curve');
      expect(cached.fixedSpeedCameras, isEmpty);
      expect(cached.toll!.segments!.single.length, 3);
      expect(cached.restrictionViolations!.single.vehicleValue, 4.2);
      expect(cached.effectiveGeometryPrecision, 6);
    });
  }
  test('native location and failure events arrive once', () async {
    await view.initPlatform(121);
    final log = <String>[];
    view.setOnRerouteFromLocationCallback(
        (l) => log.add('${l?.latitude},${l?.longitude}'));
    view.setOnRerouteFailureCallback((s) => log.add(s!));
    await send('willRerouteFromLocation', {
      'location': {'latitude': 38.8, 'longitude': -77.1}
    });
    await send('onRerouteFailure', 'no route');
    expect(log, ['38.8,-77.1', 'no route']);
  });
  test('null Android deviation coordinates do not crash', () async {
    await view.initPlatform(121);
    final data = <LatLng?>[];
    view.setOnRerouteFromLocationCallback(data.add);
    await send('willRerouteFromLocation', {
      'location': {'latitude': null, 'longitude': null}
    });
    expect(data, [null]);
  });
  test('null Android arrival coordinates retain waypoint index', () async {
    await view.initPlatform(121);
    Waypoint? point;
    view.setOnArriveAtWaypointCallback((v) => point = v);
    await send('onArriveAtWaypoint', {
      'location': {'latitude': null, 'longitude': null},
      'arrivedWaypointIndex': 1
    });
    expect(point?.arrivedWaypointIndex, 1);
    expect(point?.arrivedWaypointLocation, isNull);
  });
  test('missing one coordinate preserves the event without inventing a point',
      () async {
    await view.initPlatform(121);
    final locations = <LatLng?>[];
    view.setOnRerouteFromLocationCallback(locations.add);
    await send('willRerouteFromLocation', {
      'location': {'latitude': 42}
    });
    await send('willRerouteFromLocation', {
      'location': {'latitude': 42, 'longitude': -7.25}
    });
    expect(locations, [null, const LatLng(42, -7.25)]);
  });
  test('numeric zero coordinates retain waypoint index', () async {
    await view.initPlatform(121);
    Waypoint? point;
    view.setOnArriveAtWaypointCallback((v) => point = v);
    await send('onArriveAtWaypoint', {
      'location': {'latitude': 0, 'longitude': 0},
      'arrivedWaypointIndex': 1
    });
    expect(point?.arrivedWaypointIndex, 1);
    expect(point?.arrivedWaypointLocation?.latitude, 0.0);
    expect(point?.arrivedWaypointLocation?.longitude, 0.0);
  });
  testWidgets(
      'initial widget listeners receive all three reroute notifications once',
      (tester) async {
    final log = <String>[];
    await tester.pumpWidget(MaterialApp(
        home: NBNavigationView(
            navigationOptions: null,
            onRerouteFromLocation: (value) =>
                log.add('from ${value?.latitude}'),
            onRerouteAlongCallback: (value) =>
                log.add('along ${value?.routeOptions?.fuelType}'),
            onRerouteFailureCallback: (value) => log.add('failure $value'))));
    view.create(121);
    await tester.pump();
    await send('willRerouteFromLocation', {
      'location': {'latitude': 38.8, 'longitude': -77.1}
    });
    await send('onRerouteAlong', jsonEncode(route));
    await send('onRerouteFailure', 'no route');
    expect(log,
        ['from 38.8', 'along SupportedFuelType.diesel', 'failure no route']);
  });
  testWidgets('removed ready listener tolerates a delayed event',
      (tester) async {
    final log = <String>[];
    Widget tree(bool enabled) => MaterialApp(
        home: NBNavigationView(
            navigationOptions: null,
            onNavigationViewReady: enabled ? (v) => log.add('ready') : null));
    await tester.pumpWidget(tree(true));
    view.create(121);
    await tester.pump();
    await tester.pumpWidget(tree(false));
    await tester.pump();
    await send('onNavigationReady', null);
    expect(log, isEmpty);
  });
  testWidgets('removed deviation listener is detached after rebuild',
      (tester) async {
    final log = <String>[];
    Widget tree(bool enabled) => MaterialApp(
        home: NBNavigationView(
            navigationOptions: null,
            onRerouteFromLocation: enabled ? (v) => log.add('from') : null));
    await tester.pumpWidget(tree(true));
    view.create(121);
    await tester.pump();
    await tester.pumpWidget(tree(false));
    await tester.pump();
    await send('willRerouteFromLocation', {
      'location': {'latitude': 38.8, 'longitude': -77.1}
    });
    expect(log, isEmpty);
  });
  testWidgets('listener replaced on widget rebuild', (tester) async {
    final log = <String>[];
    Widget tree(String tag) => MaterialApp(
        home: NBNavigationView(
            navigationOptions: null,
            onRerouteFailureCallback: (v) => log.add(tag)));
    await tester.pumpWidget(tree('old'));
    view.create(121);
    await tester.pump();
    await send('onRerouteFailure', 'reason');
    await tester.pumpWidget(tree('new'));
    await tester.pump();
    await send('onRerouteFailure', 'reason');
    expect(log, ['old', 'new']);
  });
  testWidgets('null to non-null listener after rebuild', (tester) async {
    final log = <String>[];
    Widget tree(bool enabled) => MaterialApp(
        home: NBNavigationView(
            navigationOptions: null,
            onRerouteAlongCallback:
                enabled ? (v) => log.add('received') : null));
    await tester.pumpWidget(tree(false));
    view.create(121);
    await tester.pump();
    await tester.pumpWidget(tree(true));
    await tester.pump();
    await send('onRerouteAlong', jsonEncode(route));
    expect(log, ['received']);
  });
  testWidgets('progress, error, arrival and cancellation use the latest widget',
      (tester) async {
    final progress = StreamController<NavigationProgress?>(sync: true);
    view.navProgressListener = progress.stream;
    final log = <String>[];
    Widget tree(String tag) => MaterialApp(
        home: NBNavigationView(
            navigationOptions: null,
            onProgressChange: (_) => log.add('progress $tag'),
            onNavigationError: (_) => log.add('error $tag'),
            onArriveAtWaypoint: (_) => log.add('arrival $tag'),
            onNavigationCancelling: () => log.add('cancel $tag')));
    await tester.pumpWidget(tree('old'));
    view.create(121);
    await tester.pump();
    progress.add(null);
    await tester.pumpWidget(tree('new'));
    progress.add(null);
    progress.addError(StateError('test stream error'));
    await send('onArriveAtWaypoint', {'arrivedWaypointIndex': 2});
    await send('onNavigationCancelling', null);
    expect(log, [
      'progress old',
      'progress new',
      'error new',
      'arrival new',
      'cancel new',
    ]);
    await tester.pumpWidget(const SizedBox());
    expect(progress.hasListener, isFalse);
    unawaited(progress.close());
    await tester.pump();
  });
  testWidgets('removed view receives no late events', (tester) async {
    final log = <String>[];
    await tester.pumpWidget(MaterialApp(
        home: NBNavigationView(
            navigationOptions: null,
            onRerouteFromLocation: (v) => log.add('late'))));
    view.create(121);
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await send('willRerouteFromLocation', {
      'location': {'latitude': 1.2, 'longitude': 2.3}
    });
    expect(log, isEmpty);
  });
  test('clearing turn avoidances after cache restore must not inject ferries',
      () {
    final restored = RouteRequestParams.fromJson(params);
    restored.avoidType = [];
    expect(restored.toJson()['avoid'], anyOf(isNull, isEmpty));
  });
  test('clearing mixed cached avoidances also clears the legacy items', () {
    final restored = RouteRequestParams.fromJson({
      ...params,
      'avoid': ['toll', 'left_turn', 'right_turn'],
    });
    expect(restored.toJson()['avoid'], ['toll', 'left_turn', 'right_turn']);
    restored.avoidType!.clear();
    expect(restored.toJson()['avoid'], isEmpty);
  });
  test('unsetting cached avoidances does not restore the legacy list', () {
    final restored = RouteRequestParams.fromJson({
      ...params,
      'avoid': ['toll', 'right_turn'],
    });
    restored.avoidType = null;
    expect(restored.toJson()['avoid'], isNull);
    expect(RouteRequestParams.fromJson(restored.toJson()).toJson()['avoid'],
        isNull);
  });
}
