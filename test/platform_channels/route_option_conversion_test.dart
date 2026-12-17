import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('review/route-options');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final navigation = NBNavigationMethodChannel()..setMethodChannel(channel);
  Map<String, dynamic> options() => {
        'origin': [-77.1, 38.8],
        'destination': [-77.2, 38.9],
      };
  RouteRequestParams request() => RouteRequestParams(
        origin: const LatLng(38.8, -77.1),
        destination: const LatLng(38.9, -77.2),
        option: SupportedOption.fast,
      );
  Map<String, dynamic> response(Map<String, dynamic> metadata,
          {bool root = false}) =>
      {
        'routeResult': [
          jsonEncode({'routeOptions': metadata, 'legs': []})
        ],
        if (root) 'routeOptions': metadata,
      };
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('iOS route format overrides the shared request for each alternative',
      () async {
    final params = request()..geometry = SupportedGeometry.polyline;
    messenger.setMockMethodCallHandler(
        channel,
        (_) async => {
              'routeSource': 'offline',
              'routeOptions': params.toJson(),
              'routeResult': [
                jsonEncode({
                  'routeOptions': {'geometry': 'polyline6'},
                  'geometry': '_izlhA~rlgdF_{geC~ywl@',
                  'legs': [],
                }),
                jsonEncode({'geometry': '_p~iF~ps|U_ulLnnqC', 'legs': []}),
              ],
            });
    final routes = (await navigation.fetchRoute(params)).directionsRoutes;
    expect(routes.first.routeOptions!.geometry, SupportedGeometry.polyline6);
    expect(routes.first.routeOptions!.option, SupportedOption.fast);
    expect(routes.last.routeOptions!.geometry, SupportedGeometry.polyline);
    expect(params.geometry, SupportedGeometry.polyline);
    for (final route in routes) {
      final restored = DirectionsRoute.fromJson(route.toJson());
      final points =
          decode(restored.geometry!, restored.effectiveGeometryPrecision);
      expect(points.first.latitude, closeTo(38.5, 1e-6));
      expect(points.last.longitude, closeTo(-120.95, 1e-6));
    }
  });

  test('Android offline precision survives cache and launcher serialization',
      () async {
    final params = request()..geometry = SupportedGeometry.polyline;
    messenger.setMockMethodCallHandler(
        channel,
        (_) async => {
              'routeSource': 'offline',
              'routeResult': [
                jsonEncode({
                  'routeOptions': params.toJson(),
                  'geometry_precision': 6,
                  'geometry': '_izlhA~rlgdF_{geC~ywl@',
                  'legs': [],
                }),
              ],
            });
    final route = (await navigation.fetchRoute(params)).directionsRoutes.single;
    final restored = DirectionsRoute.fromJson(
        jsonDecode(jsonEncode(route)) as Map<String, dynamic>);
    expect(restored.routeOptions!.geometry, SupportedGeometry.polyline);
    expect(restored.geometryPrecision, 6);
    expect(restored.effectiveGeometryPrecision, 6);
    final config =
        NavigationLauncherConfig(route: restored, routes: [restored]);
    final launch = config.toJson();
    for (final item in [launch['route'], ...launch['routes'] as List]) {
      expect((jsonDecode(item as String) as Map)['geometry_precision'], 6);
    }
  });

  for (final root in [true, false]) {
    for (final value in ['fast', 'none', null]) {
      test('fast provider survives native option $value at root=$root',
          () async {
        messenger.setMockMethodCallHandler(
            channel,
            (_) async => response(
                {...options(), if (value != null) 'option': value},
                root: root));
        final route =
            (await navigation.fetchRoute(request())).directionsRoutes.single;
        expect(route.routeOptions!.option, SupportedOption.fast);
        expect((route.toJson()['routeOptions'] as Map)['option'], 'fast');
      });
    }
  }
  test('an explicit native flexible option remains authoritative', () async {
    messenger.setMockMethodCallHandler(
        channel, (_) async => response({...options(), 'option': 'flexible'}));
    final route =
        (await navigation.fetchRoute(request())).directionsRoutes.single;
    expect(route.routeOptions!.option, SupportedOption.flexible);
  });
  test(
      'pending requests use an option snapshot instead of mutable caller state',
      () async {
    final pending = Completer<Map<String, dynamic>>();
    messenger.setMockMethodCallHandler(channel, (_) => pending.future);
    final params = request();
    final result = navigation.fetchRoute(params);
    params.option = SupportedOption.flexible;
    pending.complete(response(options()));
    expect((await result).directionsRoutes.single.routeOptions!.option,
        SupportedOption.fast);
  });
}
