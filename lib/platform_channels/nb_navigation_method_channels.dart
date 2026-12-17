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
    if (result is String) {
      final json = jsonDecode(result) as Map<String, dynamic>;
      return _handleRouteResult(json, requestedOption);
    } else if (result is Map) {
      final Map<String, dynamic> resultMap = Map<String, dynamic>.from(result);
      return _handleRouteResult(resultMap, requestedOption);
    } else {
      throw Exception("Unexpected result type: ${result.runtimeType}");
    }
  }

  DirectionsRouteResponse _handleRouteResult(
      Map<dynamic, dynamic> result, SupportedOption? requestedOption) {
    final List<String> routeJson =
        List<String>.from(result["routeResult"] as List<dynamic>? ?? []);
    final int? errorCode = result["errorCode"] as int?;
    final String? message = result["message"] as String?;

    final Map<String, dynamic> routeRequest =
        (result["routeOptions"] as Map<Object?, Object?>?)?.map(
              (key, value) => MapEntry(key.toString(), value),
            ) ??
            {};

    final List<DirectionsRoute> routes = [];
    for (final json in routeJson) {
      final routeMap = jsonDecode(json) as Map<String, dynamic>;
      final nativeOptions = routeMap['routeOptions'];
      // Older iOS bridges return the original request alongside routes whose
      // offline geometry was encoded with a different format.
      final format = nativeOptions is Map ? nativeOptions['geometry'] : null;
      final options = {
        if (routeRequest.isEmpty && nativeOptions is Map)
          ...nativeOptions.cast<String, dynamic>(),
        ...routeRequest,
        if (format == 'polyline' || format == 'polyline6') 'geometry': format,
      };
      if (options.isNotEmpty) {
        // Older Android bridges omitted the null fast-provider sentinel.
        if (options['option'] == null && requestedOption != null) {
          options['option'] = requestedOption.description;
        }
        routeMap['routeOptions'] = options;
      }
      routes.add(DirectionsRoute.fromJson(routeMap));
    }
    return DirectionsRouteResponse(
        directionsRoutes: routes,
        message: message ??
            (routes.isEmpty && (errorCode == null || errorCode == 0)
                ? 'No routes returned'
                : null),
        errorCode: routes.isEmpty && (errorCode == null || errorCode == 0)
            ? -1
            : errorCode,
        routeSource: switch (result['routeSource']) {
          'online' => NavigationRouteSource.online,
          'offline' => NavigationRouteSource.offline,
          _ => null,
        },
        errorDetails: result['errorDetails'] is Map
            ? _offlineMap(result['errorDetails'])
            : routes.isEmpty && (errorCode == null || errorCode == 0)
                ? {'code': 'NO_ROUTES'}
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
