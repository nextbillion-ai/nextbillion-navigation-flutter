import 'dart:convert';

import 'package:flutter/material.dart';

import 'offline_diagnostics.dart';
import 'offline_test_store.dart';

class OfflineSourceDialog extends StatefulWidget {
  const OfflineSourceDialog(
      {super.key, required this.initial, required this.store});
  final Map<String, dynamic> initial;
  final OfflineTestStore? store;
  @override
  State<OfflineSourceDialog> createState() => _OfflineSourceDialogState();
}

class _OfflineSourceDialogState extends State<OfflineSourceDialog> {
  late final _controller = TextEditingController(
      text: const JsonEncoder.withIndent('  ').convert(widget.initial));
  String? _error;
  bool _saving = false;

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final json =
          Map<String, dynamic>.from(jsonDecode(_controller.text) as Map);
      final source = OfflineTestStore.configurationFromJson(json);
      final data = {'kind': json['kind'] ?? 'default', ...?source?.toMap()};
      for (final url
          in [source?.latestUrl, source?.dataRootUrl].whereType<String>()) {
        final uri = Uri.parse(url);
        if (uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment) {
          throw const FormatException(
              'Enter a data URL without credentials, query or fragment.');
        }
      }
      await widget.store?.write('data-source', data);
      if (mounted) Navigator.pop(context, data);
    } catch (error) {
      if (mounted) setState(() => _error = redactOfflineText(error.toString()));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_saving,
        child: AlertDialog(
          title: const Text('Offline Data Source'),
          content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text(
                'Default: {"kind":"default"}\nLatest: {"kind":"latest","latestUrl":"https://host/latest.json"}\nFixed: {"kind":"fixed","dataRootUrl":"https://host/data/","ambientVersion":"version"}\nUse a valid source supplied by your data provider. All offline example screens use this setting after reinitialization.'),
            TextField(
                controller: _controller,
                enabled: !_saving,
                minLines: 5,
                maxLines: 12,
                decoration: InputDecoration(
                    labelText: 'Source JSON', errorText: _error)),
          ])),
          actions: [
            TextButton(
                onPressed: _saving ? null : () => Navigator.pop(context),
                child: const Text('Back')),
            FilledButton(
                onPressed: _saving ? null : _save, child: const Text('Save')),
          ],
        ),
      );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
