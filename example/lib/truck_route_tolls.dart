import 'package:flutter/material.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

import 'offline_diagnostics.dart';
import 'offline_location_search.dart';

/// Requests road information without changing the app's global routing policy.
class TruckRouteTolls extends StatefulWidget {
  static const title = 'Truck Route & Tolls';
  const TruckRouteTolls({super.key});

  @override
  State<TruckRouteTolls> createState() => _TruckRouteTollsState();
}

class _TruckRouteTollsState extends State<TruckRouteTolls> {
  static const _fields = {
    SupportedRoadInfo.truckRoute: 'Truck routes',
    SupportedRoadInfo.tollDistance: 'Toll distance',
    SupportedRoadInfo.tollCost: 'Toll cost',
    SupportedRoadInfo.tollInfo: 'Toll locations',
  };
  final _selected = _fields.keys.toSet();
  OfflinePlace _origin =
      (name: 'Newark, NJ', position: const LatLng(40.7357, -74.1724));
  OfflinePlace _destination =
      (name: 'New Brunswick, NJ', position: const LatLng(40.4862, -74.4518));
  bool _loading = false;
  String? _error;
  DirectionsRouteResponse? _response;

  void _clearResult() {
    _response = null;
    _error = null;
  }

  Future<void> _choose(bool origin) async {
    final place = await Navigator.of(context).push<OfflinePlace>(
      MaterialPageRoute(
          builder: (_) => OfflineLocationSearch(
              center: (origin ? _origin : _destination).position)),
    );
    if (place == null || !mounted) return;
    setState(() {
      if (origin) {
        _origin = place;
      } else {
        _destination = place;
      }
      _clearResult();
    });
  }

  Future<void> _calculate() async {
    setState(() {
      _loading = true;
      _clearResult();
    });
    try {
      final response = await NBNavigation.fetchRoute(RouteRequestParams(
        origin: _origin.position,
        destination: _destination.position,
        mode: ValidModes.truck,
        option: SupportedOption.flexible,
        geometry: SupportedGeometry.polyline6,
        truckAxleCount: 2,
        truckWeight: 3500,
        roadInfo: _selected.toList(),
      ));
      if (!mounted) return;
      _response = response;
      if (response.directionsRoutes.isEmpty) {
        _error = redactOfflineText(response.message ?? 'No route found.');
      }
    } catch (error) {
      if (mounted) _error = redactOfflineText(error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _placeTile(OfflinePlace place, {required bool origin}) => ListTile(
        leading: Icon(origin ? Icons.trip_origin : Icons.place_outlined),
        title: Text(place.name),
        subtitle:
            Text('${place.position.latitude}, ${place.position.longitude}'),
        trailing: const Icon(Icons.edit_outlined),
        onTap: _loading ? null : () => _choose(origin),
      );

  @override
  Widget build(BuildContext context) {
    final response = _response;
    return Scaffold(
      appBar: AppBar(title: const Text(TruckRouteTolls.title)),
      body: SafeArea(
          child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
              child: Column(children: [
            _placeTile(_origin, origin: true),
            const Divider(height: 1),
            _placeTile(_destination, origin: false),
          ])),
          const SizedBox(height: 16),
          Text('Road information',
              style: Theme.of(context).textTheme.titleMedium),
          const Text('Flexible routing · 2 axles · 3,500 kg'),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (final field in _fields.entries)
              FilterChip(
                label: Text(field.value),
                selected: _selected.contains(field.key),
                onSelected: _loading
                    ? null
                    : (value) => setState(() {
                          if (value) {
                            _selected.add(field.key);
                          } else {
                            _selected.remove(field.key);
                          }
                          _clearResult();
                        }),
              ),
          ]),
          const SizedBox(height: 12),
          FilledButton.icon(
            icon: const Icon(Icons.route),
            label: Text(_loading ? 'Calculating…' : 'Calculate route'),
            onPressed: _loading || _selected.isEmpty ? null : _calculate,
          ),
          const SizedBox(height: 12),
          if (_loading) const LinearProgressIndicator(),
          if (_error != null)
            Text(_error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          if (response != null && response.directionsRoutes.isNotEmpty) ...[
            Text('Route source · ${response.routeSource?.name ?? "unknown"}'),
            if (response.routeSource == NavigationRouteSource.offline)
              const Text('Use online Flexible routing for toll information.'),
            for (final (index, route) in response.directionsRoutes.indexed)
              RouteRoadInfo(route: route, number: index + 1, fields: _selected),
          ],
        ],
      )),
    );
  }
}

class RouteRoadInfo extends StatelessWidget {
  const RouteRoadInfo(
      {super.key,
      required this.route,
      required this.number,
      required this.fields});
  final DirectionsRoute route;
  final int number;
  final Set<SupportedRoadInfo> fields;

  @override
  Widget build(BuildContext context) {
    final toll = route.toll;
    final locations = toll?.tollInfo;
    final distance = toll?.tollDistance;
    final segments = route.roadInfo?['truck_route'];
    return Card(
        child: Column(children: [
      ListTile(
        title: Text('Route $number',
            style: Theme.of(context).textTheme.titleMedium),
        trailing: route.distance == null
            ? null
            : Text('${(route.distance! / 1000).toStringAsFixed(1)} km'),
      ),
      if (fields.contains(SupportedRoadInfo.tollDistance))
        ListTile(
            leading: const Icon(Icons.straighten),
            title: const Text('Distance on toll roads'),
            subtitle: Text(
                distance == null ? 'Not returned' : '${_number(distance)} m')),
      if (fields.contains(SupportedRoadInfo.tollCost))
        ListTile(
            leading: const Icon(Icons.payments_outlined),
            title: const Text('Estimated toll cost'),
            subtitle: Text(formatTollCost(toll?.tollCost) ?? 'Not returned')),
      if (fields.contains(SupportedRoadInfo.tollInfo))
        _details('Toll locations',
            locations?.map((place) => TollLocationTile(place: place))),
      if (fields.contains(SupportedRoadInfo.toll))
        _details(
            'Toll segments',
            toll?.segments?.map((v) => ListTile(
                title: Text(v.value),
                subtitle: Text('Offset ${v.offset} · Length ${v.length}')))),
      for (final field in [
        SupportedRoadInfo.hazard,
        SupportedRoadInfo.fixedSpeedCamera
      ])
        if (fields.contains(field))
          _details(
              field == SupportedRoadInfo.hazard
                  ? 'Hazards'
                  : 'Fixed speed cameras',
              (field == SupportedRoadInfo.hazard
                      ? route.hazards
                      : route.fixedSpeedCameras)
                  ?.map((v) => ListTile(
                      title: Text(v.value ?? 'Event'),
                      subtitle: Text(
                          '${v.latitude}, ${v.longitude} · Offset ${v.offset}')))),
      if (fields.contains(SupportedRoadInfo.truckRoute))
        _details(
            'Truck route segments',
            segments is List
                ? segments.whereType<Map>().map((segment) {
                    final types = segment['value'];
                    return ListTile(
                      title: Text(types is List && types.isNotEmpty
                          ? types.join(', ')
                          : 'No type reported'),
                      subtitle: Text(
                          'Offset ${segment["offset"] ?? "—"} · Length ${segment["length"] ?? "—"}'),
                    );
                  })
                : null),
    ]));
  }

  Widget _details(String label, Iterable<Widget>? rows) {
    if (rows == null || rows.isEmpty) {
      return ListTile(
          title: Text(label),
          subtitle: Text(rows == null ? 'Not returned' : 'No entries'));
    }
    final children = rows.toList();
    return ExpansionTile(
        title: Text('$label (${children.length})'), children: children);
  }
}

class TollLocationTile extends StatelessWidget {
  const TollLocationTile({super.key, required this.place});
  final TollInfo place;

  @override
  Widget build(BuildContext context) => ListTile(
        title: Text(place.name ?? 'Unnamed location'),
        subtitle: Text('${place.latitude ?? "—"}, ${place.longitude ?? "—"}'),
      );
}

String _number(double value) => value == value.truncateToDouble()
    ? value.toStringAsFixed(0)
    : value.toString();

String? formatTollCost(TollCost? cost) {
  final low = cost?.minimumTollCost;
  final high = cost?.maximumTollCost;
  final range = switch ((low, high)) {
    (final min?, final max?) =>
      min == max ? _number(min) : '${_number(min)} – ${_number(max)}',
    (final min?, null) => 'From ${_number(min)}',
    (null, final max?) => 'Up to ${_number(max)}',
    _ => null,
  };
  if (range == null) return null;
  return [range, if (cost?.currency case final currency?) currency].join(' ');
}
