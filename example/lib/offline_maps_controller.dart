import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';
import 'offline_diagnostics.dart';
import 'offline_test_store.dart';

enum RegionAction { download, pause, resume, cancel, delete }

class OfflineMapsController extends ChangeNotifier {
  OfflineMapsController({OfflineNavigation? offline, OfflineTestStore? store})
      : sdk = offline ?? NBNavigation.offline,
        _store = store ?? OfflineTestStore();

  final OfflineNavigation sdk;
  final OfflineTestStore _store;
  OfflineDownloadNetworkPolicy networkPolicy =
      OfflineDownloadNetworkPolicy.wifiOnly;

  Future<void> setNetworkPolicy(OfflineDownloadNetworkPolicy policy) async {
    final config = await sdk.getConfiguration();
    await sdk.configure(routeMode: config.routeMode, networkPolicy: policy);
    networkPolicy = policy;
    _notify();
  }

  List<OfflineCountry> countries = [];
  String? country;
  Map<int, OfflineNavigationRegion> catalog = {};
  Map<int, OfflineRegionProgress> progress = {};
  Map<int, OfflineInstalledMapRegion> installed = {};
  final Set<int> _starting = {};
  final Set<int> _controls = {};
  final Map<int, String> _knownNames = {};

  bool ready = false;
  bool loading = false;
  bool _disposed = false;
  Future<void>? _refreshingLocal;
  bool _refreshAgain = false;
  String? error;
  String? _pageId;
  StreamSubscription<List<OfflineRegionProgress>>? _subscription;

  Set<int> get managedIds => {
        ...installed.keys,
        for (final item in progress.values)
          if (item.overallState != OfflineTaskState.notStarted) item.regionId,
        ..._starting,
      };

  String name(int id) => installed[id]?.name.isNotEmpty == true
      ? installed[id]!.name
      : _knownNames[id] ?? 'Region $id';

  bool isComplete(int id) {
    final region = catalog[id];
    final routingReady =
        progress[id]?.routing?.state == OfflineTaskState.completed;
    final mapReady = installed[id]?.packagesComplete == true;
    return (routingReady || region?.hasRouting == false) &&
        (mapReady || region?.hasMapTiles == false) &&
        (mapReady || routingReady);
  }

  OfflineTaskState? state(int id) {
    final current = progress[id]?.overallState;
    if (_starting.contains(id) &&
        (current == null ||
            current == OfflineTaskState.notStarted ||
            current == OfflineTaskState.failed)) {
      return OfflineTaskState.queued;
    }
    return current;
  }

  bool needsUpdate(int id) =>
      catalog[id]?.routingUpdateAvailable == true ||
      catalog[id]?.mapUpdateAvailable == true;

  List<RegionAction> actions(int id) {
    if (!ready || _controls.contains(id)) return const [];
    return switch (state(id)) {
      OfflineTaskState.running || OfflineTaskState.queued => const [
          RegionAction.pause,
          RegionAction.cancel
        ],
      OfflineTaskState.paused => const [
          RegionAction.resume,
          RegionAction.cancel,
          RegionAction.delete
        ],
      OfflineTaskState.partial || OfflineTaskState.failed => const [
          RegionAction.resume,
          RegionAction.delete
        ],
      _ => [
          if (!isComplete(id) || needsUpdate(id)) RegionAction.download,
          if (installed.containsKey(id) ||
              state(id) == OfflineTaskState.completed)
            RegionAction.delete,
        ],
    };
  }

  Future<void> open() async {
    if (loading || ready) return;
    loading = true;
    error = null;
    _notify();
    try {
      networkPolicy = (await sdk.getConfiguration()).networkPolicy;
      if (!await sdk.isMapDownloadSupported()) {
        throw StateError('Offline maps require the TomTom tile server.');
      }
      await sdk.initialize(configuration: await _store.dataConfiguration());
      if (_disposed) return;
      final pageId = await sdk.beginDownloadPage();
      if (_disposed) {
        await sdk.endDownloadPage(pageId);
        return;
      }
      _pageId = pageId;
      _subscription = sdk.progress.listen(_updateProgress, onError: _report);
      ready = true;
      await refreshLocal();
    } catch (error) {
      _report(error);
    } finally {
      loading = false;
      _notify();
    }
    if (ready && !_disposed) await loadCatalog();
  }

  void _updateProgress(List<OfflineRegionProgress> rows) {
    final previousMaps = {
      for (final row in progress.values) row.regionId: row.mapTiles?.state,
    };
    progress = {for (final row in rows) row.regionId: row};
    _notify();
    if (rows.any((row) =>
        row.mapTiles?.state == OfflineTaskState.completed &&
        previousMaps[row.regionId] != OfflineTaskState.completed)) {
      unawaited(refreshLocal());
    }
  }

  Future<void> refreshLocal() {
    if (_refreshingLocal case final pending?) {
      _refreshAgain = true;
      return pending;
    }
    return _refreshingLocal = _readLocal();
  }

  Future<void> _readLocal() async {
    try {
      do {
        _refreshAgain = false;
        final regions = await sdk.listInstalledMapRegions();
        installed = {for (final region in regions) region.regionId: region};
        _notify();
      } while (_refreshAgain && !_disposed);
    } catch (error) {
      _report(error);
    } finally {
      _refreshingLocal = null;
    }
  }

  Future<void> loadCatalog(
      {String? selectedCountry, bool force = false}) async {
    if (!ready || loading) return;
    loading = true;
    error = null;
    _notify();
    try {
      if (countries.isEmpty || force) {
        final response = await sdk.listCountries(force: force);
        countries = [...response.countries]
          ..sort((a, b) => a.name.compareTo(b.name));
        _notify();
      }
      final next = selectedCountry ??
          country ??
          (await _store.read('maps-country'))?['code'];
      if (_disposed) return;
      final selected =
          countries.where((item) => item.code == next).firstOrNull ??
              countries.where((item) => item.iso2 == 'US').firstOrNull ??
              countries.firstOrNull;
      if (selected == null) {
        country = null;
        catalog = {};
        error = 'No countries available.';
        return;
      }
      if (country != selected.code) catalog = {};
      country = selected.code;
      _notify();
      if (selectedCountry != null) {
        await _store.write('maps-country', {'code': selected.code});
      }
      // A cached catalog may still be usable when a sync fails.
      try {
        await sdk.syncRegions(countries: [selected.code], force: force);
      } catch (error) {
        _report(error);
      }
      if (_disposed) return;
      final result = await sdk.fetchRegions(country: selected.code);
      catalog = {for (final row in result.regions) row.regionId: row};
      for (final region in catalog.values) {
        _knownNames[region.regionId] = region.name;
      }
      final errors = [
        result.routingError,
        result.mapError,
        result.installedMapError
      ].whereType<String>().where((message) => message.isNotEmpty);
      if (errors.isNotEmpty) error = redactOfflineText(errors.join('\n'));
    } catch (error) {
      _report(error);
    } finally {
      loading = false;
      _notify();
    }
  }

  List<OfflineNavigationRegion> mergeDiscovery(
      List<OfflineNavigationRegion> results) {
    final unique = {
      for (final row in results)
        if (row.regionId > 0) row.regionId: catalog[row.regionId] ?? row
    };
    for (final row in unique.values) {
      _knownNames[row.regionId] = row.name;
    }
    return unique.values.toList()..sort((a, b) => a.name.compareTo(b.name));
  }

  Future<void> perform(int id, RegionAction action) async {
    if (!actions(id).contains(action)) return;
    final starts =
        action == RegionAction.download || action == RegionAction.resume;
    if (starts) {
      if (!_starting.add(id)) return;
    } else {
      if (!_controls.add(id)) return;
    }
    _notify();
    try {
      final outcome = await switch (action) {
        RegionAction.download => sdk.downloadRegion(id),
        RegionAction.pause => sdk.pauseRegion(id),
        RegionAction.resume => sdk.resumeRegion(id),
        RegionAction.cancel => sdk.cancelRegion(id),
        RegionAction.delete => sdk.deleteRegion(id),
      };
      if (outcome.hasError) {
        _report([outcome.routing.message, outcome.mapTiles.message]
                .whereType<String>()
                .firstOrNull ??
            'Region operation failed.');
      } else if (action == RegionAction.delete) {
        progress.remove(id);
      }
    } on OfflineRegionOperationException catch (error) {
      final snapshot = error.progress;
      if (snapshot != null) progress[id] = snapshot;
      if (error.installedMapRead) {
        final map = error.installedMap;
        if (map == null) {
          installed.remove(id);
        } else {
          installed[id] = map;
        }
      }
      _report(error);
    } catch (error) {
      _report(error);
    } finally {
      if (starts) {
        _starting.remove(id);
      } else {
        _controls.remove(id);
      }
      if (!_disposed) {
        _notify();
        await refreshLocal();
      }
    }
  }

  void _report(Object error) {
    this.error = redactOfflineText(error is PlatformException
        ? error.message ?? error.code
        : error.toString());
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_close());
    super.dispose();
  }

  Future<void> _close() async {
    final pageId = _pageId;
    final subscription = _subscription;
    try {
      await Future.wait([
        if (pageId != null) sdk.endDownloadPage(pageId),
        if (subscription != null) subscription.cancel(),
      ]);
    } catch (error) {
      debugPrint('Offline maps page close: $error');
    }
  }
}
