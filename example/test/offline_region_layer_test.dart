import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nb_navigation_flutter_example/offline_region_map.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart'
    show NextbillionMapController;

class _Map extends Fake implements NextbillionMapController {
  final calls = <Symbol>[];
  final sourceAdded = Completer<void>();

  @override
  bool get disposed => false;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final method = invocation.memberName;
    calls.add(method);
    if (method == #addGeoJsonSource) return sourceAdded.future;
    if (method == #setGeoJsonSource ||
        method == #addFillLayer ||
        method == #addLineLayer) {
      return Future<void>.value();
    }
    return super.noSuchMethod(invocation);
  }
}

void main() {
  final regions = [
    OfflineRegionBoundary(
        '{"type":"Polygon","coordinates":[[[0,0],[1,0],[0,1],[0,0]]]}'),
  ];

  test('old style cannot install layers after a source add completes',
      () async {
    final map = _Map();
    var current = true;
    final old = OfflineRegionLayer(map, isCurrent: () => current);
    final pending = old.show(regions);
    current = false;
    map.sourceAdded.complete();
    await pending;
    await old.show(regions);
    expect(map.calls, [#addGeoJsonSource]);
  });

  test('each style adds the source once, then updates it in place', () async {
    final map = _Map()..sourceAdded.complete();
    final layer = OfflineRegionLayer(map);
    await layer.show([]);
    expect(map.calls, isEmpty);
    await layer.show(regions);
    await layer.show([]);
    await layer.show(regions);
    await OfflineRegionLayer(map).show(regions);
    expect(map.calls, [
      #addGeoJsonSource,
      #addFillLayer,
      #addLineLayer,
      #setGeoJsonSource,
      #setGeoJsonSource,
      #addGeoJsonSource,
      #addFillLayer,
      #addLineLayer,
    ]);
  });
}
