import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

Map<String, dynamic> fixture() => {
      'routeOptions': {
        'origin': [-77.1, 38.8],
        'destination': [-77.2, 38.9]
      },
      '_nbFlutterGuidanceReady': true,
      'legs': [
        {
          'steps': [
            {
              'ref': 'I 66',
              'distance': {'value': 100, 'distanceToken': 'old'},
              'maneuver': {
                'modifier': 'left',
                'exit': 7,
                'voice_instruction': [
                  {'instruction': 'A', 'voiceToken': 'A'},
                  {'instruction': 'B', 'voiceToken': 'B'},
                ],
              },
              'bannerInstructions': [
                for (final id in ['A', 'B'])
                  {
                    'bannerToken': id,
                    'primary': {
                      'primaryToken': id,
                      'components': [
                        for (final sign in ['1', '2'])
                          {
                            'type': 'icon',
                            'text': '$id$sign',
                            'label': '$id$sign',
                            'imageURL': 'https://example.test/$id$sign.png',
                            'componentToken': '$id$sign',
                          },
                      ],
                    },
                  },
              ],
              'intersections': [
                for (final id in ['A', 'B'])
                  {
                    'bearings': [0.5, 90.25],
                    'entry': [true, true],
                    'intersectionToken': id,
                    'lanes': [
                      for (final sign in ['1', '2'])
                        {
                          'indications': ['left'],
                          'laneToken': '$id$sign'
                        },
                    ],
                  },
              ],
              'voiceInstructions': [
                {'instruction': 'A', 'voiceToken': 'A'},
                {'instruction': 'B', 'voiceToken': 'B'},
              ],
            },
          ],
        },
      ],
    };

Map stepJson(DirectionsRoute route) =>
    (((route.toJson()['legs'] as List).single as Map)['steps'] as List).single
        as Map;

void main() {
  test('banner and component metadata moves with each object', () {
    final route = DirectionsRoute.fromJson(fixture());
    final step = route.legs.single.steps!.single;
    step.bannerInstructions = step.bannerInstructions!.reversed.toList();
    final primary = step.bannerInstructions!.first.primary!;
    primary.components = primary.components!.reversed.toList();
    final banners = stepJson(route)['bannerInstructions'] as List;
    expect((banners.first as Map)['bannerToken'], 'B');
    final output = (banners.first as Map)['primary'] as Map;
    expect(output['primaryToken'], 'B');
    final components = output['components'] as List;
    expect((components.first as Map)['text'], 'B2');
    expect((components.first as Map)['label'], 'B2');
    expect((components.first as Map)['componentToken'], 'B2');
    expect(
        (components.first as Map)['imageURL'], 'https://example.test/B2.png');
    expect((components.last as Map)['componentToken'], 'B1');
  });

  test('intersections lanes and voice instructions keep their own metadata',
      () {
    final route = DirectionsRoute.fromJson(fixture());
    final step = route.legs.single.steps!.single;
    step.intersections = step.intersections!.reversed.toList();
    step.intersections!.first.lanes =
        step.intersections!.first.lanes!.reversed.toList();
    step.voiceInstructions = step.voiceInstructions!.reversed.toList();
    step.maneuver!.voiceInstructions =
        step.maneuver!.voiceInstructions!.reversed.toList();
    final output = stepJson(route);
    final intersection = (output['intersections'] as List).first as Map;
    expect(intersection['intersectionToken'], 'B');
    expect(((intersection['lanes'] as List).first as Map)['laneToken'], 'B2');
    expect(((output['voiceInstructions'] as List).first as Map)['voiceToken'],
        'B');
    expect(
        (((output['maneuver'] as Map)['voice_instruction'] as List).first
            as Map)['voiceToken'],
        'B');
  });

  test('replacement objects never inherit removed guidance metadata', () {
    final route = DirectionsRoute.fromJson(fixture());
    final step = route.legs.single.steps!.single;
    step.bannerInstructions = [
      BannerInstructions(primary: Primary(components: [Component(text: 'New')]))
    ];
    step.intersections = [
      Intersection(lanes: [
        Lane(indications: ['right'])
      ])
    ];
    step.maneuver = Maneuver(instruction: 'New');
    step.voiceInstructions = [VoiceInstruction(instruction: 'New')];
    step.distance = Distance(value: 200);
    final output = stepJson(route);
    final banner = (output['bannerInstructions'] as List).single as Map;
    expect(banner.containsKey('bannerToken'), isFalse);
    final primary = banner['primary'] as Map;
    expect(primary.containsKey('primaryToken'), isFalse);
    expect(((primary['components'] as List).single as Map)['componentToken'],
        isNull);
    expect((output['maneuver'] as Map).containsKey('exit'), isFalse);
    expect((output['distance'] as Map).containsKey('distanceToken'), isFalse);
    expect(((output['voiceInstructions'] as List).single as Map)['voiceToken'],
        isNull);
    final intersection = (output['intersections'] as List).single as Map;
    expect(intersection.containsKey('intersectionToken'), isFalse);
    expect(
        ((intersection['lanes'] as List).single as Map)['laneToken'], isNull);
  });

  test('ref and reference aliases support reads edits and explicit clearing',
      () {
    for (final key in ['ref', 'reference']) {
      final step = RouteStep.fromJson({key: 'I 66'});
      expect(step.reference, 'I 66');
      step.reference = 'US 50';
      expect(step.toJson()['ref'], 'US 50');
      expect(step.toJson()['reference'], 'US 50');
      step.reference = null;
      expect(RouteStep.fromJson(step.toJson()).reference, isNull);
      expect(step.toJson()['ref'], isNull);
    }
    expect(RouteStep.fromJson({'ref': 'old', 'reference': null}).reference,
        isNull);
  });

  test('sign labels image aliases and abbreviation aliases can be cleared', () {
    final component = Component.fromJson({
      'label': 'A1',
      'image_url': 'https://example.test/old.png',
      'abbreviation_priority': 2,
    });
    component.label = null;
    component.imageUrl = null;
    component.abbreviationPriority = null;
    final output = component.toJson();
    final restored = Component.fromJson(output);
    expect(restored.label, isNull);
    expect(restored.imageUrl, isNull);
    expect(restored.abbreviationPriority, isNull);
    expect(output['image_url'], isNull);
    expect(output['abbreviation_priority'], isNull);
  });

  test('clearing a maneuver modifier does not resurrect its native value', () {
    final route = DirectionsRoute.fromJson(fixture());
    route.legs.single.steps!.single.maneuver!.modifier = null;
    expect((stepJson(route)['maneuver'] as Map)['modifier'], isNull);
  });

  test('nested maps decoded by StandardMessageCodec retain modeled fields', () {
    const codec = StandardMessageCodec();
    final input = fixture();
    final wire = codec.decodeMessage(codec.encodeMessage(input)) as Map;
    final route = DirectionsRoute.fromJson(wire.cast<String, dynamic>());
    final step = route.legs.single.steps!.single;
    expect(step.reference, 'I 66');
    expect(
        step.bannerInstructions!.first.primary!.components!.first.label, 'A1');
    expect(step.intersections!.first.bearings, [0.5, 90.25]);
    expect((stepJson(route)['maneuver'] as Map)['exit'], 7);
  });

  test(
      'legacy none means fast while missing standalone options retain the default',
      () {
    expect(SupportedOption.fromValue('none'), SupportedOption.fast);
    expect(SupportedOption.fromValue(null), SupportedOption.flexible);
  });
}
