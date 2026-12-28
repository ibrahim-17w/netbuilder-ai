import '../models/network_intent.dart';
import 'packet_tracer/catalog.dart';

/// A read-only preview. The caller must explicitly open a new, isolated plan.
class SpreadsheetInventory {
  final List<NetNode> devices;
  final List<String> errors;
  final List<String> unconfirmedLinks;
  const SpreadsheetInventory._(
    this.devices,
    this.errors,
    this.unconfirmedLinks,
  );
  bool get canOpen => errors.isEmpty && devices.isNotEmpty;
  static const maxBytes = 65536;
  static const maxDevices = 500;
  static const example =
      'name,type,site,model,connected_to\nR1,router,HQ,,SW1\nSW1,switch,HQ,,\nPC1,pc,HQ,,SW1';

  NetworkIntent? draft(String title) {
    if (!canOpen || title.trim().isEmpty) return null;
    return NetworkIntent(
      projectName: title.trim(),
      nodes: List.unmodifiable(devices),
      notes: [
        'Imported device inventory only; no links or addresses were inferred.',
        ...unconfirmedLinks.map((s) => 'Unconfirmed connection: $s'),
      ],
    );
  }

  static SpreadsheetInventory parse(String text) {
    final devices = <NetNode>[], errors = <String>[], hints = <String>[];
    SpreadsheetInventory bad(String message) =>
        SpreadsheetInventory._([], [message], []);
    if (text.length > maxBytes) {
      return bad('Inventory exceeds the 64 KiB text limit.');
    }
    final lines = text
        .replaceFirst(RegExp('^\\uFEFF'), '')
        .split(RegExp(r'\r\n?|\n'));
    final first = lines.indexWhere((l) => l.trim().isNotEmpty);
    if (first < 0) return bad('Paste a header and at least one device.');
    final sep = lines[first].contains('\t') ? '\t' : ',';
    final header = _fields(
      lines[first],
      sep,
    )?.map((v) => v.toLowerCase()).toList();
    if (header == null || !{'name', 'type', 'site'}.every(header.contains)) {
      return bad(
        'Required column names: name, type, site. Optional: model, connected_to.',
      );
    }
    const known = {'name', 'type', 'site', 'model', 'connected_to'};
    if (header.toSet().length != header.length ||
        !header.every(known.contains)) {
      return bad(
        'Duplicate or unrecognized column. Use name, type, site and optionally model, connected_to.',
      );
    }
    final names = <String>{};
    const types = {
      'router',
      'switch',
      'pc',
      'laptop',
      'server',
      'firewall',
      'cloud',
    };
    final label = RegExp(
      r'^[\p{L}\p{N}][\p{L}\p{N} _.()/-]{0,63}$',
      unicode: true,
    );
    var n = 0;
    for (int i = first + 1; i < lines.length; i++) {
      if (lines[i].trim().isEmpty) continue;
      if (++n > maxDevices) {
        return bad('Limit: $maxDevices device rows per draft.');
      }
      final row = _fields(lines[i], sep);
      final prefix = 'Row ${i + 1}';
      if (row == null || row.length != header.length) {
        errors.add(
          '$prefix: wrong column count or unmatched quotes. Keep each device on one row.',
        );
        continue;
      }
      String get(String k) {
        final col = header.indexOf(k);
        return col < 0 ? '' : row[col];
      }

      final name = get('name'),
          type = get('type').toLowerCase(),
          site = get('site'),
          model = get('model');
      final before = errors.length;
      if (!label.hasMatch(name)) {
        errors.add('$prefix: enter a valid device name (1–64 characters).');
      }
      if (!names.add(name.toLowerCase())) {
        errors.add('$prefix: duplicate device name "$name".');
      }
      if (!types.contains(type)) {
        errors.add(
          '$prefix: unknown type "$type"; choose ${types.join(', ')}.',
        );
      }
      if (!label.hasMatch(site)) {
        errors.add('$prefix: identify the site explicitly (1–64 characters).');
      }
      final hw = model.isEmpty
          ? null
          : PacketTracerCatalog.instance.device(model);
      if (model.isNotEmpty && (hw == null || hw.type != type)) {
        errors.add(
          '$prefix: "$model" is not a confirmed $type model. Correct it or leave model blank.',
        );
      }
      if (before != errors.length) continue;
      devices.add(
        NetNode(
          name: name,
          type: type,
          siteId: site,
          model: hw?.model,
          exactModel: hw != null,
        ),
      );
      if (get('connected_to').isNotEmpty) {
        hints.add('$name → ${get('connected_to')}');
      }
    }
    if (n == 0) errors.add('Add at least one device row below the header.');
    return SpreadsheetInventory._(
      List.unmodifiable(devices),
      List.unmodifiable(errors),
      List.unmodifiable(hints),
    );
  }

  static List<String>? _fields(String line, String sep) {
    final out = <String>[];
    var value = StringBuffer(), quoted = false, closed = false;
    for (int i = 0; i < line.length; i++) {
      final c = line[i];
      if (quoted) {
        if (c != '"') {
          value.write(c);
          continue;
        }
        if (i + 1 < line.length && line[i + 1] == '"') {
          value.write('"');
          i++;
          continue;
        }
        quoted = false;
        closed = true;
      } else if (c == sep) {
        out.add(value.toString().trim());
        value = StringBuffer();
        closed = false;
      } else if (closed) {
        if (c.trim().isNotEmpty) return null;
      } else if (c == '"') {
        if (value.toString().trim().isNotEmpty) return null;
        quoted = true;
      } else {
        value.write(c);
      }
    }
    if (quoted) return null;
    out.add(value.toString().trim());
    return out;
  }
}
