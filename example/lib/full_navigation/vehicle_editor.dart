import 'package:flutter/material.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

import 'settings.dart';

class VehicleEditor extends StatefulWidget {
  const VehicleEditor(
      {super.key,
      required this.defaults,
      this.profile,
      this.editDefaults = false});
  final TruckOptions defaults;
  final TruckProfile? profile;
  final bool editDefaults;

  @override
  State<VehicleEditor> createState() => _VehicleEditorState();
}

class _VehicleEditorState extends State<VehicleEditor> {
  final form = GlobalKey<FormState>();
  late final truck =
      TruckOptions((widget.profile?.routing ?? widget.defaults).toJson());
  late bool useOverrides =
      widget.editDefaults || widget.profile?.routing != null;
  late String name = widget.profile?.name ?? '';
  late final dimensions = <int?>[
    for (int i = 0; i < 3; i++) widget.profile?.size?[i]
  ];
  late int? weight = widget.profile?.weight;
  String? error;

  Widget _integer(String label, int? value, int min, int max,
          ValueChanged<int?> update) =>
      TextFormField(
          initialValue: value?.toString(),
          keyboardType: TextInputType.number,
          decoration:
              InputDecoration(labelText: label, hintText: '$min – $max'),
          validator: (s) {
            if (s == null || s.isEmpty) return null;
            final n = int.tryParse(s);
            return n == null || n < min || n > max ? 'Enter $min – $max' : null;
          },
          onSaved: (s) => update(int.tryParse(s ?? '')));

  Widget _choices<T extends Enum>(List<T> values, Set<T> selected) =>
      Wrap(spacing: 6, children: [
        for (final v in values)
          FilterChip(
              label: Text(v.description.replaceAll('_', ' ')),
              selected: selected.contains(v),
              onSelected: (yes) => setState(() {
                    if (yes) {
                      selected.add(v);
                    } else {
                      selected.remove(v);
                    }
                  }))
      ]);

  void _save() {
    if (!form.currentState!.validate()) return;
    form.currentState!.save();
    final size = dimensions.whereType<int>().toList();
    if (size.isNotEmpty && size.length != 3) {
      setState(
          () => error = 'Enter all three dimensions or leave them all blank.');
      return;
    }
    if (widget.editDefaults) {
      Navigator.pop(context, truck);
    } else {
      Navigator.pop(
          context,
          TruckProfile(name,
              size: size.isEmpty ? null : size,
              weight: weight,
              routing: useOverrides ? truck : null));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          title: Text(
              widget.editDefaults ? 'Default truck routing' : 'Truck profile'),
          actions: [TextButton(onPressed: _save, child: const Text('Save'))]),
      body: SafeArea(
          child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                  key: form,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!widget.editDefaults) ...[
                          TextFormField(
                              initialValue: name,
                              decoration: const InputDecoration(
                                  labelText: 'Vehicle name'),
                              validator: (v) => (v ?? '').trim().isEmpty
                                  ? 'Enter a name'
                                  : null,
                              onSaved: (v) => name = v!.trim()),
                          for (final (i, label)
                              in ['Height', 'Width', 'Length'].indexed)
                            _integer(
                                '$label (cm)',
                                dimensions[i],
                                1,
                                i == 0 ? 1000 : 5000,
                                (value) => dimensions[i] = value),
                          if (error != null)
                            Text(error!,
                                style: TextStyle(
                                    color:
                                        Theme.of(context).colorScheme.error)),
                          _integer('Weight (kg)', weight, 1, 100000,
                              (v) => weight = v),
                          SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title:
                                  const Text('Override default truck routing'),
                              value: useOverrides,
                              onChanged: (v) =>
                                  setState(() => useOverrides = v)),
                        ],
                        if (useOverrides) ...[
                          _integer('Axle count', truck.axleCount, 2, 20,
                              (v) => truck.axleCount = v),
                          TextFormField(
                              initialValue: truck.axleLoad?.toString(),
                              decoration: const InputDecoration(
                                  labelText: 'Load per axle (tonnes)'),
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              validator: (v) {
                                if (v == null || v.isEmpty) return null;
                                final n = num.tryParse(v);
                                return n != null && n.isFinite && n > 0
                                    ? null
                                    : 'Enter a positive load';
                              },
                              onSaved: (v) =>
                                  truck.axleLoad = num.tryParse(v ?? '')),
                          SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Prefer truck routes'),
                              value: truck.prefer,
                              onChanged: (v) =>
                                  setState(() => truck.prefer = v)),
                          if (truck.prefer)
                            _choices(SupportedTruckType.values, truck.types),
                          const SizedBox(height: 16),
                          Text('Hazardous materials',
                              style: Theme.of(context).textTheme.titleMedium),
                          _choices(SupportedHazmatType.values, truck.cargo),
                        ],
                      ])))));
}
