import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';
import 'package:nb_navigation_flutter_example/full_navigation/settings.dart';
import 'package:nb_navigation_flutter_example/full_navigation/settings_page.dart';
import 'package:nb_navigation_flutter_example/full_navigation/stops.dart';
import 'package:nb_navigation_flutter_example/offline_diagnostics.dart';
import 'package:nb_navigation_flutter_example/offline_test_store.dart';

/// The planner can prepare a request without an API key or an active map.
/// Exercise the real platform's configuration and missing-engine error path.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
      'apply offline routing and send edited stops through the native bridge',
      (tester) async {
    final sdk = NBNavigation.offline;
    final previous = await sdk.getConfiguration();
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
        MaterialApp(navigatorKey: navigator, home: const Scaffold()));
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    final draft = navigator.currentState!.push<SettingsResult>(
        MaterialPageRoute(
            builder: (_) => NavigationSettingsPage(
                initial: NavigationSettings(),
                store: OfflineTestStore(),
                api: const ApiSettings('https://api.nextbillion.io',
                    'https://api.nextbillion.io', '', ''),
                history: OfflineMethodLog(),
                diagnostics: () => '')));
    await tester.pumpAndSettle();
    await tap(find.text('Online & offline'));
    await tap(find.byType(DropdownButton<NavigationRouteMode>));
    await tap(find.text('Offline').last);
    await tap(find.text('Apply'));
    final settings = (await draft)!.settings;
    expect(settings.source, NavigationRouteMode.offlineOnly);

    final edited = navigator.currentState!.push<List<Stop>>(MaterialPageRoute(
        builder: (_) => StopsPage(
            stops: parseStops(
                '35.2271,-80.8431;35.2280,-80.8421;35.2300,-80.8400'),
            settings: settings,
            recent: [])));
    await tester.pumpAndSettle();
    expect(find.text('Optimize online'), findsNothing);
    await tap(find.byTooltip('Curb arrival').first);
    await tap(find.text('Get directions'));
    final params = settings.request((await edited)!, const Locale('en'));
    expect(params.approaches,
        [SupportedApproaches.curb, SupportedApproaches.unrestricted]);
    try {
      await sdk.configure(
          routeMode: settings.source, networkPolicy: settings.network);
      expect((await sdk.getConfiguration()).routeMode,
          NavigationRouteMode.offlineOnly);
      final response = await NBNavigation.fetchRoute(params)
          .timeout(const Duration(seconds: 10));
      expect(response.directionsRoutes, isEmpty);
      expect(response.errorDetails?['code'], 'ENGINE_NOT_INITIALIZED');
    } finally {
      await sdk.configure(
          routeMode: previous.routeMode, networkPolicy: previous.networkPolicy);
    }
  });
}
