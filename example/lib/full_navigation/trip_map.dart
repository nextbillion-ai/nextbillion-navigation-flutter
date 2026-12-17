import 'dart:async';

import 'package:flutter/material.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

import '../offline_diagnostics.dart';
import '../offline_region_map.dart';
import 'settings.dart';

/// Owns the overlay for one map. A provider or appearance change creates a
/// fresh map and a native style reload invalidates all earlier source updates.
class TripMap extends StatefulWidget {
  const TripMap(
      {super.key,
      required this.settings,
      required this.offlineReady,
      required this.routes,
      required this.stops,
      required this.index,
      required this.onSelect,
      required this.onPoint,
      required this.onLocation,
      required this.locating,
      required this.initial,
      required this.onCamera});
  final NavigationSettings settings;
  final bool offlineReady;
  final List<DirectionsRoute> routes;
  final List<Stop> stops;
  final int index;
  final bool locating;
  final CameraPosition initial;
  final ValueChanged<CameraPosition> onCamera;
  final ValueChanged<int> onSelect;
  final ValueChanged<LatLng> onPoint, onLocation;

  @override
  State<TripMap> createState() => TripMapState();
}

class TripMapState extends State<TripMap> {
  NextbillionMapController? _map;
  NavNextBillionMap? _overlay;
  OfflineRegionLayer? _layer;
  int _generation = 0;
  Future<void> _render = Future.value();
  Future<void> _coverage = Future.value();
  int _coverageId = 0;
  int? _tapped;
  Circle? _origin;

  @override
  void dispose() {
    _generation++;
    _overlay?.dispose();
    super.dispose();
  }

  Future<void> locate() async {
    await _map?.updateMyLocationTrackingMode(MyLocationTrackingMode.tracking);
  }

  @override
  void didUpdateWidget(TripMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.routes != oldWidget.routes ||
        widget.index != oldWidget.index ||
        widget.stops != oldWidget.stops) {
      if (widget.routes != oldWidget.routes ||
          widget.stops != oldWidget.stops ||
          _tapped != widget.index) {
        _draw();
      }
      _tapped = null;
    }
    if (widget.offlineReady != oldWidget.offlineReady) {
      refresh();
    } else if (widget.settings.enabled('showRegions') !=
        oldWidget.settings.enabled('showRegions')) {
      refresh(updateResources: false);
    }
  }

  void _style() {
    final map = _map;
    if (map == null || !mounted) return;
    final generation = ++_generation;
    _layer = null;
    _origin = null;
    _overlay?.dispose();
    _overlay = null;
    bool current() => mounted && !map.disposed && generation == _generation;
    _render = _render.then<void>((_) async {
      if (!current()) return;
      final overlay = await NavNextBillionMap.create(map,
          routeLineProperties: widget.settings.line);
      if (!current()) {
        overlay.dispose();
        return;
      }
      _overlay = overlay;
      overlay.addRouteSelectedListener((i) {
        if (current() && i < widget.routes.length) {
          _tapped = i;
          widget.onSelect(i);
        }
      });
      _layer = OfflineRegionLayer(map, isCurrent: current);
      refresh();
      _draw();
    }).catchError(_report);
  }

  void _report(Object e) {
    if (mounted) debugPrint(redactOfflineText(e.toString()));
  }

  void refresh({bool updateResources = true}) {
    final layer = _layer;
    final id = ++_coverageId;
    if (!mounted ||
        layer == null ||
        !widget.settings.tomTom ||
        !widget.offlineReady) {
      return;
    }
    bool current() => layer.isCurrent && id == _coverageId;
    _coverage = _coverage.then<void>((_) async {
      if (!current()) return;
      final sdk = NBNavigation.offline;
      if (updateResources) await sdk.refreshMapResources();
      if (!current()) return;
      final boundaries = <OfflineRegionBoundary>[];
      if (widget.settings.enabled('showRegions')) {
        for (final item in await sdk.listInstalledMapRegions()) {
          if (!current()) return;
          if (!item.packagesComplete) continue;
          try {
            boundaries.add(OfflineRegionBoundary(await sdk
                .getRegionBoundary(item.regionId, fetchIfMissing: false)));
          } catch (e) {
            _report(e);
          }
        }
      }
      if (current()) await layer.show(boundaries);
    }).catchError(_report);
  }

  void _draw() {
    final generation = _generation;
    final routes = widget.routes;
    final stops = widget.stops;
    final index = widget.index;
    bool current() =>
        mounted &&
        generation == _generation &&
        widget.routes == routes &&
        widget.stops == stops &&
        widget.index == index;
    _render = _render.then<void>((_) async {
      final overlay = _overlay;
      if (!current() || overlay == null) return;
      if (_origin case final pin?) {
        _origin = null;
        await _map?.removeCircle(pin);
        if (!current()) return;
      }
      if (routes.isEmpty || routes.any((v) => v.geometry?.isNotEmpty != true)) {
        await overlay.clearRoute();
        if (stops.isNotEmpty && current()) {
          final start = stops.first.point;
          final pin = await _map?.addCircle(CircleOptions(
              geometry: start,
              circleColor: '#265DCD',
              circleStrokeColor: '#FFFFFF',
              circleStrokeWidth: 3,
              circleRadius: 8));
          if (mounted && generation == _generation) _origin = pin;
          if (stops.length == 1 && current()) {
            await _map?.animateCamera(CameraUpdate.newLatLngZoom(start, 14));
          }
        }
        return;
      }
      await overlay.drawRoute(routes, primaryRouteIndex: index);
      if (!current()) return;
      final points = [
        for (final route in routes)
          ...decode(
              route.geometry!,
              route.routeOptions?.geometry == SupportedGeometry.polyline
                  ? precision
                  : precision6)
      ];
      if (points.length < 2) return;
      await _map?.updateMyLocationTrackingMode(MyLocationTrackingMode.none);
      if (mounted && current()) {
        await _map?.animateCamera(CameraUpdate.newLatLngBounds(
            LatLngBounds.fromMultiLatLng(points),
            top: 50,
            bottom: 50,
            left: 50,
            right: 50));
      }
    }).catchError((Object e) {
      if (mounted && current()) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Map: ${redactOfflineText(e.toString())}')));
      }
    });
  }

  @override
  Widget build(BuildContext context) => NBMap(
      initialCameraPosition: widget.initial,
      styleType: widget.settings.style,
      trackCameraPosition: true,
      myLocationEnabled: widget.locating,
      onMapCreated: (map) => _map = map,
      onStyleLoadedCallback: _style,
      onUserLocationUpdated: (location) => widget.onLocation(location.position),
      onCameraIdle: () {
        final position = _map?.cameraPosition;
        if (mounted && position != null) widget.onCamera(position);
      },
      onMapLongClick: (_, point) => widget.onPoint(point));
}
