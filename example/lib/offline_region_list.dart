import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:nb_navigation_flutter/nb_navigation_flutter.dart';

/// A lazy catalog list. Only leaves correspond to downloadable region IDs.
class OfflineRegionList extends StatefulWidget {
  const OfflineRegionList({
    super.key,
    required this.regions,
    required this.query,
    required this.regionBuilder,
    this.headerBuilder,
    this.padding,
  });

  final Map<int, OfflineNavigationRegion> regions;
  final String query;
  final Widget Function(OfflineNavigationRegion) regionBuilder;
  final WidgetBuilder? headerBuilder;
  final EdgeInsets? padding;

  @override
  State<OfflineRegionList> createState() => _OfflineRegionListState();
}

class _RegionGroup {
  _RegionGroup(this.name, {this.expanded = false});

  final String name;
  final groups = SplayTreeMap<String, _RegionGroup>();
  final leaves = <OfflineNavigationRegion>[];
  int count = 0;
  bool expanded;

  static _RegionGroup build(
      Iterable<OfflineNavigationRegion> regions, String query) {
    final root = _RegionGroup('');
    for (final region in regions) {
      final levels = [
        region.country,
        region.adminL1,
        region.adminL2,
        region.adminL3
      ];
      if (query.isNotEmpty &&
          ![...levels, region.name, region.catalogName, region.regionId]
              .whereType<Object>()
              .join(' ')
              .toLowerCase()
              .contains(query)) {
        continue;
      }

      // The published level is the leaf itself. Legacy and map-only rows
      // may omit it but repeat the display name in the last populated field.
      final level = region.adminLevel ?? -1;
      final hasLevel = level >= 0 && level < levels.length;
      final parents = (hasLevel ? levels.take(level) : levels)
          .whereType<String>()
          .map((name) => name.trim())
          .where((name) => name.isNotEmpty)
          .toList();
      if (!hasLevel &&
          parents.isNotEmpty &&
          parents.last.toLowerCase() == region.name.trim().toLowerCase()) {
        parents.removeLast();
      }

      var group = root;
      group.count++;
      for (final name in parents) {
        group = group.groups.putIfAbsent(
            name.toLowerCase(),
            () => _RegionGroup(name,
                expanded: query.isNotEmpty ||
                    regions.length == 1 ||
                    name == region.country?.trim()));
        group.count++;
      }
      group.leaves.add(region);
    }
    root._sortLeaves();
    return root;
  }

  void _sortLeaves() {
    leaves.sort((a, b) {
      final order = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return order != 0 ? order : a.regionId.compareTo(b.regionId);
    });
    for (final group in groups.values) {
      group._sortLeaves();
    }
  }
}

class _OfflineRegionListState extends State<OfflineRegionList> {
  late _RegionGroup _catalog;
  late _RegionGroup _visible;
  final _rows = <WidgetBuilder>[];

  @override
  void initState() {
    super.initState();
    _updateCatalog();
  }

  @override
  void didUpdateWidget(OfflineRegionList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.regions != widget.regions) {
      _updateCatalog();
    } else if (oldWidget.query != widget.query) {
      _filter();
    }
  }

  void _updateCatalog() {
    _catalog = _RegionGroup.build(widget.regions.values, '');
    _filter();
  }

  void _filter() {
    final query = widget.query.trim().toLowerCase();
    // Searching opens matching paths without changing the user's selection.
    _visible = query.isEmpty
        ? _catalog
        : _RegionGroup.build(widget.regions.values, query);
    _updateRows();
  }

  void _updateRows() {
    _rows.clear();
    _addRows(_visible, 0);
  }

  void _addRows(_RegionGroup parent, int depth) {
    final inset = EdgeInsetsDirectional.only(start: depth * 12.0);
    for (final group in parent.groups.values) {
      _rows.add((context) => Padding(
            padding: inset,
            child: Semantics(
              expanded: group.expanded,
              child: ListTile(
                leading: Icon(
                    group.expanded ? Icons.expand_more : Icons.chevron_right),
                title: Text(group.name,
                    style: Theme.of(context).textTheme.titleMedium),
                trailing: Text('${group.count}'),
                onTap: () => setState(() {
                  group.expanded = !group.expanded;
                  _updateRows();
                }),
              ),
            ),
          ));
      if (group.expanded) _addRows(group, depth + 1);
    }
    for (final region in parent.leaves) {
      _rows.add((context) => Padding(
            key: ValueKey(region.regionId),
            padding: inset,
            child: widget.regionBuilder(region),
          ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final offset = widget.headerBuilder == null ? 0 : 1;
    final noResults = _rows.isEmpty && widget.regions.isNotEmpty;
    return ListView.builder(
      padding: widget.padding,
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: offset + (noResults ? 1 : _rows.length),
      itemBuilder: (context, index) {
        if (index < offset) return widget.headerBuilder!(context);
        if (noResults) {
          return const ListTile(title: Text('No matching regions'));
        }
        return _rows[index - offset](context);
      },
    );
  }
}
