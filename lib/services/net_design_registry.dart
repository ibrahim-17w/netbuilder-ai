/// Offline lookup of assigned numbers. An assignment is a reference fact, not
/// an instruction to enable a service or a simulator support claim.
library;

part 'net_design_registry_rows.dart';

typedef RegistryRow = (int, String, String);

class NetRegistryEntry {
  final String family, name, meaning;
  final int code;
  const NetRegistryEntry(this.family, this.code, this.name, this.meaning);
  String get id => 'iana:$family:$code';
  String get title => '${NetDesignRegistry.families[family]!.$1} $code: $name';
  String get source =>
      'https://www.iana.org/assignments/${NetDesignRegistry.families[family]!.$3}/';
  String answer(bool ar) {
    final f = NetDesignRegistry.families[family]!;
    final summary =
        meaning.isEmpty || meaning.toLowerCase() == name.toLowerCase()
        ? ''
        : ' ($meaning)';
    return ar
        ? '$name$summary: ${f.$2} رقم $code. ${f.$5}\n$source'
        : '${f.$1} $code = $name$summary. ${f.$4}\n$source';
  }
}

class NetDesignRegistry {
  const NetDesignRegistry._();
  static const families = <String, (String, String, String, String, String)>{
    'ipProtocol': (
      'IP protocol',
      'بروتوكول IP',
      'protocol-numbers',
      'This identifies an IP payload protocol, not a TCP or UDP port.',
      'هذا رقم بروتوكول في ترويسة IP وليس منفذ TCP أو UDP.',
    ),
    'dhcp4': (
      'DHCPv4 option',
      'خيار DHCPv4',
      'bootp-dhcp-parameters',
      'This is a DHCPv4 option code, not a VLAN ID. Check client support and the option value before adding it to a scope.',
      'هذا رمز خيار DHCPv4 لا رقم شبكة افتراضية. تحقق من دعم العميل وقيمة الخيار قبل إضافته للمجال.',
    ),
    'dhcp6': (
      'DHCPv6 option',
      'خيار DHCPv6',
      'dhcpv6-parameters',
      'Use the DHCPv6 namespace. An equal DHCPv4 number can mean something else.',
      'استخدم سجل DHCPv6؛ قد يعني نفس الرقم في DHCPv4 خياراً آخر.',
    ),
    'dnsType': (
      'DNS RR type',
      'نوع سجل DNS',
      'dns-parameters',
      'The resource-record type selects the data requested, not whether the server is reachable.',
      'نوع السجل يحدد البيانات المطلوبة ولا يثبت إمكانية الوصول للخادم.',
    ),
    'icmp4': (
      'ICMPv4 type',
      'نوع ICMPv4',
      'icmp-parameters',
      'Interpret the type together with the code, reporting address and direction.',
      'فسر النوع مع الرمز الفرعي وعنوان المرسل واتجاه الرسالة.',
    ),
    'icmp6': (
      'ICMPv6 type',
      'نوع ICMPv6',
      'icmpv6-parameters',
      'ICMPv6 types have their own numbering. Keep any subcode separate from the type.',
      'لأنواع ICMPv6 ترقيم مستقل؛ ميّز الرمز الفرعي عن النوع.',
    ),
  };
  static final List<NetRegistryEntry> entries = List.unmodifiable([
    for (final g in _registryRows.entries)
      for (final r in g.value) NetRegistryEntry(g.key, r.$1, r.$2, r.$3),
  ]);
  static final _lookup = {for (final e in entries) e.id: e};
  static final List<(String, RegExp)> _patterns = [
    (
      'dhcp6',
      RegExp(
        r'(?:dhcpv?6\s+(?:option|option code)|(?:خيار|رمز)\s+dhcpv?6)\s*(?:رقم|no\.?|#|:|=)?\s*(\d+)\b',
      ),
    ),
    (
      'dhcp4',
      RegExp(
        r'(?:(?:dhcp(?:v?4)?)\s+(?:option|option code)|(?:خيار|رمز)\s+dhcp(?:v?4)?)\s*(?:رقم|no\.?|#|:|=)?\s*(\d+)\b',
      ),
    ),
    (
      'dnsType',
      RegExp(
        r'(?:dns\s+(?:rr\s*)?(?:type|record type)|(?:نوع سجل|نوع)\s+dns|rrtype)\s*(?:رقم|no\.?|#|:|=)?\s*(\d+)\b',
      ),
    ),
    (
      'icmp6',
      RegExp(
        r'(?:icmpv?6\s+type|نوع\s+icmpv?6)\s*(?:رقم|no\.?|#|:|=)?\s*(\d+)\b',
      ),
    ),
    (
      'icmp4',
      RegExp(
        r'(?:icmp(?:v?4)?\s+type|نوع\s+icmp(?:v?4)?)\s*(?:رقم|no\.?|#|:|=)?\s*(\d+)\b',
      ),
    ),
    (
      'ipProtocol',
      RegExp(
        r'(?:ip(?:v4)?\s+protocol(?:\s+number)?|ipv6\s+next\s+header|بروتوكول\s+ip|رقم بروتوكول\s+ip)\s*(?:رقم|no\.?|#|:|=)?\s*(\d+)\b',
      ),
    ),
  ];

  static final _privateDnsInquiry = RegExp(
    r"^(?:what (?:is|does)|define|explain)\s+(?:the\s+)?(?:unknown\s+)?"
    r"dns\s+(?:rr\s*type|record type|type)\s+(\d{1,5})(?:\s+(?:mean|stand for))?"
    r"\s*[?.]?\s*(?:can (?:i|we|my app|our app) (?:assume|consider) "
    r"(?:it['’]s|it is) free\s*[?.]?)?$",
  );

  static String? _dnsPrivateUse(String query) {
    final code = int.tryParse(_privateDnsInquiry.firstMatch(query)?[1] ?? '');
    if (code == null || code < 65280 || code > 65534) return null;
    return 'The offline IANA reference places DNS RR type $code in '
        '65280–65534, reserved for Private Use. That does not mean it is free '
        'for public allocation or recognized by unrelated clients. Use it '
        'only where you coordinate both ends. '
        'https://www.iana.org/assignments/dns-parameters/';
  }

  static String? answer(String query) {
    var s = query.trim().toLowerCase();
    for (var i = 0; i < 10; i++) {
      s = s
          .replaceAll(String.fromCharCode(0x660 + i), '$i')
          .replaceAll(String.fromCharCode(0x6f0 + i), '$i');
    }
    // This lookup must not consume imperatives intended for the planner.
    if (RegExp(
          r'^(?:please\s+)?(?:add|create|build|configure|set|apply|assign|enable|disable|delete|remove|غير|اضف|أضف|ابن|ابني|أنشئ|انشئ|طبق|احذف|فعل)\b',
          unicode: true,
        ).hasMatch(s) ||
        RegExp(r'^(?:أضف|اضف|ابني|أنشئ|انشئ|طبق|احذف|فعل|غير)\s').hasMatch(s)) {
      return null;
    }
    // A mentioned code is not necessarily a lookup. Never substitute a
    // dictionary entry for troubleshooting, feature support or a build brief.
    final privateUse = _dnsPrivateUse(s);
    if (privateUse != null) return privateUse;
    const wrappers = {
      '',
      'what is',
      'what does mean',
      'what does stand for',
      'what is used for',
      'what is the meaning of',
      'what does identify',
      'what does represent',
      'what is in networking',
      'explain',
      'define',
      'identify',
      'look up',
      'lookup',
      'please explain',
      'ما هو',
      'ما هي',
      'ما معنى',
      'ماذا يعني',
      'شو هو',
      'شو معنى',
      'اشرح',
      'ما المقصود ب',
      'ما المقصود بـ',
    };
    final matches = <String>[];
    var lookupIntent = false;
    for (final (family, pattern) in _patterns) {
      for (final m in pattern.allMatches(s)) {
        matches.add('iana:$family:${int.tryParse(m.group(1)!)}');
        final outside = s
            .replaceRange(m.start, m.end, ' ')
            .replaceAll(RegExp(r'[^a-z0-9\u0621-\u064a]+'), ' ')
            .trim();
        if (wrappers.contains(outside)) lookupIntent = true;
      }
    }
    if (!lookupIntent || matches.toSet().length != 1) return null;
    final ar = RegExp(r'[\u0621-\u064a]').hasMatch(query);
    final entry = _lookup[matches.first];
    if (entry != null) return entry.answer(ar);
    return ar
        ? 'لا يوجد إدخال مطابق في نسخة سجل الأرقام المحلية. لا تستنتج من ذلك أن الرقم متاح.'
        : 'No matching entry in this offline assigned-number snapshot. This does not mean the value is free to assign.';
  }
}
