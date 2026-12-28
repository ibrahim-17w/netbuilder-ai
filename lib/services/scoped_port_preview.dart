import '../models/network_intent.dart';

/// A plan-only description edit. Scope is an explicit site or exact access
/// VLAN; membership is never inferred from a device name or trunk.
class ScopedPortPreview {
  final NetworkIntent source;
  final List<int> rows;
  final String description;
  ScopedPortPreview._(this.source, this.rows, this.description);
  static ScopedPortPreview preview(
    NetworkIntent plan, {
    String? site,
    int? vlan,
    required String description,
  }) {
    final text = description.trim();
    if ((site == null) == (vlan == null) ||
        text.isEmpty ||
        text.length > 64 ||
        RegExp(r'[\x00-\x1f\x7f]').hasMatch(description)) {
      throw ArgumentError(
        'Choose one scope and a single-line description (1–64 characters).',
      );
    }
    final members = {
      for (final n in plan.nodes)
        if (n.siteId == site) n.name,
    };
    final rows = <int>[];
    for (final (i, p) in plan.interfaces.indexed) {
      if (p.mode == 'access' &&
          (site == null ? p.accessVlan == vlan : members.contains(p.device)) &&
          p.description != text) {
        rows.add(i);
      }
    }
    return ScopedPortPreview._(plan, List.unmodifiable(rows), text);
  }

  NetworkIntent apply() {
    final changed = rows.toSet();
    return source.copyWith(
      interfaces: [
        for (final (i, p) in source.interfaces.indexed)
          if (changed.contains(i)) p.copyWith(description: description) else p,
      ],
    );
  }
}
