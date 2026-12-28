import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

void main() {
  Map<String, dynamic> options() => {
        'origin': [-77.1, 38.8],
        'destination': [-77.2, 38.9],
        'mode': 'truck',
        'truckAxleCount': 6,
        'emissionClasses': ['euro5', 'euro6'],
        'honorRestrictions': true,
        'hazmatType':
            SupportedHazmatType.values.map((v) => v.description).toList(),
        'roadInfo': SupportedRoadInfo.values.map((v) => v.description).toList(),
        'language': 'zh-Hant-TW'
      };

  test('fuel and ADR codes survive cache, including legacy combined codes', () {
    for (final fuel in SupportedFuelType.values) {
      for (final code in TunnelRestrictionCode.values) {
        final params = RouteRequestParams.fromJson({
          ...options(),
          'fuelType': fuel.name,
          'tunnelRestrictionCode': code.code.replaceAll('|', '/'),
        });
        expect(params.fuelType, fuel);
        expect(params.tunnelRestrictionCode, code);
        expect(params.toJson()['tunnelRestrictionCode'], code.code);
        expect(params.toJson()['fuelType'], fuel.name);
        params.tunnelRestrictionCode = null;
        params.fuelType = null;
        expect(params.toJson()['fuelType'], isNull);
        expect(params.toJson()['tunnelRestrictionCode'], isNull);
      }
    }
    expect(TunnelRestrictionCode.fromValue('unsupported'), isNull);
    expect(SupportedFuelType.fromValue('unsupported'), isNull);
  });

  test('road events retain coordinates and distinguish missing and empty lists',
      () {
    final route = DirectionsRoute.fromJson({
      'routeOptions': options(),
      'legs': [],
      'road_info': {
        'hazard': [
          {
            'offset': 2,
            'latitude': 0,
            'longitude': -77.5,
            'value': 'sharp_curve'
          },
        ],
        'fixed_speed_camera': [],
        'toll': [
          {'offset': 3, 'length': 2, 'value': 'hgv'},
        ],
      }
    });
    final restored = DirectionsRoute.fromJson(route.toJson());
    expect(restored.hazards!.single.value, 'sharp_curve');
    expect(restored.hazards!.single.offset, 2);
    expect(restored.hazards!.single.longitude, -77.5);
    expect(restored.fixedSpeedCameras, isEmpty);
    expect(restored.toll!.segments!.single.value, 'hgv');
    expect(restored.toll!.segments!.single.length, 2);
    restored.roadInfo = {'toll_distance': 200};
    expect(restored.toll!.segments, isNull);
    expect(restored.fixedSpeedCameras, isNull);
    expect(restored.hazards, isNull);
  });

  test(
      'new routing parameters survive the Flutter codec and cached option round trip',
      () {
    const codec = StandardMessageCodec();
    final wire = (codec.decodeMessage(codec.encodeMessage(options())) as Map)
        .cast<String, dynamic>();
    final params = RouteRequestParams.fromJson(wire);
    expect(params.hazmatType, SupportedHazmatType.values);
    expect(params.roadInfo, SupportedRoadInfo.values);
    expect(params.emissionClasses,
        [SupportedEmissionClass.euro5, SupportedEmissionClass.euro6]);
    final restored = RouteRequestParams.fromJson(params.toJson());
    expect(restored.truckAxleCount, 6);
    expect(restored.honorRestrictions, isTrue);
    expect(restored.language, 'zh-Hant-TW');
    expect(restored.toJson()['hazmatType'], options()['hazmatType']);
    restored.truckAxleCount = null;
    restored.emissionClasses = [];
    restored.honorRestrictions = false;
    expect(restored.toJson()['truckAxleCount'], isNull);
    expect(restored.toJson()['emissionClasses'], isEmpty);
    expect(restored.toJson()['honorRestrictions'], isFalse);
  });

  test(
      'replacement options and cleared toll data cannot inherit old request fields',
      () {
    final route = DirectionsRoute.fromJson({
      'routeOptions': {...options(), 'future_constraint': 'old'},
      'legs': [],
      'road_info': {
        'toll_distance': 123,
        'toll_cost': {'currency': 'USD'}
      }
    });
    expect(route.routeOptions!.toJson()['future_constraint'], 'old');
    route.roadInfo = {};
    route.routeOptions = RouteRequestParams(
        origin: const LatLng(1, 2), destination: const LatLng(3, 4));
    expect(route.toJson()['road_info'], isEmpty);
    expect(
        (route.toJson()['routeOptions'] as Map)
            .containsKey('future_constraint'),
        isFalse);
    final alias = RouteRequestParams.fromJson({
      ...options(),
      'avoidType': ['toll']
    });
    alias.avoidType = ['highway'];
    expect(RouteRequestParams.fromJson(alias.toJson()).avoidType, ['highway']);
  });

  test(
      'restriction records retain zero, null and future fields through replacement',
      () {
    final route = DirectionsRoute.fromJson({
      'routeOptions': options(),
      'legs': [],
      'restriction_violations': [
        {
          'type': 'height',
          'limit': 0,
          'vehicle_value': 4.5,
          'offset': 0,
          'length': 1,
          'future': 'retained'
        }
      ]
    });
    final record = route.restrictionViolations!.single;
    expect(record.limit, 0);
    expect(record.offset, 0);
    expect(record.geometry, isNull);
    expect(record.toJson()['future'], 'retained');
    route.restrictionViolations = [];
    expect(route.toJson()['restriction_violations'], isEmpty);
  });
}
