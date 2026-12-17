import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';
import 'package:nb_navigation_flutter_example/offline_navigation.dart';
import 'package:nb_navigation_flutter_example/offline_test_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final requests = <Completer<Map<String, dynamic>>>[];
  final downloads = <int>[];

  Future<void> mount(WidgetTester tester) async {
    requests.clear();
    downloads.clear();
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const offline = MethodChannel('nb_navigation_flutter/offline');
    const events = MethodChannel('nb_navigation_flutter/offline/events');
    const navigation = MethodChannel('nb_navigation_flutter');
    messenger.setMockMethodCallHandler(events, (_) async => null);
    messenger.setMockMethodCallHandler(offline, (call) async {
      if (call.method == 'downloadRegion') {
        downloads.add((call.arguments as Map)['regionId'] as int);
      }
      return switch (call.method) {
        'getConfiguration' => {
            'routeMode': 'onlineOnly',
            'networkPolicy': 'wifiOnly'
          },
        'isMapDownloadSupported' => true,
        'fetchRegions' => {
            'regions': [
              for (final id in [101, 202])
                {
                  'regionId': id,
                  'country': 'United States',
                  'adminL1': id == 101 ? 'Oregon' : 'Texas',
                  'adminL2': 'Washington',
                  'name': 'Washington',
                },
            ],
          },
        'downloadRegion' => {
            'regionId': (call.arguments as Map)['regionId'],
            'routing': {'state': 'accepted'},
            'mapTiles': {'state': 'accepted'},
          },
        'listInstalledMapRegions' => [],
        'getPreviewStatus' => {'stylesReady': false},
        _ => null,
      };
    });
    messenger.setMockMethodCallHandler(navigation, (call) async {
      final pending = Completer<Map<String, dynamic>>();
      requests.add(pending);
      return pending.future;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(offline, null);
      messenger.setMockMethodCallHandler(events, null);
      messenger.setMockMethodCallHandler(navigation, null);
    });
    await tester.pumpWidget(
        MaterialApp(home: OfflineNavigationExample(store: _MemoryStore())));
    await tester.pumpAndSettle();
  }

  testWidgets('search by ID opens the right path and downloads only its leaf',
      (tester) async {
    await mount(tester);
    await tester.tap(find.text('Load available regions'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '202');
    await tester.pumpAndSettle();
    expect(find.text('Texas'), findsOneWidget);
    expect(find.text('Oregon'), findsNothing);
    expect(find.text('Washington'), findsOneWidget);
    final menu = find.byType(PopupMenuButton<String>);
    await tester.ensureVisible(menu);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('download'));
    await tester.pumpAndSettle();
    expect(downloads, [202]);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('changing points discards old responses while a new request runs',
      (tester) async {
    await mount(tester);
    void select(LatLng point) => tester
        .widget<NBMap>(find.byType(NBMap))
        .onMapClick!(const Point<double>(0, 0), point);
    select(const LatLng(35.22, -80.84));
    select(const LatLng(35.23, -80.83));
    await tester.pump();
    await tester.tap(find.text('Calculate route'));
    await tester.pump();
    expect(requests, hasLength(1));
    select(const LatLng(35.24, -80.82));
    select(const LatLng(35.25, -80.81));
    await tester.pump();
    await tester.tap(find.text('Calculate route'));
    await tester.pump();
    expect(requests, hasLength(2));
    requests.first.complete({'routeResult': [], 'message': 'Obsolete failure'});
    await tester.pump();
    expect(find.text('Calculating…'), findsOneWidget);
    expect(find.text('Obsolete failure'), findsNothing);
    requests.last.complete({
      'routeSource': 'offline',
      'routeResult': [
        jsonEncode({
          'geometry': 'encoded',
          'legs': [],
          'routeOptions': {
            'origin': [-80.82, 35.24],
            'destination': [-80.81, 35.25]
          },
        })
      ],
    });
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<OutlinedButton>(
                find.widgetWithText(OutlinedButton, 'Navigate'))
            .onPressed,
        isNotNull);
    expect(find.textContaining('Route source: offline'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    debugDefaultTargetPlatformOverride = null;
  });
}

class _MemoryStore extends OfflineTestStore {
  @override
  Future<Map<String, dynamic>?> read(String name) async => null;
}
