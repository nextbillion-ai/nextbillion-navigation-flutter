part of '../nb_navigation_flutter.dart';

class NBNavigationMethodChannel extends NBNavigationPlatform {
  MethodChannel _channel =
      NBNavigationMethodChannelsFactory.nbNavigationChannel;

  NBNavigationMethodChannel() {
    _channel.setMethodCallHandler(handleMethodCall);
  }

  @visibleForTesting
  void setMethodChannel(MethodChannel channel) {
    _channel = channel;
    _channel.setMethodCallHandler(handleMethodCall);
  }

  @visibleForTesting
  Future<dynamic> handleMethodCall(MethodCall call) async {
    switch (call.method) {
      case NBNavigationLauncherMethodID.nbOnNavigationExit:
        final arguments = call.arguments;
        if (arguments is Map) {
          final bool? shouldRefreshRoute =
              arguments["shouldRefreshRoute"] as bool?;
          final int? remainingWaypoints =
              arguments["remainingWaypoints"] as int?;
          if (shouldRefreshRoute != null && remainingWaypoints != null) {
            navigationExitCallback?.call(
                arguments["shouldRefreshRoute"] as bool,
                arguments["remainingWaypoints"] as int);
          }
        }
      default:
        throw MissingPluginException();
    }
  }

  @override
  Future<DirectionsRouteResponse> fetchRoute(
      RouteRequestParams routeRequestParams) async {
    final requestedOption = routeRequestParams.option;
    final dynamic result = await _channel.invokeMethod(
        NBRouteMethodID.nbFetchRouteMethod, jsonEncode(routeRequestParams));
    Object? payload = result;
    if (payload is String) {
      try {
        payload = jsonDecode(payload);
      } on FormatException {
        return _invalidResponse();
      }
    }
    if (payload is! Map) return _invalidResponse();
    return _handleRouteResult(payload, requestedOption);
  }

  DirectionsRouteResponse _invalidResponse() => DirectionsRouteResponse(
      errorCode: -1,
      message: 'Invalid native route response',
      errorDetails: const {'code': 'INVALID_RESPONSE'});

  DirectionsRouteResponse _handleRouteResult(
      Map<dynamic, dynamic> result, SupportedOption? requestedOption) {
    final rows = result['routeResult'];
    final errorCode = _wireInteger(result['errorCode']);
    final message = result['message'];
    final shared = result['routeOptions'];
    final details = result['errorDetails'];
    if ((rows != null && rows is! List) ||
        (result['errorCode'] != null && errorCode == null) ||
        (message != null && message is! String) ||
        (shared != null && shared is! Map) ||
        (details != null && details is! Map)) {
      return _invalidResponse();
    }
    final routeJson = rows is List ? rows : const [];
    final routeRequest = shared is Map
        ? shared.map((key, value) => MapEntry(key.toString(), value))
        : <String, dynamic>{};

    final List<DirectionsRoute> routes = [];
    final skipped = <int>[];
    for (var i = 0; i < routeJson.length; i++) {
      try {
        final routeMap =
            jsonDecode(routeJson[i] as String) as Map<String, dynamic>;
        // The shared iOS options come from the first route. Use them only
        // as defaults for bridges that omit per-route attributes.
        final nativeOptions = routeMap['routeOptions'];
        final options = {
          ...routeRequest,
          if (nativeOptions is Map) ...nativeOptions.cast<String, dynamic>(),
        };
        if (options.isNotEmpty) {
          // Older Android bridges omitted the null fast-provider sentinel.
          if (options['option'] == null && requestedOption != null) {
            options['option'] = requestedOption.description;
          }
          routeMap['routeOptions'] = options;
        }
        routes.add(DirectionsRoute.fromJson(routeMap));
      } on Object catch (error) {
        // Do not expose the payload or let one malformed alternative hide
        // usable routes. Unrelated programming errors must still surface.
        if (!_isRouteDecodeError(error)) rethrow;
        skipped.add(i);
      }
    }
    final invalid = routes.isEmpty && skipped.isNotEmpty;
    return DirectionsRouteResponse(
        directionsRoutes: routes,
        skippedRouteIndices: List.unmodifiable(skipped),
        message: (message as String?) ??
            (routes.isEmpty && (errorCode == null || errorCode == 0)
                ? (invalid ? 'No valid routes returned' : 'No routes returned')
                : null),
        errorCode: routes.isEmpty && (errorCode == null || errorCode == 0)
            ? -1
            : errorCode,
        routeSource: switch (result['routeSource']) {
          'online' => NavigationRouteSource.online,
          'offline' => NavigationRouteSource.offline,
          _ => null,
        },
        errorDetails: details is Map
            ? details.map((key, value) => MapEntry(key.toString(), value))
            : routes.isEmpty && (errorCode == null || errorCode == 0)
                ? {'code': invalid ? 'INVALID_ROUTES' : 'NO_ROUTES'}
                : null);
  }

  @override
  Future<void> startNavigation(NavigationLauncherConfig launcherConfig) async {
    final Map<String, dynamic> arguments = {};
    if (Platform.isIOS) {
      arguments["routeOptions"] = jsonEncode(launcherConfig.route.routeOptions);
    }
    arguments["launcherConfig"] = launcherConfig.toJson();
    await _channel.invokeMethod(
        NBNavigationLauncherMethodID.nbNavigationLauncherMethod, arguments);
  }

  @override
  Future<void> startPreviewNavigation(DirectionsRoute route,
      {String? mapStyle}) async {
    final Map<String, dynamic> arguments = {};
    if (Platform.isIOS) {
      arguments["routeOptions"] = jsonEncode(route.routeOptions);
    }
    arguments["route"] = jsonEncode(route);
    arguments["mapStyle"] = mapStyle;
    await _channel.invokeMethod(
        NBNavigationLauncherMethodID.nbPreviewNavigationMethod, arguments);
  }

  @override
  Future<int?> findSelectedRouteIndex(
      LatLng clickPoint, List<List<LatLng>> coordinates) async {
    final Map<String, dynamic> arguments = {};
    arguments["clickPoint"] = clickPoint.toJson();
    arguments["coordinates"] = coordinates
        .map((coordinate) => coordinate.map((point) => point.toJson()).toList())
        .toList();
    return await _channel.invokeMethod(
        NBRouteMethodID.nbRouteSelectedIndexMethod, arguments);
  }

  @override
  Future<String?> getRoutingBaseUri() async {
    return await _channel
        .invokeMethod(NBNavigationLauncherMethodID.nbGetNavigationUriMethod);
  }

  @override
  Future<void> setRoutingBaseUri(String baseUri) async {
    final Map<String, dynamic> arguments = {};
    arguments["navigationBaseUri"] = baseUri;
    try {
      await _channel.invokeMethod(
          NBNavigationLauncherMethodID.nbSetNavigationUriMethod, arguments);
    } on PlatformException catch (e) {
      if (kDebugMode) {
        print(e);
      }
    }
  }

  @override
  Future<String?> getFormattedDuration(num durationSeconds) async {
    if (!durationSeconds.isFinite) return '';
    try {
      return await _channel.invokeMethod(NBRouteMethodID.routeFormattedDuration,
          {"duration": durationSeconds.toDouble()});
    } on PlatformException catch (e) {
      if (kDebugMode) {
        print(e);
      }
    }
    return "";
  }

  @override
  Future<void> setOnNavigationExitCallback(
      OnNavigationExitCallback navigationExitCallback) async {
    try {
      this.navigationExitCallback = navigationExitCallback;
    } on PlatformException catch (e) {
      if (kDebugMode) {
        print(e);
      }
    }
  }

  @override
  Future<Uint8List?> captureRouteDurationSymbol(
      DirectionsRoute route, bool isPrimaryRoute) async {
    if (!(route.duration ?? 0).isFinite) return null;
    try {
      return await _channel.invokeMethod(
          NBRouteMethodID.navigationCaptureRouteDurationSymbol, {
        "duration": route.duration?.toDouble() ?? 0,
        "isPrimaryRoute": isPrimaryRoute
      });
    } on PlatformException catch (e) {
      if (kDebugMode) {
        print(e);
      }
    }
    return null;
  }

  @override
  Future<Uint8List?> captureRouteWaypoints(int waypointIndex) async {
    try {
      return await _channel.invokeMethod(
          NBRouteMethodID.navigationCaptureRouteWaypoints,
          {"waypointIndex": waypointIndex});
    } on PlatformException catch (e) {
      if (kDebugMode) {
        print(e);
      }
    }
    return null;
  }
}
