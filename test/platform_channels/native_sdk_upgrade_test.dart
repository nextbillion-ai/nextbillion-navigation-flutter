import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const methods = MethodChannel('test/sdk-upgrade');
  const events = EventChannel('test/sdk-upgrade/events');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late OfflineNavigation offline;
  late List<MethodCall> calls;
  setUp(() {
    calls = [];
    offline = OfflineNavigation.withChannels(methods, events);
    messenger.setMockMethodCallHandler(methods, (call) async {
      calls.add(call);
      return null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(methods, null));

  test(
      'default and explicit data sources preserve the native configuration contract',
      () async {
    await offline.initialize();
    await offline.initialize(
        configuration: OfflineDataConfiguration.latest(
            ' https://example.test/latest.json '));
    await offline.initialize(
        configuration: OfflineDataConfiguration.fixed(
            dataRootUrl: 'https://example.test/20261111',
            ambientVersion: '1.0.1'));
    expect(calls[0].arguments, isNull);
    expect(
        calls[1].arguments, {'latestUrl': 'https://example.test/latest.json'});
    expect(calls[2].arguments, {
      'dataRootUrl': 'https://example.test/20261111',
      'ambientVersion': '1.0.1'
    });
    for (final url in ['', '/relative', 'file:///tmp/data']) {
      expect(() => OfflineDataConfiguration.latest(url), throwsArgumentError);
    }
    for (final version in ['', '../data', 'a/b']) {
      expect(
          () => OfflineDataConfiguration.fixed(
              dataRootUrl: 'https://example.test', ambientVersion: version),
          throwsArgumentError);
    }
  });

  test('country catalogs decode actual codec map types and 64-bit sizes',
      () async {
    const codec = StandardMessageCodec();
    final payload = codec.decodeMessage(codec.encodeMessage({
      'updated': '2026-11-19',
      'countries': [
        {
          'code': 'bel',
          'iso2': 'BE',
          'iso3': 'BEL',
          'name': 'Belgium',
          'path': 'bel/',
          'adminLevel': 0,
          'regionCount': 1,
          'routing': {'version': 'r1', 'sizeBytes': 5000000000, 'itemCount': 3},
          'maps': null,
          'dataset': 'tomtom',
          'updated': '2026-11-18'
        }
      ],
    }));
    messenger.setMockMethodCallHandler(methods, (call) async {
      calls.add(call);
      return payload;
    });
    final catalog = await offline.listCountries(force: true);
    final country = catalog.countries.single;
    expect(country.code, 'bel');
    expect(country.routing!.sizeBytes, 5000000000);
    expect(country.maps, isNull);
    expect(country.adminLevel, 0);
    expect(country.regionCount, 1);
    expect(calls.single.arguments, {'force': true});
    expect(() => catalog.countries.clear(), throwsUnsupportedError);
  });

  test(
      'country-scoped sync and fetch reject empty selection before calling native code',
      () async {
    await offline
        .syncRegions(force: true, countries: [' Belgium ', 'lux', 'Belgium']);
    expect(calls.single.arguments, {
      'force': true,
      'countries': ['Belgium', 'lux']
    });
    messenger.setMockMethodCallHandler(methods, (call) async {
      calls.add(call);
      return {
        'regions': [
          {
            'regionId': 7,
            'name': 'Brussels',
            'catalogName': 'Brussels',
            'adminLevel': 0,
            'adminType': 'country',
            'source': 'bel'
          }
        ]
      };
    });
    final regions = await offline.fetchRegionsForCountries(['bel', 'lux']);
    expect(calls.last.arguments, {
      'countries': ['bel', 'lux']
    });
    expect(regions.regions.single.source, 'bel');
    expect(regions.regions.single.adminLevel, 0);
    final count = calls.length;
    for (final selection in <List<String>>[
      [],
      [' '],
      ['bel', '']
    ]) {
      expect(
          () => offline.syncRegions(countries: selection), throwsArgumentError);
      await expectLater(
          offline.fetchRegionsForCountries(selection), throwsArgumentError);
    }
    expect(calls, hasLength(count));
  });

  test(
      'map failure message takes priority over a non-error routing acknowledgement',
      () async {
    messenger.setMockMethodCallHandler(
        methods,
        (_) async => {
              'regionId': 5,
              'routing': {
                'state': 'PARTIAL',
                'errorCode': 0,
                'message': 'Routing paused'
              },
              'mapTiles': {
                'state': 'FAILED',
                'errorCode': 7,
                'message': 'Map disk full'
              },
            });
    await expectLater(
        offline.downloadRegion(5),
        throwsA(isA<OfflineRegionOperationException>().having(
            (error) => error.message,
            'failed subsystem message',
            'Map disk full')));
  });
}
