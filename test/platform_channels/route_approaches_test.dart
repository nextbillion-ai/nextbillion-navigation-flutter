import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final channel = NBNavigationMethodChannelsFactory.nbNavigationChannel;
  final sent = <Map<String, dynamic>>[];
  const curb = SupportedApproaches.curb;
  const either = SupportedApproaches.unrestricted;
  const stops = [LatLng(38.82, -77.12), LatLng(38.84, -77.14)];
  RouteRequestParams request() => RouteRequestParams(
        origin: const LatLng(38.8, -77.1),
        destination: const LatLng(38.9, -77.2),
        waypoints: stops,
      );

  setUp(() {
    sent.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      final options =
          jsonDecode(call.arguments as String) as Map<String, dynamic>;
      sent.add(options);
      return {
        'routeOptions': options,
        'routeResult': [
          jsonEncode({'legs': []})
        ],
      };
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('multiple waypoints do not require approaches', () async {
    await NBNavigation.fetchRoute(request());
    await NBNavigation.fetchRoute(request()..approaches = []);
    expect(sent.map((options) => options['approaches']), [null, []]);
  });

  test('a direct trip sends only the destination approach', () async {
    await NBNavigation.fetchRoute(request()
      ..waypoints = null
      ..approaches = [curb]);
    expect(sent.single['approaches'], ['curb']);
  });

  test('skipped arrivals keep their positions through dispatch and caching',
      () async {
    for (final skipped in [null, '']) {
      final params = RouteRequestParams.fromJson({
        ...request().toJson(),
        'approaches': ['curb', skipped, 'curb'],
      });
      final response = await NBNavigation.fetchRoute(params);
      expect(sent.last['approaches'], ['curb', 'unrestricted', 'curb']);
      final restored = DirectionsRoute.fromJson(
          jsonDecode(jsonEncode(response.directionsRoutes.single))
              as Map<String, dynamic>);
      expect(restored.routeOptions!.approaches, [curb, either, curb]);
    }
  });

  test('malformed entries fail without moving the following curb', () {
    for (final invalid in ['invalid', false, 3]) {
      expect(
          () => RouteRequestParams.fromJson({
                ...request().toJson(),
                'approaches': ['curb', invalid, 'curb'],
              }),
          throwsA(isA<FormatException>()
              .having((e) => e.message, 'message', contains('approaches[1]'))));
    }
    expect(
        () => RouteRequestParams.fromJson(
            {...request().toJson(), 'approaches': 'curb'}),
        throwsFormatException);
  });

  test('dispatch checks the current stop count before calling native code',
      () async {
    final params = request()..approaches = [either, curb];
    await expectLater(NBNavigation.fetchRoute(params), throwsArgumentError);
    params.approaches = [either, either, either, either, curb];
    await expectLater(NBNavigation.fetchRoute(params), throwsArgumentError);
    expect(sent, isEmpty);
    params
      ..waypoints = [stops.first]
      ..approaches = [either, curb];
    await NBNavigation.fetchRoute(params);
    expect(sent.single['approaches'], ['unrestricted', 'curb']);
  });

  test('legacy origin-inclusive lists remain readable on all platforms',
      () async {
    final params = RouteRequestParams.fromJson({
      ...request().toJson(),
      'approaches': ['unrestricted', 'curb', 'unrestricted', 'curb'],
    });
    expect(params.approaches, [either, curb, either, curb]);
    if (Platform.isAndroid) {
      await NBNavigation.fetchRoute(params);
      expect(sent.single['approaches'], params.toJson()['approaches']);
    } else {
      await expectLater(NBNavigation.fetchRoute(params), throwsArgumentError);
      expect(sent, isEmpty);
    }
  });
}
