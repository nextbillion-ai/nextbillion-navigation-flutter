import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';
import 'package:nb_navigation_flutter_example/offline_download_manager.dart';
import 'package:nb_navigation_flutter_example/offline_test_store.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('download diagnostics source editor and stopped-engine guard',
      (tester) async {
    const key = String.fromEnvironment('ACCESS_KEY');
    expect(key, isNotEmpty);
    final store = OfflineTestStore();
    final saved = await store.read('data-source');
    final result = <String, dynamic>{'platform': Platform.operatingSystem};
    Future<void> wait(bool Function() condition, String reason) async {
      final deadline = DateTime.now().add(const Duration(seconds: 180));
      while (!condition() && DateTime.now().isBefore(deadline)) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(condition(), isTrue, reason: reason);
    }

    final source = find.widgetWithText(
        OutlinedButton, 'Configure Data Source (Engine Stopped)');
    final list = find.byKey(const ValueKey('offline-diagnostics-list'));
    Finder scrolling() =>
        find.descendant(of: list, matching: find.byType(Scrollable)).first;
    try {
      await NBNavigation.initNextBillionWithTileServer(
          accessKey: key, server: WellKnownTileServer.nbTomtom);
      await tester.pumpWidget(const MaterialApp(
          home: OfflineDownloadManager(initialCountry: 'Belgium')));
      await tester.ensureVisible(find.text('Diagnostics'));
      await tester.tap(find.text('Diagnostics'));
      await wait(
          () =>
              find.textContaining('Engine: Initialized;').evaluate().isNotEmpty,
          'Manager initialization');
      expect(tester.widget<OutlinedButton>(source).onPressed, isNull);
      final shutdown =
          find.widgetWithText(OutlinedButton, 'Shut Down Offline Engine');
      await tester.scrollUntilVisible(shutdown, 250, scrollable: scrolling());
      await Scrollable.ensureVisible(tester.element(shutdown), alignment: 0.5);
      await tester.pump(const Duration(milliseconds: 350));
      await wait(
          () => tester.widget<OutlinedButton>(shutdown).onPressed != null,
          'Catalog is no longer loading');
      await tester.tap(shutdown);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.widgetWithText(FilledButton, 'Shut Down'));
      debugPrint('NB_CONTROL shutdown confirmed');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.scrollUntilVisible(source, -250, scrollable: scrolling());
      await wait(() => tester.widget<OutlinedButton>(source).onPressed != null,
          'Source is editable only after shutdown completes');
      await Scrollable.ensureVisible(tester.element(source), alignment: 0.5);
      await tester.pump(const Duration(milliseconds: 350));
      expect(source.hitTestable(), findsOneWidget);
      debugPrint('NB_CONTROL source visible');
      await tester.tap(source);
      await tester.pump(const Duration(milliseconds: 500));
      final editor = find.descendant(
          of: find.byType(AlertDialog), matching: find.byType(TextField));
      tester.widget<TextField>(editor).controller!.text =
          '{"kind":"latest","latestUrl":"file:///invalid"}';
      debugPrint('NB_CONTROL invalid input entered');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Save'));
      debugPrint('NB_CONTROL invalid save tapped');
      await tester.pump(const Duration(milliseconds: 400));
      await wait(
          () =>
              find.textContaining('absolute HTTP(S) URL').evaluate().isNotEmpty,
          'Invalid source URL is rejected');
      // After validation iOS can replace the text-input client used by the
      // driver. Seed the second fixture through the real field controller;
      // validation, file persistence and the native initialization stay real.
      tester.widget<TextField>(editor).controller!.text = '{"kind":"default"}';
      expect(tester.widget<TextField>(editor).controller!.text,
          '{"kind":"default"}');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Save'));
      debugPrint('NB_CONTROL default save tapped');
      await wait(() => find.byType(AlertDialog).evaluate().isEmpty,
          'Source dialog closes safely after saving');
      expect((await store.read('data-source'))!['kind'], 'default');
      final initialize =
          find.widgetWithText(OutlinedButton, 'Initialize Engine');
      await tester.scrollUntilVisible(initialize, 250, scrollable: scrolling());
      await Scrollable.ensureVisible(tester.element(initialize),
          alignment: 0.5);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(initialize);
      debugPrint('NB_CONTROL reinitialize tapped');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.scrollUntilVisible(
          find.text('Offline API and Runtime Status'), -250,
          scrollable: scrolling());
      await wait(
          () =>
              find.textContaining('Engine: Initialized;').evaluate().isNotEmpty,
          'Saved source initializes the real engine');
      expect(tester.takeException(), isNull);
      result['passed'] = true;
      result['checks'] = [
        'editingBlockedWhileRunning',
        'invalidUrlRejected',
        'sourceSaved',
        'dialogLifecycleSafe',
        'engineReinitialized'
      ];
    } catch (error) {
      result['passed'] = false;
      result['error'] = error.toString();
      result['visibleDiagnostics'] = tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data)
          .whereType<String>()
          .take(100)
          .toList();
      rethrow;
    } finally {
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await NBNavigation.offline.shutdown();
      if (saved == null) {
        await store.remove('data-source');
      } else {
        await store.write('data-source', saved);
      }
      binding.reportData = result;
    }
  }, timeout: const Timeout(Duration(minutes: 7)));
}
