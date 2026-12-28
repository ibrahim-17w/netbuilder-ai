import 'network_tools.dart';

/// An explicit address-budget question is read-only, never a build instruction.
/// Only one ordinary IPv4 LAN and an unambiguous list of counted devices apply.
abstract final class LanCapacityQuestion {
  static final _question = RegExp(
    r'(?:^|[.!?]\s+)(?:will|can|could|does|is|would)\b',
  );
  static final _capacity = RegExp(
    r'\b(?:fit|hold|accommodate|support|enough|room)\b|\b(?:can|could) i put\b',
  );
  static final _change = RegExp(
    r'\b(?:build|create|configure|generate|deploy|allocate|assign|'
    r'export|each|per|every|or|reserve|reserved|spare|ptp|point.to.point|without|excluding|except|minus|not including)\b',
  );
  static final _block = RegExp(
    r'\b(?:[0-9]{1,3}\.){3}[0-9]{1,3}\s*/\s*[0-9]{1,2}\b',
  );
  static final _nodes = RegExp(
    r'\b(\d{1,9}|an?|one|two|three|four|five|six|seven|eight|nine|ten)\s+(?:ipv4\s+)?'
    r'(hosts?|pcs?|computers?|clients?|workstations?|endpoints?|devices?|laptops?|'
    r'printers?|phones?|access points?|servers?|routers?|gateways?)\b',
  );
  static final _device = RegExp(
    r'\b(?:hosts?|pcs?|computers?|clients?|workstations?|endpoints?|devices?|laptops?|'
    r'printers?|phones?|access points?|servers?|routers?|gateways?)\b',
  );
  static const _number = {
    'a': 1,
    'an': 1,
    'one': 1,
    'two': 2,
    'three': 3,
    'four': 4,
    'five': 5,
    'six': 6,
    'seven': 7,
    'eight': 8,
    'nine': 9,
    'ten': 10,
  };

  static String? answer(String raw) {
    if (raw.length > 240 ||
        raw.contains('\n') ||
        !raw.trimRight().endsWith('?')) {
      return null;
    }
    final text = raw.toLowerCase().trim();
    if (!_question.hasMatch(text) ||
        !_capacity.hasMatch(text) ||
        _change.hasMatch(text) ||
        text.contains('%')) {
      return null;
    }
    if ('/'.allMatches(text).length != 1) return null;
    final exact = _block.firstMatch(text);
    final bare =
        exact == null &&
            !RegExp(r'\b(?:ipv6|dhcpv6|delegat\w*)\b|[a-f0-9]:').hasMatch(text)
        ? RegExp(r'/\s*(\d{1,2})\b').firstMatch(text)
        : null;
    final block = exact ?? bare;
    if (block == null) return null;
    final info = NetworkTools.subnet(
      exact != null
          ? exact[0]!.replaceAll(RegExp(r'\s'), '')
          : '0.0.0.0/${bare![1]}',
    );
    if (info == null) return null;
    if (info.prefix == 31 &&
        RegExp(
          r'\b(?:normal|ordinary|broadcast)(?: ethernet)? lan\b',
        ).hasMatch(text)) {
      return 'A /31 is a point-to-point prefix under RFC 3021, not a '
          'normal Ethernet broadcast LAN prefix for multiple endpoints.';
    }
    final remainder = text.replaceRange(block.start, block.end, ' ');
    final counted = _nodes.allMatches(remainder).toList();
    if (counted.isEmpty) return null;
    final uncounted = remainder.replaceAll(_nodes, ' ');
    if (_device.hasMatch(uncounted) || RegExp(r'\d').hasMatch(uncounted)) {
      return null;
    }
    final demand = counted.fold(
      0,
      (n, m) => n + (_number[m[1]] ?? int.parse(m[1]!)),
    );
    if (demand <= 0) return null;

    // For normal LANs the all-zero and all-one host portions are reserved.
    // A /31 can have two addresses only on an RFC 3021 point-to-point link.
    if (info.prefix >= 31) {
      return 'Not for a normal LAN. /${info.prefix} is '
          '${info.prefix == 31 ? 'a point-to-point form under RFC 3021' : 'a single-host prefix'}, '
          'not a broadcast LAN with $demand assignable addresses.';
    }
    final sized =
        '${exact == null ? 'A /' : '${info.network}/'}${info.prefix} has ${info.usableHosts} usable '
        'addresses after reserving the network and broadcast addresses. '
        'The listed devices need $demand addresses, including any listed '
        'router or gateway.';
    if (demand <= info.usableHosts) {
      return 'Yes. $sized ${info.usableHosts - demand} usable addresses remain.';
    }
    if (demand > (1 << 32) - 2) {
      return 'No. $sized This demand exceeds all assignable addresses '
          'in a single IPv4 subnet.';
    }
    var minimum = 30;
    while (minimum > 0 && ((1 << (32 - minimum)) - 2) < demand) {
      minimum--;
    }
    return 'No. $sized The smallest ordinary LAN prefix that fits that '
        'count is /$minimum, assuming an available aligned block.';
  }
}
