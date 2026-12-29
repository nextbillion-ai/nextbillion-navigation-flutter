import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart' as flutter_test;
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:nb_navigation_flutter/navigation/nb_map_controller_wrapper.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';
import 'package:nb_navigation_flutter/util/asset_manager.dart';
import 'package:test/test.dart';

import 'nb_navigation_map_test.mocks.dart';

@GenerateNiceMocks([MockSpec<MapController>(), MockSpec<IAssetManager>()])
@GenerateMocks([NBNavigationPlatform])
void main() {
  flutter_test.TestWidgetsFlutterBinding.ensureInitialized();
  group('NavNextBillionMap', () {
    late NavNextBillionMap navNextBillionMap;
    late MockMapController mockMapController;
    late MockIAssetManager mockAssetManager;

    setUp(() async {
      mockMapController = MockMapController();
      mockAssetManager = MockIAssetManager();
      navNextBillionMap = await NavNextBillionMap.createWithAssetManager(
          mockMapController, mockAssetManager);
    });

    DirectionsRoute overview(List<int> levels, {bool empty = false}) =>
        DirectionsRoute.fromJson({
          'routeOptions': {
            'origin': [-120.2, 38.5],
            'destination': [-126.453, 43.252],
          },
          'legs': [],
          'geometry': empty ? null : '_p~iF~ps|U_ulLnnqC_mqNvxq`@',
          'geometry_precision': 5,
          'congestion': levels,
        });

    test('clearing independent routes during a source update cancels the draw',
        () async {
      final drawn = Completer<void>();
      final resume = Completer<void>();
      when(mockMapController.setGeoJsonSource(routeSourceId, any))
          .thenAnswer((call) async {
        final source = call.positionalArguments.last as Map;
        if (!drawn.isCompleted && (source['features'] as List).isNotEmpty) {
          drawn.complete();
          await resume.future;
        }
      });
      final draw = navNextBillionMap.drawIndependentRoutes([overview([])]);
      await drawn.future.timeout(const Duration(seconds: 2));
      await navNextBillionMap.clearRoute();
      resume.complete();
      await draw;
      expect(navNextBillionMap.routeLines, isEmpty);
    });

    test(
        'a truncated alternative keeps its slot without losing the valid route',
        () async {
      final platform = MockNBNavigationPlatform();
      NBNavigation.setNBNavigationPlatform(platform);
      addTearDown(() =>
          NBNavigation.setNBNavigationPlatform(NBNavigationPlatform.instance));
      final good = overview([]);
      final truncated = overview([])..geometry = '_';
      when(platform.captureRouteDurationSymbol(good, any))
          .thenAnswer((_) async => null);
      await navNextBillionMap.drawRoute([good, truncated]);
      expect(navNextBillionMap.routeLines.first, hasLength(3));
      expect(navNextBillionMap.routeLines.last, isEmpty);
      verifyNever(platform.captureRouteDurationSymbol(truncated, any));
    });

    test('empty overviews never create a line or duration symbol', () async {
      final noLine = overview([], empty: true);
      await navNextBillionMap.drawRoute([noLine]);
      await navNextBillionMap.drawIndependentRoutes([noLine]);
      expect(navNextBillionMap.routeLines.single, isEmpty);
      final sources = verify(mockMapController.setGeoJsonSource(
              routeDurationSourceId, captureAny))
          .captured;
      for (final source in sources) {
        expect((source as Map)['features'], isEmpty);
      }
    });

    for (final levels in [
      [1, 3],
      [1]
    ]) {
      test('every edge is rendered with the right level for $levels', () async {
        final platform = MockNBNavigationPlatform();
        NBNavigation.setNBNavigationPlatform(platform);
        addTearDown(() => NBNavigation.setNBNavigationPlatform(
            NBNavigationPlatform.instance));
        final route = overview(levels);
        when(platform.captureRouteDurationSymbol(route, true))
            .thenAnswer((_) async => null);
        await navNextBillionMap.drawRoute([route]);
        final source = verify(
                mockMapController.setGeoJsonSource(routeSourceId, captureAny))
            .captured
            .last as Map;
        final features =
            (source['features'] as List).cast<Map>().reversed.toList();
        final lastLevel = levels.length == 2 ? 'heavy' : 'unknown';
        expect(
            features
                .map((f) => (f['properties'] as Map)[congestionPropertyKey]),
            ['low', lastLevel]);
        final lines = features
            .map((f) => (f['geometry'] as Map)['coordinates'] as List)
            .toList();
        expect(lines.first.last, lines.last.first);
        expect(
            [...lines.first, lines.last.last],
            navNextBillionMap.routeLines.single
                .map((p) => [p.longitude, p.latitude]));
      });
    }

    test('selecting a visible alternative keeps its original index', () async {
      final platform = MockNBNavigationPlatform();
      NBNavigation.setNBNavigationPlatform(platform);
      addTearDown(() =>
          NBNavigation.setNBNavigationPlatform(NBNavigationPlatform.instance));
      final listeners = <OnFeatureInteractionCallback>[];
      when(mockMapController.onFeatureTapped).thenReturn(listeners);
      final overlay = await NavNextBillionMap.createWithAssetManager(
          mockMapController, mockAssetManager);
      final second = overview([]);
      when(platform.captureRouteDurationSymbol(second, any))
          .thenAnswer((_) async => null);
      when(platform.findSelectedRouteIndex(any, any))
          .thenAnswer((_) async => 0);
      await overlay.drawRoute([overview([], empty: true), second]);
      final selected = Completer<int>();
      overlay.addRouteSelectedListener(selected.complete);
      listeners.single(
          'routeLine', const Point(0, 0), const LatLng(38.5, -120.2));
      expect(await selected.future.timeout(const Duration(seconds: 3)), 1);
      expect(overlay.retrievePrimaryRouteIndex(), 1);
    });

    test('should create NavNextBillionMap', () {
      expect(navNextBillionMap, isNotNull);
    });

    test('offline precision positions both route line and duration symbol',
        () async {
      flutter_test.TestWidgetsFlutterBinding.ensureInitialized();
      final platform = MockNBNavigationPlatform();
      NBNavigation.setNBNavigationPlatform(platform);
      addTearDown(() =>
          NBNavigation.setNBNavigationPlatform(NBNavigationPlatform.instance));
      final json =
          jsonDecode(await File('test/navigation/route.json').readAsString())
              as Map<String, dynamic>;
      final route = DirectionsRoute.fromJson({
        ...json,
        'geometry': '_izlhA~rlgdF_{geC~ywl@',
        'geometry_precision': 6,
        'routeOptions': {
          'origin': [-120.2, 38.5],
          'destination': [-120.95, 40.7],
          'geometry': 'polyline',
        },
      });
      when(platform.captureRouteDurationSymbol(route, true))
          .thenAnswer((_) async => null);
      await navNextBillionMap.drawRoute([route]);
      final line = navNextBillionMap.routeLines.single;
      expect(line.first.latitude, closeTo(38.5, 1e-6));
      expect(line.first.longitude, closeTo(-120.2, 1e-6));
      final source = verify(mockMapController.setGeoJsonSource(
              routeDurationSourceId, captureAny))
          .captured
          .last as Map;
      final symbol = (source['features'] as List).single as Map;
      expect((symbol['geometry'] as Map)['coordinates'],
          [closeTo(-120.95, 1e-6), closeTo(40.7, 1e-6)]);
    });

    test(
        'style reloads replace owned listeners and disposal preserves other listeners',
        () async {
      final listeners = <OnFeatureInteractionCallback>[];
      when(mockMapController.onFeatureTapped).thenReturn(listeners);
      void other(dynamic id, Point<double> point, LatLng coordinate) {}
      listeners.add(other);
      final overlay = await NavNextBillionMap.createWithAssetManager(
          mockMapController, mockAssetManager);
      expect(listeners, hasLength(2));
      await overlay.initGeoJsonSource();
      expect(listeners, hasLength(2));
      overlay.dispose();
      overlay.dispose();
      expect(listeners, [other]);
      verifyNever(mockMapController.dispose());
    });

    test('should add route selected listener', () {
      navNextBillionMap.addRouteSelectedListener((selectedRouteIndex) {
        expect(selectedRouteIndex, equals(0));
      });

      navNextBillionMap.addRouteSelectedListener((selectedRouteIndex) {
        expect(selectedRouteIndex, equals(0));
      });

      expect(navNextBillionMap.onRerouteFailureCallback != null, true);
      navNextBillionMap.onRerouteFailureCallback!(0);

      navNextBillionMap.removeRouteSelectedListener();

      expect(navNextBillionMap.onRerouteFailureCallback, null);
    });

    test('should add route selected listener', () {
      // LatLng origin = const LatLng(1.312533169133601, 103.75986708439264);
      // LatLng dest = const LatLng(1.310473772283314, 103.77982271935586);

      navNextBillionMap.addRouteSelectedListener((selectedRouteIndex) {
        expect(selectedRouteIndex, equals(0));
      });

      navNextBillionMap.addRouteSelectedListener((selectedRouteIndex) {
        expect(selectedRouteIndex, equals(0));
      });
    });

    test('should get route line properties', () {
      const routeLineStyle = RouteLineProperties(
          routeDefaultColor: Color(0xFFE97F2F),
          routeScale: 1.0,
          alternativeRouteScale: 1.0,
          routeShieldColor: Color(0xFF54E910),
          durationSymbolPrimaryBackgroundColor: Color(0xFFE97F2F));

      expect(routeLineStyle.routeDefaultColor, equals(const Color(0xFFE97F2F)));
      expect(routeLineStyle.routeScale, equals(1.0));
      expect(routeLineStyle.alternativeRouteScale, equals(1.0));
      expect(routeLineStyle.routeShieldColor, equals(const Color(0xFF54E910)));
      expect(routeLineStyle.durationSymbolPrimaryBackgroundColor,
          equals(const Color(0xFFE97F2F)));
    });
    test('should create NavNextBillionMap', () {
      expect(navNextBillionMap, isNotNull);
      expect(navNextBillionMap.controller, equals(mockMapController));
    });

    test(
        'initGeoJsonSource will be called twice together with factor method createWithAssetManager',
        () async {
      when(mockMapController.disposed).thenReturn(false);
      await navNextBillionMap.initGeoJsonSource();

      verify(mockMapController.removeSource(routeShieldSourceId)).called(2);
      verify(mockMapController.removeSource(routeSourceId)).called(2);
      verify(mockMapController.removeSource(waypointSourceId)).called(2);
      verify(mockMapController.removeSource(routeDurationSourceId)).called(2);

      verify(mockMapController.removeLayer(routeShieldLayerId)).called(2);
      verify(mockMapController.removeLayer(routeLayerId)).called(2);
      verify(mockMapController.removeLayer(waypointLayerId)).called(2);
      verify(mockMapController.removeLayer(routeDurationLayerId)).called(2);
    });

    test('should initialize route layers', () async {
      when(mockMapController.disposed).thenReturn(false);

      when(mockMapController.findBelowLayerId(
              [nbmapLocationId, highwayShieldLayerId, nbmapAnnotationId]))
          .thenAnswer((_) async => 'belowLayer');

      await navNextBillionMap.initRouteLayers();

      //1 from factor method createWithAssetManager, 1 from initRouteLayers
      verify(mockMapController.findBelowLayerId(any)).called(2);

      verify(mockMapController.addLineLayer(
              routeShieldSourceId, routeShieldLayerId, any,
              belowLayerId: 'belowLayer'))
          .called(1);

      verify(mockMapController.addLineLayer(routeSourceId, routeLayerId, any,
              belowLayerId: 'belowLayer'))
          .called(1);

      verify(mockMapController.addSymbolLayer(any, any, any)).called(2);
    });

    test('should return if routes are empty', () {
      when(mockMapController.disposed).thenReturn(false);
      expect(
        () async => await navNextBillionMap.drawRoute([]),
        flutter_test.throwsAssertionError,
      );
    });

    test('should drawRoute if routes are not empty', () async {
      final NBNavigationPlatform mockNBNavigationPlatform =
          MockNBNavigationPlatform();
      NBNavigation.setNBNavigationPlatform(mockNBNavigationPlatform);

      WidgetsFlutterBinding.ensureInitialized();
      final file = File('test/navigation/route.json');
      final jsonString = await file.readAsString();
      final Map<String, dynamic> json =
          jsonDecode(jsonString) as Map<String, dynamic>;
      const origin = LatLng(1.312533169133601, 103.75986708439264);
      const dest = LatLng(1.310473772283314, 103.77982271935586);
      final routeRequestParams =
          RouteRequestParams(origin: origin, destination: dest);
      final DirectionsRoute route =
          DirectionsRoute.fromJsonWithOption(json, routeRequestParams);
      final List<DirectionsRoute> routes = [route];

      final Uint8List expectedResponse = Uint8List(0);

      when(mockNBNavigationPlatform.captureRouteDurationSymbol(route, true))
          .thenAnswer((_) async => expectedResponse);

      when(mockMapController.disposed).thenReturn(false);
      await navNextBillionMap.drawRoute(routes);

      //1: buildFeatureCollection(reversed), 2:buildFeatureCollection([])
      verify(mockMapController.setGeoJsonSource(routeShieldSourceId, any))
          .called(2);
    });

    test('should drawIndependentRoutes if routes are not empty', () async {
      final NBNavigationPlatform mockNBNavigationPlatform =
          MockNBNavigationPlatform();
      NBNavigation.setNBNavigationPlatform(mockNBNavigationPlatform);

      WidgetsFlutterBinding.ensureInitialized();
      final file = File('test/navigation/route.json');
      final jsonString = await file.readAsString();
      final Map<String, dynamic> json =
          jsonDecode(jsonString) as Map<String, dynamic>;
      const origin = LatLng(1.312533169133601, 103.75986708439264);
      const dest = LatLng(1.310473772283314, 103.77982271935586);
      final routeRequestParams =
          RouteRequestParams(origin: origin, destination: dest);
      final DirectionsRoute route =
          DirectionsRoute.fromJsonWithOption(json, routeRequestParams);
      final List<DirectionsRoute> routes = [route];

      final Uint8List expectedResponse = Uint8List(0);

      when(mockNBNavigationPlatform.captureRouteDurationSymbol(route, true))
          .thenAnswer((_) async => expectedResponse);

      when(mockMapController.disposed).thenReturn(false);
      await navNextBillionMap.drawIndependentRoutes(routes);

      //1: buildFeatureCollection(reversed), 2:buildFeatureCollection([])
      verify(mockMapController.setGeoJsonSource(routeShieldSourceId, any))
          .called(2);
    });

    test('should drawRoute with full overview if routes is not empty',
        () async {
      final NBNavigationPlatform mockNBNavigationPlatform =
          MockNBNavigationPlatform();
      NBNavigation.setNBNavigationPlatform(mockNBNavigationPlatform);

      WidgetsFlutterBinding.ensureInitialized();
      final file = File('test/navigation/route_full_overview.json');
      final jsonString = await file.readAsString();
      final Map<String, dynamic> json =
          jsonDecode(jsonString) as Map<String, dynamic>;
      const origin = LatLng(1.312533169133601, 103.75986708439264);
      const dest = LatLng(1.310473772283314, 103.77982271935586);
      final routeRequestParams =
          RouteRequestParams(origin: origin, destination: dest);
      final DirectionsRoute route =
          DirectionsRoute.fromJsonWithOption(json, routeRequestParams);
      final List<DirectionsRoute> routes = [route];

      final Uint8List expectedResponse = Uint8List(0);

      when(mockNBNavigationPlatform.captureRouteDurationSymbol(route, true))
          .thenAnswer((_) async => expectedResponse);

      when(mockMapController.disposed).thenReturn(false);
      await navNextBillionMap.drawRoute(routes);

      //1: buildFeatureCollection(reversed), 2:buildFeatureCollection([])
      verify(mockMapController.setGeoJsonSource(routeShieldSourceId, any))
          .called(2);
    });

    test(
        'should drawIndependentRoutes with full overview if routes is not empty',
        () async {
      final NBNavigationPlatform mockNBNavigationPlatform =
          MockNBNavigationPlatform();
      NBNavigation.setNBNavigationPlatform(mockNBNavigationPlatform);

      WidgetsFlutterBinding.ensureInitialized();
      final file = File('test/navigation/route_full_overview.json');
      final jsonString = await file.readAsString();
      final Map<String, dynamic> json =
          jsonDecode(jsonString) as Map<String, dynamic>;
      const origin = LatLng(1.312533169133601, 103.75986708439264);
      const dest = LatLng(1.310473772283314, 103.77982271935586);
      final routeRequestParams =
          RouteRequestParams(origin: origin, destination: dest);
      final DirectionsRoute route =
          DirectionsRoute.fromJsonWithOption(json, routeRequestParams);
      final List<DirectionsRoute> routes = [route];

      final Uint8List expectedResponse = Uint8List(0);

      when(mockNBNavigationPlatform.captureRouteDurationSymbol(route, true))
          .thenAnswer((_) async => expectedResponse);

      when(mockMapController.disposed).thenReturn(false);
      await navNextBillionMap.drawIndependentRoutes(routes);

      //1: buildFeatureCollection(reversed), 2:buildFeatureCollection([])
      verify(mockMapController.setGeoJsonSource(routeShieldSourceId, any))
          .called(2);
    });

    test('late route selection is ignored after the overlay is disposed',
        () async {
      final platform = MockNBNavigationPlatform();
      NBNavigation.setNBNavigationPlatform(platform);
      final result = Completer<int>();
      when(platform.findSelectedRouteIndex(any, any))
          .thenAnswer((_) => result.future);
      final listeners = <OnFeatureInteractionCallback>[];
      when(mockMapController.onFeatureTapped).thenReturn(listeners);
      final overlay = await NavNextBillionMap.createWithAssetManager(
          mockMapController, mockAssetManager);
      overlay.routeLines.addAll([
        [const LatLng(1, 1), const LatLng(2, 2)],
        [const LatLng(1, 2), const LatLng(2, 1)],
      ]);
      final selected = <int>[];
      overlay.addRouteSelectedListener(selected.add);
      listeners.single('routeLine', const Point(0, 0), const LatLng(1, 1));
      overlay.dispose();
      result.complete(1);
      await Future<void>.delayed(Duration.zero);
      expect(selected, isEmpty);
      expect(overlay.retrievePrimaryRouteIndex(), 0);
      expect(listeners, isEmpty);
    });

    test('should toggle alternative visibility', () async {
      when(mockMapController.disposed).thenReturn(false);
      await navNextBillionMap.toggleAlternativeVisibilityWith(true);
      for (final layer in [
        routeShieldLayerId,
        routeLayerId,
        routeDurationLayerId
      ]) {
        verify(mockMapController.setFilter(layer, ['literal', true])).called(1);
      }
      await navNextBillionMap.toggleAlternativeVisibilityWith(false);
      for (final layer in [
        routeShieldLayerId,
        routeLayerId,
        routeDurationLayerId
      ]) {
        verify(mockMapController.setFilter(
            layer, ['==', primaryRoutePropertyKey, 'true'])).called(1);
      }
    });

    test('should toggle duration symbol visibility', () {
      when(mockMapController.disposed).thenReturn(false);
      navNextBillionMap.toggleDurationSymbolVisibilityWith(true);

      verify(mockMapController.setVisibility(routeDurationLayerId, true))
          .called(1);
    });

    test('should clear the currently displayed route', () async {
      when(mockMapController.disposed).thenReturn(false);
      await navNextBillionMap.clearRoute();

      verify(mockMapController.setGeoJsonSource(
          routeShieldSourceId, buildFeatureCollection([]))).called(1);
      verify(mockMapController.setGeoJsonSource(
          routeSourceId, buildFeatureCollection([]))).called(1);
      verify(mockMapController.setGeoJsonSource(
          waypointSourceId, buildFeatureCollection([]))).called(1);
      verify(mockMapController.setGeoJsonSource(
          routeDurationSourceId, buildFeatureCollection([]))).called(1);
    });
  });
}
