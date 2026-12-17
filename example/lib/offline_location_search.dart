import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

typedef OfflinePlace = ({String name, LatLng position});

class OfflineLocationSearch extends StatefulWidget {
  const OfflineLocationSearch(
      {super.key, this.center, this.online = true, this.recent = const []});
  final bool online;
  final List<OfflinePlace> recent;
  final LatLng? center;

  @override
  State<OfflineLocationSearch> createState() => _OfflineLocationSearchState();
}

class _OfflineLocationSearchState extends State<OfflineLocationSearch> {
  Timer? _debounce;
  HttpClient? _client;
  List<OfflinePlace> _places = [];
  String? _message;
  bool _empty = true;
  int _revision = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _client?.close(force: true);
    super.dispose();
  }

  void _search(String text) {
    _debounce?.cancel();
    _client?.close(force: true);
    final revision = ++_revision;
    final query = text.trim();
    setState(() {
      _empty = query.isEmpty;
      _places = [];
      _message = null;
    });
    if (query.isEmpty) return;
    final parts = query.split(',');
    if (parts.length == 2) {
      final lat = double.tryParse(parts.first);
      final lng = double.tryParse(parts.last);
      if (lat != null && lng != null) {
        if (lat.abs() <= 90 && lng.abs() <= 180) {
          _places = [(name: query, position: LatLng(lat, lng))];
        } else {
          _message = 'Invalid coordinates';
        }
        return;
      }
    }
    if (!widget.online) {
      _message =
          'Offline mode. Enter latitude, longitude or choose on the map.';
      return;
    }
    _debounce = Timer(
        const Duration(milliseconds: 400), () => _discover(query, revision));
  }

  Future<void> _discover(String query, int revision) async {
    final client =
        _client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final key = await NextBillion.getAccessKey();
      final base = await NextBillion.getBaseUri();
      if (!mounted || revision != _revision) return;
      if (key == null || key.isEmpty) throw StateError('Missing key');
      final center = widget.center;
      final uri = Uri.parse(base == null || base.isEmpty
              ? 'https://api.nextbillion.io'
              : base)
          .resolve('/h/discover')
          .replace(queryParameters: {
        'key': key,
        'q': query,
        if (center != null) 'at': '${center.latitude},${center.longitude}',
      });
      final request = await client.getUrl(uri);
      request.followRedirects = false;
      final response =
          await request.close().timeout(const Duration(seconds: 12));
      if (response.statusCode != HttpStatus.ok) {
        throw const HttpException('Search failed');
      }
      final data = jsonDecode(await utf8.decoder.bind(response).join()) as Map;
      final places = <OfflinePlace>[];
      for (final item in data['items'] as List? ?? []) {
        final point = item['position'];
        if (point is Map && point['lat'] is num && point['lng'] is num) {
          places.add((
            name: item['title'] as String? ?? query,
            position: LatLng((point['lat'] as num).toDouble(),
                (point['lng'] as num).toDouble())
          ));
        }
      }
      if (!mounted || revision != _revision) return;
      setState(() {
        _places = places;
        _message = places.isEmpty ? 'No places found' : null;
      });
    } catch (_) {
      if (mounted && revision == _revision) {
        setState(() => _message =
            'Search unavailable. Enter latitude, longitude or choose on the map.');
      }
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _pick(bool current) async {
    if (current) {
      const permissions =
          MethodChannel('nb_navigation_flutter_example/permissions');
      try {
        final granted =
            await permissions.invokeMethod<bool>('requestLocationPermission');
        if (!mounted) return;
        if (granted != true) {
          setState(
              () => _message = 'Allow location access to use your location.');
          return;
        }
      } on PlatformException {
        if (mounted) setState(() => _message = 'Location access unavailable.');
        return;
      }
    }
    if (!mounted) return;
    final point = await Navigator.of(context).push<LatLng>(MaterialPageRoute(
      builder: (_) => _MapPicker(current: current, center: widget.center),
    ));
    if (!mounted || point == null) return;
    Navigator.pop(context, (
      name: current
          ? 'Your location'
          : '${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}',
      position: point
    ));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: TextField(
          autofocus: true,
          decoration: InputDecoration(
              hintText: widget.online ? 'Search here' : 'Latitude, longitude',
              border: InputBorder.none),
          onChanged: _search,
        )),
        body: ListView(children: [
          ListTile(
              leading: const Icon(Icons.my_location),
              title: const Text('Your location'),
              onTap: () => _pick(true)),
          ListTile(
              leading: const Icon(Icons.map_outlined),
              title: const Text('Choose location on map'),
              onTap: () => _pick(false)),
          if (_message != null) ListTile(title: Text(_message!)),
          if (_empty && widget.recent.isNotEmpty)
            const ListTile(title: Text('Recent places')),
          for (final place in _empty ? widget.recent : _places)
            ListTile(
                leading: const Icon(Icons.place_outlined),
                title: Text(place.name),
                onTap: () => Navigator.pop(context, place)),
        ]),
      );
}

class _MapPicker extends StatefulWidget {
  const _MapPicker({required this.current, this.center});
  final bool current;
  final LatLng? center;

  @override
  State<_MapPicker> createState() => _MapPickerState();
}

class _MapPickerState extends State<_MapPicker> {
  NextbillionMapController? _map;
  LatLng? _position;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: Text(
                widget.current ? 'Your location' : 'Choose location on map')),
        body: Stack(alignment: Alignment.center, children: [
          NBMap(
            styleType: NBMapStyleType.bright,
            initialCameraPosition: CameraPosition(
                target: widget.center ?? const LatLng(39.5, -98.35), zoom: 5),
            trackCameraPosition: true,
            onMapCreated: (map) => _map = map,
            myLocationEnabled: widget.current,
            myLocationTrackingMode: widget.current
                ? MyLocationTrackingMode.tracking
                : MyLocationTrackingMode.none,
            onUserLocationUpdated: (location) {
              if (mounted && widget.current) {
                setState(() => _position = location.position);
              }
            },
          ),
          if (!widget.current)
            const IgnorePointer(
                child: Icon(Icons.my_location,
                    color: Color(0xff315ee7), size: 34)),
        ]),
        bottomNavigationBar: SafeArea(
            minimum: const EdgeInsets.all(12),
            child: FilledButton(
              onPressed: widget.current && _position == null
                  ? null
                  : () {
                      final point = widget.current
                          ? _position
                          : _map?.cameraPosition?.target;
                      if (point != null) Navigator.pop(context, point);
                    },
              child: Text(widget.current && _position == null
                  ? 'Locating…'
                  : 'Use this location'),
            )),
      );
}
