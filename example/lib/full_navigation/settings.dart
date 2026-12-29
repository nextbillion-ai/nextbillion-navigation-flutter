import 'dart:ui';

import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

enum Vehicle { car, truck, taxi, bike, motorcycle }

const sourceLabels = {
  NavigationRouteMode.smart: 'Auto',
  NavigationRouteMode.onlineOnly: 'Online',
  NavigationRouteMode.offlineOnly: 'Offline',
  NavigationRouteMode.onlinePreferred: 'Prefer online',
  NavigationRouteMode.offlinePreferred: 'Prefer offline',
};

class Stop {
  final String name;
  final LatLng point;
  final bool curb;
  const Stop(this.name, this.point, {this.curb = false});
  Stop withCurb(bool value) => Stop(name, point, curb: value);
}

T _choice<T extends Enum>(List<T> options, Object? name, T fallback) =>
    options.firstWhere((v) => v.name == name, orElse: () => fallback);

Set<T> _selection<T extends Enum>(List<T> options, Object? saved) =>
    options.where((v) => saved is List && saved.contains(v.name)).toSet();

int? _int(Object? value) =>
    value is num && value.isFinite && value == value.toInt()
        ? value.toInt()
        : null;

Map<String, bool> _flags(Object? saved) {
  final flags = <String, bool>{};
  if (saved is Map) {
    for (final entry in saved.entries) {
      final key = entry.key;
      final value = entry.value;
      if (key is! String) continue;
      if (value is bool) flags[key] = value;
      if (value == 0 || value == 1) flags[key] = value == 1;
    }
  }
  return flags;
}

// Let the settings loader report corrupt vehicle data instead of silently
// sending a truck request without the saved vehicle dimensions.
T? _vehicleField<T extends Object>(Object? value) {
  if (value == null) return null;
  if (value is T) return value;
  throw const FormatException('Invalid saved truck settings');
}

int? _vehicleInt(Object? value, int min, int max) {
  if (value == null) return null;
  final number = _int(value);
  if (number == null || number < min || number > max) {
    throw const FormatException('Invalid saved truck number');
  }
  return number;
}

List<TruckProfile> _profiles(Object? value) => [
      for (final item in _vehicleField<List>(value) ?? const [])
        if (item is Map)
          TruckProfile.fromJson(item)
        else
          throw const FormatException('Invalid saved truck profile')
    ];

class TruckOptions {
  TruckOptions([Map json = const {}])
      : axleCount = _vehicleInt(json['count'], 2, 20),
        axleLoad = _vehicleField<num>(json['load']),
        fuel = SupportedFuelType.fromValue(_vehicleField<String>(json['fuel'])),
        tunnel = TunnelRestrictionCode.fromValue(
            _vehicleField<String>(json['tunnel'])),
        prefer = json['prefer'] == true,
        types = _selection(SupportedTruckType.values, json['types']),
        cargo = _selection(SupportedHazmatType.values, json['cargo']) {
    final load = axleLoad;
    if (load != null && (!load.isFinite || load <= 0)) {
      throw const FormatException('Invalid saved axle load');
    }
  }
  int? axleCount;
  num? axleLoad;
  SupportedFuelType? fuel;
  TunnelRestrictionCode? tunnel;
  bool prefer;
  final Set<SupportedTruckType> types;
  final Set<SupportedHazmatType> cargo;

  Map<String, dynamic> toJson() => {
        'count': axleCount,
        'load': axleLoad,
        'fuel': fuel?.name,
        'tunnel': tunnel?.code,
        'prefer': prefer,
        'types': types.map((v) => v.name).toList(),
        'cargo': cargo.map((v) => v.name).toList(),
      };
}

class TruckProfile {
  TruckProfile(this.name, {this.size, this.weight, this.routing});
  String name;
  List<int>? size;
  int? weight;
  TruckOptions? routing;

  factory TruckProfile.fromJson(Map json) {
    final size = _vehicleField<List>(json['size']);
    final name = json['name'];
    if (name is! String || (size != null && size.length != 3)) {
      throw const FormatException('Invalid saved truck profile');
    }
    final routing = _vehicleField<Map>(json['routing']);
    return TruckProfile(name,
        size: size == null
            ? null
            : [
                for (var i = 0; i < 3; i++)
                  _vehicleInt(size[i], 1, i == 0 ? 1000 : 5000) ??
                      (throw const FormatException('Invalid saved truck size'))
              ],
        weight: _vehicleInt(json['weight'], 1, 100000),
        routing: routing == null ? null : TruckOptions(routing));
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'size': size,
        'weight': weight,
        'routing': routing?.toJson(),
      };
}

/// Only preferences are stored. Coordinates, credentials and responses stay
/// out of the settings file.
class NavigationSettings {
  static const file = 'navigation-settings';
  NavigationSettings([Map json = const {}])
      : mode = _choice(NavigationRouteMode.values, json['mode'],
            NavigationRouteMode.smart),
        vehicle = _choice(Vehicle.values, json['vehicle'], Vehicle.car),
        network = _choice(OfflineDownloadNetworkPolicy.values, json['network'],
            OfflineDownloadNetworkPolicy.wifiOnly),
        style = _choice(
            NBMapStyleType.values, json['style'], NBMapStyleType.bright),
        theme = _choice(NavigationThemeMode.values, json['theme'],
            NavigationThemeMode.system),
        marker = _choice(LocationLayerRenderMode.values, json['marker'],
            LocationLayerRenderMode.gps),
        speedometerStyle = _choice(SpeedometerStyle.values,
            json['speedometerStyle'], SpeedometerStyle.circle),
        geometry = _choice(SupportedGeometry.values, json['geometry'],
            SupportedGeometry.polyline6),
        overview =
            _choice(ValidOverview.values, json['overview'], ValidOverview.full),
        emissions =
            _selection(SupportedEmissionClass.values, json['emissions']),
        roadInfo = _selection(
            SupportedRoadInfo.values, json['roadInfo'] ?? ['maxSpeed']),
        avoid = json['avoid'] is List
            ? (json['avoid'] as List).whereType<String>().toSet()
            : {},
        profiles = _profiles(json['profiles']),
        defaults = TruckOptions(_vehicleField<Map>(json['defaults']) ?? {}),
        profileIndex = _int(json['profileIndex']),
        flags = _flags(json['flags']),
        language = const ['auto', 'en', 'fr', 'de', 'id', 'zh-Hans']
                .contains(json['language'])
            ? json['language']
            : 'auto',
        units = const ['metric', 'imperial'].contains(json['units'])
            ? json['units']
            : 'auto',
        access = const ['taxi', 'hov'].contains(json['access'])
            ? json['access']
            : 'none',
        alternatives = _int(json['alternatives']) ?? 2,
        departureTime = _int(json['departureTime']),
        lineColor = _int(json['lineColor']) ?? 0xff3264d8,
        lineScale = json['lineScale'] is num
            ? (json['lineScale'] as num).toDouble()
            : 0.7 {
    if (profile == null) profileIndex = null;
    if (alternatives < 0 || alternatives > 3) alternatives = 2;
    if (!lineScale.isFinite || lineScale < 0.4 || lineScale > 1.6) {
      lineScale = 0.7;
    }
  }

  NavigationRouteMode mode;
  Vehicle vehicle;
  OfflineDownloadNetworkPolicy network;
  NBMapStyleType style;
  NavigationThemeMode theme;
  LocationLayerRenderMode marker;
  SpeedometerStyle speedometerStyle;
  SupportedGeometry geometry;
  ValidOverview overview;
  final Set<SupportedEmissionClass> emissions;
  final Set<SupportedRoadInfo> roadInfo;
  final Set<String> avoid;
  final List<TruckProfile> profiles;
  TruckOptions defaults;
  int? profileIndex;
  final Map<String, bool> flags;
  String language, units, access;
  int alternatives, lineColor;
  double lineScale;
  int? departureTime;

  Map<String, dynamic> toJson() => {
        'mode': mode.name,
        'vehicle': vehicle.name,
        'network': network.name,
        'style': style.name,
        'theme': theme.name,
        'marker': marker.name,
        'speedometerStyle': speedometerStyle.name,
        'geometry': geometry.name,
        'overview': overview.name,
        'emissions': emissions.map((v) => v.name).toList(),
        'roadInfo': roadInfo.map((v) => v.name).toList(),
        'avoid': avoid.toList(),
        'profiles': profiles.map((v) => v.toJson()).toList(),
        'defaults': defaults.toJson(),
        'profileIndex': profileIndex,
        'flags': {...flags},
        'language': language,
        'units': units,
        'access': access,
        'alternatives': alternatives,
        'departureTime': departureTime,
        'lineScale': lineScale,
        'lineColor': lineColor,
      };

  bool enabled(String key) =>
      flags[key] ??
      const {
        'showRegions',
        'simulate',
        'dissolve',
        'speedometer',
        'arrival',
        'tunnel',
      }.contains(key);
  bool get tomTom => !enabled('mapTiler');
  OfflineDataSource get provider => enabled('orbis')
      ? OfflineDataSource.tomTomOrbis
      : OfflineDataSource.tomTom;
  WellKnownTileServer get tileServer => !tomTom
      ? WellKnownTileServer.nbMapTiler
      : enabled('orbis')
          ? WellKnownTileServer.nbTomtomOrbis
          : WellKnownTileServer.nbTomtom;

  bool get supportsEmissions => onlineFlexible || vehicle == Vehicle.truck;
  bool get supportsRestrictions =>
      flexible &&
      (online ||
          vehicle == Vehicle.truck ||
          vehicle == Vehicle.car ||
          vehicle == Vehicle.taxi);

  bool supportsInfo(SupportedRoadInfo field) => switch (field) {
        SupportedRoadInfo.maxSpeed => true,
        SupportedRoadInfo.truckRoute => vehicle == Vehicle.truck,
        SupportedRoadInfo.tollCost ||
        SupportedRoadInfo.tollInfo =>
          onlineFlexible,
        SupportedRoadInfo.toll ||
        SupportedRoadInfo.tollDistance =>
          onlineFlexible || source != NavigationRouteMode.onlineOnly,
      };

  // MapTiler is online only. Keep the chosen mode for a switch back to TomTom.
  NavigationRouteMode get source =>
      tomTom ? mode : NavigationRouteMode.onlineOnly;
  bool get online => source != NavigationRouteMode.offlineOnly;
  bool get flexible => vehicle != Vehicle.car || !enabled('fast');
  bool get onlineFlexible => online && flexible;
  bool get shortest => flexible && enabled('shortest');
  bool get customPrecision =>
      !flexible && source == NavigationRouteMode.onlineOnly;
  TruckProfile? get profile {
    final index = profileIndex;
    return index != null && index >= 0 && index < profiles.length
        ? profiles[index]
        : null;
  }

  TruckOptions get truck => profile?.routing ?? defaults;

  SupportedUnits unitFor(Locale locale) => units == 'auto'
      ? (const {'US', 'LR', 'MM'}.contains(locale.countryCode)
          ? SupportedUnits.imperial
          : SupportedUnits.metric)
      : SupportedUnits.fromValue(units);

  static const basicAvoids = ['highway', 'toll', 'ferry', 'none'];
  static const extraAvoids = [
    'uturn',
    'sharp_turn',
    'service_road',
    'left_turn',
    'right_turn',
    'tunnel'
  ];

  static bool onlineOnlyAvoid(String value) => value.startsWith('geofence_id:');

  // Mixed policies share one request. Keep online options for the online
  // provider and check the actual route source when presenting the result.
  bool supportsAvoid(String value) =>
      basicAvoids.contains(value) ||
      (flexible && (online || !onlineOnlyAvoid(value)));

  Iterable<String> get customAvoids =>
      avoid.where((v) => v.contains(':') && supportsAvoid(v));

  RouteRequestParams request(List<Stop> stops, Locale locale,
      {String? baseUrl}) {
    final arrivals = stops.skip(1);
    final isTruck = vehicle == Vehicle.truck;
    final preferred = isTruck && truck.prefer;
    final avoids = avoid.where(supportsAvoid).toList();
    final info = roadInfo.where(supportsInfo).toList();
    return RouteRequestParams(
      origin: stops.first.point,
      destination: stops.last.point,
      waypoints:
          stops.sublist(1, stops.length - 1).map((s) => s.point).toList(),
      approaches: arrivals.any((s) => s.curb)
          ? arrivals
              .map((s) => s.curb
                  ? SupportedApproaches.curb
                  : SupportedApproaches.unrestricted)
              .toList()
          : null,
      baseUrl: baseUrl,
      mode: vehicle == Vehicle.taxi
          ? ValidModes.car
          : ValidModes.values.byName(vehicle.name),
      option: flexible ? SupportedOption.flexible : SupportedOption.fast,
      routeType:
          flexible ? (shortest ? RouteType.shortest : RouteType.fastest) : null,
      geometry: customPrecision ? geometry : SupportedGeometry.polyline6,
      overview: overview,
      unit: unitFor(locale),
      language: language == 'auto'
          ? (locale.languageCode == 'in' ? 'id' : locale.languageCode)
          : language,
      alternatives: alternatives > 0,
      altCount: alternatives,
      simulation: enabled('simulate'),
      departureTime: flexible ? departureTime : null,
      crossBorder: flexible ? enabled('crossBorder') : null,
      avoidType: shortest || avoids.isEmpty ? null : avoids,
      allow: vehicle == Vehicle.taxi
          ? 'taxi'
          : vehicle == Vehicle.car && access != 'none'
              ? access
              : null,
      roadInfo: info,
      honorRestrictions: supportsRestrictions ? enabled('honor') : null,
      emissionClasses:
          supportsEmissions && emissions.isNotEmpty ? emissions.toList() : null,
      fuelType: isTruck ? truck.fuel : null,
      tunnelRestrictionCode: isTruck ? truck.tunnel : null,
      truckSize: isTruck ? profile?.size : null,
      truckWeight: isTruck ? profile?.weight : null,
      truckAxleCount: isTruck ? truck.axleCount : null,
      truckAxleLoad: isTruck ? truck.axleLoad : null,
      hazmatType:
          isTruck && truck.cargo.isNotEmpty ? truck.cargo.toList() : null,
      prefer: preferred ? SupportedPrefer.truckRoute : null,
      truckType:
          preferred && truck.types.isNotEmpty ? truck.types.toList() : null,
    );
  }

  RouteLineProperties get line => RouteLineProperties(
        routeDefaultColor: Color(lineColor),
        routeShieldColor: Color(lineColor),
        durationSymbolPrimaryBackgroundColor: Color(lineColor),
        routeScale: lineScale,
        alternativeRouteScale: lineScale,
      );

  NavigationLauncherConfig launch(List<DirectionsRoute> routes, int index,
          {String? mapUrl}) =>
      NavigationLauncherConfig(
          route: routes[index],
          routes: routes,
          themeMode: theme,
          locationLayerRenderMode: marker,
          shouldSimulateRoute: enabled('simulate'),
          enableDissolvedRouteLine: enabled('dissolve'),
          useCustomNavigationStyle: enabled('custom'),
          showSpeedometer: enabled('speedometer'),
          speedometerStyle: speedometerStyle,
          showArriveDialog: enabled('arrival'),
          darkModeInTunnel: enabled('tunnel'),
          navigationMapStyleUrl: mapUrl);
}
