import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

import 'offline_diagnostics.dart';
import 'offline_test_store.dart';

/// A map-free route editor for real SDK regression. Coordinates in JSON use
/// [longitude, latitude], matching RouteRequestParams.toJson().
class OfflineRouteLab extends StatefulWidget {
  const OfflineRouteLab({super.key});
  static const title = 'Offline Route Lab';

  @override
  State<OfflineRouteLab> createState() => _OfflineRouteLabState();
}

Map<String, dynamic> offlineRoutePreset(String id) {
  final json = <String, dynamic>{
    'origin': [-77.1712, 38.8822],
    'destination': [-77.156, 38.886],
    'mode': 'car',
    'option': 'flexible',
    'geometry': 'polyline6',
    'language': 'en',
    'unit': 'metric',
    'routeType': 'fastest',
  };
  if (['N3', 'N4', 'N5', 'N6', 'N7', 'N14'].contains(id)) {
    json['destination'] = [-77.0365, 38.8977];
  }
  switch (id) {
    case 'N2':
      json.addAll({
        'origin': [-79.4428, 37.784],
        'destination': [-79.429, 37.793]
      });
    case 'N4':
      json['waypoints'] = [
        [-77.1097, 38.8814]
      ];
    case 'N5':
      json['routeType'] = 'shortest';
    case 'N6':
      json.addAll({'alternatives': true, 'altCount': 3});
    case 'N7':
      json['avoid'] = ['highway'];
    case 'N8':
      json.addAll({
        'origin': [-77.2311, 38.9187],
        'destination': [-77.357, 38.9586],
        'avoid': ['toll']
      });
    case 'N9':
      json.addAll({
        'origin': [-77.0717, 38.8964],
        'destination': [-77.0469, 38.8048],
        'mode': 'truck',
        'truckSize': [400, 250, 1200],
        'truckWeight': 18000
      });
    case 'N10':
      json.addAll({
        'origin': [-76.342, 37.023],
        'destination': [-76.29, 36.947],
        'mode': 'truck',
        'hazmatType': ['circumstantial']
      });
    case 'N11':
      json.addAll({
        'origin': [-76.63, 39.258],
        'destination': [-76.55, 39.295]
      });
    case 'N12':
      json.addAll({
        'origin': [-76.786, 37.2265],
        'destination': [-76.83, 37.13],
        'avoid': ['none']
      });
    case 'N13':
      json['geometry'] = 'polyline';
    case 'N14':
      json.addAll({'language': 'es', 'unit': 'imperial'});
    case 'Truck fields':
      json.addAll({
        'origin': [-80.8431, 35.2271],
        'destination': [-80.8400, 35.2300],
        'mode': 'truck',
        'truckWeight': 3500,
        'truckSize': [180, 200, 450],
        'truckAxleCount': 2,
        'fuelType': 'diesel',
        'tunnelRestrictionCode': 'B|D',
        'emissionClasses': ['euro5', 'euro6'],
        'honorRestrictions': false,
        'hazmatType': ['gas', 'toxic'],
        'roadInfo': ['max_speed', 'toll_distance', 'toll_cost', 'toll_info']
      });
  }
  return json;
}

/// Reject malformed editor input before model restoration can normalize it.
RouteRequestParams parseOfflineRouteRequest(String text) {
  final raw = jsonDecode(text);
  if (raw is! Map<String, dynamic>) {
    throw const FormatException('Route request must be a JSON object');
  }
  void coordinate(Object? value, String name) {
    if (value is! List ||
        value.length != 2 ||
        value.any((item) => item is! num || !item.isFinite) ||
        (value[0] as num).abs() > 180 ||
        (value[1] as num).abs() > 90) {
      throw FormatException(
          '$name must be [longitude, latitude] within valid bounds');
    }
  }

  coordinate(raw['origin'], 'origin');
  coordinate(raw['destination'], 'destination');
  if (raw['waypoints'] != null) {
    if (raw['waypoints'] is! List) {
      throw const FormatException('waypoints must be an array');
    }
    for (final point in raw['waypoints'] as List) {
      coordinate(point, 'waypoint');
    }
  }
  for (final name in [
    'alternatives',
    'simulation',
    'crossBorder',
    'honorRestrictions'
  ]) {
    if (raw[name] != null && raw[name] is! bool) {
      throw FormatException('$name must be a boolean');
    }
  }
  for (final name in [
    'truckAxleCount',
    'truckWeight',
    'altCount',
    'departureTime'
  ]) {
    if (raw[name] != null && (raw[name] is! int || (raw[name] as int) < 0)) {
      throw FormatException('$name must be a nonnegative integer');
    }
  }
  for (final name in [
    'avoid',
    'hazmatType',
    'emissionClasses',
    'roadInfo',
    'truckType'
  ]) {
    final value = raw[name];
    if (value != null &&
        (value is! List || value.any((item) => item is! String))) {
      throw FormatException('$name must be an array of strings');
    }
  }
  final count = raw['truckSize'];
  if (count != null &&
      (count is! List ||
          count.length != 3 ||
          count.any((item) => item is! int || item <= 0))) {
    throw const FormatException(
        'truckSize must contain three positive integer dimensions in centimeters');
  }
  final enums = <String, List<String>>{
    'mode': ['car', 'truck', 'bike', 'motorcycle'],
    'geometry': ['polyline', 'polyline6'],
    'option': ['fast', 'flexible'],
    'unit': ['metric', 'imperial'],
    'routeType': ['fastest', 'shortest'],
    'fuelType': SupportedFuelType.values.map((v) => v.name).toList(),
    'tunnelRestrictionCode':
        TunnelRestrictionCode.values.map((v) => v.code).toList(),
  };
  for (final entry in enums.entries) {
    if (raw[entry.key] != null && !entry.value.contains(raw[entry.key])) {
      throw FormatException(
          '${entry.key} must be one of ${entry.value.join(", ")}');
    }
  }
  return RouteRequestParams.fromJson(raw);
}

class _OfflineRouteLabState extends State<OfflineRouteLab> {
  final _editor = TextEditingController();
  final _store = OfflineTestStore();
  final _log = OfflineMethodLog(limit: 80);
  final _offline = NBNavigation.offline;
  String _preset = 'N1';
  NavigationRouteMode _mode = NavigationRouteMode.offlineOnly;
  List<DirectionsRoute> _routes = [];
  int _selected = 0;
  bool _busy = false;
  bool _simulate = true;
  String _status = 'Initialize the engine before requesting an offline route.';
  Map<String, dynamic> _result = {};

  @override
  void initState() {
    super.initState();
    _editor.text =
        const JsonEncoder.withIndent('  ').convert(offlineRoutePreset(_preset));
  }

  Future<void> _run(String name, Future<void> Function() action) async {
    if (_busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _busy = true);
    try {
      await _log.run(name, action);
    } catch (error) {
      if (mounted) setState(() => _status = offlineDebugJson(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _initialize() async {
    final data = await _store.dataConfiguration();
    await _offline.initialize(configuration: data);
    final config = await _offline.getConfiguration();
    if (mounted) {
      setState(() {
        _mode = config.routeMode;
        _status =
            'Engine initialized; process ID: $pid. Download regions in Offline Downloads.';
      });
    }
  }

  Future<void> _calculate() async {
    // Clear the previous route even when parsing or the native request fails.
    setState(() {
      _routes = [];
      _selected = 0;
      _result = {};
    });
    final params = parseOfflineRouteRequest(_editor.text);
    await _offline.configure(routeMode: _mode);
    final response = await NBNavigation.fetchRoute(params);
    final result = <String, dynamic>{
      'pid': pid,
      'time': DateTime.now().toUtc().toIso8601String(),
      'preset': _preset,
      'routeMode': _mode.name,
      'request': offlineDebugValue(params.toJson()),
      'source': response.routeSource?.name,
      'errorCode': response.errorCode,
      'message': response.message,
      'errorDetails': offlineDebugValue(response.errorDetails),
      'routeCount': response.directionsRoutes.length,
      'routes': response.directionsRoutes
          .map((route) => offlineDebugValue(route.toJson()))
          .toList(),
    };
    if (mounted) {
      setState(() {
        _routes = response.directionsRoutes;
        _result = result;
        _status =
            'Live result: ${response.routeSource?.name ?? "unknown source"}; ${_routes.length} routes; error: ${response.errorCode ?? "none"}';
      });
    }
  }

  Future<void> _saveCache() async {
    final path = await _store.write('route-cache', {
      'schema': 1,
      'provider': (await _offline.getCurrentOfflineDataSource()).name,
      'savedPid': pid,
      'savedAt': DateTime.now().toUtc().toIso8601String(),
      'selected': _selected,
      'historicalSource': _result['source'],
      'routes': OfflineTestStore.withoutCredentials(
          _routes.map((route) => route.toJson()).toList()),
    });
    if (mounted) {
      setState(() => _status =
          'Saved route cache in app storage: $path. Terminate and reopen the app to test cold restore.');
    }
  }

  Future<void> _restoreCache() async {
    final data = await _store.read('route-cache');
    if (data == null) throw StateError('No saved route cache');
    if ((data['provider'] ?? 'tomTom') !=
        (await _offline.getCurrentOfflineDataSource()).name) {
      throw StateError(
          'Switch to the original map provider to restore this route.');
    }
    if (data['schema'] != 1) {
      throw const FormatException('Unsupported cache schema');
    }
    final routes = (data['routes'] as List)
        .map((row) =>
            DirectionsRoute.fromJson(Map<String, dynamic>.from(row as Map)))
        .toList();
    if (routes.isEmpty) throw const FormatException('Empty route cache');
    final selected = data['selected'] as int;
    if (selected < 0 || selected >= routes.length) {
      throw const FormatException('Invalid cached selection');
    }
    if (mounted) {
      setState(() {
        _routes = routes;
        _selected = selected;
        _result = {
          'restoredCache': true,
          'savedPid': data['savedPid'],
          'pid': pid,
          'historicalSource': data['historicalSource'],
          'savedAt': data['savedAt']
        };
        _status =
            'Restored ${routes.length} cached routes. Saved PID: ${data['savedPid']}; current PID: $pid. No route request was made.';
      });
    }
  }

  Future<void> _roundTrip() async {
    for (final route in _routes) {
      final original = route.toJson();
      final restored = DirectionsRoute.fromJson(
              jsonDecode(jsonEncode(original)) as Map<String, dynamic>)
          .toJson();
      if (!mapEqualsDeep(original, restored)) {
        throw StateError('Route JSON changed during round-trip');
      }
    }
    if (mounted) {
      setState(() =>
          _status = 'Round-trip stable for all ${_routes.length} routes.');
    }
  }

  Future<void> _launch(String kind) async {
    final granted =
        await const MethodChannel('nb_navigation_flutter_example/permissions')
            .invokeMethod<bool>('requestLocationPermission');
    if (granted != true) {
      throw StateError('Location permission is required for navigation');
    }
    if (!mounted) return;
    final route = _routes[_selected];
    final config = NavigationLauncherConfig(
        route: route,
        routes: _routes,
        shouldSimulateRoute: _simulate,
        useCustomNavigationStyle: false);
    switch (kind) {
      case 'Full screen':
        await NBNavigation.startNavigation(config);
      case 'Preview':
        await NBNavigation.startPreviewNavigation(route);
      case 'Embedded':
        await Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => _LabNavigation(config: config, log: _log)));
    }
  }

  Future<void> _export() async {
    final memory = await OfflineTestStore.channel
        .invokeMapMethod<String, dynamic>('memory');
    final report = <String, dynamic>{
      'pid': pid,
      'platform': Platform.operatingSystem,
      'result': _result,
      'memorySample': memory,
      'calls': _log.entries
    };
    final safe = Map<String, dynamic>.from(offlineDebugValue(report) as Map);
    final path = await _store.write('route-report', safe);
    await Clipboard.setData(ClipboardData(text: offlineDebugJson(safe)));
    if (mounted) {
      setState(() => _status = 'Redacted report copied and saved: $path');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text(OfflineRouteLab.title)),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Text(
              'Use Offline Downloads to prepare both routing and map data. Presets require matching regional coverage. Restricted-road results require a known road fixture.'),
          SelectableText('Current process ID: $pid'),
          FilledButton(
              onPressed: _busy ? null : () => _run('initialize', _initialize),
              child: const Text('Initialize Engine')),
          DropdownButton<String>(
              isExpanded: true,
              value: _preset,
              items: [for (var i = 1; i <= 14; i++) 'N$i', 'Truck fields']
                  .map((id) => DropdownMenuItem(value: id, child: Text(id)))
                  .toList(),
              onChanged: _busy
                  ? null
                  : (value) => setState(() {
                        _preset = value!;
                        _editor.text = const JsonEncoder.withIndent('  ')
                            .convert(offlineRoutePreset(value));
                        _routes = [];
                        _result = {};
                      })),
          DropdownButton<NavigationRouteMode>(
              isExpanded: true,
              value: _mode,
              items: NavigationRouteMode.values
                  .map((mode) =>
                      DropdownMenuItem(value: mode, child: Text(mode.name)))
                  .toList(),
              onChanged:
                  _busy ? null : (mode) => setState(() => _mode = mode!)),
          TextField(
              controller: _editor,
              enabled: !_busy,
              minLines: 8,
              maxLines: 20,
              decoration: const InputDecoration(
                  labelText: 'Route request JSON',
                  helperText:
                      'Coordinates: [longitude, latitude]. All SDK request fields are editable.',
                  border: OutlineInputBorder())),
          FilledButton(
              onPressed: _busy ? null : () => _run('fetchRoute', _calculate),
              child: const Text('Calculate Route')),
          SelectableText(_status, key: const ValueKey('route-lab-status')),
          if (_routes.isNotEmpty)
            DropdownButton<int>(
                value: _selected,
                isExpanded: true,
                items: List.generate(
                    _routes.length,
                    (i) => DropdownMenuItem(
                        value: i,
                        child: Text(
                            'Route ${i + 1}: ${_routes[i].distance} m; ${_routes[i].duration} s'))),
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _selected = value!)),
          SwitchListTile(
              title: const Text('Simulate Navigation'),
              value: _simulate,
              onChanged:
                  _busy ? null : (value) => setState(() => _simulate = value)),
          Wrap(spacing: 8, children: [
            for (final kind in ['Full screen', 'Preview', 'Embedded'])
              OutlinedButton(
                  onPressed: _busy || _routes.isEmpty
                      ? null
                      : () => _run(kind, () => _launch(kind)),
                  child: Text(kind)),
            OutlinedButton(
                onPressed: _busy || _routes.isEmpty
                    ? null
                    : () => _run('saveCache', _saveCache),
                child: const Text('Save Route Cache')),
            OutlinedButton(
                onPressed:
                    _busy ? null : () => _run('restoreCache', _restoreCache),
                child: const Text('Restore Route Cache')),
            OutlinedButton(
                onPressed: _busy || _routes.isEmpty
                    ? null
                    : () => _run('roundTrip', _roundTrip),
                child: const Text('Verify JSON Round-trip')),
            OutlinedButton(
                onPressed: _busy ? null : () => _run('export', _export),
                child: const Text('Export Report')),
            OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => _run('deleteCache', () async {
                          await _store.remove('route-cache');
                          if (mounted) {
                            setState(
                                () => _status = 'Saved route cache deleted.');
                          }
                        }),
                child: const Text('Delete Route Cache')),
          ]),
          ExpansionTile(
              title: const Text('Request and Native Result'),
              children: [SelectableText(offlineDebugJson(_result))]),
          ExpansionTile(
              title: const Text('Call History'),
              children: [SelectableText(_log.export())]),
        ]),
      );

  @override
  void dispose() {
    _editor.dispose();
    super.dispose();
  }
}

/// Compare decoded JSON structurally; key ordering is not significant.
bool mapEqualsDeep(Object? a, Object? b) {
  if (a is Map && b is Map) {
    return a.length == b.length &&
        a.keys.every(
            (key) => b.containsKey(key) && mapEqualsDeep(a[key], b[key]));
  }
  if (a is List && b is List) {
    return a.length == b.length &&
        List.generate(a.length, (i) => i)
            .every((i) => mapEqualsDeep(a[i], b[i]));
  }
  return a == b;
}

class _LabNavigation extends StatelessWidget {
  const _LabNavigation({required this.config, required this.log});
  final NavigationLauncherConfig config;
  final OfflineMethodLog log;
  void _event(String name, Object? value) {
    // A bounded record avoids keeping every high-frequency progress payload.
    log.entries.insert(0, {
      'event': name,
      'time': DateTime.now().toUtc().toIso8601String(),
      'value': offlineDebugValue(value)
    });
    if (log.entries.length > log.limit) log.entries.removeLast();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Embedded Navigation')),
        body: NBNavigationView(
            navigationOptions: config,
            onNavigationViewReady: (_) => _event('ready', null),
            onProgressChange: (progress) =>
                _event('progress', progress?.toString()),
            onNavigationCancelling: () => _event('cancel', null),
            onArriveAtWaypoint: (waypoint) =>
                _event('arrival', waypoint?.toString()),
            onRerouteFromLocation: (location) =>
                _event('rerouteFrom', location?.toString()),
            onRerouteAlongCallback: (route) =>
                _event('rerouteAlong', route?.toJson()),
            onRerouteFailureCallback: (message) =>
                _event('rerouteFailure', message),
            onNavigationError: (error) {
              _event('navigationError', error);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(offlineDebugJson(error))));
              }
            }),
      );
}
