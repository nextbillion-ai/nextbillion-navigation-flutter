part of '../nb_navigation_flutter.dart';

class BannerInstructions {
  Map<String, dynamic>? _nativeJson;
  double? distanceAlongGeometry;
  Primary? primary;
  Primary? secondary;
  Primary? sub;

  BannerInstructions({
    this.distanceAlongGeometry,
    this.primary,
    this.sub,
    this.secondary,
  });

  factory BannerInstructions.fromJson(Map<String, dynamic> map) {
    return BannerInstructions(
      distanceAlongGeometry: (map['distanceAlongGeometry'] as num?)?.toDouble(),
      primary: map['primary'] is Map
          ? Primary.fromJson((map['primary'] as Map).cast<String, dynamic>())
          : null,
      sub: map['sub'] is Map
          ? Primary.fromJson((map['sub'] as Map).cast<String, dynamic>())
          : null,
      secondary: map['secondary'] is Map
          ? Primary.fromJson((map['secondary'] as Map).cast<String, dynamic>())
          : null,
    ).._nativeJson = _copyRouteMetadata(map, ['primary', 'sub', 'secondary']);
  }

  Map<String, dynamic> toJson() {
    return _mergeRouteJson(_nativeJson, {
      'distanceAlongGeometry': distanceAlongGeometry,
      'primary': primary?.toJson(),
      'sub': sub?.toJson(),
      'secondary': secondary?.toJson(),
    });
  }
}

class Primary {
  Map<String, dynamic>? _nativeJson;
  List<Component>? components;
  num? degrees;
  String? instruction;
  String? modifier;
  String? text;
  String? type;
  String? drivingSide;

  Primary({
    this.components,
    this.degrees,
    this.instruction,
    this.modifier,
    this.text,
    this.type,
    this.drivingSide,
  });

  factory Primary.fromJson(Map<String, dynamic> map) {
    return Primary(
      components: (map['components'] as List<dynamic>?)
              ?.map(
                  (x) => Component.fromJson((x as Map).cast<String, dynamic>()))
              .toList() ??
          [],
      degrees: map['degrees'] as num?,
      instruction: map['instruction'] as String? ?? "",
      modifier: map['modifier'] as String?,
      text: map['text'] as String? ?? "",
      type: map['type'] as String? ?? "",
      drivingSide: map['driving_side'] as String?,
    ).._nativeJson = _copyRouteMetadata(map, ['components']);
  }

  Map<String, dynamic> toJson() {
    return _mergeRouteJson(_nativeJson, {
      'components': components?.map((x) => x.toJson()).toList() ?? [],
      'degrees': degrees,
      'instruction': instruction,
      'modifier': modifier,
      'text': text,
      'type': type,
      'driving_side': drivingSide,
    });
  }
}

class Component {
  Map<String, dynamic>? _nativeJson;
  String? countryCode;
  String? text;
  String? type;
  String? subType;
  String? abbreviation;
  num? abbreviationPriority;
  String? imageBaseUrl;
  String? imageUrl;
  List<String>? directions;
  bool? active;
  String? reference;
  String? label;

  Component({
    this.countryCode,
    this.text,
    this.type,
    this.subType,
    this.abbreviation,
    this.abbreviationPriority,
    this.imageBaseUrl,
    this.imageUrl,
    this.directions,
    this.active,
    this.reference,
    this.label,
  });

  factory Component.fromJson(Map<String, dynamic> map) {
    return Component(
      countryCode: map['countryCode'] as String? ?? "",
      text: map['text'] as String? ?? "",
      type: map['type'] as String? ?? "",
      subType: map['subType'] as String? ?? "",
      abbreviation: map['abbr'] as String? ?? "",
      abbreviationPriority: (map.containsKey('abbr_priority')
          ? map['abbr_priority']
          : map['abbreviation_priority']) as num?,
      imageBaseUrl: map['imageBaseURL'] as String?,
      imageUrl: (map.containsKey('imageURL')
          ? map['imageURL']
          : map['image_url']) as String?,
      directions: (map['directions'] as List?)?.whereType<String>().toList(),
      active: map['active'] as bool?,
      reference: map['reference'] as String?,
      label: map['label'] as String?,
    ).._nativeJson = _copyRouteJson(map);
  }

  Map<String, dynamic> toJson() {
    return _mergeRouteJson(_nativeJson, {
      'countryCode': countryCode,
      'text': text,
      'type': type,
      'subType': subType,
      'abbr': abbreviation,
      'abbr_priority': abbreviationPriority,
      'abbreviation_priority': abbreviationPriority,
      'imageBaseURL': imageBaseUrl,
      'imageURL': imageUrl,
      'image_url': imageUrl,
      'directions': directions,
      'reference': reference,
      'active': active,
      'label': label,
    });
  }
}
