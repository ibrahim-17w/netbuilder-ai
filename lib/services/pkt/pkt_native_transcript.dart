// Patterns here are composed from raw-string pieces with `+`: raw strings
// cannot interpolate, and most of these contain `$`.
// ignore_for_file: prefer_interpolation_to_compose_strings
/// Reads numeric observations, not configuration or commands to execute.
class NativeTranscript {
  final int? sent, received;
  final List<String> hops;
  const NativeTranscript(this.sent, this.received, this.hops);
  static NativeTranscript? parse(String input, String expected) {
    if (input.length > 16000 || input.trim().isEmpty) return null;
    final lines = input.trim().split(RegExp(r'[\r\n]+'));
    final ip = r'(\d{1,3}(?:\.\d{1,3}){3})';
    final ping = RegExp(
      '^(?:Pinging |Sending [0-9]+, [0-9]+-byte ICMP Echos to )' + ip + r'\b',
      caseSensitive: false,
    );
    final trace = RegExp(
      '^Tracing (?:route to |the route to )' + ip + r'\b',
      caseSensitive: false,
    );
    var targets = 0, tracing = false;
    int? sent, received;
    final hops = <String>[];
    for (final raw in lines) {
      final s = raw.trim();
      final t = trace.firstMatch(s), p = ping.firstMatch(s);
      if (t != null || p != null) {
        if ((t ?? p)!.group(1) != expected || ++targets > 1) return null;
        tracing = t != null;
        continue;
      }
      if (targets != 1) continue;
      if (tracing) {
        final hop = RegExp(r'^(\d+)\s+(.*)$').firstMatch(s);
        if (hop == null) continue;
        final n = int.tryParse(hop.group(1)!);
        if (n != hops.length + 1 || hops.length >= 30) return null;
        final body = hop.group(2)!;
        final addresses = RegExp(
          ip,
        ).allMatches(body).map((m) => m.group(1)!).toSet();
        if (addresses.length > 1 ||
            addresses.any((a) => a.split('.').any((v) => int.parse(v) > 255))) {
          return null;
        }
        if (addresses.isEmpty && !body.contains('*')) return null;
        hops.add(addresses.isEmpty ? '*' : addresses.single);
      } else {
        final w = RegExp(
          r'Packets:\s*Sent\s*=\s*(\d+)\s*,\s*Received\s*=\s*(\d+)',
          caseSensitive: false,
        ).firstMatch(s);
        final ios = RegExp(
          r'Success rate is \d+ percent \((\d+)/(\d+)\)',
          caseSensitive: false,
        ).firstMatch(s);
        if (w == null && ios == null) continue;
        if (sent != null) return null;
        sent = int.tryParse(w?.group(1) ?? ios!.group(2)!);
        received = int.tryParse(w?.group(2) ?? ios!.group(1)!);
      }
    }
    if (targets != 1) return null;
    if (tracing) {
      return hops.isEmpty ? null : NativeTranscript(null, null, hops);
    }
    if (sent == null ||
        received == null ||
        sent <= 0 ||
        received < 0 ||
        received > sent) {
      return null;
    }
    // A Windows ping counts ICMP unreachable messages as received; only a
    // matching echo reply with a TTL establishes a positive ping.
    if (received > 0 &&
        lines.any((s) => s.trim().toLowerCase().startsWith('pinging '))) {
      final replies = RegExp(
        '^Reply from ' + RegExp.escape(expected) + r':\s+bytes=\d+.*\bTTL=\d+',
        caseSensitive: false,
      );
      if (lines.where((s) => replies.hasMatch(s.trim())).length != received) {
        return null;
      }
    }
    return NativeTranscript(sent, received, const []);
  }
}
