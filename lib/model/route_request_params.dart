part of '../nb_navigation_flutter.dart';

// Native JSON and StandardMessageCodec can encode the same integer as an
// int, a double or a decimal string. Never truncate a fractional value.
int? _wireInteger(Object? value) {
  if (value is int) return value;
  if (value is String) {
    final text = value.trim();
    if (!RegExp(r'^-?[0-9]+(?:\.0+)?$').hasMatch(text)) return null;
    return int.tryParse(text.split('.').first);
  }
  if (value is num && value.isFinite && value == value.toInt()) {
    return value.toInt();
  }
  return null;
}

/// Represents the request parameters for a route.
/// Refer to Navigation API https://docs.nextbillion.ai/docs/navigation/api/navigation
class RouteRequestParams {
  Map<String, dynamic>? _nativeJson;

  /// The origin point of route request.
  LatLng origin;

  /// The destination point of route request.
  LatLng destination;

  /// Upper bound on alternatives when [alternatives] is true. Defaults to three.
  int? altCount;

  /// Whether to try to return alternative routes (true) or not (false, default). An alternative
  /// route is a route that is significantly different than the fastest route, but also still
  /// reasonably fast. Such a route does not exist in all circumstances. Up to three alternatives may
  /// be returned.
  /// The default is false.
  bool? alternatives;

  /// The route classes that the calculated routes will avoid.
  /// Possible values are:
  /// [SupportedAvoid.toll]
  /// [SupportedAvoid.ferry]
  /// [SupportedAvoid.highway]
  /// [SupportedAvoid.none]
  /// Please note that when this parameter is not provided in the input, [SupportedAvoid.ferry] are set to be avoided by default.
  /// When this parameter is provided, only the mentioned objects are avoided.
  @Deprecated(
      "This property is deprecated. Use [RouteRequestParams.avoidType] instead.")
  List<SupportedAvoid>? avoid;

  /// The route elements to avoid when calculating routes.
  ///
  /// ### Notes:
  /// - This parameter is only effective when `route_type=fastest`.
  ///
  /// #### 1. When [option] is set to [SupportedOption.flexible]:
  /// - Possible values:
  ///   `toll`, `highway`, `ferry`, `sharp_turn`, `uturn`, `service_road`, `tunnel`,
  ///   `left_turn`, `right_turn`, `bbox`, `geofence_id`, `none`.
  /// - Left and right turns can be avoided online and offline. Geofence IDs
  ///   require online routing.
  ///   Offline routing supports `bbox`.
  /// - By default (when not provided), `[ferry]` is avoided.
  /// - When specified, **only** the mentioned types will be avoided.
  ///
  /// - **bbox**:
  ///   - Format: `bbox:min_latitude,min_longitude,max_latitude,max_longitude`.
  ///   - Multiple bounding boxes can be specified (e.g., `avoid=bbox:34.0635,-118.2547,34.0679,-118.2478 | bbox:34.0521,-118.2342,34.0478,-118.2437`).
  ///   - The perimeter of each bounding box must not exceed 500 km.
  ///   - Bounding boxes act as hard filters; if they block all valid routes, a 4xx error will be returned.
  ///
  /// - **sharp_turn**:
  ///   - Default allowed turn angle range is `[120, 240]`.
  ///   - To customize, use the `turn_angle_range` parameter.
  ///
  /// - **geofence_id**:
  ///   - Only geofences created via the NextBillion.ai Geofence API are supported.
  ///
  /// - **tunnel**:
  ///   - If no alternate route is available, the service will return a 4xx error.
  ///
  /// #### 2. When [option] is set to [SupportedOption.fast]:
  /// - Possible values: [SupportedAvoid.toll], [SupportedAvoid.ferry], [SupportedAvoid.highway], [SupportedAvoid.none].
  ///
  /// #### 3. Defaults:
  /// - If the parameter is not set, [ferry] is avoided by default.
  /// - If the parameter is set, only the specified avoid types are applied.

  List<String>? avoidType;

  ///The same base URL which was used during the request that resulted in this root directions
  String? baseUrl;
  int? departureTime;

  /// A valid Nbmap access token used to making the request.
  String? key;

  /// The language of returned turn-by-turn text instructions. The default is en (English).
  String? language;

  /// A string specifying the primary mode of transportation for the routes.
  /// This parameter, if set, should be set to
  /// [ValidModes.car], [ValidModes.truck],[ValidModes.bike],[ValidModes.motorcycle]
  /// [ValidModes.car] is used by default.
  /// Notes: When using [ValidModes.truck],[ValidModes.bike] or [ValidModes.motorcycle] ,
  /// you must also set option to [SupportedOption.flexible] for the mode to take effect.
  ValidModes? mode;

  /// Displays the requested type of overview geometry. Can be
  /// [ValidOverview.full], [ValidOverview.simplified], [ValidOverview.none].
  /// The default is [ValidOverview.full].
  ValidOverview? overview;

  bool? simulation;

  /// This parameter defines the weight of the truck including trailers and shipped goods in kilograms (kg).
  /// Minimum: 1
  /// Maximum: 100000
  /// This parameter is effective only when the mode=[ValidModes.truck] and option = [SupportedOption.flexible]
  int? truckWeight;

  /// This defines the dimensions of a truck in centimeters (cm).
  /// This should be specified if the route involves a truck, and the size restrictions may affect the route calculation.
  /// The list contains the dimensions of the truck in the order [height, width, length].
  /// Maximum dimensions are as follows:
  /// Height = 1000 cm
  /// Width = 5000 cm
  /// Length = 5000 cm
  /// This parameter is effective only when the mode=[ValidModes.truck] and option = [SupportedOption.flexible]
  List<int>? truckSize;

  /// The unit of measurement of the route. Can be
  /// [SupportedUnits.imperial], [SupportedUnits.metric]
  /// The default is [SupportedUnits.metric].
  SupportedUnits? unit;

  /// A list of Points to visit in order.
  /// Note that these coordinates are different than the direction responses
  /// waypoints that these are the non-snapped coordinates.
  List<LatLng>? waypoints;

  /// Allowed Values:
  /// [SupportedOption.fast] gets the directions and route guidance in real time for trips starting at current time.
  /// The routes returned through this service have the traffic conditions factored in to avoid any delays under usual circumstances.
  ///
  /// [SupportedOption.flexible] offers customizable features for advanced navigation experience.
  /// It serves requests for truck specific routing, time based routing, allows choosing between fastest and shortest route types and also offers to return segment-wise speed limits of the route suggested.
  /// The traffic conditions are also factored in by the service to avoid delays under usual circumstances.
  ///
  /// The default is [SupportedOption.flexible].
  SupportedOption? option;

  /// The format of the returned geometry. Allowed values are:
  /// [SupportedGeometry.polyline], [SupportedGeometry.polyline6]
  /// The default is [SupportedGeometry.polyline6].
  SupportedGeometry? geometry;

  /// Specify the type of hazardous material being carried and the service will avoid roads which are not suitable for the type of goods specified.
  /// Please note that this parameter is effective only when mode=truck.
  /// @return  a string  list representing the avoid types . Allowed Values:
  /// [SupportedHazmatType.general]
  /// [SupportedHazmatType.circumstantial]
  /// [SupportedHazmatType.explosive]
  /// [SupportedHazmatType.harmfulToWater]
  List<SupportedHazmatType>? hazmatType;

  /// Arrival side for each intermediate waypoint, followed by [destination].
  /// Exclude [origin]. For N intermediate [waypoints], supply N + 1 entries.
  /// Omit this field or pass null or an empty list to leave all stops unrestricted.
  ///
  /// [SupportedApproaches.curb] requests arrival on the local driving side.
  /// Use [SupportedApproaches.unrestricted] for stops without a restriction.
  /// With one intermediate stop, use `[SupportedApproaches.unrestricted,
  /// SupportedApproaches.curb]` to restrict only the destination.
  List<SupportedApproaches>? approaches;

  /// Specify if crossing an international border is expected for operations near border areas.
  /// When set to false, the API will prohibit routes going back & forth between countries.
  /// Consequently, routes within the same country will be preferred if they are feasible for the given set of destination or waypoints.
  /// When set to true, the routes will be allowed to go back & forth between countries as needed.
  ///
  /// This feature is available in North America region only. Please get in touch with support@nextbillion.ai to enquire/enable other areas.
  bool? crossBorder;

  /// Specify the total load per axle (including the weight of trailers and shipped goods) of the truck, in tonnes.
  /// When used, the service will return routes which are legally allowed to carry the load specified per axle.
  ///
  /// Please note this parameter is effective only when `mode=truck`.
  num? truckAxleLoad;

  /// Axle count, including trailers. The native Flexible API accepts 2..20.
  int? truckAxleCount;

  /// Offline trucks use the highest requested class. Cars require online routing.
  List<SupportedEmissionClass>? emissionClasses;

  /// Flexible routing fuel type. Applied offline for trucks only.
  SupportedFuelType? fuelType;

  /// Explicit ADR tunnel rule for Flexible trucks, independent of other cargo restrictions.
  TunnelRestrictionCode? tunnelRestrictionCode;

  /// Restriction policy for Flexible routes, including offline cars and trucks.
  bool? honorRestrictions;

  /// Possible values are: [taxi], [hov]
  String? allow;

  /// Specifies the types of road information to include in the route response.
  /// When provided, the API will return road-level details for the specified types.
  ///
  /// **Allowed Values:**
  /// - [SupportedRoadInfo.maxSpeed] - Include speed limit information
  /// - [SupportedRoadInfo.truckRoute] - Include truck route information
  /// - [SupportedRoadInfo.tollDistance] - Distance on tolled roads in meters
  /// - [SupportedRoadInfo.tollCost] - Estimated minimum and maximum charges
  /// - [SupportedRoadInfo.tollInfo] - Online toll names and locations
  /// - [SupportedRoadInfo.toll] - Toll segments
  ///
  /// Read toll results from [DirectionsRoute.toll] on each returned route.
  ///
  /// Multiple values can be specified simultaneously.
  /// Defaults to [[SupportedRoadInfo.maxSpeed]] if not explicitly set.
  List<SupportedRoadInfo>? roadInfo;

  /// The type of route to calculate. The default is [RouteType.fastest].
  /// The [RouteType.shortest] only available for [RouteRequestParams.option] set as [SupportedOption.flexible]
  RouteType? routeType;

  /// Prioritizes truck-friendly roads when calculating routes.
  /// This configuration aims to maximize truck-friendly road inclusion in the final route.
  ///
  /// **Requirements:**
  /// - Only effective when `option=flexible` and `mode=truck`
  /// - The `truck_type` setting is ineffective without this parameter
  ///
  /// **Allowed Values:**
  /// - [SupportedPrefer.truckRoute]
  SupportedPrefer? prefer;

  /// Specifies the types of truck for route calculation.
  /// This parameter works in conjunction with [prefer] parameter.
  ///
  /// **Requirements:**
  /// - Only effective when `option=flexible`, `mode=truck`, and `prefer=truck_route`
  ///
  /// **Allowed Values:**
  /// - [SupportedTruckType.rigidTruck] - Rigid truck type
  /// - [SupportedTruckType.semiTrailer] - Semi-trailer truck type
  /// - [SupportedTruckType.bDouble] - B-double truck type
  /// - [SupportedTruckType.roadTrain] - Road train truck type
  /// - [SupportedTruckType.genericTruck] - Generic truck type
  List<SupportedTruckType>? truckType;

  RouteRequestParams({
    required this.origin,
    required this.destination,
    this.altCount,
    this.alternatives,
    @Deprecated('This property is deprecated. Use [avoidType] instead.')
    this.avoid,
    this.avoidType,
    this.baseUrl,
    this.departureTime,
    this.key,
    this.language,
    this.mode,
    this.overview,
    this.simulation,
    this.truckWeight,
    this.truckSize,
    this.unit,
    this.waypoints,
    this.option = SupportedOption.flexible,
    this.geometry,
    this.hazmatType,
    this.approaches,
    this.crossBorder,
    this.truckAxleLoad,
    this.truckAxleCount,
    this.emissionClasses,
    this.fuelType,
    this.tunnelRestrictionCode,
    this.honorRestrictions,
    this.allow,
    this.roadInfo = const [SupportedRoadInfo.maxSpeed],
    this.routeType,
    this.prefer,
    this.truckType,
  })  : assert(
          mode != ValidModes.truck ||
              (truckWeight == null ||
                  (truckWeight >= 1 && truckWeight <= 100000)),
          'truckWeight must be between 1 and 100000 kg when mode is truck',
        ),
        assert(
          mode != ValidModes.truck ||
              (truckSize == null ||
                  (truckSize.length == 3 &&
                      truckSize[0] <= 1000 &&
                      truckSize[1] <= 5000 &&
                      truckSize[2] <= 5000)),
          'truckSize must have exactly 3 values [height, width, length] and must not exceed: height=1000 cm, width=5000 cm, length=5000 cm when mode is truck',
        );

  // Validate at dispatch because callers can edit waypoints and approaches
  // independently, including after restoring a cached route.
  void _validateApproaches() {
    final count = approaches?.length ?? 0;
    if (count == 0) return;
    final arrivals = (waypoints?.length ?? 0) + 1;
    if (count == arrivals) return;
    // Existing Android offline callers may supply an extra origin entry.
    // Preserve that list verbatim. Never pad requests that may go online.
    if (Platform.isAndroid && count == arrivals + 1) return;
    throw ArgumentError.value(count, 'approaches.length',
        'Expected $arrivals entries (one per waypoint plus the destination)');
  }

  static List<SupportedApproaches> _parseApproaches(Object? value) {
    if (value == null) return [];
    if (value is! List) {
      throw const FormatException('approaches must be an array');
    }
    return List.generate(value.length, (index) {
      final item = value[index];
      // A skipped arrival still occupies a position in the list.
      if (item == null || item == '') return SupportedApproaches.unrestricted;
      final approach =
          item is String ? SupportedApproaches.fromValue(item) : null;
      if (approach == null) {
        throw FormatException(
            'approaches[$index] must be curb, unrestricted, null or empty');
      }
      return approach;
    });
  }

  factory RouteRequestParams.fromJson(Map<String, dynamic> map) {
    if (map.isEmpty) {
      throw ArgumentError('RouteRequestParams cannot be empty. Received: $map');
    }

    LatLng parseLatLng(dynamic value) {
      if (value is List && value.length == 2) {
        final lat = value[1];
        final lng = value[0];
        if (lat is num && lng is num) {
          return LatLng(lat.toDouble(), lng.toDouble());
        }
      }
      throw ArgumentError('LatLng is invalid. Received: $value');
    }

    int? integer(String field) {
      final value = map[field];
      if (value == null) return null;
      return _wireInteger(value) ?? (throw FormatException('Invalid $field'));
    }

    final mode = ValidModes.fromValue(map['mode'] as String?);
    final weight = integer('truckWeight');
    if (mode == ValidModes.truck &&
        weight != null &&
        (weight < 0 || weight > 100000)) {
      throw const FormatException('Invalid truckWeight');
    }
    final axles = integer('truckAxleCount');
    if (axles != null && axles != 0 && (axles < 2 || axles > 20)) {
      throw const FormatException('Invalid truckAxleCount');
    }
    List<int>? parseTruckSize(Object? value) {
      if (value == null || (value is List && value.isEmpty)) return null;
      if (value is! List || (mode == ValidModes.truck && value.length != 3)) {
        throw const FormatException('Invalid truckSize');
      }
      return List.generate(value.length, (index) {
        final size = _wireInteger(value[index]);
        if (size == null || size <= 0 || size > (index == 0 ? 1000 : 5000)) {
          throw FormatException('Invalid truckSize[$index]');
        }
        return size;
      });
    }

    return RouteRequestParams(
      altCount: integer('altCount'),
      alternatives: map['alternatives'] as bool?,
      avoid: (map['avoid'] as List<dynamic>?)
          ?.map((x) => SupportedAvoid.values
              .where((e) => e.description == x)
              .firstOrNull)
          .whereType<SupportedAvoid>()
          .toList(),
      avoidType: (map['avoid'] as List?)?.map((x) => x.toString()).toList() ??
          (map['avoidType'] as List?)?.map((x) => x.toString()).toList() ??
          [],
      baseUrl: map['baseUrl'] as String?,
      departureTime: integer('departureTime'),
      destination: parseLatLng(map['destination']),
      key: map['key'] as String?,
      language: map['language'] as String?,
      mode: mode,
      origin: parseLatLng(map['origin']),
      overview: ValidOverview.fromValue(map['overview'] as String?),
      simulation: map['simulation'] as bool?,
      truckWeight: weight == 0 ? null : weight,
      truckSize: parseTruckSize(map['truckSize']),
      unit: SupportedUnits.fromValue(map['unit'] as String?),
      option: SupportedOption.fromValue(map['option'] as String?),
      geometry: SupportedGeometry.fromValue(map["geometry"] as String?),
      waypoints: (map['waypoints'] as List?)
              ?.map((point) => parseLatLng(point))
              .toList() ??
          [],
      hazmatType: (map['hazmatType'] as List<dynamic>?)
              ?.map((x) => SupportedHazmatType.fromValue(x as String?))
              .whereType<SupportedHazmatType>()
              .toList() ??
          [],
      approaches: _parseApproaches(map['approaches']),
      crossBorder: map['crossBorder'] as bool?,
      truckAxleLoad: (map['truckAxleLoad'] as num?)?.toDouble(),
      truckAxleCount: axles == 0 ? null : axles,
      emissionClasses: (map['emissionClasses'] as List?)
          ?.map((dynamic value) =>
              SupportedEmissionClass.fromValue(value as String?))
          .whereType<SupportedEmissionClass>()
          .toList(),
      fuelType: SupportedFuelType.fromValue(map['fuelType'] as String?),
      tunnelRestrictionCode: TunnelRestrictionCode.fromValue(
          map['tunnelRestrictionCode'] as String?),
      honorRestrictions: map['honorRestrictions'] as bool?,
      allow: map['allow'] as String?,
      roadInfo: (map['roadInfo'] as List<dynamic>?)
              ?.map((x) => SupportedRoadInfo.fromValue(x as String?))
              .whereType<SupportedRoadInfo>()
              .toList() ??
          [SupportedRoadInfo.maxSpeed],
      routeType: RouteType.fromValue(map['routeType'] as String?),
      prefer: SupportedPrefer.fromValue(map['prefer'] as String?),
      truckType: (map['truckType'] as List<dynamic>?)
              ?.map((x) => SupportedTruckType.fromValue(x as String?))
              .whereType<SupportedTruckType>()
              .toList() ??
          [],
    ).._nativeJson = _copyRouteMetadata(map, ['avoidType']);
  }

  Map<String, dynamic> toJson() {
    return _mergeRouteJson(_nativeJson, {
      'altCount': altCount,
      'alternatives': alternatives,
      // A decoded list is mirrored in the legacy field. Clearing the modern
      // list must not resurrect that snapshot.
      'avoid': avoidType?.isNotEmpty == true || _nativeJson?['avoid'] is List
          ? avoidType
          : avoid?.map((e) => e.description).toList(),
      'approaches': approaches?.map((e) => e.description).toList(),
      'baseUrl': baseUrl,
      'departureTime': departureTime,
      'destination': destination.toGeoJsonCoordinates(),
      'key': key,
      'language': language,
      'mode': mode?.description,
      'origin': origin.toGeoJsonCoordinates(),
      'overview': overview?.description,
      'simulation': simulation,
      'truckWeight': truckWeight,
      'truckSize': truckSize,
      'unit': unit?.description,
      'option': option?.description,
      'geometry': geometry?.description,
      'waypoints': waypoints?.map((e) => e.toGeoJsonCoordinates()).toList(),
      'hazmatType': hazmatType?.map((e) => e.description).toList(),
      'crossBorder': crossBorder,
      'truckAxleLoad': truckAxleLoad,
      'truckAxleCount': truckAxleCount,
      'emissionClasses': emissionClasses?.map((value) => value.name).toList(),
      'fuelType': fuelType?.name,
      'tunnelRestrictionCode': tunnelRestrictionCode?.code,
      'honorRestrictions': honorRestrictions,
      'allow': allow,
      'roadInfo': roadInfo?.map((e) => e.description).toList(),
      'routeType': routeType?.description,
      'prefer': prefer?.description,
      'truckType': truckType?.isNotEmpty == true
          ? truckType?.map((e) => e.description).toList()
          : null,
    });
  }
}
