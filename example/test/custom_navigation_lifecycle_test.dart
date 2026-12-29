import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';
import 'package:nb_navigation_flutter_example/custom_view_on_navigation_view.dart';

void main() {
  for (final action in ['dispose', 'clear', 'new request']) {
    testWidgets('pending fetch cannot change custom navigation after $action',
        (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final requests = <Completer<Map<String, dynamic>>>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel("nb_navigation_flutter");
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'route/fetchRoute') {
          final response = Completer<Map<String, dynamic>>();
          requests.add(response);
          return response.future;
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester
          .pumpWidget(const MaterialApp(home: CustomViewOnNavigationView()));
      final m = tester.widget<NBMap>(find.byType(NBMap));
      m.onUserLocationUpdated!(UserLocation(
          position: const LatLng(38, -77),
          altitude: 1,
          bearing: 1,
          speed: 1,
          horizontalAccuracy: 1,
          verticalAccuracy: 1,
          timestamp: DateTime.now(),
          heading: null));
      m.onMapLongClick!(const Point<double>(0, 0), const LatLng(39, -77));
      await tester.pump();
      expect(requests, hasLength(1));
      final state = tester.state<CustomViewOnNavigationViewState>(
          find.byType(CustomViewOnNavigationView));
      Map<String, dynamic> result(int distance) => {
            'routeResult': [
              jsonEncode({
                'routeOptions': {
                  'origin': [-77, 38],
                  'destination': [-77, 39]
                },
                'legs': [],
                'distance': distance,
                'duration': 10
              })
            ]
          };
      if (action == 'dispose') {
        await tester.pumpWidget(const SizedBox.shrink());
      } else if (action == 'clear') {
        await tester.tap(find.text('Clear Routes'));
      } else {
        m.onMapLongClick!(const Point<double>(0, 0), const LatLng(40, -77));
        await tester.pump();
        expect(requests, hasLength(2));
        requests.last.complete(result(20));
        await tester.pumpAndSettle();
        expect(state.routes.single.distance, 20);
      }
      requests.first.complete(result(10));
      await tester.pumpAndSettle();
      if (action == 'new request') {
        expect(state.routes.single.distance, 20);
      } else {
        expect(state.routes, isEmpty);
      }
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
