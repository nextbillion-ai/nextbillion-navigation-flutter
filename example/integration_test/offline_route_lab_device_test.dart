import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';
import 'package:nb_navigation_flutter_example/offline_diagnostics.dart';
import 'package:nb_navigation_flutter_example/offline_route_lab.dart';
import 'package:nb_navigation_flutter_example/offline_test_store.dart';

/// Valid native navigation sessions, not empty platform-view construction.
/// Memory samples are diagnostic evidence, not proof that no leaks exist.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('route lab persistence and valid navigation lifecycle stress',
      (tester) async {
    const key = String.fromEnvironment('ACCESS_KEY');
    const cycles =
        int.fromEnvironment('NAVIGATION_STRESS_CYCLES', defaultValue: 100);
    expect(key, isNotEmpty);
    final store = OfflineTestStore();
    final originalCache = await store.read('route-cache');
    final originalReport = await store.read('route-report');
    final offline = NBNavigation.offline;
    final config = await offline.getConfiguration();
    final results = <String, dynamic>{
      'pid': pid,
      'platform': Platform.operatingSystem,
      'requestedCycles': cycles,
      'completedCycles': 0,
      'samples': <Object?>[],
      'errors': <Object?>[]
    };
    final documents =
        await OfflineTestStore.channel.invokeMethod<String>('documents');
    Future<void> save() async {
      await File('$documents/offline-route-regression.json')
          .writeAsString(offlineDebugJson(results), flush: true);
      binding.reportData =
          Map<String, dynamic>.from(offlineDebugValue(results) as Map);
    }

    Future<void> until(bool Function() predicate, String reason) async {
      final deadline = DateTime.now().add(const Duration(seconds: 40));
      while (!predicate() && DateTime.now().isBefore(deadline)) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(predicate(), isTrue, reason: reason);
    }

    Future<void> button(String title) async {
      await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      await tester.pump(const Duration(milliseconds: 350));
      final finder = find.text(title);
      // The outer ListView also contains a scrollable JSON editor.
      final scrollable = find
          .descendant(
              of: find.byType(ListView), matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(finder, 240,
          scrollable: scrollable, maxScrolls: 40);
      await tester.tap(finder);
      await tester.pump(const Duration(milliseconds: 350));
    }

    try {
      await NBNavigation.initNextBillionWithTileServer(
          accessKey: key, server: WellKnownTileServer.nbTomtom);
      await offline.configure(routeMode: NavigationRouteMode.onlineOnly);
      await tester.pumpWidget(const MaterialApp(home: OfflineRouteLab()));
      await button('Initialize Engine');
      await until(
          () => tester
              .widget<SelectableText>(
                  find.byKey(const ValueKey('route-lab-status')))
              .data!
              .startsWith('Engine initialized'),
          'Real engine initializes through the new page');
      // Use the truck preset via the actual editor, without relying on map taps.
      // Seed the fixture independently of the device keyboard client; route
      // parsing, native requests and cache persistence still use the real UI.
      tester.widget<TextField>(find.byType(TextField)).controller!.text =
          jsonEncode(offlineRoutePreset('Truck fields'));
      await button('Calculate Route');
      await until(
          () => tester
              .widget<SelectableText>(
                  find.byKey(const ValueKey('route-lab-status')))
              .data!
              .startsWith('Live result:'),
          'Real native route request completes');
      expect(
          tester
              .widget<SelectableText>(
                  find.byKey(const ValueKey('route-lab-status')))
              .data,
          matches(RegExp(r'^Live result: online; [1-9][0-9]* routes;')));
      await button('Save Route Cache');
      await until(
          () => tester
              .widget<SelectableText>(
                  find.byKey(const ValueKey('route-lab-status')))
              .data!
              .startsWith('Saved route cache'),
          'Route persisted');
      final cache = await OfflineTestStore().read('route-cache');
      expect(cache!['savedPid'], pid);
      expect(jsonEncode(cache), isNot(contains(key)));
      final route = DirectionsRoute.fromJson(
          Map<String, dynamic>.from((cache['routes'] as List).first as Map));
      expect(route.routeOptions?.truckAxleCount, 2);
      expect(route.routeOptions?.honorRestrictions, false);
      expect(
          mapEqualsDeep(
              route.toJson(),
              DirectionsRoute.fromJson(jsonDecode(jsonEncode(route.toJson()))
                      as Map<String, dynamic>)
                  .toJson()),
          isTrue);
      results['routeLab'] = {
        'nativeSource': 'online',
        'cacheCredentialFree': true,
        'roundTripStable': true,
        'truckOptionsRetained': true
      };
      await button('Restore Route Cache');
      await until(
          () => tester
              .widget<SelectableText>(
                  find.byKey(const ValueKey('route-lab-status')))
              .data!
              .startsWith('Restored '),
          'Cache restored through the page');
      await button('Export Report');
      await until(
          () => tester
              .widget<SelectableText>(
                  find.byKey(const ValueKey('route-lab-status')))
              .data!
              .startsWith('Redacted report copied'),
          'Report export works');
      results['reportExported'] = (await store.read('route-report')) != null;
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      final allowed =
          await const MethodChannel('nb_navigation_flutter_example/permissions')
              .invokeMethod<bool>('requestLocationPermission');
      expect(allowed, true,
          reason: 'Allow location for real native navigation');
      (results['samples'] as List).add(await OfflineTestStore.channel
          .invokeMapMethod<String, dynamic>('memory'));
      for (var i = 0; i < cycles; i++) {
        NavigationViewController? controller;
        var progress = 0;
        final errors = <Object>[];
        await tester.pumpWidget(MaterialApp(
            home: Scaffold(
                body: NBNavigationView(
          key: ValueKey('valid-session-$i'),
          navigationOptions: NavigationLauncherConfig(
              route: route,
              routes: [route],
              shouldSimulateRoute: true,
              useCustomNavigationStyle: false),
          onNavigationViewReady: (value) => controller = value,
          onProgressChange: (_) => progress++,
          onNavigationError: errors.add,
        ))));
        await until(
            () => errors.isNotEmpty || (controller != null && progress > 0),
            'Valid navigation session ${i + 1} emits progress');
        expect(errors, isEmpty);
        if ((i + 1) % 10 == 0 || i == 0) {
          final active = await OfflineTestStore.channel
              .invokeMapMethod<String, dynamic>('memory');
          (results['samples'] as List)
              .add({'cycle': i + 1, 'active': true, ...?active});
          debugPrint('NB_NAV_MEMORY ${jsonEncode(active)}');
        }
        await controller!.dispose();
        await tester.pumpWidget(const MaterialApp(home: SizedBox()));
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
        results['completedCycles'] = i + 1;
        if ((i + 1) % 10 == 0) {
          (results['samples'] as List).add({
            'cycle': i + 1,
            ...?await OfflineTestStore.channel
                .invokeMapMethod<String, dynamic>('memory')
          });
          await save();
          debugPrint('NB_VALID_NAV_CYCLES ${i + 1}/$cycles');
        }
      }
      await tester.pump(const Duration(seconds: 10));
      results['idleMemory'] = await OfflineTestStore.channel
          .invokeMapMethod<String, dynamic>('memory');
      results['passed'] = true;
    } catch (error) {
      (results['errors'] as List).add(offlineDebugValue(error));
      results['passed'] = false;
      rethrow;
    } finally {
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await offline.configure(
          routeMode: config.routeMode, networkPolicy: config.networkPolicy);
      if (originalCache == null) {
        await store.remove('route-cache');
      } else {
        await store.write('route-cache', originalCache);
      }
      if (originalReport == null) {
        await store.remove('route-report');
      } else {
        await store.write('route-report', originalReport);
      }
      await save();
    }
  }, timeout: const Timeout(Duration(minutes: 35)));
}
