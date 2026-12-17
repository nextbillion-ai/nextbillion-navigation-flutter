part of '../nb_navigation_flutter.dart';

List<RouteRestrictionViolation>? _restrictionViolations(dynamic value) =>
    (value as List?)
        ?.map((dynamic row) => RouteRestrictionViolation.fromJson(
            (row as Map).cast<String, dynamic>()))
        .toList();

/// A restriction returned by the service. Missing numeric values stay absent;
/// zero remains a valid reported value. Geometry uses the route's precision.
class RouteRestrictionViolation {
  Map<String, dynamic>? _nativeJson;
  final String? type;
  final num? limit;
  final num? vehicleValue;
  final List<String>? names;
  final String? geometry;
  final int? offset;
  final int? length;
  final String? hazmatType;

  RouteRestrictionViolation(
      {this.type,
      this.limit,
      this.vehicleValue,
      this.names,
      this.geometry,
      this.offset,
      this.length,
      this.hazmatType});

  factory RouteRestrictionViolation.fromJson(Map<String, dynamic> map) =>
      RouteRestrictionViolation(
        type: map['type'] as String?,
        limit: map['limit'] as num?,
        vehicleValue: map['vehicle_value'] as num?,
        names: (map['names'] as List?)?.cast<String>(),
        geometry: map['geometry'] as String?,
        offset: (map['offset'] as num?)?.toInt(),
        length: (map['length'] as num?)?.toInt(),
        hazmatType: map['hazmat_type'] as String?,
      ).._nativeJson = _copyRouteJson(map);

  Map<String, dynamic> toJson() => _mergeRouteJson(_nativeJson, {
        'type': type,
        'limit': limit,
        'vehicle_value': vehicleValue,
        'names': names,
        'geometry': geometry,
        'offset': offset,
        'length': length,
        'hazmat_type': hazmatType,
      });
}

class DirectionsRoute {
  Map<String, dynamic>? _nativeJson;
  num? distance;
  num? duration;
  String? geometry;
  List<Leg> legs;
  String? routeIndex;
  RouteRequestParams? routeOptions;
  num? weight;
  String? weightName;
  String? countryCode;
  String? voiceLanguage;
  List<CongestionLevel>? congestion;
  Map<String, dynamic>? roadInfo;

  /// A typed snapshot of the toll fields in [roadInfo], or null if absent.
  ///
  /// Read again after editing [roadInfo]. The native JSON and cached routes
  /// continue to store these fields only under `road_info`.
  RouteToll? get toll => RouteToll._fromRoadInfo(roadInfo);

  List<RouteRestrictionViolation>? restrictionViolations;

  DirectionsRoute({
    this.distance,
    this.duration,
    this.geometry,
    required this.legs,
    this.routeIndex,
    this.routeOptions,
    this.weight,
    this.countryCode,
    this.weightName,
    this.voiceLanguage,
    this.congestion,
    this.roadInfo,
    this.restrictionViolations,
  });

  factory DirectionsRoute.fromJson(Map<String, dynamic> map) {
    return DirectionsRoute(
      distance: map['distance'] as num?,
      duration: map['duration'] as num?,
      geometry: map['geometry'] as String?,
      legs: (map['legs'] as List?)
              ?.whereType<Map<dynamic, dynamic>>() // Filter only valid maps
              .map((leg) {
            final Map<String, dynamic> convertedMap =
                leg.cast<String, dynamic>();
            return Leg.fromJson(convertedMap);
          }).toList() ??
          [],
      routeIndex: map['routeIndex'] as String?,
      routeOptions: map['routeOptions'] != null
          ? RouteRequestParams.fromJson(
              (map['routeOptions'] as Map).cast<String, dynamic>())
          : throw ArgumentError('routeOptions cannot be null'),
      weight: map['weight'] as num?,
      countryCode: map['countryCode'] as String?,
      weightName: map['weight_name'] as String?,
      voiceLanguage: map['voiceLocale'] as String?,
      congestion: (map['congestion'] as List<dynamic>?)
              ?.map((level) => CongestionLevelExtension.fromValue(level as int))
              .toList() ??
          [],
      roadInfo:
          (map['road_info'] as Map<dynamic, dynamic>?)?.cast<String, dynamic>(),
      restrictionViolations:
          _restrictionViolations(map['restriction_violations']),
    ).._nativeJson = _copyRouteMetadata(
        map, ['legs', 'road_info', 'routeOptions', 'restriction_violations']);
  }

  factory DirectionsRoute.fromJsonWithOption(
      Map<String, dynamic> map, RouteRequestParams option) {
    return DirectionsRoute(
      distance: map['distance'] as num?,
      duration: map['duration'] as num?,
      geometry: map['geometry'] as String?,
      legs: (map['legs'] as List?)
              ?.whereType<Map<dynamic, dynamic>>() // Filter only valid maps
              .map((leg) {
            final Map<String, dynamic> convertedMap =
                leg.cast<String, dynamic>();
            return Leg.fromJson(convertedMap);
          }).toList() ??
          [],
      routeIndex: map['routeIndex'] as String?,
      routeOptions: option,
      weight: map['weight'] as num?,
      countryCode: map['countryCode'] as String?,
      weightName: map['weight_name'] as String?,
      voiceLanguage: map['voiceLocale'] as String?,
      congestion: (map['congestion'] as List<dynamic>?)
              ?.map((level) => CongestionLevelExtension.fromValue(level as int))
              .toList() ??
          [],
      roadInfo:
          (map['road_info'] as Map<dynamic, dynamic>?)?.cast<String, dynamic>(),
      restrictionViolations:
          _restrictionViolations(map['restriction_violations']),
    ).._nativeJson = _copyRouteMetadata(
        map, ['legs', 'road_info', 'routeOptions', 'restriction_violations']);
  }

  Map<String, dynamic> toJson() {
    return _mergeRouteJson(_nativeJson, {
      'distance': distance,
      'duration': duration,
      'geometry': geometry,
      'legs': legs.map((x) => x.toJson()).toList(),
      'routeIndex': routeIndex,
      'routeOptions': routeOptions?.toJson(),
      'weight': weight,
      'countryCode': countryCode,
      'weight_name': weightName,
      'voiceLocale': voiceLanguage,
      "congestion":
          congestion?.map((congestion) => congestion.index).toList() ?? [],
      'road_info': roadInfo,
      'restriction_violations':
          restrictionViolations?.map((value) => value.toJson()).toList(),
    });
  }
}

// Retain native annotations and future SDK fields through a Dart round trip.
// Merge modeled values recursively so application edits still take effect.
Map<String, dynamic> _copyRouteJson(Map<String, dynamic> map) =>
    (_copyRouteValue(map) as Map).cast<String, dynamic>();

// Each modeled child retains its own metadata, so replacing or moving a child
// cannot import fields from the object that previously occupied its position.
Map<String, dynamic> _copyRouteMetadata(
        Map<String, dynamic> map, List<String> children) =>
    _copyRouteJson(Map<String, dynamic>.of(map)
      ..removeWhere((key, _) => children.contains(key)));

dynamic _copyRouteValue(dynamic value) {
  if (value is Map) {
    return value.map(
        (dynamic key, dynamic item) => MapEntry(key, _copyRouteValue(item)));
  }
  if (value is List) return value.map(_copyRouteValue).toList();
  return value;
}

Map<String, dynamic> _mergeRouteJson(
    Map<String, dynamic>? original, Map<String, dynamic> updated) {
  dynamic merge(dynamic old, dynamic value) {
    if (value is Map) {
      return <String, dynamic>{
        if (old is Map) ...old.cast<String, dynamic>(),
        for (final entry in value.entries)
          entry.key as String:
              merge(old is Map ? old[entry.key] : null, entry.value),
      };
    }
    if (value is List) {
      return _copyRouteValue(value);
    }
    return value;
  }

  return (merge(_copyRouteValue(original), updated) as Map)
      .cast<String, dynamic>();
}

class Leg {
  Map<String, dynamic>? _nativeJson;
  Distance? distance;
  TimeDuration? duration;
  List<RouteStep>? steps;
  String? summary;

  Leg({this.distance, this.duration, this.steps, this.summary});

  factory Leg.fromJson(Map<String, dynamic> map) {
    return Leg(
      distance: map['distance'] != null
          ? Distance.fromJson((map['distance'] as Map).cast<String, dynamic>())
          : null,
      duration: map['duration'] != null
          ? TimeDuration.fromJson(
              (map['duration'] as Map).cast<String, dynamic>())
          : null,
      steps: (map['steps'] as List<dynamic>?)
              ?.whereType<Map<dynamic, dynamic>>() // Fi
              .map((step) {
            final Map<String, dynamic> convertedMap =
                step.cast<String, dynamic>();
            // final Map<String, dynamic> convertedMap = Map<String, dynamic>.from(step);
            return RouteStep.fromJson(convertedMap);
          }).toList() ??
          [],
      summary: map['summary'] as String?,
    ).._nativeJson = _copyRouteMetadata(map, ['steps', 'distance', 'duration']);
  }

  Map<String, dynamic> toJson() {
    return _mergeRouteJson(_nativeJson, {
      'distance': distance?.toJson(),
      'duration': duration?.toJson(),
      'steps': steps?.map((x) => x.toJson()).toList(),
      'summary': summary,
    });
  }
}

class Distance {
  Map<String, dynamic>? _nativeJson;
  num? value;

  Distance({
    this.value,
  });

  factory Distance.fromJson(Map<String, dynamic> map) {
    return Distance(
      value: (map['value'] as num?) ?? 0.0,
    ).._nativeJson = _copyRouteJson(map);
  }

  Map<String, dynamic> toJson() {
    return _mergeRouteJson(_nativeJson, {
      'value': value,
    });
  }
}

class TimeDuration {
  Map<String, dynamic>? _nativeJson;
  num? value;

  TimeDuration({
    this.value,
  });

  factory TimeDuration.fromJson(Map<String, dynamic> map) {
    return TimeDuration(
      value: (map['value'] as num?) ?? 0.0,
    ).._nativeJson = _copyRouteJson(map);
  }

  Map<String, dynamic> toJson() {
    return _mergeRouteJson(_nativeJson, {
      'value': value,
    });
  }
}
