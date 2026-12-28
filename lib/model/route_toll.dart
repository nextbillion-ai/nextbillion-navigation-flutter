part of '../nb_navigation_flutter.dart';

/// Toll data reported for one [DirectionsRoute]. Each field is optional.
class RouteToll {
  /// Distance on tolled roads in meters, including a reported zero.
  final double? tollDistance;

  /// Estimated charges in the currency returned by the routing service.
  final TollCost? tollCost;

  /// Toll locations in response order. A missing list remains null.
  final List<TollInfo>? tollInfo;

  /// Null means unavailable. An empty list means no toll segments matched.
  final List<RoadInfoTollSegment>? segments;

  const RouteToll._(
      this.tollDistance, this.tollCost, this.tollInfo, this.segments);

  static RouteToll? _fromRoadInfo(Map<String, dynamic>? roadInfo) {
    if (roadInfo == null) return null;
    final distance = _tollNumber(roadInfo['toll_distance']);
    final cost = roadInfo['toll_cost'];
    final locations = roadInfo['toll_info'];
    final segments = roadInfo['toll'];
    if (distance == null &&
        cost is! Map &&
        locations is! List &&
        segments is! List) {
      return null;
    }
    return RouteToll._(
      distance,
      cost is Map ? TollCost._fromJson(cost) : null,
      locations is List
          ? List.unmodifiable(
              locations.whereType<Map>().map(TollInfo._fromJson))
          : null,
      segments is List
          ? List.unmodifiable(segments
              .whereType<Map>()
              .where((m) =>
                  m['offset'] is int &&
                  m['length'] is int &&
                  m['value'] is String)
              .map((m) => RoadInfoTollSegment(m['offset'] as int,
                  m['length'] as int, m['value'] as String)))
          : null,
    );
  }
}

/// Offset and length reference coordinates in the route geometry.
class RoadInfoTollSegment {
  final int offset;
  final int length;
  final String value;
  const RoadInfoTollSegment(this.offset, this.length, this.value);
}

class RoadInfoPoint {
  final int offset;
  final double latitude;
  final double longitude;
  final String? value;
  const RoadInfoPoint(this.offset, this.latitude, this.longitude, this.value);
}

List<RoadInfoPoint>? _roadPoints(Object? raw) {
  if (raw is! List) return null;
  final points = <RoadInfoPoint>[];
  for (final point in raw.whereType<Map>()) {
    final offset = point['offset'];
    final lat = _tollNumber(point['latitude']);
    final lon = _tollNumber(point['longitude']);
    final value = point['value'];
    if (offset is int && lat != null && lon != null) {
      points
          .add(RoadInfoPoint(offset, lat, lon, value is String ? value : null));
    }
  }
  return List.unmodifiable(points);
}

/// The range of estimated toll charges, without currency conversion.
class TollCost {
  final double? minimumTollCost;
  final double? maximumTollCost;
  final String? currency;

  TollCost._fromJson(Map<dynamic, dynamic> json)
      : minimumTollCost = _tollNumber(json['minimum_toll_cost']),
        maximumTollCost = _tollNumber(json['maximum_toll_cost']),
        currency =
            json['currency'] is String ? json['currency'] as String : null;
}

/// A toll location, which can also be a reference point for a toll zone.
class TollInfo {
  final String? name;
  final double? latitude;
  final double? longitude;

  TollInfo._fromJson(Map<dynamic, dynamic> json)
      : name = json['name'] is String ? json['name'] as String : null,
        latitude = _tollNumber(json['latitude']),
        longitude = _tollNumber(json['longitude']);
}

double? _tollNumber(Object? value) =>
    value is num && value.isFinite ? value.toDouble() : null;
