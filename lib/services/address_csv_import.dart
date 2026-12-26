import '../models/network_intent.dart';
import 'network_math.dart';
import 'packet_tracer/catalog.dart';
import 'packet_tracer/hardware_check.dart';

class AddressImportPreview {
  const AddressImportPreview(this.plan, this.changes, this.errors);
  final NetworkIntent? plan;
  final List<String> changes;
  final List<String> errors;

  static AddressImportPreview parse(NetworkIntent original, String csv) {
    if (csv.length > 65536) {
      return const AddressImportPreview(null, [], [
        'CSV exceeds 64 KiB of text.',
      ]);
    }
    final lines = csv.replaceFirst('\ufeff', '').split(RegExp(r'\r?\n'));
    final errors = <String>[], changes = <String>[];
    final header = _fields(lines.first)?.map((s) => s.toLowerCase()).join(',');
    if (!const {
      'device,port,ip,prefix',
      'device,port,ipv4,prefix',
      'device,port,ipv6,prefix',
    }.contains(header)) {
      return const AddressImportPreview(null, [], [
        'Use header: device,port,ip,prefix',
      ]);
    }
    final edits = <(String, String), InterfaceAddr>{};
    final seen = <(String, String, bool)>{};
    final changed = <(bool, String)>{};
    final nodes = {
      for (final node in original.nodes) node.name.toLowerCase(): node,
    };
    for (var i = 1; i < lines.length; i++) {
      if (lines[i].trim().isEmpty) continue;
      final row = _fields(lines[i]);
      final line = 'Row ${i + 1}';
      if (row == null || row.length != 4) {
        errors.add('$line: expected four CSV fields.');
        continue;
      }
      final node = nodes[row[0].toLowerCase()];
      if (node == null ||
          original.nodes
                  .where((n) => n.name.toLowerCase() == row[0].toLowerCase())
                  .length !=
              1) {
        errors.add('$line: select a uniquely named existing device.');
        continue;
      }
      final requested = ptPortName(row[1]);
      final candidates = <String>{
        for (final a in original.addressing)
          if (a.node == node.name) a.iface,
        for (final c in original.interfaces)
          if (c.device == node.name) c.iface,
        for (final link in original.wiredLinks)
          if (link.a == node.name)
            link.aIf
          else if (link.b == node.name)
            link.bIf,
      };
      final variants = PtHardwareCheck.variantsForNode(node);
      for (final p in variants.firstOrNull?.ports ?? const <PtPort>[]) {
        if (!p.inferred &&
            const {'copper', 'fiber', 'serial'}.contains(p.medium) &&
            variants.every(
              (v) => v.ports.any(
                (other) =>
                    !other.inferred &&
                    ptPortName(other.name) == ptPortName(p.name),
              ),
            )) {
          candidates.add(p.name);
        }
      }
      final port = candidates
          .where((p) => p.isNotEmpty && ptPortName(p) == requested)
          .firstOrNull;
      if (port == null) {
        errors.add('$line: unknown or unconfirmed port on ${node.name}.');
        continue;
      }
      final key = (node.name, requested);
      final v6 = row[2].contains(':');
      if (!seen.add((node.name, requested, v6))) {
        errors.add('$line: duplicate device, port and IP family.');
        continue;
      }
      final prefix = int.tryParse(row[3]);
      final address = v6 ? row[2].toLowerCase() : _ipv4(row[2]);
      if (address == null ||
          (v6 && _ipv6Key(address) == null) ||
          prefix == null ||
          prefix < 0 ||
          prefix > (v6 ? 128 : 32) ||
          (v6 && header!.contains(',ipv4,')) ||
          (!v6 && header!.contains(',ipv6,'))) {
        errors.add(
          '$line: enter a valid IP address and matching prefix (IPv4: 0-32, IPv6: 0-128).',
        );
        continue;
      }
      final old = original.addressing
          .where((a) => a.node == node.name && ptPortName(a.iface) == requested)
          .toList();
      if (old.length > 1) {
        errors.add(
          '$line: the current plan has multiple address rows for this port.',
        );
        continue;
      }
      final cidr = '$address/$prefix';
      final current = edits[key] ?? old.firstOrNull;
      final previous = v6 ? current?.ip6Cidr : current?.ipCidr;
      if (previous == cidr) continue;
      edits[key] = InterfaceAddr(
        node: node.name,
        iface: current?.iface ?? port,
        ipCidr: v6 ? current?.ipCidr ?? '' : cidr,
        ip6Cidr: v6 ? cidr : current?.ip6Cidr,
      );
      changes.add('${node.name} $port: ${previous ?? 'unassigned'} → $cidr');
      changed.add((v6, address));
    }
    final rows = <InterfaceAddr>[];
    final inserted = <(String, String)>{};
    for (final a in original.addressing) {
      final key = (a.node, ptPortName(a.iface));
      rows.add(edits[key] ?? a);
      inserted.add(key);
    }
    rows.addAll(
      edits.entries
          .where((entry) => !inserted.contains(entry.key))
          .map((e) => e.value),
    );
    final ipCounts = <(bool, String), int>{};
    for (final row in rows) {
      final v4 = _ipv4(row.ipCidr.split('/').first);
      final v6 = _ipv6Key((row.ip6Cidr ?? '').split('/').first);
      if (v4 != null) {
        ipCounts.update((false, v4), (n) => n + 1, ifAbsent: () => 1);
      }
      if (v6 != null) {
        ipCounts.update((true, v6), (n) => n + 1, ifAbsent: () => 1);
      }
    }
    for (final (v6, display) in changed) {
      if ((ipCounts[(v6, v6 ? _ipv6Key(display)! : display)] ?? 0) > 1) {
        errors.add('Duplicate IP address $display in the proposed plan.');
      }
    }
    return AddressImportPreview(
      errors.isEmpty && changes.isNotEmpty
          ? original.copyWith(addressing: rows)
          : null,
      changes,
      errors.toSet().toList(),
    );
  }

  static String? _ipv6Key(String raw) {
    if (!RegExp(r'^[0-9a-fA-F:]+$').hasMatch(raw) || !raw.contains(':')) {
      return null;
    }
    if (raw.split(':').any((word) => word.length > 4)) return null;
    return NetworkMath.ipv6ToBig(raw)?.toRadixString(16);
  }

  static String? _ipv4(String raw) {
    final parts = raw.split('.');
    if (parts.length != 4 ||
        parts.any((s) => !RegExp(r'^\d{1,3}$').hasMatch(s))) {
      return null;
    }
    final octets = parts.map(int.parse).toList();
    return octets.any((n) => n > 255) ? null : octets.join('.');
  }

  static List<String>? _fields(String line) {
    final pattern = RegExp(r'\s*(?:"((?:""|[^"])*)"|([^",]*))\s*(,|$)');
    final result = <String>[];
    var pos = 0;
    while (true) {
      final match = pattern.matchAsPrefix(line, pos);
      if (match == null) return null;
      result.add((match[1]?.replaceAll('""', '"') ?? match[2]!).trim());
      if (match[3]!.isEmpty) return result;
      pos = match.end;
    }
  }
}
