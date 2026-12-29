import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';
import 'package:nb_navigation_flutter_example/truck_route_tolls.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('nb_navigation_flutter');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Map<String, dynamic> request;
  late Map<String, dynamic> response;

  testWidgets('road information distinguishes absent and empty toll fields',
      (tester) async {
    final route = DirectionsRoute(legs: [], roadInfo: {
      'toll_info': [],
      'toll': [
        {'offset': 2, 'length': 4, 'value': 'hgv'}
      ],
    });
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: RouteRoadInfo(route: route, number: 1, fields: const {
      SupportedRoadInfo.toll,
      SupportedRoadInfo.tollInfo,
      SupportedRoadInfo.tollCost,
    })))));
    expect(find.text('No entries'), findsOneWidget);
    expect(find.text('Not returned'), findsOneWidget);
    await tester.tap(find.textContaining('Toll segments'));
    await tester.pumpAndSettle();
    expect(find.text('hgv'), findsOneWidget);
  });

  testWidgets('partial fees and segments are not displayed as missing or free',
      (tester) async {
    final route = DirectionsRoute(legs: [], roadInfo: {
      'toll_distance': 0,
      'toll_cost': {'maximum_toll_cost': 6.15, 'currency': 'USD'},
      'toll': [
        {'offset': 3, 'length': 2}
      ],
    });
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: RouteRoadInfo(route: route, number: 1, fields: const {
      SupportedRoadInfo.tollDistance,
      SupportedRoadInfo.tollCost,
      SupportedRoadInfo.toll,
    })))));
    expect(find.text('0 m'), findsOneWidget);
    expect(find.text('Up to 6.15 USD'), findsOneWidget);
    await tester.tap(find.text('Toll segments (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Unknown applicability'), findsOneWidget);
    expect(find.text('Offset 3 · Length 2'), findsOneWidget);
  });

  setUp(() {
    response = {
      'routeSource': 'online',
      'routeResult': [
        jsonEncode({
          'legs': [],
          'road_info': {
            'truck_route': [
              {
                'offset': 4,
                'length': 8,
                'value': ['STAA', 'NN']
              }
            ],
            'toll_distance': 1800,
            'toll_cost': {
              'minimum_toll_cost': 0,
              'maximum_toll_cost': 6.25,
              'currency': 'USD'
            },
            'toll_info': [
              {'name': 'Gate A', 'latitude': 40.5, 'longitude': -74.3}
            ],
          },
        })
      ],
    };
    messenger.setMockMethodCallHandler(channel, (call) async {
      request = jsonDecode(call.arguments as String) as Map<String, dynamic>;
      return {'routeOptions': request, ...response};
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<void> mount(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: TruckRouteTolls()));
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final item = find.text(label);
    await tester.ensureVisible(item);
    await tester.pumpAndSettle();
    await tester.tap(item);
    await tester.pumpAndSettle();
  }

  testWidgets(
      'requests four fields and presents truck segments separately from tolls',
      (tester) async {
    await mount(tester);
    await tap(tester, 'Calculate route');
    expect(request['roadInfo'],
        ['truck_route', 'toll_distance', 'toll_cost', 'toll_info']);
    expect(request['option'], 'flexible');
    expect(request['mode'], 'truck');
    expect(find.text('1800 m'), findsOneWidget);
    expect(find.text('0 – 6.25 USD'), findsOneWidget);
    await tap(tester, 'Toll locations (1)');
    expect(find.text('Gate A'), findsOneWidget);
    expect(find.text('40.5, -74.3'), findsOneWidget);
    await tap(tester, 'Truck route segments (1)');
    expect(find.text('STAA, NN'), findsOneWidget);
    expect(find.text('Offset 4 · Length 8'), findsOneWidget);
  });

  testWidgets(
      'deselected fields are omitted and missing cost is not shown as zero',
      (tester) async {
    await mount(tester);
    await tap(tester, 'Truck routes');
    response = {
      'routeSource': 'offline',
      'routeResult': [
        jsonEncode({
          'legs': [],
          'road_info': {'toll_distance': 0, 'toll_info': []}
        })
      ],
    };
    await tap(tester, 'Calculate route');
    expect(request['roadInfo'], ['toll_distance', 'toll_cost', 'toll_info']);
    expect(find.text('0 m'), findsOneWidget);
    expect(find.text('Not returned'), findsOneWidget);
    expect(find.text('No entries'), findsOneWidget);
    expect(find.text('Truck route segments'), findsNothing);
    expect(find.textContaining('Use online Flexible'), findsOneWidget);
    await tap(tester, 'Toll cost');
    expect(find.text('0 m'), findsNothing);
    await tap(tester, 'Toll locations');
    await tap(tester, 'Toll distance');
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull);
  });

  testWidgets('empty routes show a redacted error and allow retry',
      (tester) async {
    await mount(tester);
    response = {'routeResult': [], 'message': 'No route key=example-secret'};
    await tap(tester, 'Calculate route');
    expect(find.textContaining('No route'), findsOneWidget);
    expect(find.textContaining('example-secret'), findsNothing);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNotNull);
  });
}
