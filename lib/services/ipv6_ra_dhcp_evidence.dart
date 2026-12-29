/// Evaluates receiver-side IPv6 observations without creating traffic or
/// editing configuration. RA router lifetime is distinct from DHCPv6 IA_NA.
abstract final class Ipv6RaDhcpEvidence {
  static final _title = RegExp(
    r'^(?:ipv6 ra dhcp evidence|أدلة إعلان الموجّه وdhcpv6)\s*:$',
    caseSensitive: false,
  );
  static final _observer = RegExp(
    r'^observer:\s+([a-z0-9_.-]{1,64})\s+([a-z0-9_.:/-]{1,64})$',
    caseSensitive: false,
  );
  static final _window = RegExp(
    r'^window:\s+(\d{1,5})s$',
    caseSensitive: false,
  );
  static final _ra = RegExp(
    r'^ra\s+t=(\d{1,5})s\s+source=([0-9a-f:]{2,39})\s+hop=(\d{1,3})\s+code=(\d{1,3})\s+validation=(confirmed|unknown|failed)\s+lifetime=(\d{1,5})s\s+m=([01])\s+o=([01])$',
    caseSensitive: false,
  );
  static final _dhcp = RegExp(
    r'^dhcpv6 reply:\s+(unknown|noaddrsavail|ia-na-success(?:\s+[0-9a-f:]{2,39}))$',
    caseSensitive: false,
  );
  static final _route = RegExp(
    r'^default route:\s+(unknown|none|via\s+[0-9a-f:]{2,39})$',
    caseSensitive: false,
  );

  static List<int>? _address(String raw) {
    if (!raw.contains(':')) return null;
    try {
      return Uri.parseIPv6Address(raw);
    } on FormatException {
      return null;
    }
  }

  static String _addressKey(List<int> raw) =>
      raw.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  static String? reply(String raw, {required bool arabic}) {
    String t(String en, String ar) => arabic ? ar : en;
    final split = raw.indexOf('\n');
    if (!_title.hasMatch((split < 0 ? raw : raw.substring(0, split)).trim())) {
      return null;
    }
    String guide() => t(
      'Use Observer: HOST1 eth0; Window: 120s; then RA t=10s source=fe80::1 hop=255 code=0 validation=confirmed lifetime=1800s m=1 o=0. Optional: DHCPv6 Reply: ia-na-success 2001:db8::10 and Default route: via fe80::1 (or none/unknown). Use one host interface and one window; confirm RA validation only when checksum and structure are checked.',
      'حدّد جهاز المراقبة وواجهته مثل Observer: HOST1 eth0 ثم Window: 120s. أدخل صفاً مثل RA t=10s source=fe80::1 hop=255 code=0 validation=confirmed lifetime=1800s m=1 o=0. يمكنك إرفاق DHCPv6 Reply: ia-na-success 2001:db8::10 وDefault route: via fe80::1 أو none أو unknown. استخدم واجهة مضيف واحدة، ولا تؤكّد صلاحية الإعلان إلا بعد فحص البنية والمجموع الاختباري.',
    );
    if (raw.length > 8000 || split < 0) return guide();
    String? observer, link, dhcp, observedRoute;
    int? window;
    final ras = <_ObservedRa>[];
    for (final line
        in raw
            .split('\n')
            .skip(1)
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)) {
      final o = _observer.firstMatch(line);
      final w = _window.firstMatch(line);
      final ra = _ra.firstMatch(line);
      final d = _dhcp.firstMatch(line);
      final r = _route.firstMatch(line);
      if (o != null && observer == null) {
        observer = o[1];
        link = o[2];
      } else if (w != null && window == null) {
        window = int.parse(w[1]!);
      } else if (ra != null && ras.length < 25) {
        final address = _address(ra[2]!);
        final lifetime = int.parse(ra[6]!);
        final hop = int.parse(ra[3]!);
        final code = int.parse(ra[4]!);
        if (address == null || lifetime > 65535 || hop > 255 || code > 255) {
          return guide();
        }
        final linkLocal = address[0] == 0xfe && (address[1] & 0xc0) == 0x80;
        ras.add((
          addressKey: _addressKey(address),
          name: ra[2]!,
          at: int.parse(ra[1]!),
          lifetime: lifetime,
          m: ra[7]!,
          o: ra[8]!,
          usable:
              linkLocal &&
              hop == 255 &&
              code == 0 &&
              ra[5]!.toLowerCase() == 'confirmed',
        ));
      } else if (d != null && dhcp == null) {
        dhcp = d[1]!.toLowerCase();
      } else if (r != null && observedRoute == null) {
        observedRoute = r[1]!.toLowerCase();
      } else {
        return guide();
      }
    }
    if (observer == null ||
        link == null ||
        window == null ||
        window == 0 ||
        ras.any((r) => r.at > window!)) {
      return guide();
    }

    final lines = <String>['$observer / $link'];
    if (dhcp != null && dhcp != 'unknown') {
      if (dhcp.startsWith('ia-na-success')) {
        final address = dhcp.split(RegExp(r'\s+')).last;
        final bytes = _address(address);
        if (bytes == null ||
            bytes.every((b) => b == 0) ||
            bytes.first == 0xff ||
            (bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80)) {
          return guide();
        }
        lines.add(
          t(
            'The supplied DHCPv6 Reply reports an IA_NA address: $address. It does not supply an IPv6 default router.',
            'يفيد ردّ DHCPv6 المرفق بعنوان IA_NA: $address. لا يوفّر هذا الرد موجّهاً افتراضياً لـ IPv6.',
          ),
        );
      } else {
        lines.add(
          t(
            'The supplied DHCPv6 Reply reports NoAddrsAvail; it does not invalidate any default-router advertisement.',
            'يفيد ردّ DHCPv6 المرفق بالحالة NoAddrsAvail؛ وهذا لا يُبطل إعلان موجّه افتراضي.',
          ),
        );
      }
    }

    final bySource = <String, List<_ObservedRa>>{};
    for (final ra in ras.where((r) => r.usable)) {
      bySource.putIfAbsent(ra.addressKey, () => []).add(ra);
    }
    final candidates = <String>{};
    for (final group in bySource.values) {
      final latest = group.reduce((a, b) => a.at > b.at ? a : b);
      final tied = group.where((row) => row.at == latest.at);
      if (tied.any(
        (row) =>
            row.lifetime != latest.lifetime ||
            row.m != latest.m ||
            row.o != latest.o,
      )) {
        lines.add(
          t(
            '${latest.name}: conflicting observations at the same time; no conclusion for this source.',
            '${latest.name}: قراءات متعارضة عند الوقت نفسه؛ لا استنتاج لهذا المصدر.',
          ),
        );
        continue;
      }
      final remaining = latest.at + latest.lifetime - window;
      if (latest.lifetime == 0) {
        lines.add(
          t(
            '${latest.name}: lifetime zero. This advertisement does not nominate this router as a default.',
            '${latest.name}: عمر الإعلان صفر. لا يرشّح الإعلان هذا الموجّه ليكون افتراضياً.',
          ),
        );
      } else if (remaining <= 0) {
        lines.add(
          t(
            '${latest.name}: the observed lifetime has expired by the end of the window, unless refreshed outside these rows.',
            '${latest.name}: ينتهي العمر المرصود قبل نهاية الفترة ما لم يتجدّد خارج القراءات المرفقة.',
          ),
        );
      } else {
        candidates.add(latest.addressKey);
        lines.add(
          t(
            '${latest.name}: a default-router candidate in these observations (about $remaining seconds remaining).',
            '${latest.name}: موجّه افتراضي محتمل في هذه القراءات (متبقٍّ نحو $remaining ثانية).',
          ),
        );
      }
    }
    if (ras.any((r) => !r.usable)) {
      lines.add(
        t(
          'Ignored RA rows lacking confirmed validation, a link-local source, IPv6 hop limit 255 or ICMPv6 code 0.',
          'تم تجاهل الإعلانات التي لا تستوفي صلاحية البنية أو المصدر المحلي أو حدّ القفزات 255 أو رمز ICMPv6 صفر.',
        ),
      );
    }
    if (bySource.isEmpty) {
      lines.add(
        t(
          'No validated RA was supplied. This does not show that no router advertises on the link.',
          'لم يُرفق إعلان صالح. لا يعني ذلك أن الرابط يخلو من الموجّهات المعلِنة.',
        ),
      );
    }
    if (observedRoute == 'none') {
      lines.add(
        t(
          'The host route snapshot shows no default route on this interface.',
          'لا تُظهر لقطة مسارات المضيف مساراً افتراضياً على هذه الواجهة.',
        ),
      );
    } else if (observedRoute != null && observedRoute != 'unknown') {
      final gateway = observedRoute.split(RegExp(r'\s+')).last;
      final addr = _address(gateway);
      if (addr == null || addr.every((b) => b == 0) || addr.first == 0xff) {
        return guide();
      }
      lines.add(
        candidates.contains(_addressKey(addr))
            ? t(
                'The host snapshot points to $gateway and matches an observed candidate; assignment source and reachability remain unverified.',
                'تُظهر لقطة المضيف $gateway وهو مرشّح مرصود؛ لم يُثبت مصدر المسار أو إمكانية الوصول.',
              )
            : t(
                'The host snapshot points to $gateway; the supplied advertisements do not establish a matching current candidate.',
                'تُظهر لقطة المضيف $gateway؛ ولا تثبت الإعلانات المرفقة وجود مرشّح مطابق حالياً.',
              ),
      );
    }
    lines.add(
      t(
        'M/O flags signal DHCPv6 availability; they do not override router lifetime or prove a route or working traffic. No changes were made.',
        'تشير علامتا M وO إلى توافر DHCPv6، ولا تتجاوزان عمر الموجّه أو تثبتان وجود مسار أو نجاح الاتصال. لم يتم إجراء أي تغيير.',
      ),
    );
    return lines.join('\n');
  }
}

typedef _ObservedRa = ({
  String addressKey,
  String name,
  int at,
  int lifetime,
  String m,
  String o,
  bool usable,
});
