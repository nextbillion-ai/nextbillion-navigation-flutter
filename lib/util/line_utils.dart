part of '../nb_navigation_flutter.dart';

/// Returns an empty line for malformed or incomplete geometry. A partial
/// polyline must never be shown as a complete route.
List<LatLng> decode(String encodedPath, int precision) {
  final factor = pow(10, precision);
  final path = <LatLng>[];
  var lat = 0;
  var lng = 0;
  var readingLatitude = true;
  var shift = 0;
  var value = 0;
  for (final code in encodedPath.codeUnits) {
    if (code < 63 || code > 126 || shift > 25) return [];
    final chunk = code - 63;
    value |= (chunk & 31) << shift;
    if (chunk >= 32) {
      shift += 5;
      continue;
    }
    final delta = value.isOdd ? ~(value >> 1) : value >> 1;
    if (readingLatitude) {
      lat += delta;
    } else {
      lng += delta;
      if (lat.abs() > 90 * factor || lng.abs() > 180 * factor) return [];
      path.add(LatLng(lat / factor, lng / factor));
    }
    readingLatitude = !readingLatitude;
    shift = 0;
    value = 0;
  }
  return readingLatitude && shift == 0 ? path : [];
}
