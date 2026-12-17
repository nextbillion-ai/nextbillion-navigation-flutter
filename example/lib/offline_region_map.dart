import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

class OfflineRegionBoundary {
  OfflineRegionBoundary(String json) {
    final object = jsonDecode(json) as Map<String, dynamic>;
    features = switch (object['type']) {
      'FeatureCollection' =>
        (object['features'] as List).whereType<Map<String, dynamic>>().toList(),
      'Feature' => [object],
      'Polygon' || 'MultiPolygon' => [
          {
            'type': 'Feature',
            'properties': <String, dynamic>{},
            'geometry': object
          },
        ],
      _ => [],
    };
  }

  late final List<Map<String, dynamic>> features;

  LatLngBounds? get bounds {
    final positions = <LatLng>[];
    void read(Object? node) {
      if (node is! List) return;
      if (node.length >= 2 && node[0] is num && node[1] is num) {
        positions.add(
            LatLng((node[1] as num).toDouble(), (node[0] as num).toDouble()));
      } else {
        for (final child in node) {
          read(child);
        }
      }
    }

    for (final feature in features) {
      final geometry = feature['geometry'];
      if (geometry is Map) read(geometry['coordinates']);
    }
    if (positions.isEmpty) return null;
    var south = positions.first.latitude;
    var north = south;
    var west = positions.first.longitude;
    var east = west;
    for (final position in positions) {
      if (position.latitude < south) south = position.latitude;
      if (position.latitude > north) north = position.latitude;
      if (position.longitude < west) west = position.longitude;
      if (position.longitude > east) east = position.longitude;
    }
    return LatLngBounds(
        southwest: LatLng(south, west), northeast: LatLng(north, east));
  }

  static Map<String, dynamic> collection(
          Iterable<OfflineRegionBoundary> boundaries) =>
      {
        'type': 'FeatureCollection',
        'features': [
          for (final boundary in boundaries) ...boundary.features,
        ]
      };
}

/// Each instance belongs to one map style. A style reload needs a new source.
class OfflineRegionLayer {
  static const _source = 'app-offline-regions';
  final NextbillionMapController controller;
  bool _sourceAdded = false;

  OfflineRegionLayer(this.controller, {bool Function()? isCurrent})
      : _isCurrent = isCurrent;

  final bool Function()? _isCurrent;
  bool get isCurrent => _isCurrent?.call() ?? !controller.disposed;

  Future<void> show(Iterable<OfflineRegionBoundary> boundaries) async {
    if (!isCurrent || (!_sourceAdded && boundaries.isEmpty)) return;
    final data = OfflineRegionBoundary.collection(boundaries);
    if (_sourceAdded) {
      await controller.setGeoJsonSource(_source, data);
      return;
    }
    await controller.addGeoJsonSource(_source, data);
    if (!isCurrent) return;
    _sourceAdded = true;
    await controller.addFillLayer(
      _source,
      'app-offline-regions-fill',
      const FillLayerProperties(fillColor: '#315ee7', fillOpacity: 0.21),
    );
    if (!isCurrent) return;
    await controller.addLineLayer(
      _source,
      'app-offline-regions-outline',
      const LineLayerProperties(lineColor: '#315ee7', lineWidth: 2),
    );
  }
}

class OfflineRegionMap extends StatefulWidget {
  const OfflineRegionMap({
    super.key,
    required this.title,
    required this.boundary,
    required this.onStyleReady,
  });

  final String title;
  final OfflineRegionBoundary boundary;
  final VoidCallback onStyleReady;

  @override
  State<OfflineRegionMap> createState() => _OfflineRegionMapState();
}

class _OfflineRegionMapState extends State<OfflineRegionMap> {
  NextbillionMapController? _map;
  String? _error;
  int _styleGeneration = 0;

  Future<void> _styleLoaded() async {
    final map = _map;
    if (map == null) return;
    final generation = ++_styleGeneration;
    bool current() =>
        mounted &&
        _map == map &&
        !map.disposed &&
        generation == _styleGeneration;
    try {
      await OfflineRegionLayer(map, isCurrent: current).show([widget.boundary]);
      if (!current()) return;
      final bounds = widget.boundary.bounds;
      if (bounds != null) {
        await map.animateCamera(CameraUpdate.newLatLngBounds(
          bounds,
          left: 32,
          top: 32,
          right: 32,
          bottom: 32,
        ));
      }
      if (current()) widget.onStyleReady();
    } catch (_) {
      if (current()) {
        setState(() => _error = 'Unable to display the region boundary.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bounds = widget.boundary.bounds;
    final center = bounds == null
        ? const LatLng(0, 0)
        : LatLng(
            (bounds.northeast.latitude + bounds.southwest.latitude) / 2,
            (bounds.northeast.longitude + bounds.southwest.longitude) / 2,
          );
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Stack(
        children: [
          NBMap(
            styleType: NBMapStyleType.bright,
            initialCameraPosition: CameraPosition(target: center, zoom: 6),
            onMapCreated: (controller) => _map = controller,
            onStyleLoadedCallback: _styleLoaded,
          ),
          if (_error case final error?)
            SafeArea(child: ListTile(title: Text(error))),
        ],
      ),
    );
  }
}
