import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';
import 'package:nb_navigation_flutter_example/offline_diagnostics.dart';
import 'package:nb_navigation_flutter_example/offline_route_lab.dart';
import 'package:nb_navigation_flutter_example/offline_test_store.dart';

/// AOT app installed once and driven across separate OS processes by the adb
/// runner. Real system connectivity is disabled outside the app, never mocked.
void main() => runApp(const MaterialApp(home: _ColdStartPage()));

class _ColdStartPage extends StatefulWidget {
  const _ColdStartPage();
  @override
  State<_ColdStartPage> createState() => _ColdStartState();
}

class _ColdStartState extends State<_ColdStartPage> {
  final _offline = NBNavigation.offline;
  final _log = OfflineMethodLog(limit: 300);
  Map<String, dynamic> _report = {};
  Map<String, dynamic>? _fixture;
  String _status = 'BOOTING';
  late Directory _directory;
  String _phase = '';
  Future<void> _writes = Future<void>.value();
  NavigationLauncherConfig? _navigation;
  NavigationViewController? _controller;
  int _progress = 0;
  final _navigationErrors = <Object>[];
  static const _key = String.fromEnvironment('ACCESS_KEY');

  @override
  void initState() {
    super.initState();
    unawaited(_boot());
  }

  void _check(bool condition, String reason) {
    if (!condition) throw StateError(reason);
  }

  Future<void> _save() {
    _report['currentPhase'] = _phase;
    _report['currentPid'] = pid;
    _report['status'] = _status;
    _report['calls'] = _log.entries.reversed.toList();
    final processes =
        Map<String, dynamic>.from(_report['processes'] as Map? ?? {});
    processes['$pid'] = _log.entries.reversed.toList();
    _report['processes'] = processes;
    final text = offlineDebugJson(_report).replaceAll(_key, '[REDACTED]');
    _writes = _writes.then((_) async {
      final temp = File('${_directory.path}/offline-cold-start-report.tmp');
      await temp.writeAsString(text, flush: true);
      await temp.rename('${_directory.path}/offline-cold-start-report.json');
    });
    return _writes;
  }

  Future<T> _call<T>(String name, Future<T> Function() action) async {
    if (mounted) setState(() => _status = '${_phase.toUpperCase()}: $name');
    final pending = _log.run(
        name,
        () => action().timeout(name == 'downloadRegion'
            ? const Duration(minutes: 20)
            : const Duration(seconds: 90)));
    await _save();
    try {
      return await pending;
    } finally {
      await _save();
    }
  }

  Future<void> _fixtureSave() async =>
      File('${_directory.path}/offline-cold-start-fixture.json')
          .writeAsString(jsonEncode(_fixture), flush: true);

  Future<void> _boot() async {
    try {
      _check(_key.isNotEmpty, 'Supply ACCESS_KEY through the private config');
      _directory = Directory(
          (await OfflineTestStore.channel.invokeMethod<String>('documents'))!);
      _phase = (await OfflineTestStore.channel.invokeMethod<String>('phase'))!;
      final reportFile =
          File('${_directory.path}/offline-cold-start-report.json');
      if (await reportFile.exists()) {
        _report =
            jsonDecode(await reportFile.readAsString()) as Map<String, dynamic>;
      }
      final previousFailure = _report.remove('failure');
      if (previousFailure != null) {
        final history =
            List<Object?>.from(_report['previousFailures'] as List? ?? []);
        history.add(previousFailure);
        _report['previousFailures'] = history;
      }
      final fixtureFile =
          File('${_directory.path}/offline-cold-start-fixture.json');
      if (await fixtureFile.exists()) {
        _fixture = jsonDecode(await fixtureFile.readAsString())
            as Map<String, dynamic>;
      }
      await NBNavigation.initNextBillionWithTileServer(
          accessKey: _key, server: WellKnownTileServer.nbTomtom);
      await _offline.configure(
          networkPolicy: OfflineDownloadNetworkPolicy.anyNetwork);
      await _offline.initialize();
      switch (_phase) {
        case 'prepare':
          await _prepare();
        case 'offline':
          await _verify();
        case 'cleanup':
          await _cleanup();
        default:
          throw StateError('Unknown test phase: $_phase');
      }
      if (mounted) setState(() => _status = '${_phase.toUpperCase()}_OK');
      await _save();
    } catch (error) {
      _report['failure'] = {
        'phase': _phase,
        'pid': pid,
        'error': offlineDebugValue(error)
      };
      if (mounted) setState(() => _status = '${_phase.toUpperCase()}_FAILED');
      if (_phase.isNotEmpty) await _save();
    }
  }

  Future<void> _prepare() async {
    _check(_fixture?['owned'] != true,
        'Clean up the previous owned fixture before preparing again');
    _report = {'platform': 'android', 'preparePid': pid};
    await _offline.configure(routeMode: NavigationRouteMode.onlineOnly);
    final request =
        parseOfflineRouteRequest(jsonEncode(offlineRoutePreset('N1')));
    final response = await _call(
        'fetchRoute.onlinePreflight', () => NBNavigation.fetchRoute(request));
    _check(
        response.routeSource == NavigationRouteSource.online &&
            response.directionsRoutes.isNotEmpty,
        'Online preflight must succeed before downloading');
    await _call(
        'syncRegions.usa', () => _offline.syncRegions(countries: ['usa']));
    final catalog = await _call(
        'fetchRegions.usa', () => _offline.fetchRegions(country: 'usa'));
    final region = catalog.regions.singleWhere(
        (row) => row.regionId == 6119 && row.name == 'Falls Church');
    final installed = await _offline.listInstalledMapRegions();
    _check(
        !region.routingInstalled &&
            !region.routingPartial &&
            !installed.any((row) => row.regionId == region.regionId),
        'Test needs a fresh Falls Church region; existing data is preserved');
    _fixture = {
      'regionId': region.regionId,
      'owned': true,
      'preparePid': pid,
      'request': OfflineTestStore.withoutCredentials(request.toJson()),
      'route': OfflineTestStore.withoutCredentials(
          response.directionsRoutes.first.toJson())
    };
    await _fixtureSave();
    final page = await _offline.beginDownloadPage();
    OfflineRegionProgress? progress;
    final subscription = _offline.progress.listen((rows) {
      for (final row in rows) {
        if (row.regionId == region.regionId) progress = row;
      }
    });
    try {
      await _call('getRegionBoundary.fetch',
          () => _offline.getRegionBoundary(region.regionId));
      final operation = await _call(
          'downloadRegion', () => _offline.downloadRegion(region.regionId));
      _check(
          !operation.hasError, 'Combined download acknowledged successfully');
      final deadline = DateTime.now().add(const Duration(minutes: 20));
      while (DateTime.now().isBefore(deadline)) {
        final local = await _offline.listInstalledMapRegions();
        if (progress?.routing?.state == OfflineTaskState.completed &&
            local.any((row) =>
                row.regionId == region.regionId && row.packagesComplete)) {
          break;
        }
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      _check(progress?.routing?.state == OfflineTaskState.completed,
          'Routing tiles completed');
      _check(
          (await _offline.listInstalledMapRegions()).any(
              (row) => row.regionId == region.regionId && row.packagesComplete),
          'Map packages completed');
      _report['prepare'] = {
        'passed': true,
        'regionId': region.regionId,
        'routing': offlineDebugValue(progress),
        'pid': pid
      };
    } finally {
      await subscription.cancel();
      await _offline.endDownloadPage(page);
    }
  }

  Future<void> _verify() async {
    final fixture = _fixture!;
    _check(fixture['preparePid'] != pid,
        'Offline phase must use a different OS process');
    final network = await OfflineTestStore.channel
        .invokeMapMethod<String, dynamic>('network');
    var reachable = false;
    try {
      final socket = await Socket.connect('api.nextbillion.io', 443,
          timeout: const Duration(seconds: 4));
      reachable = true;
      socket.destroy();
    } catch (_) {}
    _report['offlineNetwork'] = {...?network, 'apiSocketReachable': reachable};
    _check(network?['connected'] == false && !reachable,
        'Real system networking must be disconnected');
    final id = fixture['regionId'] as int;
    _check(
        (await _call('listInstalledMapRegions.local',
                _offline.listInstalledMapRegions))
            .any((row) => row.regionId == id && row.packagesComplete),
        'Installed map restored without network');
    await _call('getRegionBoundary.local',
        () => _offline.getRegionBoundary(id, fetchIfMissing: false));
    await _call('refreshMapResources', _offline.refreshMapResources);
    _report['offlinePreview'] = offlineDebugValue(
        await _call('getPreviewStatus', _offline.getPreviewStatus));
    final request = RouteRequestParams.fromJson(
        Map<String, dynamic>.from(fixture['request'] as Map));
    final policies = <Object?>[];
    for (final mode in NavigationRouteMode.values) {
      await _offline.configure(routeMode: mode);
      final response = await _call(
          'fetchRoute.${mode.name}', () => NBNavigation.fetchRoute(request));
      policies.add({
        'mode': mode.name,
        'source': response.routeSource?.name,
        'routeCount': response.directionsRoutes.length,
        'errorCode': response.errorCode,
        'errorDetails': response.errorDetails
      });
      if (mode == NavigationRouteMode.onlineOnly) {
        _check(response.directionsRoutes.isEmpty && response.errorCode != null,
            'Online-only must fail when disconnected');
      } else {
        _check(
            response.routeSource == NavigationRouteSource.offline &&
                response.directionsRoutes.isNotEmpty,
            '${mode.name} must return a real offline route');
      }
    }
    _report['policies'] = policies;
    await _offline.configure(routeMode: NavigationRouteMode.offlineOnly);
    final route = DirectionsRoute.fromJson(
        Map<String, dynamic>.from(fixture['route'] as Map));
    _check(
        mapEqualsDeep(
            route.toJson(),
            DirectionsRoute.fromJson(jsonDecode(jsonEncode(route.toJson()))
                    as Map<String, dynamic>)
                .toJson()),
        'Cached JSON is stable');
    final permission =
        await const MethodChannel('nb_navigation_flutter_example/permissions')
            .invokeMethod<bool>('requestLocationPermission');
    _report['locationPermissionGranted'] = permission;
    _check(permission == true,
        'Location permission is required before launching native navigation');
    if (mounted) {
      setState(() => _navigation = NavigationLauncherConfig(
          route: route,
          routes: [route],
          shouldSimulateRoute: true,
          useCustomNavigationStyle: false));
    }
    final deadline = DateTime.now().add(const Duration(seconds: 45));
    while (_navigationErrors.isEmpty &&
        (_controller == null || _progress == 0) &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    _report['cachedNavigation'] = {
      'ready': _controller != null,
      'progressCount': _progress,
      'errors': _navigationErrors.map(offlineDebugValue).toList()
    };
    _check(_navigationErrors.isEmpty && _controller != null && _progress > 0,
        'Cached route launches valid native navigation after disconnected cold start');
    await _controller!.dispose();
    if (mounted) setState(() => _navigation = null);
    _report['offline'] = {
      'passed': true,
      'pid': pid,
      'differentProcess': true,
      'cachedNavigationProgress': _progress
    };
  }

  Future<void> _cleanup() async {
    if (_fixture?['owned'] == true) {
      final id = _fixture!['regionId'] as int;
      await _call('deleteRegion.owned', () => _offline.deleteRegion(id));
      final deadline = DateTime.now().add(const Duration(seconds: 45));
      while ((await _offline.listInstalledMapRegions())
              .any((row) => row.regionId == id) &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      _check(
          !(await _offline.listInstalledMapRegions())
              .any((row) => row.regionId == id),
          'Owned map deleted');
      _fixture!['owned'] = false;
      await _fixtureSave();
    }
    await _offline.shutdown();
    _report['cleanup'] = {'passed': true, 'pid': pid};
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar:
            AppBar(title: const Text('Android Offline Cold Start Regression')),
        body: _navigation == null
            ? SelectableText('$_status\nPID: $pid')
            : NBNavigationView(
                navigationOptions: _navigation,
                onNavigationViewReady: (controller) => _controller = controller,
                onProgressChange: (_) => _progress++,
                onNavigationError: _navigationErrors.add,
              ),
      );
}
