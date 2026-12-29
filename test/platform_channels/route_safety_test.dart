import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('route.safety');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final nav = NBNavigationMethodChannel()..setMethodChannel(channel);
  final params = RouteRequestParams(
      origin: const LatLng(38, -77), destination: const LatLng(39, -77));
  Map<String, dynamic> route([Map<String, dynamic> attributes = const {}]) => {
        'routeOptions': {...params.toJson(), 'mode': 'truck', ...attributes},
        'geometry': '????',
        'distance': 5,
        'duration': 10,
        'legs': []
      };
  Future<DirectionsRouteResponse> fetch(Object? payload) {
    messenger.setMockMethodCallHandler(channel, (_) async => payload);
    return nav.fetchRoute(params);
  }

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('native error codes accept integral doubles', () async {
    final result =
        await fetch({'errorCode': 422.0, 'message': 'Invalid request'});
    expect(result.errorCode, 422);
    expect(result.message, 'Invalid request');
  });
  test('malformed envelopes produce a safe error response', () async {
    for (final payload in [
      'not JSON',
      '[]',
      {'errorCode': 422.3},
      {'errorDetails': []},
      {'message': 255},
      {'routeResult': {}},
      {'routeOptions': []}
    ]) {
      final result = await fetch(payload);
      expect(result.errorDetails?['code'], 'INVALID_RESPONSE');
      expect(result.directionsRoutes, isEmpty);
    }
  });
  final truck = route({
    'truckWeight': 3500.0,
    'truckSize': [380.0, 250.0, '1000.0'],
    'truckAxleCount': '3.0'
  });
  test('valid truck numbers survive fetch and reroute', () async {
    final response = await fetch({
      'routeResult': [jsonEncode(truck), jsonEncode(route())]
    });
    expect(response.skippedRouteIndices, isEmpty);
    expect(response.directionsRoutes, hasLength(2));
    final options = response.directionsRoutes.first.routeOptions!;
    expect(options.truckSize, [380, 250, 1000]);
    expect(options.truckWeight, 3500);
    expect(options.truckAxleCount, 3);
    final view = MethodChannelNavigationView();
    final weights = <int?>[];
    view.setOnRerouteAlongCallback(
        (r) => weights.add(r?.routeOptions?.truckWeight));
    view.setOnRerouteFailureCallback((_) => fail('unexpected reroute failure'));
    for (final data in [truck, jsonEncode(truck), null]) {
      await view.handleMethodCall(MethodCall('onRerouteAlong', data));
    }
    expect(weights, [3500, 3500, null]);
  });

  test('invalid truck values are never truncated or silently zeroed', () {
    for (final value in [
      {'truckWeight': 3500.5},
      {'truckWeight': double.infinity},
      {'truckWeight': -1},
      {'truckWeight': 100001},
      {'truckAxleCount': 1},
      {
        'truckSize': [380, 250]
      },
      for (final bad in [0, -1, 1001, 'oops', 380.5])
        {
          'truckSize': [bad, 250, 1000]
        }
    ]) {
      expect(
          () => DirectionsRoute.fromJson(route(value)), throwsFormatException);
    }
  });

  test('bad routes are isolated and each bad reroute reports one failure',
      () async {
    final bad = route({'truckWeight': 3.5});
    final response = await fetch({
      'routeResult': [jsonEncode(bad), jsonEncode(truck)]
    });
    expect(response.skippedRouteIndices, [0]);
    expect(response.directionsRoutes.single.routeOptions?.truckWeight, 3500);
    final view = MethodChannelNavigationView();
    final failures = <String?>[];
    view.setOnRerouteAlongCallback((_) => fail('unexpected success'));
    view.setOnRerouteFailureCallback(failures.add);
    for (final data in [bad, jsonEncode(bad), '[', [], {}]) {
      await view.handleMethodCall(MethodCall('onRerouteAlong', data));
    }
    expect(failures, List.filled(5, 'Invalid reroute response'));
    view.setOnRerouteAlongCallback((_) {
      throw const FormatException('from app');
    });
    await expectLater(
        view.handleMethodCall(MethodCall('onRerouteAlong', truck)),
        throwsFormatException);
    expect(failures, hasLength(5));
  });

  test('unreadable restriction records stay incomplete after serialization',
      () {
    for (final invalid in [
      {'type': 'weight'},
      [null],
      [
        {'type': 'height', 'limit': {}}
      ],
      [
        {'type': 'height', 'offset': 0.9}
      ],
      [
        {
          'type': 'height',
          'names': ['bridge', false]
        }
      ],
      [
        {'type': 2}
      ]
    ]) {
      final r = DirectionsRoute.fromJson(
          {...route(), 'restriction_violations': invalid});
      expect(r.hasIncompleteRestrictions, isTrue);
      expect(DirectionsRoute.fromJson(r.toJson()).hasIncompleteRestrictions,
          isTrue);
    }
    expect(
        DirectionsRoute.fromJson(route()).hasIncompleteRestrictions, isFalse);
  });
}
