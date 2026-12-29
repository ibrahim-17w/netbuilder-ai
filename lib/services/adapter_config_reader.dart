import 'ipv6_tools.dart';

typedef AdapterConfigReport = ({
  List<String> findings,
  List<String> arabicFindings,
  List<String> nextCommands,
  Set<String> factTags,
  bool hasLinkLocal,
});

class _Adapter {
  _Adapter(this.name);
  final String name;
  final ipv4 = <String>{};
  final ipv6 = <String>{};
  final gateways = <String>{};
  final masks = <String>{};
  bool sawGateway = false;
  bool disconnected = false;
  bool? dhcp;
  bool get hasFields =>
      ipv4.isNotEmpty || ipv6.isNotEmpty || sawGateway || disconnected;
}

/// Interprets ipconfig as adapter configuration, not as the routing table.
abstract final class AdapterConfigReader {
  static final _heading = RegExp(
    r'^(?:[\w -]+\s+adapter\s+([^:]+)|([^:]+ Connection))\s*:(?:\s*\([^)]*\))?$',
    caseSensitive: false,
  );
  static final _field = RegExp(
    r'^(IP Address|IPv4 Address|Autoconfiguration IPv4 Address|'
    r'IPv6 Address|Temporary IPv6 Address|Link-local IPv6 Address|'
    r'Default Gateway|Subnet Mask|Media State|DHCP Enabled)[ .\t]*:[ \t]*(.*)$',
    caseSensitive: false,
  );
  static final _addressShape = RegExp(r'^[a-fA-F0-9.:]+(?:%[A-Za-z0-9_.-]+)?$');

  static List<int>? _octets(String s) {
    final p = s.split('.');
    if (p.length != 4) return null;
    final parts = p.map(int.tryParse).toList();
    if (parts.any((p) => p == null || p < 0 || p > 255)) return null;
    return parts.cast<int>();
  }

  static bool _v6(String s) =>
      s.contains(':') &&
      _addressShape.hasMatch(s) &&
      Ipv6Tools.parse(s) != null;
  static bool _v4(String s) => _addressShape.hasMatch(s) && _octets(s) != null;
  static Iterable<String> _addresses(String text) =>
      text.split(RegExp(r'[\s(),\[\]]+')).where((s) => _v4(s) || _v6(s));

  static bool _outside(String ip, String gateway, String mask) {
    final a = _octets(ip);
    final b = _octets(gateway);
    final m = _octets(mask);
    if (a == null || b == null || m == null) return false;
    final bits = m.map((n) => n.toRadixString(2).padLeft(8, '0')).join();
    if (bits.contains('01') || bits.startsWith('0')) return false;
    for (var i = 0; i < 4; i++) {
      if ((a[i] & m[i]) != (b[i] & m[i])) return true;
    }
    return false;
  }

  static AdapterConfigReport? analyze(String text) {
    final adapters = <_Adapter>[];
    var current = _Adapter('');
    var gatewayContinuation = false;
    var labeled = false;
    var recognized = false;
    for (final raw in text.split('\n')) {
      final line = raw.trim();
      final heading = _heading.firstMatch(line);
      if (heading != null) {
        if (current.hasFields) adapters.add(current);
        current = _Adapter((heading.group(1) ?? heading.group(2)!).trim());
        labeled = true;
        gatewayContinuation = false;
        continue;
      }
      final f = _field.firstMatch(line);
      if (f == null) {
        if (gatewayContinuation && (_v4(line) || _v6(line))) {
          current.gateways.add(line);
        } else {
          gatewayContinuation = false;
        }
        continue;
      }
      final key = f.group(1)!.toLowerCase();
      final value = f.group(2)!.trim();
      gatewayContinuation = key == 'default gateway';
      switch (key) {
        case 'default gateway':
          current.sawGateway = true;
          current.gateways.addAll(_addresses(value));
          recognized = true;
        case 'subnet mask':
          current.masks.addAll(_addresses(value).where(_v4));
          recognized = true;
        case 'ip address' || 'ipv4 address' || 'autoconfiguration ipv4 address':
          current.ipv4.addAll(_addresses(value).where(_v4));
        case 'ipv6 address' ||
            'temporary ipv6 address' ||
            'link-local ipv6 address':
          current.ipv6.addAll(_addresses(value).where(_v6));
        case 'media state':
          current.disconnected = value.toLowerCase().contains(
            'media disconnected',
          );
        case 'dhcp enabled':
          current.dhcp = value.toLowerCase() == 'yes'
              ? true
              : value.toLowerCase() == 'no'
              ? false
              : null;
      }
    }
    if (current.hasFields) adapters.add(current);
    final marker = RegExp(
      r'^\s*Windows IP Configuration\s*$',
      caseSensitive: false,
      multiLine: true,
    );
    if (adapters.isEmpty || !(recognized || labeled || marker.hasMatch(text))) {
      return null;
    }

    final en = <String>[];
    final ar = <String>[];
    final facts = <String>{};
    bool hasLinkLocal = false;
    for (final adapter in adapters.take(20)) {
      final label = adapter.name.isEmpty ? 'Pasted adapter' : adapter.name;
      final labelAr = adapter.name.isEmpty ? 'المحوّل المعروض' : adapter.name;
      void add(String english, String arabic) {
        en.add('$label: $english');
        ar.add('$labelAr: $arabic');
      }

      if (adapter.disconnected) {
        add(
          'media disconnected in this output; other adapters are separate.',
          'الوسيط غير متصل في هذه المخرجات؛ حالة المحوّلات الأخرى منفصلة.',
        );
        continue;
      }
      for (final v4 in adapter.ipv4) {
        if (v4.startsWith('169.254.')) {
          hasLinkLocal = true;
          if (adapters.length == 1) facts.add('apipa_169');
          final detail = adapter.dhcp == true
              ? 'DHCP is enabled, but this address is link-local; verify the lease for this adapter.'
              : 'This address is link-local; it does not by itself show why no ordinary IPv4 address was obtained.';
          add(
            'APIPA address $v4. $detail',
            'العنوان $v4 من نطاق APIPA المحلي للوصلة. افحص حالة DHCP وعقد الإيجار لهذا المحوّل؛ العنوان وحده لا يحدد السبب.',
          );
        } else if (v4 == '0.0.0.0') {
          add(
            'no usable IPv4 address shown (0.0.0.0).',
            'لا يظهر عنوان IPv4 صالح للاستخدام (0.0.0.0).',
          );
        } else {
          add('IPv4 $v4.', 'عنوان IPv4 هو $v4.');
        }
      }
      for (final ipv6 in adapter.ipv6.take(5)) {
        add('IPv6 $ipv6.', 'عنوان IPv6 هو $ipv6.');
      }
      final v4Gateway = adapter.gateways
          .where(_v4)
          .where((ip) => ip != '0.0.0.0')
          .toList();
      final v6Gateway = adapter.gateways
          .where(_v6)
          .where((ip) => Ipv6Tools.parse(ip)!.any((b) => b != 0))
          .toList();
      if (!adapter.sawGateway) {
        add(
          'default gateway field not shown in this capture.',
          'حقل البوابة الافتراضية غير ظاهر في هذه اللقطة.',
        );
      } else {
        for (final gw in v4Gateway) {
          add('IPv4 default gateway $gw.', 'بوابة IPv4 الافتراضية هي $gw.');
          if (adapter.ipv4.length == 1 &&
              adapter.masks.length == 1 &&
              !adapter.ipv4.single.startsWith('169.254.') &&
              adapter.ipv4.single != '0.0.0.0' &&
              _outside(adapter.ipv4.single, gw, adapter.masks.single)) {
            add(
              'This gateway is outside the subnet shown for this IPv4 address. Verify the mask and intended gateway before changing either.',
              'تقع هذه البوابة خارج الشبكة المعروضة لعنوان IPv4. افحص القناع والبوابة المقصودة قبل تعديل أي منهما.',
            );
          }
        }
        for (final gw in v6Gateway) {
          add('IPv6 default gateway $gw.', 'بوابة IPv6 الافتراضية هي $gw.');
        }
        if (v4Gateway.isEmpty && adapter.ipv4.isNotEmpty) {
          add(
            'no IPv4 default gateway is listed on this adapter. This is not a full routing-table check.',
            'لا تظهر بوابة IPv4 افتراضية لهذا المحوّل. هذا ليس فحصاً كاملاً لجدول التوجيه.',
          );
        } else if (v4Gateway.isEmpty && v6Gateway.isEmpty) {
          add(
            'no default gateway address is listed on this adapter.',
            'لا يظهر عنوان بوابة افتراضية لهذا المحوّل.',
          );
        }
      }
    }
    if (adapters.length > 20) {
      en.add('Only the first 20 adapter sections are shown.');
      ar.add('تم عرض أقسام أول 20 محوّلاً فقط.');
    }
    return (
      findings: en,
      arabicFindings: ar,
      factTags: facts,
      hasLinkLocal: hasLinkLocal,
      nextCommands: ['ipconfig /all', 'route print -4', 'route print -6'],
    );
  }
}
