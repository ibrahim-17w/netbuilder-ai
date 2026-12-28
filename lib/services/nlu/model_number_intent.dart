// Identical disambiguation at the slot and hardware readers. No numeric
// threshold is a substitute for explicit count or model syntax.
final _quantityLead = RegExp(
  r'\b(?:exactly|at\s+least|at\s+most|more\s+than|fewer\s+than|minimum\s+of|maximum\s+of|a\s+total\s+of|total\s+of|quantity\s+of)\s*$',
  caseSensitive: false,
);
final _inventoryLabel = RegExp(
  r'\b(?:routers|switches|firewalls|phones|controllers)\s*[:=]\s*$',
  caseSensitive: false,
);
final _nextNoun = RegExp(
  r'^\s+(?:(?:core|edge|access|managed|wan|branch|ip|wireless)\s+)*(router|switch|pc|computer|workstation|desktop|laptop|server|printer|firewall|phone|controller|device)(?:es|s)?\b',
  caseSensitive: false,
);
final _multiplier = RegExp(r'^\s*[x×]\s+', caseSensitive: false);

bool numericModelIsExplicitQuantity(String before, String after, String kind) {
  if (_inventoryLabel.hasMatch(before)) return true;
  final marker = _multiplier.firstMatch(after);
  final word = _nextNoun
      .firstMatch(marker == null ? after : after.substring(marker.end - 1))?[1]
      ?.toLowerCase();
  if (word == null) return false;
  final nounKind = switch (word) {
    'computer' || 'workstation' || 'desktop' => 'pc',
    'controller' => 'wlc',
    _ => word,
  };
  return marker != null || _quantityLead.hasMatch(before) || nounKind != kind;
}

bool explicitInventoryLabelBeforeNumber(String before) =>
    _inventoryLabel.hasMatch(before);
