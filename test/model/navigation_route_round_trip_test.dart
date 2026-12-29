import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

void main() {
  test('leg annotations keep their own index and short entry arrays stay short',
      () {
    final leg = Leg.fromJson({
      'annotation': {
        'congestion': ['low', null, 'heavy']
      }
    });
    expect(leg.congestion,
        [CongestionLevel.low, CongestionLevel.unknown, CongestionLevel.heavy]);
    expect((leg.toJson()['annotation'] as Map)['congestion'],
        ['low', null, 'heavy']);
    final cross = Intersection.fromJson({
      'bearings': [0, 45, 90],
      'entry': [true]
    });
    expect(cross.entry, [true]);
    expect(cross.toJson()['entry'], [true]);
  });

  test('explicit precision wins, missing or invalid precision uses the format',
      () {
    final options = RouteRequestParams(
      origin: const LatLng(38.5, -120.2),
      destination: const LatLng(40.7, -120.95),
      geometry: SupportedGeometry.polyline6,
    );
    final route = DirectionsRoute.fromJsonWithOption(
        {'geometry_precision': 5, 'legs': []}, options);
    expect(route.effectiveGeometryPrecision, 5);
    expect(route.toJson()['geometry_precision'], 5);
    route.geometryPrecision = null;
    expect(route.toJson(), isNot(contains('geometry_precision')));
    expect(route.effectiveGeometryPrecision, 6);

    options.geometry = SupportedGeometry.polyline;
    for (final value in [null, 0, 7, 5.5, '6']) {
      final legacy = DirectionsRoute.fromJson({
        'routeOptions': options.toJson(),
        if (value != null) 'geometry_precision': value,
      });
      expect(legacy.effectiveGeometryPrecision, 5);
      expect(legacy.toJson(), isNot(contains('geometry_precision')));
    }
    expect(DirectionsRoute(legs: []).effectiveGeometryPrecision, 6);
  });

  test('native lane banners, images and fractional bearings survive launching',
      () {
    // Use JSON text to exercise the actual runtime types received from native.
    final input = jsonDecode('''
    {
      "routeOptions":{"origin":[-80.84,35.22],"destination":[-80.83,35.23]},
      "geometry":"encoded", "_nbFlutterGuidanceReady":true,
      "legs":[{"steps":[{
        "intersections":[{"bearings":[0.5,90.25,180.75],
          "entry":[true,true,true],"intersection_in":1,"intersection_out":2}],
        "bannerInstructions":[{"primary":{"type":"turn","components":[
          {"type":"icon","imageURL":"https://example.test/sign@3x.png?key=a",
           "label":"A1","abbr_priority":2}
        ]},"sub":{"components":[
          {"type":"lane","directions":["left","straight"],"active":true}
        ]}}]
      }]}]
    }''') as Map<String, dynamic>;
    final route = DirectionsRoute.fromJson(input);
    final config = NavigationLauncherConfig(route: route, routes: [route]);
    final output = jsonDecode(config.toJson()['route'] as String) as Map;
    final leg = (output['legs'] as List).single as Map;
    final step = (leg['steps'] as List).single as Map;
    final intersection = (step['intersections'] as List).single as Map;
    expect(intersection['bearings'], [0.5, 90.25, 180.75]);
    expect(intersection['intersection_in'], 1);
    expect(intersection['intersection_out'], 2);
    final banner = (step['bannerInstructions'] as List).single as Map;
    final lane = ((banner['sub'] as Map)['components'] as List).single as Map;
    final image =
        ((banner['primary'] as Map)['components'] as List).single as Map;
    expect(lane['directions'], ['left', 'straight']);
    expect(image['imageURL'], 'https://example.test/sign@3x.png?key=a');
    expect(image['abbr_priority'], 2);
    expect(image['label'], 'A1');
  });

  test('legacy intersection keys migrate without inventing a missing exit', () {
    final intersection = Intersection.fromJson({
      'bearings': [0, 90, 180],
      'in': 1,
      'out': 2
    });
    expect(intersection.toJson()['intersection_out'], 2);
    intersection.bearings = [];
    expect(intersection.toJson()['intersection_in'], -1);
    expect(intersection.toJson()['intersection_out'], -1);
    expect(Intersection.fromJson({}).toJson()['intersection_out'], -1);
  });

  test('older image and abbreviation aliases remain readable', () {
    final component = Component.fromJson({
      'image_url': 'https://example.test/shield.png',
      'abbreviation_priority': 2,
    });
    expect(component.toJson()['imageURL'], 'https://example.test/shield.png');
    expect(component.toJson()['abbr_priority'], 2);
  });
}
