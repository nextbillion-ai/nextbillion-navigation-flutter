part of '../nb_navigation_flutter.dart';

bool _isRouteDecodeError(Object error) =>
    error is FormatException ||
    error is ArgumentError ||
    error is TypeError ||
    error is AssertionError;

List<RouteRestrictionViolation>? _restrictionViolations(Object? value) {
  if (value == null) return null;
  if (value is! List) return [RouteRestrictionViolation()];
  // Do not turn an unreadable restriction into a claim that none apply.
  return [
    for (final row in value)
      if (row is Map)
        RouteRestrictionViolation.fromJson(row.cast<String, dynamic>())
      else
        RouteRestrictionViolation()
  ];
}

List<CongestionLevel> _congestionLevels(List<dynamic> levels) => [
      for (final level in levels)
        if (level is int)
          CongestionLevelExtension.fromValue(level)
        else if (level is String)
          CongestionLevelExtension.fromDescription(level)
        else
          CongestionLevel.unknown
    ];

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

  factory RouteRestrictionViolation.fromJson(Map<String, dynamic> map) {
    final names = map['names'];
    // An invalid field must not discard the entire route or suggest that the
    // restriction is complete. Keep a placeholder across cache round trips.
    if ((map['type'] != null && map['type'] is! String) ||
        (names != null && (names is! List || names.any((v) => v is! String))) ||
        (map['limit'] != null && map['limit'] is! num) ||
        (map['vehicle_value'] != null && map['vehicle_value'] is! num) ||
        (map['geometry'] != null && map['geometry'] is! String) ||
        (map['hazmat_type'] != null && map['hazmat_type'] is! String) ||
        (map['offset'] != null && _wireInteger(map['offset']) == null) ||
        (map['length'] != null && _wireInteger(map['length']) == null)) {
      return RouteRestrictionViolation();
    }
    return RouteRestrictionViolation(
      type: map['type'] as String?,
      limit: map['limit'] as num?,
      vehicleValue: map['vehicle_value'] as num?,
      names: names is List ? List<String>.from(names) : null,
      geometry: map['geometry'] as String?,
      offset: _wireInteger(map['offset']),
      length: _wireInteger(map['length']),
      hazmatType: map['hazmat_type'] as String?,
    ).._nativeJson = _copyRouteJson(map);
  }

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

  /// Actual decimal places in the encoded route and steps, when reported by
  /// the SDK. Offline routes may use six even when five were requested.
  int? geometryPrecision;

  /// Precision to pass to [decode], including for legacy cached routes.
  int get effectiveGeometryPrecision =>
      _validPrecision(geometryPrecision) ??
      (routeOptions?.geometry == SupportedGeometry.polyline
          ? precision
          : precision6);

  static int? _validPrecision(Object? value) =>
      value is num && (value == precision || value == precision6)
          ? value.toInt()
          : null;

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
  RouteToll? get toll => RouteToll._fromRoadInfo(roadInfo);

  List<RouteRestrictionViolation>? restrictionViolations;

  /// Some records lacked a restriction type. Do not treat these as clearance.
  bool get hasIncompleteRestrictions =>
      restrictionViolations?.any((v) => v.type?.trim().isNotEmpty != true) ??
      false;

  DirectionsRoute({
    this.distance,
    this.duration,
    this.geometry,
    this.geometryPrecision,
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
    final options = map['routeOptions'];
    if (options == null) throw ArgumentError('routeOptions cannot be null');
    return DirectionsRoute.fromJsonWithOption(
      map,
      RouteRequestParams.fromJson((options as Map).cast<String, dynamic>()),
    );
  }

  factory DirectionsRoute.fromJsonWithOption(
      Map<String, dynamic> map, RouteRequestParams option) {
    // Older preview builds could cache two unpublished road event types.
    // Copy before filtering so the caller's original payload stays intact.
    final rawInfo = map['road_info'] as Map?;
    final info = rawInfo == null
        ? null
        : (Map<String, dynamic>.from(rawInfo)
          ..remove('hazard')
          ..remove('fixed_speed_camera'));
    return DirectionsRoute(
      distance: map['distance'] as num?,
      duration: map['duration'] as num?,
      geometry: map['geometry'] as String?,
      geometryPrecision: _validPrecision(map['geometry_precision']),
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
      congestion: _congestionLevels(
          map['congestion'] is List ? map['congestion'] as List : const []),
      roadInfo: info,
      restrictionViolations:
          _restrictionViolations(map['restriction_violations']),
    ).._nativeJson = _copyRouteMetadata(map, [
        'legs',
        'road_info',
        'routeOptions',
        'restriction_violations',
        'geometry_precision'
      ]);
  }

  Map<String, dynamic> toJson() {
    return _mergeRouteJson(_nativeJson, {
      'distance': distance,
      'duration': duration,
      'geometry': geometry,
      if (_validPrecision(geometryPrecision) != null)
        'geometry_precision': geometryPrecision,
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

  /// Segment annotations belong to this leg, not the simplified route overview.
  List<CongestionLevel>? get congestion {
    final annotation = _nativeJson?['annotation'];
    final levels = annotation is Map ? annotation['congestion'] : null;
    return levels is List ? _congestionLevels(levels) : null;
  }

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
