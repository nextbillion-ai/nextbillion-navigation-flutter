import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, setEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

import 'full_navigation/guidance.dart';
import 'full_navigation/settings.dart';
import 'full_navigation/settings_page.dart';
import 'full_navigation/stops.dart';
import 'full_navigation/trip_map.dart';
import 'offline_diagnostics.dart';
import 'offline_location_search.dart';
import 'offline_maps_page.dart';
import 'offline_test_store.dart';

class FullNavigationExample extends StatefulWidget {
  static const title = 'Full Navigation Experience Example';
  const FullNavigationExample({super.key, this.store});
  final OfflineTestStore? store;

  @override
  State<FullNavigationExample> createState() => _FullNavigationState();
}

class _FullNavigationState extends State<FullNavigationExample>
    with WidgetsBindingObserver {
  final sdk = NBNavigation.offline;
  late final store = widget.store ?? OfflineTestStore();
  final history = OfflineMethodLog();
  final recent = <OfflinePlace>[];
  var map = GlobalKey<TripMapState>();
  CameraPosition camera =
      const CameraPosition(target: LatLng(39.5, -98.35), zoom: 4);
  LatLng? location;
  bool locating = false;
  bool useLocation = false;
  bool configuring = true;
  bool fetching = false;
  bool launching = false;
  bool ownsExitCallback = false;
  bool recording = false;
  static const native = MethodChannel('example/navigation_settings');

  Future<void> _stopLog() async {
    if (!recording) return;
    recording = false;
    try {
      await native.invokeMethod<void>('stopLog');
    } catch (e) {
      _notice(e);
    }
  }

  int revision = 0;
  NavigationSettings settings = NavigationSettings();
  OfflineNavigationConfiguration? previous;
  Future<void>? initialization;
  bool offlineReady = false;
  StreamSubscription<List<OfflineRegionProgress>>? updates;
  Timer? refresh;
  List<Stop> stops = [];
  RouteRequestParams? request;
  DirectionsRouteResponse? result;
  List<DirectionsRoute> get routes => result?.directionsRoutes ?? const [];
  int selected = 0;
  String? error;
  static const defaultUrl = 'https://api.nextbillion.io';
  ApiSettings api = const ApiSettings(defaultUrl, defaultUrl, '', '');
  String? routingBase;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) map.currentState?.refresh();
  }

  void _notice(Object message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(redactOfflineText(message.toString()))));
    }
  }

  Future<void> _load() async {
    NavigationSettings next = NavigationSettings();
    try {
      previous = await sdk.getConfiguration();
      final saved = await store.read(NavigationSettings.file);
      settings.flags['orbis'] = await sdk.getCurrentOfflineDataSource() ==
          OfflineDataSource.tomTomOrbis;
      if (saved != null) {
        next = NavigationSettings(saved);
      } else {
        next.network = previous!.networkPolicy;
      }
    } catch (e) {
      _notice(e);
    }
    try {
      routingBase = await NBNavigation.getRoutingBaseUri();
      final base = await NextBillion.getBaseUri();
      api = ApiSettings(base?.isNotEmpty == true ? base! : defaultUrl,
          routingBase?.isNotEmpty == true ? routingBase! : defaultUrl, '', '');
    } catch (_) {/* The SDK also supports its default endpoint. */}
    if (!mounted) return;
    if (routingBase?.isEmpty == true) routingBase = null;
    await _apply(next, save: false);
  }

  Future<void> _initialize() async {
    final pending = initialization ??= store
        .dataConfiguration()
        .then((source) => sdk.initialize(configuration: source));
    try {
      await pending;
      if (!mounted || !identical(initialization, pending) || offlineReady) {
        return;
      }
      setState(() => offlineReady = true);
      Set<int>? completedMaps;
      updates ??= sdk.progress.listen((rows) {
        // The SDK can repeat identical progress snapshots even while idle.
        final completed = {
          for (final row in rows)
            if (row.mapTiles?.state == OfflineTaskState.completed) row.regionId
        };
        if (setEquals(completedMaps, completed)) return;
        completedMaps = completed;
        refresh?.cancel();
        refresh = Timer(const Duration(milliseconds: 350),
            () => map.currentState?.refresh());
      }, onError: _notice);
    } catch (e) {
      if (identical(initialization, pending)) initialization = null;
      if (!settings.online) rethrow;
    }
  }

  // Rapid map toggles share the same temporary settings file.
  Future<void> _pendingSave = Future.value();
  Future<void> _save() {
    final snapshot = settings.toJson();
    return _pendingSave = _pendingSave.then((_) async {
      try {
        await store.write(NavigationSettings.file, snapshot);
      } catch (_) {
        _notice('Could not save settings. Changes apply to this session.');
      }
    });
  }

  Future<void> _apply(NavigationSettings next,
      {ApiSettings? endpoints,
      Map<String, dynamic>? source,
      bool save = true,
      bool maps = false}) async {
    // Preserve the selected alternative when changing only the presentation.
    final keepRoute = routes.isNotEmpty &&
        endpoints == null &&
        source == null &&
        settings.tileServer == next.tileServer &&
        settings.source == next.source &&
        jsonEncode(request) ==
            jsonEncode(next.request(
                stops, WidgetsBinding.instance.platformDispatcher.locale,
                baseUrl: routingBase));
    setState(() {
      configuring = true;
      if (!keepRoute) _invalidate();
    });
    try {
      previous ??= await sdk.getConfiguration();
      if (!mounted) return;
      final switchProvider = next.tomTom && next.provider != settings.provider;
      if (source != null && !switchProvider) {
        try {
          await initialization;
        } catch (_) {
          /* A failed initialization can be retried with the new source. */
        }
        if (!mounted) return;
        refresh?.cancel();
        initialization = null;
        if (!mounted) return;
        setState(() => offlineReady = false);
        await sdk.shutdown();
        await store.write('data-source', source);
        if (!mounted) return;
      }
      if (next.tileServer != settings.tileServer) {
        try {
          await initialization;
        } catch (_) {
          // A provider change can recover from a failed initialization.
        }
        if (!mounted) return;
        if (switchProvider) {
          final config = source != null
              ? OfflineTestStore.configurationFromJson(source)
              : await store.dataConfiguration();
          try {
            await sdk.switchOfflineDataSource(next.provider,
                configuration: config);
          } on PlatformException {
            // The SDK can change the tile server before initialization fails.
            final current = await sdk.getCurrentOfflineDataSource();
            if (mounted && current != settings.provider) {
              setState(() {
                settings.flags['mapTiler'] = false;
                settings.flags['orbis'] =
                    current == OfflineDataSource.tomTomOrbis;
                initialization = null;
                offlineReady = false;
                map = GlobalKey<TripMapState>();
              });
            }
            rethrow;
          }
          if (source != null) await store.write('data-source', source);
        } else {
          final ok =
              await NBNavigation.switchTileServer(server: next.tileServer);
          if (!ok) throw StateError('Unable to switch the tile server.');
        }
        // The native provider switch reattaches the shared progress stream.
        refresh?.cancel();
        initialization = null;
        offlineReady = false;
        if (!mounted && !next.tomTom) {
          await NBNavigation.switchTileServer(server: settings.tileServer);
          return;
        }
      }
      if (!mounted) return;
      setState(() {
        if (source != null ||
            next.tileServer != settings.tileServer ||
            next.lineColor != settings.lineColor ||
            next.lineScale != settings.lineScale ||
            next.style != settings.style ||
            endpoints != null) {
          map = GlobalKey<TripMapState>();
        }
        settings = next;
      });
      if (endpoints != null) {
        if (endpoints.key.isNotEmpty) {
          await NextBillion.setAccessKey(endpoints.key);
        }
        await NextBillion.setBaseUri(endpoints.global);
        await NBNavigation.setRoutingBaseUri(endpoints.routing);
        routingBase = endpoints.routing;
        api = ApiSettings(
            endpoints.global, endpoints.routing, '', endpoints.mapStyle);
      }
      if (!mounted) return;
      await sdk.configure(
          routeMode: settings.source, networkPolicy: settings.network);
      if (!mounted) return;
      if (save) await _save();
      if (!mounted) return;
      if (!settings.enabled('logging')) history.entries.clear();
      if (settings.tomTom &&
          (source != null ||
              settings.source != NavigationRouteMode.onlineOnly ||
              settings.enabled('showRegions'))) {
        unawaited(_initialize().catchError((Object e) => _notice(e)));
      }
    } catch (e) {
      if (mounted && !keepRoute && stops.length >= 2) {
        setState(() => error = redactOfflineText(e.toString()));
      } else {
        _notice(e);
      }
      return;
    } finally {
      if (mounted) setState(() => configuring = false);
    }
    if (!mounted) return;
    if (maps) {
      await _maps();
    } else if (!keepRoute && stops.length >= 2) {
      await _calculate();
    }
  }

  void _change(void Function(NavigationSettings) edit) {
    final next = NavigationSettings(settings.toJson());
    edit(next);
    unawaited(_apply(next));
  }

  void _toggleRegions() {
    // Only change the overlay. Keep any in-flight route request and selection.
    final show = !settings.enabled('showRegions');
    setState(() {
      settings = NavigationSettings(settings.toJson())
        ..flags['showRegions'] = show;
    });
    if (show && !offlineReady) {
      unawaited(_initialize().catchError((Object e) => _notice(e)));
    }
    unawaited(_save());
  }

  Future<void> _maps() async {
    if (!settings.tomTom) {
      final enable = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('Switch to TomTom?'),
                  content: const Text(
                      'Offline maps require TomTom or TomTom Orbis.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Cancel')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Switch'))
                  ]));
      if (mounted && enable == true) {
        await _apply(
            NavigationSettings(settings.toJson())..flags['mapTiler'] = false,
            maps: true);
      }
      return;
    }
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => OfflineMapsPage(store: store)));
    if (!mounted) return;
    try {
      final config = await sdk.getConfiguration();
      if (!mounted) return;
      settings.network = config.networkPolicy;
      await _save();
      map.currentState?.refresh();
      if (mounted &&
          stops.length >= 2 &&
          (routes.isEmpty ||
              settings.source != NavigationRouteMode.onlineOnly)) {
        await _calculate();
      }
    } catch (e) {
      _notice(e);
    }
  }

  Future<void> _settings() async {
    final change = await Navigator.push<SettingsResult>(
        context,
        MaterialPageRoute(
            builder: (_) => NavigationSettingsPage(
                initial: settings,
                store: store,
                api: api,
                history: history,
                diagnostics: () => offlineDebugJson({
                      'request': request?.toJson(),
                      'source': result?.routeSource?.name,
                      'message': error ?? result?.message,
                      'code': result?.errorCode,
                      'details': result?.errorDetails,
                      'routes': [for (final route in routes) route.toJson()],
                    }))));
    if (mounted && change != null) {
      await _apply(change.settings,
          endpoints: change.api, maps: change.openMaps, source: change.source);
    }
  }

  void _invalidate() {
    revision++;
    result = null;
    request = null;
    error = null;
    selected = 0;
    fetching = false;
  }

  void _setStops(List<Stop> points) {
    setState(() {
      _invalidate();
      stops = points;
      useLocation = false;
    });
    if (stops.length >= 2) unawaited(_calculate());
  }

  void _point(LatLng point) {
    final stop = Stop(
        '${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}',
        point);
    if (stops.length < 2) {
      _setStops([...stops, stop]);
    } else {
      _setStops(
          [...stops.take(stops.length - 1), stop.withCurb(stops.last.curb)]);
    }
  }

  Future<void> _pick(int index) async {
    final stop = await searchStop(context, settings,
        index < stops.length ? stops[index].point : camera.target, recent);
    if (!mounted || stop == null) return;
    if (index >= stops.length) {
      _setStops([...stops, stop]);
    } else {
      _setStops([...stops]..[index] = stop.withCurb(stops[index].curb));
    }
  }

  Future<void> _edit() async {
    final points = await Navigator.push<List<Stop>>(
        context,
        MaterialPageRoute(
            builder: (_) =>
                StopsPage(stops: stops, settings: settings, recent: recent)));
    if (mounted && points != null) _setStops(points);
  }

  Future<bool> _permission({bool guidance = false}) async {
    const channel = MethodChannel('nb_navigation_flutter_example/permissions');
    final granted =
        await channel.invokeMethod<bool>('requestLocationPermission') ?? false;
    if (!granted) {
      _notice(guidance
          ? 'Allow location access to start navigation.'
          : 'Allow location access to use GPS.');
    }
    return granted;
  }

  Future<void> _locate() async {
    try {
      if (!await _permission() || !mounted) return;
      setState(() {
        locating = true;
        useLocation = stops.isEmpty;
      });
      await WidgetsBinding.instance.endOfFrame;
      await map.currentState?.locate();
      if (mounted && useLocation && location != null) {
        _setStops([Stop('Your location', location!)]);
      }
    } catch (e) {
      _notice(e);
    }
  }

  Future<T> _logged<T>(String name, Future<T> Function() call,
          [Map<String, Object?> args = const {}]) =>
      settings.enabled('logging')
          ? history.run(name, call, arguments: args)
          : call();

  Future<void> _calculate() async {
    if (stops.length < 2 || configuring) return;
    setState(() {
      _invalidate();
      fetching = true;
    });
    final id = revision;
    try {
      final params = settings.request(
          stops, WidgetsBinding.instance.platformDispatcher.locale,
          baseUrl: routingBase);
      request = params;
      await sdk.configure(
          routeMode: settings.source, networkPolicy: settings.network);
      if (!mounted || id != revision) return;
      if (settings.source != NavigationRouteMode.onlineOnly) {
        await _initialize();
      }
      if (!mounted || id != revision) return;
      final response = await _logged(
          'fetchRoute', () => NBNavigation.fetchRoute(params), params.toJson());
      if (!mounted || id != revision) return;
      setState(() {
        result = response;
        if (routes.isEmpty) {
          error =
              response.errorDetails?['code'] == 'OFFLINE_DATA_VERSION_MISMATCH'
                  ? 'Update the road network for this trip in Offline Maps.'
                  : redactOfflineText(response.message ?? 'No route found');
        }
      });
    } catch (e) {
      if (mounted && id == revision) {
        setState(() => error = redactOfflineText(e.toString()));
      }
    } finally {
      if (mounted && id == revision) setState(() => fetching = false);
    }
  }

  Future<void> _launch({bool preview = false}) async {
    final id = revision;
    setState(() => launching = true);
    try {
      final style = api.mapStyle.isEmpty ? null : api.mapStyle;
      if (preview) {
        await _logged(
            'previewNavigation',
            () => NBNavigation.startPreviewNavigation(routes[selected],
                mapStyle: style));
        return;
      }
      final simulated = settings.enabled('simulate');
      // Android's foreground NavigationService requires location permission
      // even when its location provider simulates a trip.
      if (defaultTargetPlatform == TargetPlatform.android || !simulated) {
        if (!await _permission(guidance: true) || !mounted || id != revision) {
          return;
        }
      }
      if (!simulated) setState(() => locating = true);
      if (!mounted || id != revision) return;
      final options = settings.launch(routes, selected, mapUrl: style);
      if (settings.enabled('csv')) {
        recording = await native.invokeMethod<bool>('startLog') ?? false;
        if (!mounted || id != revision) {
          await _stopLog();
          return;
        }
      }
      ownsExitCallback = true;
      await NBNavigation.setOnNavigationExitCallback((refresh, remaining) {
        unawaited(_stopLog());
        if (!mounted || id != revision || simulated) return;
        if (!refresh) {
          _setStops([]);
        } else if (location != null &&
            remaining > 0 &&
            remaining < stops.length) {
          _setStops([
            Stop('Your location', location!),
            ...stops.skip(stops.length - remaining)
          ]);
        }
      });
      if (mounted && id == revision) {
        await _logged(
            'startNavigation', () => NBNavigation.startNavigation(options));
      }
    } catch (e) {
      await _stopLog();
      _notice(e);
    } finally {
      if (mounted) setState(() => launching = false);
    }
  }

  @override
  void dispose() {
    revision++;
    WidgetsBinding.instance.removeObserver(this);
    refresh?.cancel();
    unawaited(updates?.cancel());
    unawaited(_stopLog());
    if (ownsExitCallback) {
      unawaited(NBNavigation.setOnNavigationExitCallback((_, __) {}));
    }
    final original = previous;
    if (original != null) {
      unawaited(sdk
          .configure(
              routeMode: original.routeMode,
              networkPolicy: original.networkPolicy)
          .catchError((Object _) {}));
    }
    if (!settings.tomTom) {
      unawaited(NBNavigation.switchTileServer(
              server: settings.enabled('orbis')
                  ? WellKnownTileServer.nbTomtomOrbis
                  : WellKnownTileServer.nbTomtom)
          .catchError((Object _) => false));
    }
    super.dispose();
  }

  Widget _menu<T>(IconData icon, String label, String tooltip,
          Map<T, String> values, ValueChanged<T> choose) =>
      PopupMenuButton<T>(
          tooltip: tooltip,
          onSelected: choose,
          itemBuilder: (_) => [
                for (final entry in values.entries)
                  PopupMenuItem(value: entry.key, child: Text(entry.value))
              ],
          child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 18),
                const SizedBox(width: 6),
                Text(label),
                const Icon(Icons.expand_more, size: 16)
              ])));

  Widget _search(int i, String hint, IconData icon) => InkWell(
      onTap: () => _pick(i),
      child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(children: [
            Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 10),
            Expanded(
                child: Text(i < stops.length ? stops[i].name : hint,
                    maxLines: 1, overflow: TextOverflow.ellipsis))
          ])));

  Widget _planner() => Column(children: [
        Row(children: [
          Expanded(
              child: Column(children: [
            _search(0, 'Choose start', Icons.trip_origin),
            if (stops.isNotEmpty)
              _search(stops.length > 1 ? stops.length - 1 : 1,
                  'Choose destination', Icons.place_outlined),
          ])),
          IconButton(
              tooltip: 'Edit stops',
              onPressed: _edit,
              icon: const Icon(Icons.playlist_add)),
          if (stops.isNotEmpty)
            IconButton(
                tooltip: 'Clear trip',
                onPressed: () => _setStops([]),
                icon: const Icon(Icons.close)),
        ]),
        const Divider(height: 1),
        SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              _menu(
                  Icons.route,
                  sourceLabels[settings.source]!,
                  'Route mode',
                  sourceLabels,
                  (v) => _change((s) {
                        s.mode = v;
                        if (v != NavigationRouteMode.onlineOnly) {
                          s.flags['mapTiler'] = false;
                        }
                      })),
              _menu(
                  switch (settings.vehicle) {
                    Vehicle.truck => Icons.local_shipping,
                    Vehicle.bike => Icons.directions_bike,
                    Vehicle.motorcycle => Icons.motorcycle,
                    Vehicle.taxi => Icons.local_taxi,
                    _ => Icons.directions_car
                  },
                  settings.vehicle == Vehicle.truck
                      ? settings.profile?.name ?? 'truck'
                      : settings.vehicle.name,
                  'Vehicle',
                  {for (final v in Vehicle.values) v: v.name},
                  (v) => _change((s) => s.vehicle = v)),
              TextButton.icon(
                  onPressed: _settings,
                  icon: const Icon(Icons.tune, size: 18),
                  label: const Text('Options')),
            ])),
      ]);

  Widget _summary() {
    final unit = request?.unit ?? SupportedUnits.metric;
    final hasLine =
        routes.isNotEmpty && routes[selected].geometry?.isNotEmpty == true;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      if (fetching || configuring) const LinearProgressIndicator(),
      if (error != null)
        ListTile(
            title: Text(error!, maxLines: 3, overflow: TextOverflow.ellipsis),
            trailing:
                TextButton(onPressed: _calculate, child: const Text('Retry'))),
      if (routes.isEmpty && error == null && !fetching && !configuring)
        Padding(
            padding: const EdgeInsets.all(10),
            child: Text(stops.isEmpty
                ? 'Search or long press the map to set a start'
                : 'Long press the map to set a destination')),
      if (routes.isNotEmpty) ...[
        ListTile(
            dense: true,
            title: Text(
                '${duration(routes[selected].duration)}  ·  ${distance(routes[selected].distance, unit)}',
                style: Theme.of(context).textTheme.titleMedium),
            subtitle: Text(
                '${result?.routeSource?.name ?? "Unknown source"} · ${stops.length} stops · ${settings.enabled("simulate") ? "Simulation" : "GPS"}'),
            trailing: TextButton(
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => RouteDetails(
                            route: routes[selected],
                            index: selected,
                            params: request!))),
                child: const Text('Details & steps'))),
        if (result?.routeSource == NavigationRouteSource.offline &&
            settings.flexible &&
            !settings.shortest &&
            settings.avoid.any(NavigationSettings.onlineOnlyAvoid))
          const ListTile(
              dense: true,
              leading: Icon(Icons.info_outline),
              title: Text('Offline routes ignore geofence ID avoidances.')),
        if (routes[selected].toll case final toll?)
          TollSummary(toll: toll, unit: unit),
        if (routes.length > 1)
          SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final (i, route) in routes.indexed)
                  Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                          label: Text('${i + 1} · ${duration(route.duration)}'),
                          selected: i == selected,
                          onSelected: (_) => setState(() => selected = i)))
              ])),
        if (!hasLine)
          const Text('Enable route overview to draw and navigate.')
        else
          Wrap(spacing: 6, alignment: WrapAlignment.center, children: [
            TextButton(
                onPressed: () => _launch(preview: true),
                child: const Text('Preview')),
            FilledButton.icon(
                onPressed: _launch,
                icon: const Icon(Icons.navigation, size: 17),
                label:
                    Text(settings.enabled('simulate') ? 'Simulate' : 'Start')),
          ]),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final blocked = configuring || launching;
    final showRegions = settings.enabled('showRegions');
    return Scaffold(
        appBar: AppBar(title: const Text('Full Navigation'), actions: [
          IconButton(
              tooltip: OfflineMapsPage.title,
              onPressed: blocked ? null : _maps,
              icon: const Icon(Icons.download_for_offline_outlined)),
          IconButton(
              tooltip: 'Settings',
              onPressed: blocked ? null : _settings,
              icon: const Icon(Icons.settings_outlined)),
        ]),
        body: SafeArea(
            child: AbsorbPointer(
                absorbing: blocked,
                child: LayoutBuilder(builder: (context, box) {
                  final planner = _planner();
                  final summary = _summary();
                  final canvas = Stack(fit: StackFit.expand, children: [
                    TripMap(
                        key: map,
                        settings: settings,
                        offlineReady: offlineReady,
                        routes: routes,
                        stops: stops,
                        index: selected,
                        initial: camera,
                        locating: locating,
                        onSelect: (i) => setState(() => selected = i),
                        onPoint: _point,
                        onCamera: (v) => camera = v,
                        onLocation: (v) {
                          location = v;
                          if (useLocation && mounted) {
                            _setStops([Stop('Your location', v)]);
                          }
                        }),
                    Positioned(
                        right: 10,
                        top: 8,
                        child: Material(
                            color: Theme.of(context).colorScheme.surface,
                            elevation: 2,
                            borderRadius: BorderRadius.circular(24),
                            child: Column(children: [
                              PopupMenuButton<NBMapStyleType>(
                                  tooltip: 'Map style',
                                  icon: const Icon(Icons.layers_outlined),
                                  onSelected: (v) =>
                                      _change((s) => s.style = v),
                                  itemBuilder: (_) => [
                                        for (final v in NBMapStyleType.values)
                                          PopupMenuItem(
                                              value: v, child: Text(v.name))
                                      ]),
                              if (settings.tomTom)
                                IconButton.filledTonal(
                                    tooltip: showRegions
                                        ? 'Hide downloaded regions'
                                        : 'Show downloaded regions',
                                    isSelected: showRegions,
                                    selectedIcon: const Icon(Icons.map),
                                    icon: const Icon(Icons.map_outlined),
                                    onPressed: _toggleRegions),
                              IconButton(
                                  tooltip: 'My location',
                                  onPressed: _locate,
                                  icon: const Icon(Icons.my_location)),
                            ]))),
                  ]);
                  if (box.maxHeight < 430 && box.maxWidth > 550) {
                    return Row(children: [
                      SizedBox(
                          width: 320,
                          child: SingleChildScrollView(
                              child: Column(children: [planner, summary]))),
                      Expanded(child: canvas)
                    ]);
                  }
                  return Column(children: [
                    ConstrainedBox(
                        constraints:
                            BoxConstraints(maxHeight: box.maxHeight * .32),
                        child: SingleChildScrollView(child: planner)),
                    Expanded(child: canvas),
                    ConstrainedBox(
                        constraints:
                            BoxConstraints(maxHeight: box.maxHeight * .40),
                        child: SingleChildScrollView(child: summary)),
                  ]);
                }))));
  }
}
