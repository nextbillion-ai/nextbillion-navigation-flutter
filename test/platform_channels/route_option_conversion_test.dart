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
