import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

import '../offline_location_search.dart';
import 'settings.dart';

Future<Stop?> searchStop(BuildContext context, NavigationSettings settings,
    LatLng? center, List<OfflinePlace> recent) async {
  final place = await Navigator.push<OfflinePlace>(
      context,
      MaterialPageRoute(
          builder: (_) => OfflineLocationSearch(
              center: center, online: settings.online, recent: recent)));
  if (place == null) return null;
  recent.remove(place);
  recent.insert(0, place);
  if (recent.length > 10) recent.removeLast();
  return Stop(place.name, place.position);
}

List<Stop> parseStops(String value) {
  final stops = <Stop>[];
  for (final item in value
      .split(RegExp(r'[;|\n]'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)) {
    final parts = item.split(',');
    final lat = double.tryParse(parts.first);
    final lng = double.tryParse(parts.last);
    if (parts.length != 2 ||
        lat == null ||
        lng == null ||
        !lat.isFinite ||
        !lng.isFinite ||
        lat.abs() > 90 ||
        lng.abs() > 180) {
      throw FormatException('Invalid coordinates at stop ${stops.length + 1}');
    }
    stops.add(Stop(item, LatLng(lat, lng)));
  }
  if (stops.length < 2) {
    throw const FormatException('Enter a start and a destination');
  }
  return stops;
}

List<Stop> optimizedStops(List<Stop> stops, List steps) {
  final order = steps.map((step) => step['location_index'] as int).toList();
  if (order.length != stops.length ||
      order.toSet().length != stops.length ||
      order.first != 0 ||
      order.last != stops.length - 1 ||
      order.any((i) => i < 0 || i >= stops.length)) {
    throw const FormatException('Optimization did not return every stop.');
  }
  return order.map((i) => stops[i]).toList();
}

Future<List<Stop>> _optimize(
    HttpClient client, List<Stop> stops, NavigationSettings settings) async {
  final key = await NextBillion.getAccessKey();
  final base = await NextBillion.getBaseUri();
  if (key == null || key.isEmpty) throw StateError('Missing key');
  Future<Map> send(String path, {Map? body, String? id}) async {
    final uri = Uri.parse(
            base == null || base.isEmpty ? 'https://api.nextbillion.io' : base)
        .resolve(path)
        .replace(queryParameters: {'key': key, if (id != null) 'id': id});
    final req = await client.openUrl(body == null ? 'GET' : 'POST', uri);
    req.followRedirects = false;
    if (body != null) {
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(body));
    }
    final response = await req.close();
    if (response.statusCode != 200) {
      throw const HttpException('Optimization failed');
    }
    return jsonDecode(await utf8.decoder.bind(response).join()) as Map;
  }

  final truck = settings.vehicle == Vehicle.truck;
  final task = await send('/optimization/v2', body: {
    'description': 'Navigation optimize route',
    'jobs': [
      for (int i = 1; i < stops.length - 1; i++) {'id': i, 'location_index': i}
    ],
    'vehicles': [
      {'id': 1, 'start_index': 0, 'end_index': stops.length - 1}
    ],
    'locations': {
      'id': 1,
      'location': [
        for (final stop in stops)
          '${stop.point.latitude},${stop.point.longitude}'
      ]
    },
    'option': {
      'routing': {
        'mode': truck ? 'truck' : 'car',
        if (truck && settings.profile?.size != null)
          'truck_size': settings.profile!.size,
        if (truck && settings.profile?.weight != null)
          'truck_weight': settings.profile!.weight,
        if (settings.vehicle == Vehicle.taxi) 'allow': ['taxi', 'hov'],
      }
    },
  });
  final id = task['id'] as String;
  for (int i = 0; i < 15; i++) {
    await Future<void>.delayed(const Duration(seconds: 2));
    final result = await send('/optimization/v2/result', id: id);
    final routes = result['result']?['routes'] as List?;
    if (routes != null && routes.isNotEmpty) {
      return optimizedStops(stops, routes.first['steps']);
    }
  }
  throw TimeoutException('Optimization timed out');
}

class StopsPage extends StatefulWidget {
  const StopsPage(
      {super.key,
      required this.stops,
      required this.settings,
      required this.recent});
  final List<Stop> stops;
  final NavigationSettings settings;
  final List<OfflinePlace> recent;
  @override
  State<StopsPage> createState() => _StopsPageState();
}

class _StopsPageState extends State<StopsPage> {
  late List<Stop> stops = [...widget.stops];
  HttpClient? client;
  @override
  void dispose() {
    client?.close(force: true);
    super.dispose();
  }

  Future<void> _edit([int? index]) async {
    final stop = await searchStop(
        context,
        widget.settings,
        index == null ? stops.lastOrNull?.point : stops[index].point,
        widget.recent);
    if (!mounted || stop == null) return;
    setState(() {
      if (index != null) {
        stops[index] = stop.withCurb(stops[index].curb);
      } else {
        stops.insert(stops.length < 2 ? stops.length : stops.length - 1, stop);
      }
    });
  }

  Future<void> _import() async {
    String value = '';
    final key = GlobalKey<FormState>();
    final list = await showDialog<List<Stop>>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Import coordinates'),
                content: Form(
                    key: key,
                    child: TextFormField(
                        autofocus: true,
                        minLines: 3,
                        maxLines: 6,
                        decoration: const InputDecoration(
                            labelText: 'Latitude, longitude per line',
                            hintText: '40.7357, -74.1724\n40.4862, -74.4518'),
                        onChanged: (v) => value = v,
                        validator: (s) {
                          try {
                            parseStops(value);
                            return null;
                          } on FormatException catch (e) {
                            return e.message;
                          }
                        })),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () {
                        if (key.currentState!.validate()) {
                          Navigator.pop(ctx, parseStops(value));
                        }
                      },
                      child: const Text('Replace stops'))
                ]));
    if (mounted && list != null) setState(() => stops = list);
  }

  Future<void> _sort() async {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    setState(() => client = http);
    try {
      final result = await _optimize(http, stops, widget.settings)
          .timeout(const Duration(seconds: 45));
      if (mounted) setState(() => stops = result);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Unable to optimize. Stop order unchanged.')));
      }
    } finally {
      http.close(force: true);
      if (mounted) setState(() => client = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canSort = widget.settings.online &&
        const {Vehicle.car, Vehicle.truck, Vehicle.taxi}
            .contains(widget.settings.vehicle);
    return Scaffold(
        appBar: AppBar(title: const Text('Edit stops'), actions: [
          IconButton(
              tooltip: 'Import coordinates',
              onPressed: client == null ? _import : null,
              icon: const Icon(Icons.paste)),
          IconButton(
              tooltip: 'Reverse trip',
              onPressed: client != null || stops.length < 2
                  ? null
                  : () => setState(() => stops = stops.reversed.toList()),
              icon: const Icon(Icons.swap_vert)),
        ]),
        body: SafeArea(
            child: AbsorbPointer(
                absorbing: client != null,
                child: Column(children: [
                  if (client != null) const LinearProgressIndicator(),
                  Expanded(
                      child: ReorderableListView.builder(
                          buildDefaultDragHandles: false,
                          itemCount: stops.length,
                          // Support Flutter versions before onReorderItem.
                          // ignore: deprecated_member_use
                          onReorder: (from, to) => setState(() {
                                final stop = stops.removeAt(from);
                                stops.insert(to > from ? to - 1 : to, stop);
                              }),
                          itemBuilder: (_, i) {
                            final stop = stops[i];
                            final label = i == 0
                                ? 'Start'
                                : i == stops.length - 1
                                    ? 'Destination'
                                    : 'Stop $i';
                            return ListTile(
                                key: ObjectKey(stop),
                                onTap: () => _edit(i),
                                leading: ReorderableDragStartListener(
                                    index: i,
                                    child: const Padding(
                                        padding:
                                            EdgeInsets.symmetric(vertical: 10),
                                        child: Icon(Icons.drag_handle))),
                                title: Text(stop.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis),
                                subtitle: Text(
                                    '$label${i != 0 && stop.curb ? " · Curb" : ""}'),
                                trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (i != 0)
                                        IconButton(
                                            tooltip: 'Curb arrival',
                                            isSelected: stop.curb,
                                            icon: const Icon(Icons.alt_route),
                                            selectedIcon:
                                                const Icon(Icons.check_circle),
                                            onPressed: () => setState(() =>
                                                stops[i] =
                                                    stop.withCurb(!stop.curb))),
                                      IconButton(
                                          tooltip: 'Remove stop',
                                          icon: const Icon(Icons.close),
                                          onPressed: () =>
                                              setState(() => stops.removeAt(i)))
                                    ]));
                          })),
                  Wrap(alignment: WrapAlignment.center, children: [
                    TextButton.icon(
                        onPressed: () => _edit(),
                        icon: const Icon(Icons.add),
                        label: Text(stops.isEmpty
                            ? 'Choose start'
                            : stops.length == 1
                                ? 'Choose destination'
                                : 'Add stop')),
                    if (canSort)
                      TextButton.icon(
                          onPressed: stops.length >= 4 ? _sort : null,
                          icon: const Icon(Icons.shuffle),
                          label: const Text('Optimize online')),
                  ]),
                  Padding(
                      padding: const EdgeInsets.all(12),
                      child: SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                              onPressed: stops.length >= 2
                                  ? () => Navigator.pop(context, stops)
                                  : null,
                              child: const Text('Get directions')))),
                ]))));
  }
}
