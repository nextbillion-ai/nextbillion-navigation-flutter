part of '../nb_navigation_flutter.dart';

class Intersection {
  Map<String, dynamic>? _nativeJson;
  List<num>? bearings;
  List<String>? classes;
  List<dynamic>? entry;
  int? inCount;
  List<Lane>? lanes;
  int? outCount;
  Coordinate? location;

  Intersection({
    this.bearings,
    this.classes,
    this.entry,
    this.inCount,
    this.lanes,
    this.outCount,
    this.location,
  });

  factory Intersection.fromJson(Map<String, dynamic> map) {
    final rawBearings = map['bearings'] as List? ?? [];
    final valid = [
      for (var i = 0; i < rawBearings.length; i++)
        if (rawBearings[i] is num && (rawBearings[i] as num).isFinite) i
    ];
    final rawEntry = map['entry'] as List?;
    int index(dynamic value) =>
        value is int && valid.contains(value) ? valid.indexOf(value) : -1;
    return Intersection(
      bearings: [for (final i in valid) rawBearings[i] as num],
      classes: (map['classes'] as List?)?.whereType<String>().toList() ?? [],
      // Keep partial entry arrays partial. Missing directions are unknown.
      entry: rawEntry == null
          ? []
          : [
              for (final i in valid)
                if (i < rawEntry.length) rawEntry[i]
            ],
      inCount: index(map['intersection_in'] ?? map['in']),
      lanes: (map['lanes'] as List?)
          ?.whereType<Map>()
          .map((lane) => Lane.fromJson(lane.cast<String, dynamic>()))
          .toList(),
      outCount: index(map['intersection_out'] ?? map['out']),
      location: map['location'] != null
          ? Coordinate.fromJson(
              (map['location'] as Map).cast<String, dynamic>())
          : null,
    ).._nativeJson = _copyRouteMetadata(map, ['lanes', 'location']);
  }

  Map<String, dynamic> toJson() {
    return _mergeRouteJson(_nativeJson, {
      'bearings': bearings,
      'classes': classes,
      'entry': entry,
      'intersection_in': _validIndex(inCount),
      'lanes': lanes?.map((lane) => lane.toJson()).toList(),
      'intersection_out': _validIndex(outCount),
      'location': location?.toJson(),
    });
  }

  int _validIndex(int? index) =>
      index != null && index >= 0 && index < (bearings?.length ?? 0)
          ? index
          : -1;
}

class Lane {
  Map<String, dynamic>? _nativeJson;
  List<String>? indications;
  bool? valid;
  bool? active;
  String? validIndication;

  Lane({
    this.indications,
    this.valid,
    this.active,
    this.validIndication,
  });

  factory Lane.fromJson(Map<String, dynamic> map) {
    return Lane(
      indications: (map['indications'] as List?)
          ?.whereType<String>()
          .toList(), // Ensures only Strings are included
      valid: map['valid'] as bool?,
      active: map['active'] as bool?,
      validIndication: map['valid_indication'] as String?,
    ).._nativeJson = _copyRouteJson(map);
  }

  Map<String, dynamic> toJson() {
    return _mergeRouteJson(_nativeJson, {
      'indications': indications,
      'valid': valid,
      'active': active,
      'valid_indication': validIndication,
    });
  }
}
