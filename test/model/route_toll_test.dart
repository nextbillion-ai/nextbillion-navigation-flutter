import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

void main() {
  final options = RouteRequestParams(
    origin: const LatLng(38, -77),
    destination: const LatLng(39, -78),
    roadInfo: const [
      SupportedRoadInfo.truckRoute,
      SupportedRoadInfo.tollDistance,
      SupportedRoadInfo.tollCost,
      SupportedRoadInfo.tollInfo,
    ],
  );

  test(
      'native and cached routes expose typed tolls without changing the wire format',
      () {
    final roadInfo = {
      'truck_route': [
        {
          'offset': 3,
          'length': 2,
          'value': ['NN']
        }
      ],
      'toll_distance': 1200,
      'toll_cost': {
        'minimum_toll_cost': 0,
        'maximum_toll_cost': 4.25,
        'currency': 'USD',
        'future': true,
      },
      'toll_info': [
        {'name': 'A', 'latitude': 0, 'longitude': -77.3},
        {'name': 'B', 'latitude': 38.9, 'longitude': 0, 'id': 2},
      ],
    };
    final route = DirectionsRoute.fromJsonWithOption(
        {'road_info': roadInfo, 'legs': []}, options);
    final encoded = jsonDecode(jsonEncode(route)) as Map<String, dynamic>;
    expect(encoded.containsKey('toll'), isFalse);
    expect(encoded['road_info'], roadInfo);
    for (final item in [route, DirectionsRoute.fromJson(encoded)]) {
      final toll = item.toll!;
      expect(toll.tollDistance, 1200.0);
      expect(toll.tollCost!.minimumTollCost, 0);
      expect(toll.tollCost!.maximumTollCost, 4.25);
      expect(toll.tollCost!.currency, 'USD');
      expect(toll.tollInfo!.map((location) => location.name), ['A', 'B']);
      expect(toll.tollInfo!.first.latitude, 0);
      expect(toll.tollInfo!.first.longitude, -77.3);
      expect(toll.tollInfo!.last.longitude, 0);
      expect(toll.tollInfo!.clear, throwsUnsupportedError);
      expect(item.toJson()['road_info'], roadInfo);
    }
  });

  test('zero, empty, missing and replaced toll fields stay distinct', () {
    final route = DirectionsRoute(legs: []);
    expect(route.toll, isNull);
    route.roadInfo = {'truck_route': [], 'toll_cost': null};
    expect(route.toll, isNull);
    route.roadInfo!['toll_distance'] = 0;
    final original = route.toll!;
    expect(original.tollDistance, 0);
    expect(original.tollInfo, isNull);
    expect(original.tollCost, isNull);
    route.roadInfo!['toll_info'] = [];
    expect(route.toll!.tollInfo, isEmpty);
    expect(original.tollInfo, isNull);
    route.roadInfo = {
      'toll_cost': {'currency': 'EUR', 'maximum_toll_cost': 5}
    };
    expect(route.toll!.tollDistance, isNull);
    expect(route.toll!.tollCost!.minimumTollCost, isNull);
    expect(route.toll!.tollCost!.maximumTollCost, 5);
    route.roadInfo = null;
    expect(route.toll, isNull);
    expect(route.toJson()['road_info'], isNull);
  });

  test(
      'unexpected optional data does not discard valid locations or raw fields',
      () {
    final route = DirectionsRoute.fromJsonWithOption({
      'road_info': {
        'toll_distance': 'unknown',
        'toll_cost': {'currency': 123, 'minimum_toll_cost': false},
        'toll_info': [
          null,
          {'name': 'Zone', 'latitude': 1.5},
          'unknown'
        ],
      }
    }, options);
    final toll = route.toll!;
    expect(toll.tollDistance, isNull);
    expect(toll.tollCost!.currency, isNull);
    expect(toll.tollCost!.minimumTollCost, isNull);
    expect(toll.tollInfo!.single.name, 'Zone');
    expect(toll.tollInfo!.single.longitude, isNull);
    expect(route.roadInfo!['toll_info'], hasLength(3));
  });

  test('partial toll records preserve data without claiming zero matches', () {
    final info = {
      'toll': [
        {'offset': 1.0, 'length': 2},
        {'value': 'all'}
      ],
      'toll_info': [null],
    };
    final route =
        DirectionsRoute.fromJsonWithOption({'road_info': info}, options);
    final cached = DirectionsRoute.fromJson(
        jsonDecode(jsonEncode(route)) as Map<String, dynamic>);
    expect(cached.roadInfo, info);
    expect(cached.toll!.segments, hasLength(2));
    expect(cached.toll!.segments!.first.offset, 1);
    expect(cached.toll!.segments!.first.value, isNull);
    expect(cached.toll!.segments!.last.offset, isNull);
    expect(cached.toll!.tollInfo, isNull);
  });
}
