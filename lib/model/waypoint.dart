part of '../nb_navigation_flutter.dart';

class Waypoint {
  LatLng? arrivedWaypointLocation;
  int? arrivedWaypointIndex;

  Waypoint({
    this.arrivedWaypointLocation,
    this.arrivedWaypointIndex,
  });

  factory Waypoint.fromJson(Map<String, dynamic> json) {
    return Waypoint(
      arrivedWaypointLocation: _navigationCoordinates(json['location']),
      arrivedWaypointIndex: json['arrivedWaypointIndex'] as int?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'location': {
        "latitude": arrivedWaypointLocation?.latitude,
        "longitude": arrivedWaypointLocation?.longitude
      },
      'arrivedWaypointIndex': arrivedWaypointIndex,
    };
  }

  @override
  String toString() {
    return 'NavigationProgress(location: $arrivedWaypointLocation, arrivedWaypointIndex: $arrivedWaypointIndex)';
  }
}

LatLng? _navigationCoordinates(dynamic value) {
  if (value is! Map) return null;
  final lat = value['latitude'];
  final lng = value['longitude'];
  if (lat is! num || lng is! num) return null;
  return LatLng(lat.toDouble(), lng.toDouble());
}
