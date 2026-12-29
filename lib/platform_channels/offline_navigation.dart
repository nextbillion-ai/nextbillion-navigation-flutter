part of '../nb_navigation_flutter.dart';

enum OfflineDataSource { tomTom, tomTomOrbis }

/// Navigation SDK regional downloads, shared by full-screen and embedded
/// navigation. Initialize the NextBillion account before using this API.
/// Do not also configure Maps Flutter's RegionalOffline manager for this flow.
class OfflineNavigation {
  static final OfflineNavigation instance = OfflineNavigation._();
  final MethodChannel _methods;
  final EventChannel _events;
  Stream<List<OfflineRegionProgress>>? _progress;
  Stream<List<OfflineRegionProgress>>? _nativeProgress;
  List<OfflineRegionProgress>? _lastProgress;
  int _progressListeners = 0;
  int _pageSequence = 0;

  OfflineNavigation._()
      : _methods = const MethodChannel('nb_navigation_flutter/offline'),
        _events = const EventChannel('nb_navigation_flutter/offline/events');

  @visibleForTesting
  OfflineNavigation.withChannels(this._methods, this._events);

  /// Sets process-wide policy for subsequent route requests and reroutes.
  /// SDK-managed timeouts/retries and enforcement of active downloads are retained.
  Future<void> configure({
    NavigationRouteMode routeMode = NavigationRouteMode.onlineOnly,
    OfflineDownloadNetworkPolicy networkPolicy =
        OfflineDownloadNetworkPolicy.wifiOnly,
  }) =>
      _methods.invokeMethod<void>('configure', {
        'routeMode': routeMode.name,
        'networkPolicy': networkPolicy.name,
      });

  Future<OfflineNavigationConfiguration> getConfiguration() async =>
      OfflineNavigationConfiguration.fromMap(_offlineMap(
          await _methods.invokeMethod<dynamic>('getConfiguration')));

  /// Idempotent native initialization using SDK-owned data directories.
  /// Run asynchronously after normal map/account setup; map creation need not
  /// wait for offline setup or download readiness.
  /// The configuration is selected on native initialization. Shut down before
  /// changing it. Latest-release adoption and offline fallback follow the SDK.
  Future<void> initialize({OfflineDataConfiguration? configuration}) =>
      _methods.invokeMethod<void>('initialize', configuration?.toMap());

  /// Version required by the installed engine for regional road data.
  Future<String> getDataEngineVersion() async =>
      (await _methods.invokeMethod<String>('getDataEngineVersion'))!;

  /// The offline provider selected by the native tile server.
  Future<OfflineDataSource> getCurrentOfflineDataSource() async =>
      OfflineDataSource.values.byName((await _methods
          .invokeMethod<String>('getCurrentOfflineDataSource'))!);

  /// Switch both offline data and the process-wide tile server. Stop navigation
  /// and pause active downloads first. Reload regions and routes afterwards.
  Future<void> switchOfflineDataSource(OfflineDataSource source,
      {OfflineDataConfiguration? configuration}) async {
    // Native sends an empty snapshot on provider changes before reattaching.
    // Keep the cached snapshot for no-op switches and rejected requests.
    await _methods.invokeMethod<void>('switchOfflineDataSource',
        {'source': source.name, ...?configuration?.toMap()});
  }

  /// Countries advertised by the native data source, including optional sizes.
  Future<OfflineCountryCatalog> listCountries({bool force = false}) async =>
      OfflineCountryCatalog.fromMap(_offlineMap(await _methods
          .invokeMethod<dynamic>('listCountries', {'force': force})));

  /// Whether the active tile server supports regional map downloads.
  /// MapTiler is online only. TomTom and TomTom Orbis support offline maps.
  Future<bool> isMapDownloadSupported() async =>
      await _methods.invokeMethod<bool>('isMapDownloadSupported') ?? false;

  /// Refreshes routing and map catalogs using the native cache TTL, or forces
  /// refresh. Network connectivity is needed when the catalog is not cached.
  /// Omit [countries] for the SDK's whole-catalog behavior. A supplied list must
  /// contain at least one published country name or code.
  Future<void> syncRegions({bool force = false, List<String>? countries}) =>
      _methods.invokeMethod<void>('syncRegions', {
        'force': force,
        if (countries != null) 'countries': _countries(countries),
      });

  /// Reads the routing catalog and queries the map catalog. Use full English
  /// country names or codes returned by [listCountries].
  /// Call [syncRegions] before the first catalog read. This is not a local-only
  /// query; while offline use installed map records and native progress.
  Future<OfflineNavigationRegions> fetchRegions(
      {String country = 'United States'}) async {
    if (country.trim().isEmpty) {
      throw ArgumentError.value(country, 'country', 'Must not be blank');
    }
    return OfflineNavigationRegions.fromMap(_offlineMap(await _methods
        .invokeMethod<dynamic>('fetchRegions', {'country': country.trim()})));
  }

  Future<OfflineNavigationRegions> fetchRegionsForCountries(
          List<String> countries) async =>
      OfflineNavigationRegions.fromMap(_offlineMap(await _methods
          .invokeMethod<dynamic>(
              'fetchRegions', {'countries': _countries(countries)})));

  List<String> _countries(List<String> values) {
    if (values.isEmpty || values.any((value) => value.trim().isEmpty)) {
      throw ArgumentError(
          'countries must contain nonblank country names or codes');
    }
    return values.map((value) => value.trim()).toSet().toList();
  }

  Future<List<OfflineInstalledMapRegion>> listInstalledMapRegions() async =>
      List.unmodifiable((await _methods
                  .invokeListMethod<dynamic>('listInstalledMapRegions') ??
              [])
          .map((dynamic row) =>
              OfflineInstalledMapRegion.fromMap(_offlineMap(row))));

  /// Starts both native downloads. May wait for routing work while map work
  /// remains queued/active. Observe [progress] and reread installed records;
  /// a completed Future or 100% transfer is not proof of display readiness.
  Future<OfflineRegionOperation> downloadRegion(int regionId) =>
      _manage('downloadRegion', regionId);
  Future<OfflineRegionOperation> pauseRegion(int regionId) =>
      _manage('pauseRegion', regionId);
  Future<OfflineRegionOperation> resumeRegion(int regionId) =>
      _manage('resumeRegion', regionId);

  /// Stops pending work while retaining data already persisted by the SDK.
  Future<OfflineRegionOperation> cancelRegion(int regionId) =>
      _manage('cancelRegion', regionId);

  /// Deletes routing and map data. All management methods throw
  /// [OfflineRegionOperationException] on a partial/combined SDK failure.
  /// Inspect its outcome and observations before retrying: deletion is not
  /// transactional and may leave one subsystem's data installed.
  Future<OfflineRegionOperation> deleteRegion(int regionId) =>
      _manage('deleteRegion', regionId);

  Future<OfflineRegionOperation> _manage(String method, int regionId) async {
    _validateRegionId(regionId);
    try {
      final value = _offlineMap(
          await _methods.invokeMethod<dynamic>(method, {'regionId': regionId}));
      final outcome = OfflineRegionOperation.fromMap(value);
      if (outcome.hasError) {
        throw PlatformException(
            code: 'OFFLINE_OPERATION_FAILED',
            message: (outcome.routing.hasError
                    ? outcome.routing.message
                    : null) ??
                (outcome.mapTiles.hasError ? outcome.mapTiles.message : null) ??
                'Offline operation failed',
            details: {
              'partialOperation': {
                ...value,
                'operation': method,
                'mayHaveSideEffects': true
              }
            });
      }
      return outcome;
    } on PlatformException catch (error) {
      final details = error.details;
      if (details is Map && details['partialOperation'] is Map) {
        throw OfflineRegionOperationException._(
            error, _offlineMap(details['partialOperation']));
      }
      rethrow;
    }
  }

  /// Returns the current snapshot then native updates, shared by subscribers.
  /// Routing installed state is restored from the native local catalog.
  /// Cancel a page's subscription on disposal; this never cancels downloads.
  Stream<List<OfflineRegionProgress>> get progress =>
      _progress ??= Stream<List<OfflineRegionProgress>>.multi((controller) {
        if (_progressListeners++ == 0) _lastProgress = null;
        final source = _nativeProgress ??=
            _events.receiveBroadcastStream().map((dynamic rows) {
          return _lastProgress = List<OfflineRegionProgress>.unmodifiable(
              (rows as List).map((dynamic row) =>
                  OfflineRegionProgress.fromMap(_offlineMap(row))));
        });
        final subscription = source.listen(controller.add,
            onError: controller.addError, onDone: controller.close);
        final snapshot = _lastProgress;
        if (snapshot != null) controller.add(snapshot);
        controller.onCancel = () {
          if (--_progressListeners == 0) _lastProgress = null;
          return subscription.cancel();
        };
      }, isBroadcast: true);

  Future<OfflineMapPreviewStatus> getPreviewStatus() async =>
      OfflineMapPreviewStatus.fromMap(_offlineMap(
          await _methods.invokeMethod<dynamic>('getPreviewStatus')));

  /// SDK diagnostics, including engine/data/schema versions. A healthy engine
  /// does not guarantee that every road needed by a requested trip is installed.
  Future<Map<String, dynamic>> healthCheck() async => Map.unmodifiable(
      _offlineMap(await _methods.invokeMethod<dynamic>('healthCheck')));

  Future<String> getRegionBoundary(int regionId,
      {bool fetchIfMissing = true}) async {
    _validateRegionId(regionId);
    return (await _methods.invokeMethod<String>('getRegionBoundary', {
      'regionId': regionId,
      'fetchIfMissing': fetchIfMissing,
    }))!;
  }

  /// Call when the Flutter download route opens. The token owns a native page
  /// session, independently of the host Activity/view controller lifetime.
  Future<String> beginDownloadPage() async {
    final token = '${DateTime.now().microsecondsSinceEpoch}_${_pageSequence++}';
    await _methods.invokeMethod<void>('beginDownloadPage', {'pageId': token});
    return token;
  }

  /// An older token cannot close a newer page session. Does not cancel tasks.
  Future<void> endDownloadPage(String pageId) =>
      _methods.invokeMethod<void>('endDownloadPage', {'pageId': pageId});

  /// Refreshes the native map engine's registered resources. This does not
  /// create a map or establish that a style bundle is cached. Read
  /// [getPreviewStatus] after loading the application's map style; a fresh
  /// download-only session can legitimately report resources not ready.
  Future<void> refreshMapResources() =>
      _methods.invokeMethod<void>('refreshMapResources');

  /// Process-level teardown only. Close navigation and download pages first.
  /// Downloaded data is retained. Initialize again before further offline use.
  Future<void> shutdown() => _methods.invokeMethod<void>('shutdown');

  void _validateRegionId(int regionId) {
    if (regionId <= 0 || regionId > 0x7fffffff) {
      throw RangeError.range(regionId, 1, 0x7fffffff, 'regionId');
    }
  }
}
