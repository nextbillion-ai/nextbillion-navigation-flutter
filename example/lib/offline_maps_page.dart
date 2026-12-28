import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

import 'offline_maps_controller.dart';
import 'offline_region_list.dart';
import 'offline_test_store.dart';
import 'offline_diagnostics.dart';
import 'offline_discovery_view.dart';
import 'offline_region_map.dart';

class OfflineMapsPage extends StatefulWidget {
  const OfflineMapsPage({super.key, this.offline, this.store});
  final OfflineNavigation? offline;
  final OfflineTestStore? store;

  static const title = 'Offline maps management';

  @override
  State<OfflineMapsPage> createState() => _OfflineMapsPageState();
}

class _OfflineMapsPageState extends State<OfflineMapsPage> {
  late final _controller =
      OfflineMapsController(offline: widget.offline, store: widget.store);
  final _selected = <int>{};
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    unawaited(_controller.open());
  }

  @override
  void dispose() {
    _search.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _preview(int id, {bool local = false}) async {
    try {
      final json =
          await _controller.sdk.getRegionBoundary(id, fetchIfMissing: !local);
      final boundary = OfflineRegionBoundary(json);
      if (boundary.bounds == null) throw const FormatException();
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (context) => OfflineRegionMap(
          title: _controller.name(id),
          boundary: boundary,
          onStyleReady: () {
            unawaited(_controller.sdk
                .refreshMapResources()
                .catchError((Object error) {
              debugPrint(redactOfflineText(error.toString()));
            }));
          },
        ),
      ));
    } catch (_) {
      if (mounted) _message('The map boundary for this region is unavailable.');
    }
  }

  void _message(String value) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _perform(int id, RegionAction action) async {
    if (action == RegionAction.delete) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Delete ${_controller.name(id)}?'),
          content: const Text(
              'The downloaded map and routing data will be removed.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel')),
            TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Delete')),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    await _controller.perform(id, action);
  }

  Future<void> _setNetworkPolicy(OfflineDownloadNetworkPolicy? value) async {
    if (value == null) return;
    try {
      await _controller.setNetworkPolicy(value);
    } on PlatformException catch (error) {
      if (mounted) _message(redactOfflineText(error.message ?? error.code));
    }
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 4,
        child: Scaffold(
          appBar: AppBar(
            title: const Text(OfflineMapsPage.title),
            bottom: const TabBar(isScrollable: true, tabs: [
              Tab(text: 'Regions'),
              Tab(text: 'Around Area'),
              Tab(text: 'Along Route'),
              Tab(text: 'Downloads'),
            ]),
          ),
          body: ListenableBuilder(
            listenable: _controller,
            builder: (context, _) => Column(
              children: [
                if (MediaQuery.viewInsetsOf(context).bottom == 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        const Expanded(flex: 2, child: Text('Download using')),
                        Expanded(
                            flex: 3,
                            child: DropdownButton<OfflineDownloadNetworkPolicy>(
                              isExpanded: true,
                              value: _controller.networkPolicy,
                              items: [
                                if (_controller.networkPolicy ==
                                    OfflineDownloadNetworkPolicy.unmetered)
                                  const DropdownMenuItem(
                                      value: OfflineDownloadNetworkPolicy
                                          .unmetered,
                                      child: Text('Unmetered')),
                                const DropdownMenuItem(
                                    value:
                                        OfflineDownloadNetworkPolicy.wifiOnly,
                                    child: Text('Wi-Fi only')),
                                const DropdownMenuItem(
                                    value:
                                        OfflineDownloadNetworkPolicy.anyNetwork,
                                    child: Text('Wi-Fi or mobile data',
                                        overflow: TextOverflow.ellipsis)),
                              ],
                              onChanged:
                                  _controller.ready ? _setNetworkPolicy : null,
                            )),
                      ],
                    ),
                  ),
                if (_controller.loading) const LinearProgressIndicator(),
                if (_controller.error case final error?)
                  MaterialBanner(
                    content: Text(error,
                        maxLines: 3, overflow: TextOverflow.ellipsis),
                    actions: [
                      TextButton(
                        onPressed: _controller.loading
                            ? null
                            : () {
                                if (_controller.ready) {
                                  _controller.loadCatalog(force: true);
                                  _controller.refreshLocal();
                                } else {
                                  _controller.open();
                                }
                              },
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                Expanded(
                    child: TabBarView(children: [
                  _discover(),
                  _discoveryMap(alongRoute: false),
                  _discoveryMap(alongRoute: true),
                  _downloads(),
                ])),
              ],
            ),
          ),
        ),
      );

  Widget _discoveryMap({required bool alongRoute}) => OfflineDiscoveryView(
        alongRoute: alongRoute,
        country: _controller.loading
            ? null
            : _controller.countries
                .where((value) => value.code == _controller.country)
                .firstOrNull,
        onResults: _showDiscoveryResults,
      );

  void _showDiscoveryResults(List<OfflineNavigationRegion> results) {
    final rows = _controller.mergeDiscovery(results);
    final selected = <int>{};
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
          builder: (context, update) => SafeArea(
                top: false,
                child: FractionallySizedBox(
                  heightFactor: 0.65,
                  child: Column(
                    children: [
                      ListTile(title: Text('Regions found (${rows.length})')),
                      Expanded(
                        child: rows.isEmpty
                            ? const Center(
                                child: Text(
                                    'No regions found in the selected country'))
                            : ListView.builder(
                                itemCount: rows.length,
                                itemBuilder: (context, index) {
                                  final region = rows[index];
                                  final id = region.regionId;
                                  final canDownload = _controller
                                      .actions(id)
                                      .contains(RegionAction.download);
                                  return CheckboxListTile(
                                    value: selected.contains(id),
                                    onChanged: !canDownload
                                        ? null
                                        : (value) => update(() {
                                              if (value == true) {
                                                selected.add(id);
                                              } else {
                                                selected.remove(id);
                                              }
                                            }),
                                    title: Text(region.name),
                                    subtitle: Text([
                                      if (region.mapSizeBytes case final bytes?)
                                        'Map ${_size(bytes)}',
                                      if (region.routingSizeBytes
                                          case final bytes?)
                                        'Routing ${_size(bytes)}',
                                      if (_controller.needsUpdate(id))
                                        'Update available'
                                      else if (_controller.isComplete(id))
                                        'Downloaded',
                                    ].join(' · ')),
                                  );
                                },
                              ),
                      ),
                      FilledButton.icon(
                        icon: const Icon(Icons.download),
                        label: Text('Download selected (${selected.length})'),
                        onPressed: selected.isEmpty
                            ? null
                            : () {
                                Navigator.pop(context);
                                for (final id in selected) {
                                  unawaited(
                                      _perform(id, RegionAction.download));
                                }
                              },
                      ),
                    ],
                  ),
                ),
              )),
    );
  }

  Widget _discover() {
    final regionsToDownload = _selected
        .where(_controller.catalog.containsKey)
        .where(
          (id) => _controller.actions(id).contains(RegionAction.download),
        )
        .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            children: [
              if (MediaQuery.viewInsetsOf(context).bottom == 0) ...[
                DropdownButtonFormField<String>(
                  key: ValueKey(_controller.country),
                  initialValue: _controller.country,
                  isExpanded: true,
                  decoration: const InputDecoration(
                      labelText: 'Country', border: OutlineInputBorder()),
                  items: [
                    for (final country in _controller.countries)
                      DropdownMenuItem(
                          value: country.code, child: Text(country.name)),
                  ],
                  onChanged: _controller.loading
                      ? null
                      : (value) {
                          setState(_selected.clear);
                          _controller.loadCatalog(selectedCountry: value);
                        },
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _search,
                onTapOutside: (_) => FocusScope.of(context).unfocus(),
                decoration: const InputDecoration(
                  labelText: 'Search regions',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
        ),
        Expanded(
          child: _controller.catalog.isEmpty
              ? Center(
                  child: Text(_controller.loading
                      ? 'Loading regions…'
                      : 'No matching regions'))
              : RefreshIndicator(
                  onRefresh: () => _controller.loadCatalog(force: true),
                  child: OfflineRegionList(
                    regions: _controller.catalog,
                    query: _search.text,
                    regionBuilder: (region) {
                      final id = region.regionId;
                      final downloadable = _controller
                          .actions(id)
                          .contains(RegionAction.download);
                      final sizes = [
                        if (region.mapSizeBytes case final bytes?)
                          'Map ${_size(bytes)}',
                        if (region.routingSizeBytes case final bytes?)
                          'Routing ${_size(bytes)}',
                      ];
                      final location = {
                        region.adminL1,
                        region.adminL2,
                        region.adminL3
                      }
                          .whereType<String>()
                          .where((value) =>
                              value.isNotEmpty && value != region.name)
                          .join(' · ');
                      return ListTile(
                        leading: Checkbox(
                          value: downloadable && _selected.contains(id),
                          onChanged: !downloadable
                              ? null
                              : (selected) => setState(() {
                                    if (selected == true) {
                                      _selected.add(id);
                                    } else {
                                      _selected.remove(id);
                                    }
                                  }),
                        ),
                        title: Text(region.name),
                        subtitle: Text([
                          if (location.isNotEmpty) location,
                          if (sizes.isNotEmpty) sizes.join(' · '),
                          if (_controller.needsUpdate(id))
                            'Update available'
                          else if (_controller.isComplete(id))
                            'Downloaded',
                        ].join('\n')),
                        trailing: _menu(id),
                        onTap: () => _preview(id),
                      );
                    },
                  ),
                ),
        ),
        if (regionsToDownload.isNotEmpty)
          SafeArea(
            minimum: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.download),
                label: Text('Download selected (${regionsToDownload.length})'),
                onPressed: () {
                  setState(_selected.clear);
                  for (final id in regionsToDownload) {
                    unawaited(_perform(id, RegionAction.download));
                  }
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _downloads() {
    final ids = _controller.managedIds.toList()
      ..sort((a, b) => _controller.name(a).compareTo(_controller.name(b)));
    if (ids.isEmpty) {
      return const Center(child: Text('No downloads yet'));
    }
    return RefreshIndicator(
      onRefresh: _controller.refreshLocal,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: ids.length,
        itemBuilder: (context, index) {
          final id = ids[index];
          final progress = _controller.progress[id];
          final installed = _controller.installed[id];
          return ListTile(
            title: Text(_controller.name(id)),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _progressLine('Map', progress?.mapTiles,
                      installed: installed?.packagesComplete ?? false),
                  _progressLine('Routing', progress?.routing),
                  if (installed != null) Text(_size(installed.totalBytes)),
                ],
              ),
            ),
            trailing: _menu(id),
            onTap: () => _preview(id, local: true),
          );
        },
      ),
    );
  }

  Widget _progressLine(String title, OfflineSubtaskProgress? progress,
      {bool installed = false}) {
    final state = progress?.state;
    final status = installed || state == OfflineTaskState.completed
        ? 'Downloaded'
        : switch (state) {
            OfflineTaskState.running => '${progress?.percent ?? 0}%',
            OfflineTaskState.queued => 'Queued',
            OfflineTaskState.paused => 'Paused',
            OfflineTaskState.partial => 'Partial',
            OfflineTaskState.failed =>
              redactOfflineText(progress?.error ?? 'Failed'),
            _ => 'Pending',
          };
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$title · $status'),
          if (!installed && state == OfflineTaskState.running)
            LinearProgressIndicator(value: (progress?.percent ?? 0) / 100),
        ],
      ),
    );
  }

  Widget _menu(int id) {
    final actions = _controller.actions(id);
    return PopupMenuButton<RegionAction>(
      enabled: actions.isNotEmpty,
      onSelected: (action) => _perform(id, action),
      itemBuilder: (context) => [
        for (final action in actions)
          PopupMenuItem(
            value: action,
            child: Text(switch (action) {
              RegionAction.download =>
                _controller.needsUpdate(id) ? 'Update' : 'Download',
              RegionAction.pause => 'Pause',
              RegionAction.resume => 'Resume',
              RegionAction.cancel => 'Cancel download',
              RegionAction.delete => 'Delete',
            }),
          ),
      ],
    );
  }

  String _size(int bytes) => bytes >= 1024 * 1024
      ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB'
      : '${(bytes / 1024).toStringAsFixed(1)} KB';
}
