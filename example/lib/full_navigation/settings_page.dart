import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

import '../offline_diagnostics.dart';
import '../offline_maps_page.dart';
import '../offline_source_dialog.dart';
import '../offline_test_store.dart';
import 'settings.dart';
import 'vehicle_editor.dart';

typedef SettingsResult = ({
  NavigationSettings settings,
  bool openMaps,
  Map<String, dynamic>? source,
  ApiSettings? api
});

class ApiSettings {
  final String global, routing, key, mapStyle;
  const ApiSettings(this.global, this.routing, this.key, this.mapStyle);

  static String? validate(String value, {bool style = false}) {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (!style && uri.path.isNotEmpty && uri.path != '/')) {
      return style
          ? 'Use an HTTPS URL without credentials or query parameters'
          : 'Enter an HTTPS origin, e.g. https://api.nextbillion.io';
    }
    return null;
  }
}

class NavigationSettingsPage extends StatefulWidget {
  const NavigationSettingsPage(
      {super.key,
      required this.initial,
      required this.store,
      required this.api,
      required this.history,
      required this.diagnostics});
  final NavigationSettings initial;
  final ApiSettings api;
  final OfflineMethodLog history;
  final String Function() diagnostics;
  final OfflineTestStore store;

  @override
  State<NavigationSettingsPage> createState() => _NavigationSettingsPageState();
}

class _NavigationSettingsPageState extends State<NavigationSettingsPage> {
  late final s = NavigationSettings(widget.initial.toJson());
  ApiSettings? api;

  Map<String, dynamic>? source;
  Future<void> _dataSource() async {
    try {
      final saved = source ??
          await widget.store.read('data-source') ??
          {'kind': 'default'};
      if (!mounted) return;
      final change = await showDialog<Map<String, dynamic>>(
          context: context,
          builder: (_) => OfflineSourceDialog(initial: saved, store: null));
      if (change != null && mounted) setState(() => source = change);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(redactOfflineText(e.toString()))));
      }
    }
  }

  Future<void> _apply({bool maps = false}) async {
    if (source != null) {
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('Change offline data source?'),
                  content: const Text(
                      'This restarts the offline engine for all examples and interrupts active downloads. Installed data is retained.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Cancel')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Restart engine'))
                  ]));
      if (!mounted || confirmed != true) return;
    }
    if (maps) s.flags['mapTiler'] = false;
    Navigator.pop(
        context, (settings: s, openMaps: maps, api: api, source: source));
  }

  Widget _choice<T>(String title, T value, Map<T, String> values,
          ValueChanged<T> update) =>
      ListTile(
          title: Text(title),
          trailing: DropdownButton<T>(
              value: value,
              underline: const SizedBox(),
              items: [
                for (final entry in values.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value))
              ],
              onChanged: (v) {
                if (v != null) setState(() => update(v));
              }));

  Widget _toggle(String key, String title, {String? help}) => SwitchListTile(
      title: Text(title),
      subtitle: help == null ? null : Text(help),
      value: s.enabled(key),
      onChanged: (v) => setState(() => s.flags[key] = v));

  Widget _chips<T>(String label, Iterable<T> values, Set<T> selected,
          String Function(T) text, {void Function(T)? select}) =>
      Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: Theme.of(context).textTheme.titleSmall),
            Wrap(spacing: 6, children: [
              for (final v in values)
                FilterChip(
                    selected: selected.contains(v),
                    label: Text(text(v)),
                    onSelected: (yes) => setState(() {
                          if (yes) {
                            select?.call(v);
                            selected.add(v);
                          } else {
                            selected.remove(v);
                          }
                        }))
            ])
          ]));

  Widget _section(IconData icon, String title, List<Widget> children,
          {String? subtitle}) =>
      ExpansionTile(
          leading: Icon(icon),
          title: Text(title),
          subtitle: subtitle == null ? null : Text(subtitle),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: children);

  Future<void> _truck({int? index, bool defaults = false}) async {
    final result = await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => VehicleEditor(
                defaults: s.defaults,
                editDefaults: defaults,
                profile: index == null ? null : s.profiles[index])));
    if (!mounted || result == null) return;
    setState(() {
      if (result is TruckOptions) {
        s.defaults = result;
        return;
      }
      if (index == null) {
        s.profiles.add(result);
      } else {
        s.profiles[index] = result;
      }
      s.profileIndex = index ?? s.profiles.length - 1;
      s.vehicle = Vehicle.truck;
    });
  }

  Future<void> _delete(int index) async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text('Delete ${s.profiles[index].name}?'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel')),
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Delete')),
                ]));
    if (!mounted || ok != true) return;
    setState(() {
      s.profiles.removeAt(index);
      final active = s.profileIndex;
      if (active == index) {
        s.profileIndex = null;
      } else if (active != null && active > index) {
        s.profileIndex = active - 1;
      }
    });
  }

  Widget _vehicles() => _section(
      Icons.local_shipping_outlined,
      'Vehicle dimensions',
      [
        ListTile(
            title: const Text('Default truck routing'),
            subtitle: const Text('Axles, truck types and hazardous materials'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _truck(defaults: true)),
        for (int i = -1; i < s.profiles.length; i++)
          ListTile(
              leading: Icon(s.profileIndex == (i < 0 ? null : i)
                  ? Icons.check_circle
                  : Icons.circle_outlined),
              title: Text(i < 0 ? 'Default truck' : s.profiles[i].name),
              subtitle: i < 0
                  ? null
                  : Text([
                      if (s.profiles[i].size != null)
                        '${s.profiles[i].size!.join(' × ')} cm',
                      if (s.profiles[i].weight != null)
                        '${s.profiles[i].weight} kg',
                      s.profiles[i].routing == null
                          ? 'Default routing'
                          : 'Custom routing'
                    ].join(' · ')),
              onTap: () => setState(() {
                    s.profileIndex = i < 0 ? null : i;
                    s.vehicle = Vehicle.truck;
                  }),
              trailing: i < 0
                  ? null
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                          tooltip: 'Edit vehicle',
                          onPressed: () => _truck(index: i),
                          icon: const Icon(Icons.edit_outlined)),
                      IconButton(
                          tooltip: 'Delete vehicle',
                          onPressed: () => _delete(i),
                          icon: const Icon(Icons.delete_outline))
                    ])),
        ListTile(
            leading: const Icon(Icons.add),
            title: const Text('Add truck'),
            onTap: () => _truck()),
      ],
      subtitle: s.profile?.name ?? 'Default truck');

  static bool _validBox(String item) {
    if (!item.startsWith('bbox:')) return false;
    final parts = item.substring(5).split(',');
    if (parts.length != 4) return false;
    final values = parts.map(double.tryParse).toList();
    if (values.any((v) => v == null || !v.isFinite)) return false;
    final [south, west, north, east] = values.cast<double>();
    return -90 <= south &&
        south < north &&
        north <= 90 &&
        -180 <= west &&
        west < east &&
        east <= 180;
  }

  Future<void> _advanced() async {
    final form = GlobalKey<FormState>();
    String time = s.departureTime?.toString() ?? '';
    final editable = s.customAvoids.toList();
    String avoids = editable.join('\n');
    final result = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Advanced routing'),
                content: SingleChildScrollView(
                    child: Form(
                        key: form,
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          TextFormField(
                              initialValue: time,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                  labelText: 'Departure (Unix seconds)',
                                  helperText: 'Leave blank for now'),
                              onChanged: (v) => time = v.trim(),
                              validator: (_) =>
                                  time.isEmpty || (int.tryParse(time) ?? 0) > 0
                                      ? null
                                      : 'Enter a positive timestamp'),
                          if (!s.shortest)
                            TextFormField(
                                initialValue: avoids,
                                minLines: 2,
                                maxLines: 5,
                                decoration: InputDecoration(
                                    labelText: 'Custom avoidances',
                                    helperText: s.online
                                        ? 'One per line, bbox:south,west,north,east or geofence_id:ID (online only)'
                                        : 'One per line, bbox:south,west,north,east. Geofence IDs require online routing.',
                                    helperMaxLines: 3),
                                onChanged: (v) => avoids = v,
                                validator: (_) {
                                  for (final item in avoids
                                      .split('\n')
                                      .map((e) => e.trim())) {
                                    if (item.isEmpty) continue;
                                    if (RegExp(r'^geofence_id:[\w-]+$')
                                        .hasMatch(item)) {
                                      if (s.supportsAvoid(item)) continue;
                                      return 'Geofence IDs require online routing';
                                    }
                                    if (!_validBox(item)) {
                                      return s.online
                                          ? 'Invalid box or geofence'
                                          : 'Invalid box';
                                    }
                                  }
                                  return null;
                                }),
                        ]))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () {
                        if (form.currentState!.validate()) {
                          Navigator.pop(ctx, true);
                        }
                      },
                      child: const Text('Done'))
                ]));
    if (!mounted || result != true) return;
    setState(() {
      s.departureTime = int.tryParse(time);
      if (s.shortest) return;
      // Keep online-only IDs when editing bounding boxes offline.
      s.avoid.removeAll(editable);
      s.avoid.addAll(
          avoids.split('\n').map((v) => v.trim()).where((v) => v.isNotEmpty));
      if (s.avoid.length > 1) s.avoid.remove('none');
    });
  }

  Widget _options() => _section(
      Icons.tune,
      'Route options',
      [
        if (s.vehicle == Vehicle.car)
          _toggle('fast', 'Fast API', help: 'Off uses Flexible routing')
        else
          const ListTile(
              title: Text('Flexible API'),
              subtitle: Text('Required for this vehicle')),
        _choice('Alternatives', s.alternatives,
            {0: 'Off', 1: '1', 2: '2', 3: '3'}, (v) => s.alternatives = v),
        if (s.flexible) ...[
          _toggle('shortest', 'Shortest route',
              help: 'Off uses the fastest route'),
          _toggle('crossBorder', 'Allow border crossings'),
          ListTile(
              title: const Text('Advanced routing'),
              subtitle: Text('Departure · ${s.departureTime ?? "Now"}'
                  ' · ${s.shortest ? 0 : s.customAvoids.length} custom avoidances'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _advanced),
        ],
        if (!s.shortest)
          _chips(
              'Avoid',
              [
                ...NavigationSettings.basicAvoids,
                ...NavigationSettings.extraAvoids.where(s.supportsAvoid)
              ],
              s.avoid,
              (v) => v.replaceAll('_', ' '), select: (v) {
            if (v == 'none') {
              s.avoid.clear();
            } else {
              s.avoid.remove('none');
            }
          })
        else
          const ListTile(
              subtitle: Text('Avoidances apply to fastest routes only.')),
        if (s.flexible &&
            !s.shortest &&
            s.source != NavigationRouteMode.onlineOnly)
          const ListTile(
              subtitle:
                  Text('Geofence ID avoidances apply only to online routes.')),
        if (s.vehicle == Vehicle.car)
          _choice(
              'Allowed access',
              s.access,
              {'none': 'Default', 'taxi': 'Taxi', 'hov': 'HOV'},
              (v) => s.access = v),
        if (s.supportsRestrictions) _toggle('honor', 'Honor restrictions'),
        if (s.supportsEmissions)
          _chips('Emission classes', SupportedEmissionClass.values, s.emissions,
              (v) => v.name),
        if (s.vehicle == Vehicle.truck) ...[
          _choice(
              'Fuel type',
              s.truck.fuel?.name ?? '',
              {
                '': 'Default',
                for (final v in SupportedFuelType.values)
                  v.name: v.name.toUpperCase()
              },
              (v) => s.truck.fuel = SupportedFuelType.fromValue(v)),
          _choice(
              'ADR tunnel code',
              s.truck.tunnel?.code ?? '',
              {
                '': 'Automatic',
                for (final v in TunnelRestrictionCode.values) v.code: v.code
              },
              (v) => s.truck.tunnel = TunnelRestrictionCode.fromValue(v)),
        ],
        if (s.supportsEmissions &&
            s.emissions.isNotEmpty &&
            (s.vehicle == Vehicle.car || s.vehicle == Vehicle.taxi))
          const ListTile(
              subtitle: Text('Car emission classes require online routing.')),
        _chips(
            'Road information',
            SupportedRoadInfo.values.where(s.supportsInfo),
            s.roadInfo,
            (v) => v.description.replaceAll('_', ' ')),
        _choice(
            'Overview',
            s.overview,
            {for (final v in ValidOverview.values) v: v.name},
            (v) => s.overview = v),
        if (s.customPrecision)
          _choice(
              'Geometry',
              s.geometry,
              {for (final v in SupportedGeometry.values) v: v.name},
              (v) => s.geometry = v)
        else
          const ListTile(title: Text('Geometry'), trailing: Text('polyline6')),
      ],
      subtitle:
          '${s.flexible ? "Flexible" : "Fast"} · ${s.shortest ? "Shortest" : "Fastest"}');

  Future<void> _show(String title, Future<String> Function() read) async {
    String value;
    try {
      value = await read();
    } catch (e) {
      value = redactOfflineText(e.toString());
    }
    if (!mounted) return;
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => Scaffold(
                appBar: AppBar(title: Text(title)),
                body: SafeArea(
                    child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: SelectableText(value))))));
  }

  Widget _native(String label, String method) => ListTile(
      title: Text(label),
      trailing: const Icon(Icons.open_in_new),
      onTap: () async {
        try {
          await const MethodChannel('example/navigation_settings')
              .invokeMethod<void>(method);
        } on PlatformException catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(e.message ?? 'Native settings unavailable')));
          }
        }
      });

  Future<void> _api() async {
    final current = api ?? widget.api;
    String key = current.key,
        global = current.global,
        routing = current.routing,
        style = current.mapStyle;
    final form = GlobalKey<FormState>();
    final result = await showDialog<ApiSettings>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('API settings'),
                content: SingleChildScrollView(
                    child: Form(
                        key: form,
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          const Text(
                              'Session only. The SDK sends the key to these hosts. Use trusted servers.'),
                          TextFormField(
                              initialValue: key,
                              obscureText: true,
                              autocorrect: false,
                              enableSuggestions: false,
                              decoration: const InputDecoration(
                                  labelText: 'New key (blank keeps current)'),
                              onChanged: (v) => key = v.trim()),
                          TextFormField(
                              initialValue: global,
                              decoration: const InputDecoration(
                                  labelText: 'Global base URL'),
                              onChanged: (v) => global = v.trim(),
                              validator: (_) => ApiSettings.validate(global)),
                          TextFormField(
                              initialValue: routing,
                              decoration: const InputDecoration(
                                  labelText: 'Routing base URL'),
                              onChanged: (v) => routing = v.trim(),
                              validator: (_) => ApiSettings.validate(routing)),
                          TextFormField(
                              initialValue: style,
                              decoration: const InputDecoration(
                                  labelText: 'Navigation map style URL'),
                              onChanged: (v) => style = v.trim(),
                              validator: (_) => style.isEmpty
                                  ? null
                                  : ApiSettings.validate(style, style: true)),
                        ]))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () {
                        if (form.currentState!.validate()) {
                          Navigator.pop(
                              ctx,
                              ApiSettings(Uri.parse(global).origin,
                                  Uri.parse(routing).origin, key, style));
                        }
                      },
                      child: const Text('Done'))
                ]));
    if (result != null && mounted) setState(() => api = result);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          title: const Text('Settings'),
          actions: [TextButton(onPressed: _apply, child: const Text('Apply'))]),
      body: SafeArea(
          child: SingleChildScrollView(
              child: Column(children: [
        _choice('Vehicle', s.vehicle,
            {for (final v in Vehicle.values) v: v.name}, (v) => s.vehicle = v),
        _options(),
        _vehicles(),
        _section(
            Icons.cloud_download_outlined,
            'Online & offline',
            [
              ListTile(
                title: const Text('Tile server'),
                subtitle: DropdownButton<WellKnownTileServer>(
                  value: s.tileServer,
                  isExpanded: true,
                  itemHeight: null,
                  items: const [
                    DropdownMenuItem(
                        value: WellKnownTileServer.nbTomtom,
                        child: Text('TomTom')),
                    DropdownMenuItem(
                        value: WellKnownTileServer.nbTomtomOrbis,
                        child: Text('TomTom Orbis')),
                    DropdownMenuItem(
                        value: WellKnownTileServer.nbMapTiler,
                        child: Text('MapTiler (online only)')),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() {
                      s.flags['mapTiler'] = v == WellKnownTileServer.nbMapTiler;
                      if (s.tomTom) {
                        s.flags['orbis'] =
                            v == WellKnownTileServer.nbTomtomOrbis;
                      }
                    });
                  },
                ),
              ),
              if (s.tomTom) ...[
                _choice('Route mode', s.mode, sourceLabels, (v) => s.mode = v),
                _choice(
                    'Downloads',
                    s.network,
                    {
                      OfflineDownloadNetworkPolicy.wifiOnly: 'Wi-Fi only',
                      OfflineDownloadNetworkPolicy.anyNetwork: 'Any network',
                      if (Platform.isAndroid)
                        OfflineDownloadNetworkPolicy.unmetered: 'Unmetered',
                    },
                    (v) => s.network = v),
                _toggle('showRegions', 'Show downloaded regions'),
                ListTile(
                    title: const Text('Offline data source'),
                    subtitle: Text(source == null
                        ? 'Default, latest or fixed version'
                        : '${source!["kind"]} · Restart on apply'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _dataSource),
              ] else
                const ListTile(
                    leading: Icon(Icons.info_outline),
                    title: Text('MapTiler requires an internet connection.'),
                    subtitle: Text(
                        'Switch to TomTom to download maps and navigate offline.')),
              ListTile(
                  title: const Text(OfflineMapsPage.title),
                  subtitle: Text(s.tomTom
                      ? 'Apply settings and open downloads'
                      : 'Apply settings and switch to TomTom'),
                  trailing: const Icon(Icons.download),
                  onTap: () => _apply(maps: true)),
            ],
            subtitle:
                '${sourceLabels[s.source]} · ${!s.tomTom ? "MapTiler" : s.enabled("orbis") ? "TomTom Orbis" : "TomTom"}'),
        _choice(
            'Distance units',
            s.units,
            {'auto': 'Automatic', 'metric': 'Metric', 'imperial': 'Imperial'},
            (v) => s.units = v),
        _choice(
            'Language',
            s.language,
            {
              'auto': 'Automatic',
              'en': 'English',
              'fr': 'Français',
              'de': 'Deutsch',
              'id': 'Indonesia',
              'zh-Hans': '简体中文'
            },
            (v) => s.language = v),
        _choice(
            'Dark mode',
            s.theme,
            {for (final v in NavigationThemeMode.values) v: v.name},
            (v) => s.theme = v),
        _choice(
            'Map style',
            s.style,
            {for (final v in NBMapStyleType.values) v: v.name},
            (v) => s.style = v),
        _section(Icons.navigation_outlined, 'Navigation view style', [
          if (Platform.isAndroid)
            _native('Native navigation style', 'navigationView'),
          _toggle('simulate', 'Simulate navigation'),
          _choice(
              'Location marker',
              s.marker,
              {for (final v in LocationLayerRenderMode.values) v: v.name},
              (v) => s.marker = v),
          _toggle('custom', 'Use native custom style'),
          _toggle('dissolve', 'Dissolve traveled route'),
          _toggle('speedometer', 'Speedometer'),
          if (s.enabled('speedometer'))
            _choice(
                'Speedometer style',
                s.speedometerStyle,
                const {
                  SpeedometerStyle.circle: 'Circle',
                  SpeedometerStyle.square: 'Square',
                },
                (v) => s.speedometerStyle = v),
          _toggle('arrival', 'Arrival dialog (full screen)'),
          _toggle('tunnel', 'Dark mode in tunnels',
              help: 'On iOS use system dark mode.'),
        ]),
        _section(Icons.timeline, 'Route line style', [
          if (Platform.isAndroid)
            _native('Native route line style', 'routeLine'),
          _choice(
              'Map route color',
              s.lineColor,
              {
                0xff3264d8: 'Blue',
                0xff00796b: 'Teal',
                0xff7b1fa2: 'Purple',
                0xffc2410c: 'Orange'
              },
              (v) => s.lineColor = v),
          ListTile(
              title: const Text('Line width'),
              trailing: Text(s.lineScale.toStringAsFixed(1))),
          Slider(
              min: 0.4,
              max: 1.6,
              divisions: 12,
              value: s.lineScale,
              onChanged: (v) => setState(() => s.lineScale = v)),
        ]),
        _section(Icons.developer_mode, 'Developer options', [
          if (Platform.isAndroid)
            _native('Native developer options', 'developer'),
          _toggle('csv', 'Record navigation CSV',
              help:
                  'The SDK saves route and location data on this device during guidance.'),
          _toggle('logging', 'Enable logging',
              help: 'Redacted route and navigation calls in memory'),
          ListTile(
              title: const Text('Last route request and result'),
              onTap: () =>
                  _show('Route diagnostics', () async => widget.diagnostics())),
          ListTile(
              title: const Text('Call history'),
              onTap: () =>
                  _show('Call history', () async => widget.history.export())),
          ListTile(
              title: const Text('Offline diagnostics'),
              onTap: () => _show('Offline diagnostics', () async {
                    final sdk = NBNavigation.offline;
                    return offlineDebugJson({
                      'configuration': await sdk.getConfiguration(),
                      'preview': await sdk.getPreviewStatus(),
                      'installed': await sdk.listInstalledMapRegions(),
                      'health': await sdk.healthCheck()
                    });
                  })),
        ]),
        ListTile(
            leading: const Icon(Icons.dns_outlined),
            title: const Text('API settings'),
            onTap: _api),
        const AboutListTile(
            icon: Icon(Icons.info_outline),
            applicationName: 'NBNavigation examples',
            applicationVersion: '0.5.0'),
      ]))));
}
