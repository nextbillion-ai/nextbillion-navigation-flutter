import 'package:flutter/material.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

import '../offline_diagnostics.dart';
import '../truck_route_tolls.dart';

String distance(num? meters, SupportedUnits unit) {
  if (meters == null) return '—';
  if (unit == SupportedUnits.imperial) {
    return '${(meters / 1609.344).toStringAsFixed(1)} mi';
  }
  return meters < 1000
      ? '${meters.round()} m'
      : '${(meters / 1000).toStringAsFixed(1)} km';
}

String duration(num? seconds) {
  if (seconds == null) return '—';
  final minutes = (seconds / 60).ceil();
  return minutes < 60
      ? '$minutes min'
      : '${minutes ~/ 60} h ${minutes % 60} min';
}

class TollSummary extends StatelessWidget {
  const TollSummary({super.key, required this.toll, required this.unit});
  final RouteToll toll;
  final SupportedUnits unit;

  @override
  Widget build(BuildContext context) {
    final locations = toll.tollInfo;
    final items = [
      if (formatTollCost(toll.tollCost) case final amount?) amount,
      if (toll.tollDistance case final meters?) distance(meters, unit),
      if (locations != null)
        '${locations.length} ${locations.length == 1 ? "location" : "locations"}',
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    final hasLocations = locations != null && locations.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: !hasLocations
              ? null
              : () => showModalBottomSheet<void>(
                    context: context,
                    showDragHandle: true,
                    builder: (context) => SafeArea(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: locations.length + 1,
                        itemBuilder: (context, i) => i == 0
                            ? ListTile(
                                title: Text('Toll locations',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium))
                            : TollLocationTile(place: locations[i - 1]),
                      ),
                    ),
                  ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(children: [
              Icon(Icons.toll,
                  size: 18, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(
                  child: Text('Tolls · ${items.join(" · ")}',
                      style: Theme.of(context).textTheme.bodySmall)),
              if (hasLocations) const Icon(Icons.chevron_right, size: 18),
            ]),
          ),
        ),
      ),
    );
  }
}

class RouteDetails extends StatelessWidget {
  const RouteDetails(
      {super.key,
      required this.route,
      required this.index,
      required this.params});
  final DirectionsRoute route;
  final int index;
  final RouteRequestParams params;

  @override
  Widget build(BuildContext context) {
    final unit = params.unit!;
    final fields = {...?params.roadInfo};
    return Scaffold(
        appBar: AppBar(title: const Text('Route details')),
        body: SafeArea(
            child: ListView(children: [
          ListTile(
              title: Text(
                  '${duration(route.duration)} · ${distance(route.distance, unit)}'),
              subtitle:
                  Text('${route.legs.length} legs · ${params.mode!.name}')),
          for (final warning
              in route.restrictionViolations ?? <RouteRestrictionViolation>[])
            ListTile(
                leading: const Icon(Icons.warning_amber),
                title: Text(warning.type ?? 'Incomplete restriction data'),
                subtitle: Text([
                  ...?warning.names,
                  if (warning.limit != null) 'Limit ${warning.limit}',
                  if (warning.vehicleValue != null)
                    'Vehicle ${warning.vehicleValue}'
                ].join(' · '))),
          if (fields.any((v) => v != SupportedRoadInfo.maxSpeed))
            RouteRoadInfo(route: route, number: index + 1, fields: fields),
          if (route.roadInfo != null)
            ExpansionTile(
                title: const Text('Road information'),
                children: [SelectableText(offlineDebugJson(route.roadInfo))]),
          for (final (i, leg) in route.legs.indexed)
            ExpansionTile(
                initiallyExpanded: i == 0,
                title: Text('Leg ${i + 1} · ${leg.summary ?? "Directions"}'),
                children: [
                  for (final step in leg.steps ?? <RouteStep>[])
                    ListTile(
                        title: Text(step.maneuver?.instruction ??
                            step.name ??
                            'Continue'),
                        trailing: Text(distance(step.distance?.value, unit)))
                ]),
        ])));
  }
}
