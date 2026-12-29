import 'linked_trunk_evidence.dart';
import 'paired_route_evidence.dart';

/// Correlate evidence before single-command parsers flatten device boundaries.
abstract final class CrossDeviceEvidence {
  static ({String command, String text})? review(
    String raw, {
    required bool arabic,
  }) {
    if (!raw.contains('\n')) return null;
    final trunk = LinkedTrunkEvidence.reply(raw, arabic: arabic);
    final route = PairedRouteEvidence.reply(raw, arabic: arabic);
    if (trunk == null && route == null) return null;
    return (
      command: [
        if (trunk != null) 'show interfaces trunk',
        if (route != null) 'ip route get',
      ].join(' + '),
      text: [?trunk, ?route].join('\n\n'),
    );
  }
}
