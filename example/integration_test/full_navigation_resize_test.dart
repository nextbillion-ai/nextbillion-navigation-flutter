import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';
import 'package:nb_navigation_flutter_example/full_navigation_example.dart';
import 'package:nb_navigation_flutter_example/offline_test_store.dart';

class _Session extends OfflineTestStore {
  @override
  Future<Map<String, dynamic>?> read(String name) async => null;

  @override
  Future<String> write(String name, Map<String, dynamic> value) async => name;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  const key = String.fromEnvironment('ACCESS_KEY');

  testWidgets('Full Navigation survives removal immediately after map resize',
      (tester) async {
    await NBNavigation.initNextBillionWithTileServer(
        accessKey: key, server: WellKnownTileServer.nbTomtom);
    final surface = find.descendant(
        of: find.byType(NBMap), matching: find.byType(AndroidViewSurface));

    for (var round = 1; round <= 20; round++) {
      final page = FullNavigationExample(store: _Session());
      Widget frame(double height) => MaterialApp(
          home: FractionallySizedBox(heightFactor: height, child: page));
      await tester.pumpWidget(frame(1));
      final deadline = DateTime.now().add(const Duration(seconds: 15));
      while ((surface.evaluate().isEmpty ||
              find.byType(LinearProgressIndicator).evaluate().isNotEmpty) &&
          DateTime.now().isBefore(deadline)) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(surface, findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      final controller = tester.widget<AndroidViewSurface>(surface).controller;
      final before = tester.getSize(surface);

      // Remove the same native view on the next frame. Settling here lets
      // an outstanding VirtualDisplay resize finish and hides the regression.
      await tester.pumpWidget(frame(0.8));
      final after = tester.getSize(surface);
      expect(tester.widget<AndroidViewSurface>(surface).controller,
          same(controller));
      await tester.pumpWidget(const SizedBox.shrink());
      expect(after.height, lessThan(before.height));
      await tester.pump(const Duration(milliseconds: 250));
      debugPrint(
          'FULL_NAV resize round=$round hybrid=${controller.requiresViewComposition}');
    }
    await tester.pump(const Duration(seconds: 1));
  },
      skip: !Platform.isAndroid || key.isEmpty,
      timeout: const Timeout(Duration(minutes: 5)));
}
