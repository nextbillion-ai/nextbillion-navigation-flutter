import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';
import 'offline_location_search.dart';
import 'offline_diagnostics.dart';

class OfflineDiscoveryView extends StatefulWidget {
  const OfflineDiscoveryView({
    super.key,
    required this.alongRoute,
    required this.country,
    required this.onResults,
  });

  final bool alongRoute;
  final OfflineCountry? country;
  final ValueChanged<List<OfflineNavigationRegion>> onResults;

  @override
  State<OfflineDiscoveryView> createState() => _OfflineDiscoveryViewState();
}

class _OfflineDiscoveryViewState extends State<OfflineDiscoveryView>
    with AutomaticKeepAliveClientMixin {
  static const _channel = MethodChannel('example/offline_discovery');
  NextbillionMapController? _map;
  OfflinePlace? _origin;
  OfflinePlace? _destination;
  List<LatLng> _coordinates = [];
  double _radiusKm = 25;
  bool _loading = false;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  Future<void> _chooseLocation(int index) async {
    final location = await Navigator.of(context).push<OfflinePlace>(
      MaterialPageRoute(
        builder: (context) =>
            OfflineLocationSearch(center: _map?.cameraPosition?.target),
      ),
    );
    if (!mounted || location == null) return;
    if (widget.alongRoute) {
      setState(() {
        if (index == 0) {
          _origin = location;
        } else {
          _destination = location;
        }
        _coordinates = [];
      });
      await _map?.clearLines();
    }
    await _map?.animateCamera(CameraUpdate.newLatLngZoom(location.position, 9));
  }

  Future<String> _routeRequest() async {
    return jsonEncode(RouteRequestParams(
      origin: _origin!.position,
      destination: _destination!.position,
      mode: ValidModes.car,
      overview: ValidOverview.full,
      geometry: SupportedGeometry.polyline6,
      option: SupportedOption.fast,
      baseUrl: await NBNavigation.getRoutingBaseUri(),
    ));
  }

  Future<void> _discover() async {
    final country = widget.country;
    final center = _map?.cameraPosition?.target;
    if (country == null || _loading) return;
    if (!widget.alongRoute && center == null) {
      setState(() => _error = 'Wait for the map to load.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _channel.invokeMapMethod<String, dynamic>(
        widget.alongRoute
            ? 'offline/regionsAlongRoute'
            : 'offline/regionsAround',
        {
          'country': country.name,
          if (widget.alongRoute) 'request': await _routeRequest(),
          if (!widget.alongRoute) ...{
            'latitude': center!.latitude,
            'longitude': center.longitude,
            'radiusMeters': _radiusKm * 1000,
          },
        },
      );
      if (!mounted || widget.country?.code != country.code) return;
      final coordinates = (data?['coordinates'] as List? ?? []).map((point) {
        final coordinate = point as List;
        return LatLng((coordinate[0] as num).toDouble(),
            (coordinate[1] as num).toDouble());
      }).toList();
      if (coordinates.isNotEmpty) {
        _coordinates = coordinates;
        await _drawRoute(fitCamera: true);
      }
      final rows = (data?['regions'] as List? ?? [])
          .map((row) => OfflineNavigationRegion.fromMap(
              Map<String, dynamic>.from(row as Map)))
          .toList();
      if (mounted && widget.country?.code == country.code) {
        widget.onResults(rows);
      }
    } catch (error) {
      if (mounted && widget.country?.code == country.code) {
        setState(() {
          _error = error is PlatformException
              ? redactOfflineText(error.message ?? error.code)
              : 'Unable to find offline regions.';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _drawRoute({bool fitCamera = false}) async {
    final map = _map;
    if (map == null || _coordinates.length < 2) return;
    await map.clearLines();
    await map.addLine(LineOptions(
        geometry: _coordinates, lineColor: '#315ee7', lineWidth: 5));
    if (!fitCamera || !mounted) return;
    var south = _coordinates.first.latitude;
    var north = south;
    var west = _coordinates.first.longitude;
    var east = west;
    for (final point in _coordinates) {
      south = math.min(south, point.latitude);
      north = math.max(north, point.latitude);
      west = math.min(west, point.longitude);
      east = math.max(east, point.longitude);
    }
    await map.animateCamera(CameraUpdate.newLatLngBounds(
      LatLngBounds(
          southwest: LatLng(south, west), northeast: LatLng(north, east)),
      left: 30,
      right: 30,
      top: 30,
      bottom: 30,
    ));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    const center = LatLng(39.5, -98.35);
    final route = widget.alongRoute;
    return Column(
      children: [
        if (route) ...[
          ListTile(
            leading: const Icon(Icons.trip_origin),
            title: Text(_origin?.name ?? 'Choose origin',
                maxLines: 1, overflow: TextOverflow.ellipsis),
            onTap: _loading ? null : () => _chooseLocation(0),
          ),
          ListTile(
            leading: const Icon(Icons.place_outlined),
            title: Text(_destination?.name ?? 'Choose destination',
                maxLines: 1, overflow: TextOverflow.ellipsis),
            onTap: _loading ? null : () => _chooseLocation(1),
          ),
        ],
        Expanded(
          child: Stack(
            alignment: Alignment.center,
            children: [
              NBMap(
                styleType: NBMapStyleType.bright,
                initialCameraPosition:
                    const CameraPosition(target: center, zoom: 3),
                trackCameraPosition: true,
                onMapCreated: (map) => _map = map,
                onStyleLoadedCallback: _drawRoute,
              ),
              if (!route)
                const IgnorePointer(
                    child: Icon(Icons.my_location,
                        size: 34, color: Color(0xff315ee7))),
              if (!route)
                Positioned(
                  right: 12,
                  top: 12,
                  child: FloatingActionButton.small(
                    heroTag: null,
                    onPressed: _loading ? null : () => _chooseLocation(0),
                    tooltip: 'Search for a location',
                    child: const Icon(Icons.search),
                  ),
                ),
            ],
          ),
        ),
        if (!route)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              children: [
                Text('${_radiusKm.round()} km'),
                Expanded(
                  child: Slider(
                    min: 5,
                    max: 100,
                    divisions: 19,
                    value: _radiusKm,
                    onChanged: _loading
                        ? null
                        : (value) => setState(() => _radiusKm = value),
                  ),
                ),
              ],
            ),
          ),
        if (_error case final error?)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(error,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _loading ||
                      widget.country == null ||
                      (route && (_origin == null || _destination == null))
                  ? null
                  : _discover,
              child: Text(_loading
                  ? 'Finding regions…'
                  : (route
                      ? 'Get route and find regions'
                      : 'Find regions in this area')),
            ),
          ),
        ),
      ],
    );
  }
}
