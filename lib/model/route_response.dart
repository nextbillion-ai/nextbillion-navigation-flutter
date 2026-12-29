part of '../nb_navigation_flutter.dart';

class DirectionsRouteResponse {
  String? message;
  int? errorCode;
  List<DirectionsRoute> directionsRoutes;
  NavigationRouteSource? routeSource;
  Map<String, dynamic>? errorDetails;

  /// Original, zero-based positions of malformed native routes excluded
  /// from [directionsRoutes]. Valid routes retain their relative order.
  final List<int> skippedRouteIndices;

  DirectionsRouteResponse(
      {this.message,
      this.errorCode,
      this.directionsRoutes = const [],
      this.routeSource,
      this.skippedRouteIndices = const [],
      this.errorDetails});
}
