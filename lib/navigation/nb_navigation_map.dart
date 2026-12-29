part of '../nb_navigation_flutter.dart';

typedef OnRouteSelectedCallback = void Function(int selectedRouteIndex);

class NavNextBillionMap implements NavigationMap {
  late MapController controller;
  late IAssetManager assetManager;

  MapRouteLayerProvider routeLayerProvider = MapRouteLayerProvider();
  Map<String, LayerProperties> routeLayers = {};

  RouteLineProperties routeLineProperties;
  List<List<LatLng>> routeLines = [];

  OnRouteSelectedCallback? _onRouteSelectedCallback;
  OnRouteSelectedCallback? get onRerouteFailureCallback =>
      _onRouteSelectedCallback;

  bool _isIndependentRoute = false;
  int _primaryRouteIndex = 0;
  final List<DirectionsRoute> _routes = [];
  bool _disposed = false;
  int _revision = 0;

  bool _current(int revision) =>
      revision == _revision && !_disposed && !controller.disposed;

  NavNextBillionMap._create(this.controller,
      {this.routeLineProperties = const RouteLineProperties()});

  static Future<NavNextBillionMap> create(NextbillionMapController controller,
      {RouteLineProperties routeLineProperties =
          const RouteLineProperties()}) async {
    final MapController mapController =
        NextbillionMapControllerWrapper(controller);
    final navMap = NavNextBillionMap._create(mapController,
        routeLineProperties: routeLineProperties);
    navMap.assetManager = AssetManager();
    await navMap.initGeoJsonSource();
    return navMap;
  }

  @visibleForTesting
  static Future<NavNextBillionMap> createWithAssetManager(
      MapController mapController, IAssetManager assetManager,
      {RouteLineProperties routeLineProperties =
          const RouteLineProperties()}) async {
    final navMap = NavNextBillionMap._create(mapController,
        routeLineProperties: routeLineProperties);
    navMap.assetManager = assetManager;
    await navMap.initGeoJsonSource();
    return navMap;
  }

  @override
  Future<void> initGeoJsonSource() async {
    if (_disposed || controller.disposed) {
      return;
    }
    await _removePreviousSource();
    await _prepareSources();
    await _loadAssetImage();
    await initRouteLayers();
    _addListeners();
  }

  Future<void> _removePreviousSource() async {
    if (_disposed || controller.disposed) {
      return;
    }
    await safeRemoveLayer(routeShieldLayerId);
    await safeRemoveLayer(routeLayerId);
    await safeRemoveLayer(waypointLayerId);
    await safeRemoveLayer(routeDurationLayerId);

    await safeRemoveSource(routeShieldSourceId);
    await safeRemoveSource(routeSourceId);
    await safeRemoveSource(waypointSourceId);
    await safeRemoveSource(routeDurationSourceId);
  }

  Future<void> _prepareSources() async {
    if (_disposed || controller.disposed) {
      return;
    }

    await safeAddGeoJsonSource(routeShieldSourceId, buildFeatureCollection([]));
    await safeAddGeoJsonSource(routeSourceId, buildFeatureCollection([]));
    await safeAddGeoJsonSource(waypointSourceId, buildFeatureCollection([]));
    await safeAddGeoJsonSource(
        routeDurationSourceId, buildFeatureCollection([]));
  }

  Future<void> _loadAssetImage() async {
    if (_disposed || controller.disposed) {
      return;
    }
    final origin =
        await assetManager.load(routeLineProperties.originMarkerName);
    if (_disposed || controller.disposed) {
      return;
    }
    final destination =
        await assetManager.load(routeLineProperties.destinationMarkerName);
    if (_disposed || controller.disposed) {
      return;
    }
    await controller.addImage(originMarkerName, origin);
    if (_disposed || controller.disposed) {
      return;
    }
    await controller.addImage(destinationMarkerName, destination);
  }

  /// add route shield layer, route layer, waypoint layer and route duration layer
  @override
  Future<void> initRouteLayers() async {
    if (_disposed || controller.disposed) {
      return;
    }
    final String? belowLayer = await controller.findBelowLayerId(
        [nbmapLocationId, highwayShieldLayerId, nbmapAnnotationId]);

    final LineLayerProperties routeShieldLayer =
        routeLayerProvider.initializeRouteShieldLayer(
      routeLineProperties.routeScale,
      routeLineProperties.alternativeRouteScale,
      routeLineProperties.routeShieldColor,
      routeLineProperties.alternativeRouteShieldColor,
    );

    if (_disposed || controller.disposed) {
      return;
    }
    await controller.addLineLayer(
        routeShieldSourceId, routeShieldLayerId, routeShieldLayer,
        belowLayerId: belowLayer);

    routeLayers[routeShieldLayerId] = routeShieldLayer;

    final LineLayerProperties routeLayer =
        routeLayerProvider.initializeRouteLayer(
      routeLineProperties.routeScale,
      routeLineProperties.alternativeRouteScale,
      routeLineProperties.routeDefaultColor,
      routeLineProperties.alternativeRouteDefaultColor,
      routeLineProperties.routeModerateColor,
      routeLineProperties.routeHeavyColor,
      routeLineProperties.routeSevereColor,
      routeLineProperties.alternativeRouteModerateColor,
      routeLineProperties.alternativeRouteHeavyColor,
      routeLineProperties.alternativeRouteSevereColor,
    );

    if (_disposed || controller.disposed) {
      return;
    }
    await controller.addLineLayer(routeSourceId, routeLayerId, routeLayer,
        belowLayerId: belowLayer);

    routeLayers[routeLayerId] = routeLayer;

    final SymbolLayerProperties wayPointLayer = routeLayerProvider
        .initializeWayPointLayer(originMarkerName, destinationMarkerName);
    if (_disposed || controller.disposed) {
      return;
    }
    await controller.addSymbolLayer(
        waypointSourceId, waypointLayerId, wayPointLayer);

    final SymbolLayerProperties durationSymbolLayer =
        routeLayerProvider.initializeDurationSymbolLayer();

    if (_disposed || controller.disposed) {
      return;
    }
    await controller.addSymbolLayer(
        routeDurationSourceId, routeDurationLayerId, durationSymbolLayer,
        belowLayerId: nbmapWaynameLayer);

    routeLayers[routeDurationLayerId] = durationSymbolLayer;
  }

  /// Draws the route on the map based on the provided [routes].
  /// it clears the previous route before drawing the new one.
  /// and then draws the route line, waypoints, and route duration symbol.
  /// The [primaryRouteIndex] parameter is used to determine the primary route to be drawn. Default is 0.
  @override
  Future<void> drawRoute(List<DirectionsRoute> routes,
          {int primaryRouteIndex = 0}) =>
      _draw(routes, primaryRouteIndex, independent: false);

  /// Draw routes with independent origin and destination markers.
  @override
  Future<void> drawIndependentRoutes(List<DirectionsRoute> routes,
          {int primaryRouteIndex = 0}) =>
      _draw(routes, primaryRouteIndex, independent: true);

  Future<void> _draw(List<DirectionsRoute> routes, int index,
      {required bool independent}) async {
    assert(index >= 0 && index < routes.length,
        'primaryRouteIndex must refer to a route.');
    if (_disposed ||
        controller.disposed ||
        index < 0 ||
        index >= routes.length) {
      return;
    }
    // Snapshot before yielding. A caller can replace or clear its list while
    // the native map is updating its sources.
    final snapshot = List<DirectionsRoute>.of(routes);
    final revision = ++_revision;
    await _reset(revision);
    if (!_current(revision)) return;
    _routes.addAll(snapshot);
    _primaryRouteIndex = index;
    _isIndependentRoute = independent;
    await _drawRoutesFeatureCollections(revision);
    if (!_current(revision)) return;
    if (independent) {
      await _drawWayPointsWithRoutes(revision);
    } else {
      await _drawWayPoints(revision);
    }
    if (_current(revision)) await _drawRouteDurationSymbol(revision);
  }

  Future<void> _drawRoutesFeatureCollections(int revision) async {
    if (_disposed || controller.disposed) {
      return;
    }
    final List<Map<String, dynamic>> routeLineFeatures = [];
    final List<Map<String, dynamic>> primaryRouteFeatures = [];

    for (int i = 0; i < _routes.length; i++) {
      final DirectionsRoute route = _routes[i];
      final bool isPrimary = i == _primaryRouteIndex;

      final List<Map<String, dynamic>> geoJson =
          _buildCongestionFeatureCollection(route, isPrimary);

      if (isPrimary) {
        primaryRouteFeatures.addAll(geoJson);
      } else {
        routeLineFeatures.addAll(geoJson);
      }
    }

    // Add the primary route's GeoJSON features at the beginning
    routeLineFeatures.insertAll(0, primaryRouteFeatures);

    if (routeLineFeatures.isEmpty) {
      return;
    }

    final List<Map<String, dynamic>> reversed =
        routeLineFeatures.reversed.toList();
    await safeSetGeoJsonSource(
        routeShieldSourceId, buildFeatureCollection(reversed));
    if (!_current(revision)) return;
    await safeSetGeoJsonSource(routeSourceId, buildFeatureCollection(reversed));
  }

  List<Map<String, dynamic>> _buildCongestionFeatureCollection(
      DirectionsRoute route, bool isPrimary) {
    final line = decode(route.geometry ?? '', route.effectiveGeometryPrecision);
    // Keep an index for every alternative, including overview=none.
    routeLines.add(line);
    if (line.length < 2) return [];
    return _buildCongestionFeatureFromRoute(line, route.congestion, isPrimary);
  }

  List<Map<String, dynamic>> _buildCongestionFeatureFromRoute(
    List<LatLng> coordinates,
    List<CongestionLevel>? congestion,
    bool isPrimary,
  ) {
    final List<Map<String, dynamic>> congestionFeatures = [];

    if (congestion == null ||
        congestion.isEmpty ||
        congestion.length > coordinates.length - 1) {
      final Map<String, dynamic> json =
          Line("routeLine", LineOptions(geometry: coordinates)).toGeoJson();
      final Map<String, dynamic> properties =
          json["properties"] as Map<String, dynamic>;
      properties[primaryRoutePropertyKey] = isPrimary ? "true" : "false";
      json["properties"] = properties;
      congestionFeatures.add(json);
      return congestionFeatures;
    }

    // Each level belongs to an edge. Consecutive runs share their end
    // vertex. Missing trailing levels must never shorten the route.
    var start = 0;
    var level = congestion.first;
    for (var end = 1; end < coordinates.length; end++) {
      final next =
          end < congestion.length ? congestion[end] : CongestionLevel.unknown;
      if (end < coordinates.length - 1 && level == next) continue;
      final segment = coordinates.sublist(start, end + 1);
      final geoJson =
          Line("routeLine", LineOptions(geometry: segment)).toGeoJson();
      geoJson["properties"] = {
        congestionPropertyKey: level.description,
        primaryRoutePropertyKey: isPrimary.toString()
      };
      congestionFeatures.add(geoJson);
      start = end;
      level = next;
    }
    return congestionFeatures;
  }

  Future<void> _drawWayPoints(int revision) async {
    if (_disposed || controller.disposed) {
      return;
    }
    if (_routes.isEmpty) {
      return;
    }
    final route = _routes[_primaryRouteIndex];
    final List<Map<String, dynamic>> wayPoints = [];
    _addWaypoint(wayPoints, _start(route), originMarkerName);
    await _addIntermediaryWaypoints(wayPoints, route, revision);
    if (!_current(revision)) return;
    _addWaypoint(wayPoints, _end(route), destinationMarkerName);

    await safeSetGeoJsonSource(
        waypointSourceId, buildFeatureCollection(wayPoints));
  }

  Future<void> _drawWayPointsWithRoutes(int revision) async {
    if (_disposed || controller.disposed) {
      return;
    }

    final List<Map<String, dynamic>> wayPoints = [];
    final DirectionsRoute primaryRoute = _routes[_primaryRouteIndex];
    final origin = _start(primaryRoute);
    final destination = _end(primaryRoute);

    _addWaypoint(wayPoints, origin, originMarkerName);
    await _addIntermediaryWaypoints(wayPoints, primaryRoute, revision);
    if (!_current(revision)) return;
    _addWaypoint(wayPoints, destination, destinationMarkerName);

    for (final route in _routes) {
      final startCoordinate = _start(route);
      final endCoordinate = _end(route);

      if (!_coordinatesEqual(startCoordinate, origin)) {
        _addWaypoint(wayPoints, startCoordinate, originMarkerName);
      }

      if (!_coordinatesEqual(endCoordinate, destination)) {
        _addWaypoint(wayPoints, endCoordinate, destinationMarkerName);
      }
    }

    await safeSetGeoJsonSource(
        waypointSourceId, buildFeatureCollection(wayPoints));
  }

  Coordinate? _start(DirectionsRoute route) =>
      route.legs.firstOrNull?.steps?.firstOrNull?.maneuver?.coordinate;

  Coordinate? _end(DirectionsRoute route) =>
      route.legs.lastOrNull?.steps?.lastOrNull?.maneuver?.coordinate;

  void _addWaypoint(List<Map<String, dynamic>> wayPoints,
      Coordinate? coordinate, String markerName) {
    if (coordinate != null) {
      final waypointGeo = _generateWaypointSymbolGeo(coordinate, markerName);
      wayPoints.add(waypointGeo);
    }
  }

  Future<void> _addIntermediaryWaypoints(List<Map<String, dynamic>> wayPoints,
      DirectionsRoute route, int revision) async {
    for (int i = 0; i < route.legs.length - 1; i++) {
      final Leg leg = route.legs[i];
      final Coordinate? destination =
          leg.steps?.lastOrNull?.maneuver?.coordinate;
      if (destination != null) {
        final String waypointName = "$destinationMarkerName${i + 1}";
        _addWaypoint(wayPoints, destination, waypointName);
        if (_disposed || controller.disposed) {
          return;
        }
        await _buildWaypointNumberView(waypointName, i + 1, revision);
        if (!_current(revision)) return;
      }
    }
  }

  bool _coordinatesEqual(Coordinate? coord1, Coordinate? coord2) {
    if (coord1 == null || coord2 == null) {
      return false;
    }
    return coord1.latitude == coord2.latitude &&
        coord1.longitude == coord2.longitude;
  }

  Map<String, dynamic> _generateWaypointSymbolGeo(
      Coordinate coordinate, String propertiesValue) {
    final SymbolOptions coordinateSymbol = SymbolOptions(
        geometry: LatLng(coordinate.latitude, coordinate.longitude));
    final Map<String, dynamic> coordinateGeo = coordinateSymbol.toGeoJson();
    final Map<String, dynamic> properties =
        coordinateGeo["properties"] as Map<String, dynamic>;
    properties[waypointPropertyKey] = propertiesValue;
    coordinateGeo["properties"] = properties;
    return coordinateGeo;
  }

  Future<void> _buildWaypointNumberView(
      String waypointName, int index, int revision) async {
    if (!_current(revision)) {
      return;
    }
    final image = await NBNavigation.captureRouteWaypoints(index);
    if (!_current(revision)) {
      return;
    }
    if (image != null) {
      await controller.addImage(waypointName, image);
    }
  }

  Future<void> _drawRouteDurationSymbol(int revision) async {
    if (_disposed || controller.disposed) {
      return;
    }
    final List<Map<String, dynamic>> durationSymbols = [];
    for (int i = 0; i < _routes.length; i++) {
      final DirectionsRoute route = _routes[i];
      final bool isPrimary = i == _primaryRouteIndex;
      final line = routeLines[i];
      if (line.length < 2) continue;
      final LatLng centerPoint = line[line.length ~/ 2];
      final SymbolOptions durationSymbol = SymbolOptions(
          geometry: LatLng(centerPoint.latitude, centerPoint.longitude));
      final Map<String, dynamic> geoJson = durationSymbol.toGeoJson();
      final Map<String, dynamic> properties =
          geoJson["properties"] as Map<String, dynamic>;
      properties[primaryRoutePropertyKey] = isPrimary ? "true" : "false";
      final String durationSymbolKey = "ROUTE_DURATION_SYMBOL_ICON_KEY$i";
      properties[routeDurationSymbolIconKey] = durationSymbolKey;
      geoJson["properties"] = properties;
      durationSymbols.add(geoJson);
      if (_disposed || controller.disposed) {
        return;
      }
      await _setRouteDurationSymbol(durationSymbolKey, i, route, revision);
      if (!_current(revision)) return;
    }
    await safeSetGeoJsonSource(
        routeDurationSourceId, buildFeatureCollection(durationSymbols));
  }

  Future<void> _setRouteDurationSymbol(String durationSymbolKey, int index,
      DirectionsRoute route, int revision) async {
    if (!_current(revision)) {
      return;
    }
    final image = await NBNavigation.captureRouteDurationSymbol(
        route, index == _primaryRouteIndex);

    if (!_current(revision)) {
      return;
    }
    if (image != null) {
      await controller.addImage(durationSymbolKey, image);
    }
  }

  /// Adds a listener for route selection.
  /// The [clickedPoint] represents the point clicked on the map.
  /// The [onRouteSelectedCallback] will be invoked when a route is selected.
  @override
  void addRouteSelectedListener(
      OnRouteSelectedCallback onRouteSelectedCallback) {
    _onRouteSelectedCallback = onRouteSelectedCallback;
  }

  /// Removes the listener for route selection.
  @override
  void removeRouteSelectedListener() {
    _onRouteSelectedCallback = null;
  }

  /// Toggles the visibility of alternative routes on the map.
  /// The [alternativeVisible] parameter determines whether alternative routes should be visible or not.
  @override
  Future<void> toggleAlternativeVisibilityWith(bool alternativeVisible) async {
    if (_disposed || controller.disposed) {
      return;
    }

    for (final entry in routeLayers.entries) {
      if (entry.key == routeShieldLayerId ||
          entry.key == routeLayerId ||
          entry.key == routeDurationLayerId) {
        if (alternativeVisible) {
          if (_disposed || controller.disposed) {
            return;
          }
          Platform.isIOS
              ? await controller
                  .setFilter(entry.key, ['<=', primaryRoutePropertyKey, 'true'])
              : await controller.setFilter(entry.key, ['literal', true]);
        } else {
          if (_disposed || controller.disposed) {
            return;
          }
          await controller
              .setFilter(entry.key, ['==', primaryRoutePropertyKey, 'true']);
        }
      }
    }
  }

  /// Toggles the visibility of the duration symbol on the map.
  /// The [durationSymbolVisible] parameter determines whether the duration symbol should be visible or not.
  @override
  void toggleDurationSymbolVisibilityWith(bool durationSymbolVisible) {
    if (_disposed || controller.disposed) {
      return;
    }
    controller.setVisibility(routeDurationLayerId, durationSymbolVisible);
  }

  /// Clears the currently displayed route from the map.
  @override
  Future<void> clearRoute() => _reset(++_revision);

  Future<void> _reset(int revision) async {
    routeLines.clear();
    _primaryRouteIndex = 0;
    _routes.clear();
    _isIndependentRoute = false;
    await _clearSources(revision);
  }

  Future<void> clearSources() => _clearSources(++_revision);

  Future<void> _clearSources(int revision) async {
    for (final source in [
      routeShieldSourceId,
      routeSourceId,
      waypointSourceId,
      routeDurationSourceId
    ]) {
      if (!_current(revision)) return;
      await safeSetGeoJsonSource(source, buildFeatureCollection([]));
    }
  }

  void _addListeners() {
    if (_disposed || controller.disposed) {
      return;
    }
    controller.onFeatureTapped.remove(_onFeatureTapped);
    controller.onFeatureTapped.add(_onFeatureTapped);
  }

  void _onFeatureTapped(dynamic id, Point<double> point, LatLng coordinates) {
    if (!_disposed && id == 'routeLine') _findRouteSelectedIndex(coordinates);
  }

  /// Releases this route overlay's callbacks without disposing its map owner.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    controller.onFeatureTapped.remove(_onFeatureTapped);
    _onRouteSelectedCallback = null;
    _routes.clear();
    routeLines.clear();
  }

  Future<void> _findRouteSelectedIndex(LatLng clickedPoint) async {
    if (routeLines.length < 2) {
      return;
    }
    try {
      final revision = _revision;
      final visible = [
        for (var i = 0; i < routeLines.length; i++)
          if (routeLines[i].length >= 2) i
      ];
      if (visible.isEmpty) return;
      final selected = await NBNavigation._nbNavigationPlatform
          .findSelectedRouteIndex(
              clickedPoint, [for (final i in visible) routeLines[i]]);
      if (!_current(revision) ||
          selected == null ||
          selected < 0 ||
          selected >= visible.length) {
        return;
      }
      final routeIndex = visible[selected];
      if (routeIndex < routeLines.length && routeIndex != _primaryRouteIndex) {
        final drawing =
            _draw(_routes, routeIndex, independent: _isIndependentRoute);
        final nextRevision = _revision;
        await drawing;
        if (_current(nextRevision)) {
          _onRouteSelectedCallback?.call(routeIndex);
        }
      }
    } catch (error) {
      if (kDebugMode) debugPrint('Unable to select route: $error');
    }
  }

  Future safeRemoveLayer(String layerId) async {
    if (!_disposed && !controller.disposed) {
      await controller.removeLayer(layerId);
    }
  }

  Future safeRemoveSource(String sourceId) async {
    if (!_disposed && !controller.disposed) {
      await controller.removeSource(sourceId);
    }
  }

  Future safeAddGeoJsonSource(
      String sourceId, Map<String, dynamic> geoJson) async {
    if (!_disposed && !controller.disposed) {
      await controller.addGeoJsonSource(sourceId, geoJson);
    }
  }

  Future safeSetGeoJsonSource(
      String sourceId, Map<String, dynamic> geoJson) async {
    if (!_disposed && !controller.disposed) {
      await controller.setGeoJsonSource(sourceId, geoJson);
    }
  }

  /// Returns the primary route index.
  int retrievePrimaryRouteIndex() {
    return _primaryRouteIndex;
  }

  /// Returns the list of routes.
  List<DirectionsRoute> retrieveRoutes() {
    return _routes;
  }
}
