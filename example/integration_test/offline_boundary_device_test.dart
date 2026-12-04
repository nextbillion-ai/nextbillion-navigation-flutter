import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';
import 'package:nb_navigation_flutter_example/offline_diagnostics.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
      'uncached boundary fetch warms metadata without downloading tiles',
      (tester) async {
    const key = String.fromEnvironment('ACCESS_KEY');
    expect(key, isNotEmpty);
    final offline = NBNavigation.offline;
    final log = OfflineMethodLog(limit: 100);
    final result = <String, dynamic>{
      'platform': Platform.operatingSystem,
      'pid': pid
    };
    try {
      await NBNavigation.initNextBillionWithTileServer(
          accessKey: key, server: WellKnownTileServer.nbTomtom);
      await offline.initialize();
      await offline.syncRegions(countries: ['usa']);
      final before = (await offline.listInstalledMapRegions())
          .map((row) => row.regionId)
          .toSet();
      final catalog = await offline.fetchRegions(country: 'usa');
      int? id;
      for (final region in catalog.regions
          .where((row) => row.hasRouting && row.hasMapTiles)
          .take(30)) {
        try {
          await log.run(
              'cacheOnly.before',
              () => offline.getRegionBoundary(region.regionId,
                  fetchIfMissing: false),
              arguments: {'regionId': region.regionId});
        } on PlatformException catch (error) {
          expect(error.code, 'OFFLINE_DATA_NOT_READY');
          id = region.regionId;
          break;
        }
      }
      expect(id, isNotNull,
          reason: 'Need a catalog region without cached detail');
      result['regionId'] = id;
      final fetched = await log.run(
          'fetchMissing', () => offline.getRegionBoundary(id!),
          arguments: {'regionId': id});
      final parsed = jsonDecode(fetched) as Map;
      expect(parsed['type'], isNotNull);
      final cached = await log.run('cacheOnly.after',
          () => offline.getRegionBoundary(id!, fetchIfMissing: false),
          arguments: {'regionId': id});
      expect(jsonDecode(cached), jsonDecode(fetched));
      expect(
          (await offline.listInstalledMapRegions())
              .map((row) => row.regionId)
              .toSet(),
          before);
      result['passed'] = true;
      result['installedMapIdsUnchanged'] = true;
    } catch (error) {
      result['passed'] = false;
      result['error'] = offlineDebugValue(error);
      rethrow;
    } finally {
      await offline.shutdown();
      result['calls'] = log.entries.reversed.toList();
      binding.reportData =
          Map<String, dynamic>.from(offlineDebugValue(result) as Map);
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
