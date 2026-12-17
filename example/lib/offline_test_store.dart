import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

/// Example-only, app-private storage. Cached routes never include request keys.
class OfflineTestStore {
  static const channel = MethodChannel('example/offline_regression');
  static const _names = {
    'route-cache',
    'data-source',
    'route-report',
    'navigation-settings',
    'maps-country'
  };

  Future<File> _file(String name) async {
    if (!_names.contains(name)) throw ArgumentError.value(name, 'name');
    final path = await channel.invokeMethod<String>('documents');
    if (path == null) throw StateError('App storage is unavailable');
    return File('$path/offline-$name.json');
  }

  Future<Map<String, dynamic>?> read(String name) async {
    final file = await _file(name);
    if (!await file.exists()) return null;
    return Map<String, dynamic>.from(
        jsonDecode(await file.readAsString()) as Map);
  }

  Future<String> write(String name, Map<String, dynamic> value) async {
    final file = await _file(name);
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(value), flush: true);
    await temp.rename(file.path);
    return file.path;
  }

  Future<void> remove(String name) async {
    final file = await _file(name);
    if (await file.exists()) await file.delete();
  }

  Future<OfflineDataConfiguration?> dataConfiguration() async =>
      configurationFromJson(await read('data-source') ?? {});

  static OfflineDataConfiguration? configurationFromJson(
      Map<String, dynamic> json) {
    switch (json['kind'] ?? 'default') {
      case 'default':
        return null;
      case 'latest':
        return OfflineDataConfiguration.latest(json['latestUrl'] as String);
      case 'fixed':
        return OfflineDataConfiguration.fixed(
            dataRootUrl: json['dataRootUrl'] as String,
            ambientVersion: json['ambientVersion'] as String);
      default:
        throw const FormatException('Unknown offline data source');
    }
  }

  /// Remove credentials recursively before persisting launchable route JSON.
  /// Diagnostic redaction must not replace non-secret route values.
  static Object? withoutCredentials(Object? value) {
    if (value is Map) {
      return <String, dynamic>{
        for (final entry in value.entries)
          if (!RegExp(r'^(key|token|api[_-]?key|access[_-]?(key|token))$',
                  caseSensitive: false)
              .hasMatch(entry.key.toString()))
            entry.key.toString(): withoutCredentials(entry.value),
      };
    }
    if (value is List) return value.map(withoutCredentials).toList();
    if (value is String) {
      final uri = Uri.tryParse(value);
      if (uri != null && ['http', 'https'].contains(uri.scheme)) {
        final queries = Map<String, List<String>>.from(uri.queryParametersAll)
          ..removeWhere((key, _) => RegExp(
                  r'^(key|token|api[_-]?key|access[_-]?(key|token))$',
                  caseSensitive: false)
              .hasMatch(key));
        return uri
            .replace(
                userInfo: '',
                queryParameters: queries.isEmpty ? null : queries,
                query: queries.isEmpty ? '' : null)
            .toString();
      }
    }
    return value;
  }
}
