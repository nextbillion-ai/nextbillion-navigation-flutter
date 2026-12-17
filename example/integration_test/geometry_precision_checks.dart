import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';
import 'package:nb_navigation_flutter_example/offline_test_store.dart';

/// N13 uses a short Falls Church route. Check actual coordinates so that a
/// request and a cached route that both have the wrong precision cannot pass.
Future<DirectionsRoute> checkN13Cache(
    DirectionsRoute route,
    int expectedPrecision,
    double Function(LatLng, LatLng) meters,
    Map<String, dynamic> report) async {
  expect(route.effectiveGeometryPrecision, expectedPrecision);
  final directory = await Directory.systemTemp.createTemp('nb-precision-');
  try {
    final file = File('${directory.path}/route.json');
    await file.writeAsString(
        jsonEncode(OfflineTestStore.withoutCredentials(route.toJson())),
        flush: true);
    final restored = DirectionsRoute.fromJson(
        jsonDecode(await file.readAsString()) as Map<String, dynamic>);
    expect(restored.geometryPrecision, route.geometryPrecision);
    expect(restored.effectiveGeometryPrecision, expectedPrecision);
    expect(restored.geometry, route.geometry);
    final line =
        decode(restored.geometry!, restored.effectiveGeometryPrecision);
    final steps = restored.legs.expand((leg) => leg.steps!).toList();
    expect(steps, isNotEmpty);
    var count = 0;
    for (final step in steps) {
      if (step.geometry == null || step.geometry!.isEmpty) {
        expect(step.distance?.value ?? 0, 0,
            reason: 'Missing moving step shape');
        continue;
      }
      final points =
          decode(step.geometry!, restored.effectiveGeometryPrecision);
      expect(points, isNotEmpty);
      expect(points.every((point) => meters(line.first, point) < 5000), isTrue,
          reason: 'Step $count falls outside the N13 fixture');
      final start = step.maneuver?.coordinate;
      if (start != null) {
        expect(meters(points.first, LatLng(start.latitude, start.longitude)),
            lessThan(50),
            reason: 'Step $count starts far from its maneuver');
      }
      count++;
    }
    expect(count, greaterThan(0));
    report['cache'] = {
      'precision': restored.effectiveGeometryPrecision,
      'nativePrecision': restored.geometryPrecision,
      'routePoints': line.length,
      'stepShapes': count,
      'steps': steps.length,
    };
    return restored;
  } finally {
    await directory.delete(recursive: true);
  }
}

Future<void> _until(
    WidgetTester tester, bool Function() done, String message) async {
  final watch = Stopwatch()..start();
  while (!done() && watch.elapsed < const Duration(seconds: 60)) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  expect(done(), isTrue, reason: message);
}

/// Exercise the real map controller using the disk copy.
Future<Map<String, dynamic>> checkN13Map(
    WidgetTester tester, DirectionsRoute route) async {
  final line = decode(route.geometry!, route.effectiveGeometryPrecision);
  NextbillionMapController? map;
  NavNextBillionMap? overlay;
  var loaded = false;
  const empty = MaterialApp(home: SizedBox());
  try {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: NBMap(
      initialCameraPosition: CameraPosition(target: line.first, zoom: 14),
      onMapCreated: (controller) => map = controller,
      onStyleLoadedCallback: () => loaded = true,
    ))));
    await _until(tester, () => loaded && map != null, 'Map style did not load');
    overlay = await NavNextBillionMap.create(map!);
    await overlay.drawRoute([route]);
    expect(overlay.routeLines.single, orderedEquals(line));
    return {'drawnPoints': overlay.routeLines.single.length};
  } finally {
    overlay?.dispose();
    await tester.pumpWidget(empty);
  }
}

Future<Map<String, dynamic>> checkN13Navigation(WidgetTester tester,
    DirectionsRoute route, double Function(LatLng, LatLng) meters) async {
  final start = decode(route.geometry!, route.effectiveGeometryPrecision).first;
  NavigationViewController? controller;
  final errors = <Object>[];
  double? offset;
  try {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: NBNavigationView(
      navigationOptions: NavigationLauncherConfig(
          route: route,
          routes: [route],
          shouldSimulateRoute: true,
          useCustomNavigationStyle: false),
      onNavigationViewReady: (value) => controller = value,
      onProgressChange: (value) {
        final point = value?.location;
        if (point != null && (value?.distanceRemaining ?? 0) > 0) {
          offset ??= meters(start, point);
        }
      },
      onNavigationError: errors.add,
    ))));
    await _until(
        tester,
        () => errors.isNotEmpty || (controller != null && offset != null),
        'Cached navigation did not emit ready and progress');
    expect(errors, isEmpty);
    expect(offset, lessThan(50),
        reason: 'Simulated navigation started off route');
    return {'firstProgressOffsetMeters': offset};
  } finally {
    await controller?.dispose();
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pump(const Duration(milliseconds: 300));
  }
}
