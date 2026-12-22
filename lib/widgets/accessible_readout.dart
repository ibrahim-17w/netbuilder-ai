import 'package:flutter/material.dart';

/// One equivalent spoken label for a read-only visual cluster. Keep actual
/// buttons, fields and selectable text outside this wrapper so their native
/// actions and keyboard semantics remain intact.
class AccessibleReadout extends StatelessWidget {
  const AccessibleReadout({
    super.key,
    required this.label,
    required this.child,
    this.heading = false,
    this.live = false,
  });

  final String label;
  final Widget child;
  final bool heading;
  final bool live;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    header: heading,
    liveRegion: live,
    label: label,
    excludeSemantics: true,
    child: child,
  );
}
