import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';
import 'package:nb_navigation_flutter_example/offline_region_list.dart';

void main() {
  OfflineNavigationRegion region(int id, String name,
          {String? country, String? l1, String? l2, String? l3, int? level}) =>
      OfflineNavigationRegion.fromMap({
        'regionId': id,
        'name': name,
        'country': country,
        'adminL1': l1,
        'adminL2': l2,
        'adminL3': l3,
        'adminLevel': level,
      });

  Widget list(Map<int, OfflineNavigationRegion> regions, [String query = '']) =>
      MaterialApp(
        home: Scaffold(
          body: OfflineRegionList(
            regions: regions,
            query: query,
            regionBuilder: (row) => ListTile(title: Text(row.name)),
          ),
        ),
      );

  testWidgets(
      'groups by parent path, counts leaves and restores expansion after search',
      (tester) async {
    final regions = {
      42: region(42, 'Washington',
          country: 'United States', l1: 'Texas', l2: 'Washington', level: 2),
      33: region(33, 'Washington',
          country: 'United States', l1: 'Oregon', l2: 'Washington', level: 2),
      41: region(41, 'Travis',
          country: 'United States', l1: ' Texas ', l2: 'Travis', level: 2),
    };
    await tester.pumpWidget(list(regions));
    expect(find.text('United States'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Oregon')).dy,
        lessThan(tester.getTopLeft(find.text('Texas')).dy));
    expect(find.text('Washington'), findsNothing);
    await tester.tap(find.text('Texas'));
    await tester.pump();
    expect(find.text('Washington'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Travis')).dy,
        lessThan(tester.getTopLeft(find.text('Washington')).dy));

    await tester.pumpWidget(list(regions, 'washINGTON'));
    expect(find.text('Washington'), findsNWidgets(2));
    expect(find.text('Travis'), findsNothing);
    await tester.pumpWidget(list(regions, ' oregon '));
    expect(find.byKey(const ValueKey(33)), findsOneWidget);
    expect(find.text('Texas'), findsNothing);
    await tester.pumpWidget(list(regions, 'unknown'));
    expect(find.text('No matching regions'), findsOneWidget);
    await tester.pumpWidget(list(regions));
    expect(find.byKey(const ValueKey(33)), findsNothing);
    expect(find.byKey(const ValueKey(42)), findsOneWidget);
    await tester.tap(find.text('United States'));
    await tester.pump();
    expect(find.text('Texas'), findsNothing);
  });

  testWidgets('a county can share its name with its parent state',
      (tester) async {
    await tester.pumpWidget(list({
      1: region(1, 'New York',
          country: 'United States', l1: 'New York', l2: 'New York', level: 2),
      2: region(2, 'Kings',
          country: 'United States', l1: 'New York', l2: 'Kings', level: 2),
    }));
    expect(find.byKey(const ValueKey(1)), findsNothing);
    await tester.tap(find.text('New York'));
    await tester.pump();
    expect(find.text('New York'), findsNWidgets(2));
    expect(find.byKey(const ValueKey(1)), findsOneWidget);
    expect(find.text('Kings'), findsOneWidget);
  });

  testWidgets('supports three levels, legacy gaps and ungrouped leaves',
      (tester) async {
    final regions = {
      1: region(1, 'Town',
          country: 'A', l1: 'Province', l2: 'District', l3: 'Town', level: 3),
      2: region(2, 'County',
          country: 'A', l1: 'Province', l2: ' ', l3: 'County', level: -1),
      3: region(3, 'Monaco', country: 'Monaco', level: 0),
      4: region(4, 'Map only'),
    };
    await tester.pumpWidget(list(regions));
    expect(find.text('Monaco'), findsOneWidget);
    expect(find.text('Map only'), findsOneWidget);
    await tester.tap(find.text('Province'));
    await tester.pump();
    expect(find.text('County'), findsOneWidget);
    expect(find.text('Town'), findsNothing);
    await tester.tap(find.text('District'));
    await tester.pump();
    expect(find.text('Town'), findsOneWidget);
    await tester.pumpWidget(list({5: region(5, 'New area', country: 'B')}));
    expect(find.text('New area'), findsOneWidget);
    expect(find.text('Province'), findsNothing);
  });
}
