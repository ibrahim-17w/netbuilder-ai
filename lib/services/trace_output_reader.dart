import 'ipv6_tools.dart';

typedef TraceOutputReport = ({
  String command,
  String vendor,
  List<String> findings,
  List<String> arabicFindings,
  List<String> nextCommands,
});

/// Pasted probe evidence, not a live trace or a statement about application
/// reachability. A silent intermediate router may still forward probes.
abstract final class TraceOutputReader {
  static final _header = RegExp(
    r'^[ \t]*(Tracing(?: the)? route to|traceroute to)[ \t]+([^\r\n]+)',
    caseSensitive: false,
    multiLine: true,
  );
  static final _row = RegExp(
    r'^[ \t]*(\d{1,3})[ \t]+([^\r\n]+)$',
    multiLine: true,
  );
  static final _rtt = RegExp(
    r'\b\d+(?:\.\d+)?[ \t]*m(?:s|sec)\b',
    caseSensitive: false,
  );
  static final _address = RegExp(
    r'(?<![\w:.])(?:[0-9a-f:.]*:[0-9a-f:.]+(?:%[A-Za-z0-9_.-]+)?'
    r'|(?:\d{1,3}\.){3}\d{1,3})(?![\w:.])',
    caseSensitive: false,
  );
  static final _error = RegExp(
    r'(?<!\S)![A-Z](?:\d+)?\b|\bunreachable\b|\b(?:administratively prohibited|timed out)\b',
    caseSensitive: false,
  );

  static String? _key(String ip) {
    if (ip.contains(':')) {
      final expanded = Ipv6Tools.expand(ip);
      if (expanded == null) return null;
      final zone = ip.indexOf('%');
      return zone < 0 ? expanded : '$expanded%${ip.substring(zone + 1)}';
    }
    final parts = ip.split('.');
    if (parts.length != 4 || parts.any((p) => (int.tryParse(p) ?? 999) > 255)) {
      return null;
    }
    return parts.map(int.parse).join('.');
  }

  static TraceOutputReport? analyze(String input) {
    final headers = _header.allMatches(input).toList();
    if (headers.isEmpty) return null;
    final header = headers.first;
    final label = header.group(1)!.toLowerCase();
    final isWindows = label == 'tracing route to';
    final isCisco = label == 'tracing the route to';
    final command = isWindows ? 'tracert' : 'traceroute';
    final vendor = isWindows
        ? 'Windows'
        : isCisco
        ? 'Cisco IOS'
        : 'Linux';
    final targetText = header.group(2)!;
    final target = _address
        .allMatches(targetText)
        .map((m) => m.group(0)!)
        .where((ip) => _key(ip) != null)
        .firstOrNull;
    final key = target == null ? null : _key(target);
    final en = <String>[];
    final ar = <String>[];
    final next = <String>[];
    void add(String english, String arabic) {
      en.add(english);
      ar.add(arabic);
    }

    if (headers.length > 1) {
      add(
        'The paste contains multiple traces. Compare them separately by destination and probe type.',
        'تتضمن المخرجات عدة عمليات تتبّع. قارنها بشكل منفصل حسب الوجهة ونوع المسبار.',
      );
    } else {
      final blank = <String>[];
      final rejected = <String>[];
      String? lastIp;
      String? lastHop;
      var rowCount = 0;
      var reached = false;
      var admin = false;
      for (final row in _row.allMatches(input.substring(header.end))) {
        final hop = row.group(1)!;
        final details = row.group(2)!;
        final timing = _rtt.hasMatch(details);
        final error = _error.firstMatch(details);
        if (!timing && error == null && !details.contains('*')) continue;
        rowCount++;
        final ips = <String, String>{};
        for (final m in _address.allMatches(details)) {
          final raw = m.group(0)!;
          final normalized = _key(raw);
          if (normalized != null) ips[normalized] = raw;
        }
        if (ips.isEmpty &&
            (details.contains('*') ||
                details.toLowerCase().contains('timed out'))) {
          blank.add(hop);
        }
        if (ips.isNotEmpty) {
          lastIp = ips.values.last;
          lastHop = hop;
        }
        if (error != null &&
            !error.group(0)!.toLowerCase().contains('timed out')) {
          rejected.add(hop);
          admin |=
              const {
                '!X',
                'administratively prohibited',
              }.contains(error.group(0)!.toUpperCase()) ||
              error.group(0)!.toLowerCase() == 'administratively prohibited';
        }
        if (timing &&
            error == null &&
            ips.length == 1 &&
            ips.containsKey(key)) {
          reached = true;
        }
      }
      if (rowCount == 0) {
        add(
          'No hop rows were included. Paste the numbered hop rows below the trace header.',
          'لا توجد صفوف قفزات مقروءة. أرسل الصفوف المرقمة أسفل عنوان التتبّع.',
        );
      } else if (reached) {
        add(
          'The target responded at $target in this trace. This is not proof the application works.',
          'استجابت الوجهة $target في هذا التتبّع، لكن ذلك لا يثبت أن التطبيق يعمل.',
        );
      } else {
        final last = lastIp == null
            ? ''
            : ' Last reported address: $lastIp (hop $lastHop).';
        final lastAr = lastIp == null
            ? ''
            : ' آخر عنوان ظاهر: $lastIp (القفزة $lastHop).';
        add(
          'Reaching the target is not confirmed by the pasted trace.$last',
          'لا تؤكد هذه المخرجات الوصول إلى الوجهة.$lastAr',
        );
      }
      if (blank.isNotEmpty) {
        final hops = blank.join(', ');
        if (reached) {
          add(
            'Intermediate hop(s) $hops did not reply; those gaps did not stop these probes from reaching the target.',
            'لم تستجب القفزات الوسيطة $hops، لكن ذلك لم يمنع هذه المسابر من الوصول إلى الوجهة.',
          );
        } else {
          add(
            'No reply shown at hop(s) $hops. A timeout alone does not identify a broken device.',
            'لا يظهر رد عند القفزات $hops. انتهاء المهلة وحده لا يحدد جهازاً معطلاً.',
          );
        }
      }
      if (rejected.isNotEmpty) {
        final hops = rejected.join(', ');
        add(
          admin
              ? 'An administrative rejection was reported at hop(s) $hops for at least one probe.'
              : 'An error response was reported at hop(s) $hops for at least one probe.',
          admin
              ? 'ظهرت رسالة رفض إداري عند القفزات $hops لمسبار واحد على الأقل.'
              : 'ظهر رد خطأ عند القفزات $hops لمسبار واحد على الأقل.',
        );
      }
      next.add(
        isWindows
            ? 'tracert -d <destination>'
            : isCisco
            ? 'traceroute <destination>'
            : 'traceroute -n <destination>',
      );
    }
    return (
      command: command,
      vendor: vendor,
      findings: en,
      arabicFindings: ar,
      nextCommands: next,
    );
  }
}
