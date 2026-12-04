part of '../nb_navigation_flutter.dart';

class Maneuver {
  Map<String, dynamic>? _nativeJson;
  num? bearingAfter;
  num? bearingBefore;
  num? bearing;
  Coordinate? coordinate;
  String? instruction;
  String? modifier;
  String? type;
  bool? muted;
  List<VoiceInstruction>? voiceInstructions;

  Maneuver({
    this.bearingAfter,
    this.bearingBefore,
    this.coordinate,
    this.instruction,
    this.modifier,
    this.type,
    this.voiceInstructions,
    this.bearing,
    this.muted,
  });

  factory Maneuver.fromJson(Map<String, dynamic> map) {
    return Maneuver(
      bearingAfter: (map['bearing_after'] as num?)?.toDouble(),
      bearingBefore: (map['bearing_before'] as num?)?.toDouble(),
      bearing: (map['bearing'] as num?)?.toDouble(),
      coordinate: map['coordinate'] is Map
          ? Coordinate.fromJson(
              (map['coordinate'] as Map).cast<String, dynamic>())
          : null,
      instruction: map['instruction'] as String?,
      modifier: map['modifier'] as String?,
      type: map['maneuver_type'] as String?,
      muted: map['muted'] as bool?,
      voiceInstructions: (map['voice_instruction'] is List)
          ? (map['voice_instruction'] as List)
              .map((vi) => VoiceInstruction.fromJson(
                  (vi as Map).cast<String, dynamic>()))
              .toList()
          : [],
    ).._nativeJson =
        _copyRouteMetadata(map, ['coordinate', 'voice_instruction']);
  }

  Map<String, dynamic> toJson() {
    return _mergeRouteJson(_nativeJson, {
      'bearing_after': bearingAfter,
      'bearing_before': bearingBefore,
      'coordinate': coordinate?.toJson(),
      'instruction': instruction,
      'maneuver_type': type,
      'bearing': bearing,
      'muted': muted,
      'voice_instruction': voiceInstructions?.map((vi) => vi.toJson()).toList(),
      'modifier': modifier,
    });
  }
}

class Coordinate {
  Map<String, dynamic>? _nativeJson;
  double latitude;
  double longitude;

  Coordinate({required this.latitude, required this.longitude});

  factory Coordinate.fromJson(Map<String, dynamic> map) {
    final latitude = num.tryParse(map['latitude'].toString())?.toDouble();
    final longitude = num.tryParse(map['longitude'].toString())?.toDouble();
    if (latitude == null || longitude == null) {
      throw ArgumentError('Invalid latitude or longitude value');
    }
    return Coordinate(
      latitude: latitude,
      longitude: longitude,
    ).._nativeJson = _copyRouteJson(map);
  }

  Map<String, dynamic> toJson() {
    return _mergeRouteJson(
        _nativeJson, {'latitude': latitude, 'longitude': longitude});
  }
}

class VoiceInstruction {
  Map<String, dynamic>? _nativeJson;
  String? instruction;
  String? ssmlAnnouncement;
  double? distanceAlongGeometry;
  String? unit;

  VoiceInstruction({
    this.instruction,
    this.ssmlAnnouncement,
    this.distanceAlongGeometry,
    this.unit,
  });

  factory VoiceInstruction.fromJson(Map<String, dynamic> map) {
    return VoiceInstruction(
      instruction: map['instruction'] as String?,
      ssmlAnnouncement: map['ssmlAnnouncement'] as String?,
      distanceAlongGeometry:
          (map['distance_along_geometry'] as num?)?.toDouble(),
      unit: map['unit'] as String?,
    ).._nativeJson = _copyRouteJson(map);
  }

  Map<String, dynamic> toJson() {
    return _mergeRouteJson(_nativeJson, {
      'instruction': instruction,
      'ssmlAnnouncement': ssmlAnnouncement,
      'distance_along_geometry': distanceAlongGeometry,
      'unit': unit,
    });
  }
}
