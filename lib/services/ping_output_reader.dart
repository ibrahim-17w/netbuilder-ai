import 'ipv6_tools.dart';

typedef PingOutputReport = ({
  String vendor,
  List<String> findings,
  List<String> arabicFindings,
  List<String> nextCommands,
  Set<String> factTags,
});

/// Separates the echo reply, ICMP error, and command summary in a pasted ping.
abstract final class PingOutputReader {
  static final _header = RegExp(
    r'^[ \t]*(Pinging|PING|Sending[ \t]+\d+,[ \t]*\d+-byte[ \t]+ICMP[ \t]+Echos[ \t]+to)'
    r'[ \t]+([^\r\n]*(?:bytes|timeout[ \t]+is)[^\r\n]*)$',
    caseSensitive: false,
    multiLine: true,
  );
  static final _windowsCounts = RegExp(
    r'Packets:\s*Sent\s*=\s*(\d+),\s*Received\s*=\s*(\d+)(?:,\s*Lost\s*=\s*(\d+))?',
    caseSensitive: false,
  );
  static final _linuxCounts = RegExp(
    r'^[ \t]*(\d+)[ \t]+packets?[ \t]+transmitted,[ \t]+(\d+)[ \t]+(?:packets?[ \t]+)?received\b',
    caseSensitive: false,
    multiLine: true,
  );
  static final _ciscoCounts = RegExp(
    r'Success\s+rate\s+is\s+(\d+)\s+percent(?:\s*\((\d+)/(\d+)\))?',
    caseSensitive: false,
  );
  static final _address = RegExp(
    r'(?<![\w:.])(?:[0-9a-f:.]*:[0-9a-f:.]+(?:%[A-Za-z0-9_.-]+)?'
    r'|(?:\d{1,3}\.){3}\d{1,3})(?![\w:.])',
    caseSensitive: false,
  );
  static final _windowsReply = RegExp(
    r'^[ \t]*Reply from (.+?):[ \t]+(.+)$',
    caseSensitive: false,
  );
  static final _linuxReply = RegExp(
    r'^[ \t]*\d+[ \t]+bytes from[ \t]+(.+?)[ \t]*:[ \t]+(.+)$',
    caseSensitive: false,
  );
  static final _linuxError = RegExp(
    r'^[ \t]*From[ \t]+(.+?)[ \t]+icmp_seq=\d+[ \t]+(.+)$',
    caseSensitive: false,
  );
  static final _error = RegExp(
    r'\b(?:unreachable|time to live exceeded|time exceeded|hop limit exceeded|packet too big|fragmentation needed|administratively prohibited|general failure)\b',
    caseSensitive: false,
  );
  static final _echo = RegExp(
    r'\b(?:bytes=\d+|ttl=\d+|hlim=\d+|time[=<]\s*[\d.]+)',
    caseSensitive: false,
  );
  static final _timeout = RegExp(
    r'^[ \t]*Request timed out\.?\s*$',
    caseSensitive: false,
  );

  static String? _ipKey(String address) {
    if (address.contains(':')) {
      final normalized = Ipv6Tools.expand(address);
      if (normalized == null) return null;
      final zone = address.indexOf('%');
      return zone < 0 ? normalized : '$normalized%PLACEHOLDER';
    }
    final parts = address.split('.');
    if (parts.length != 4 || parts.any((p) => (int.tryParse(p) ?? 999) > 255)) {
      return null;
    }
    return parts.map(int.parse).join('.');
  }

  static String? _ipIn(String value) => _address
      .allMatches(value)
      .map((m) => m.group(0)!)
      .where((ip) => _ipKey(ip) != null)
      .lastOrNull;

  static PingOutputReport? analyze(String text) {
    final headers = _header.allMatches(text).toList();
    final windows = _windowsCounts.allMatches(text).toList();
    final linux = _linuxCounts.allMatches(text).toList();
    final cisco = _ciscoCounts.allMatches(text).toList();
    if (headers.isEmpty && windows.isEmpty && linux.isEmpty && cisco.isEmpty) {
      return null;
    }
    final label = headers.firstOrNull?.group(1) ?? '';
    final vendor = label.toLowerCase() == 'pinging' || windows.isNotEmpty
        ? 'Windows'
        : label.toLowerCase() == 'ping' || linux.isNotEmpty
        ? 'Linux'
        : 'Cisco IOS';
    final en = <String>[];
    final ar = <String>[];
    final next = <String>[];
    final facts = <String>{};
    void add(String english, String arabic) {
      en.add(english);
      ar.add(arabic);
    }

    PingOutputReport report() => (
      vendor: vendor,
      findings: en,
      arabicFindings: ar,
      nextCommands: next,
      factTags: facts,
    );
    if (headers.length > 1 ||
        windows.length + linux.length + cisco.length > 1) {
      add(
        'The paste combines multiple ping tests. Paste one direction and destination at a time.',
        'تجمع المخرجات عدة اختبارات ping. أرسل اختباراً واحداً باتجاه واحد ووجهة واحدة.',
      );
      return report();
    }

    final target = _ipIn(headers.firstOrNull?.group(2) ?? '');
    final targetKey = target == null ? null : _ipKey(target);
    final echoes = <String, String>{};
    final errors = <(String?, String)>{};
    var timedOut = false;
    for (final raw in text.split('\n')) {
      final line = raw.trim();
      final hostReply =
          _windowsReply.firstMatch(line) ?? _linuxReply.firstMatch(line);
      final errorReply = hostReply ?? _linuxError.firstMatch(line);
      if (errorReply != null) {
        final address = _ipIn(errorReply.group(1)!);
        final details = errorReply.group(2)!;
        final failure = _error.firstMatch(details);
        if (failure != null) {
          errors.add((address, failure.group(0)!));
        } else if (hostReply != null &&
            address != null &&
            (_linuxReply.hasMatch(line) || _echo.hasMatch(details))) {
          echoes[_ipKey(address)!] = address;
        }
      } else if (_timeout.hasMatch(line)) {
        timedOut = true;
      } else {
        final failure = _error.firstMatch(line);
        if (failure != null &&
            RegExp(
              r'^(?:Destination|General failure|Packet too big)\b',
              caseSensitive: false,
            ).hasMatch(line)) {
          errors.add((null, failure.group(0)!));
        }
      }
    }
    final win = windows.firstOrNull;
    final lin = linux.firstOrNull;
    final ios = cisco.firstOrNull;
    final sent = int.tryParse(
      win?.group(1) ?? lin?.group(1) ?? ios?.group(3) ?? '',
    );
    final received = int.tryParse(
      win?.group(2) ?? lin?.group(2) ?? ios?.group(2) ?? '',
    );
    final lost = int.tryParse(win?.group(3) ?? '');
    final percent = int.tryParse(ios?.group(1) ?? '');
    final inconsistent =
        (sent != null &&
            received != null &&
            (received > sent ||
                (lost != null && sent - received != lost) ||
                (percent != null &&
                    sent > 0 &&
                    ((received * 100 / sent) - percent).abs() >= 1))) ||
        (received == 0 && echoes.isNotEmpty) ||
        (percent != null && percent > 100);
    if (inconsistent) {
      add(
        'The echo lines and packet counters do not agree. Paste the complete output before interpreting it.',
        'لا تتطابق أسطر الردود مع عدادات الحزم. أرسل المخرجات الكاملة قبل تفسيرها.',
      );
      return report();
    }

    for (final (address, failure) in errors.take(8)) {
      final source = address == null ? '' : ' reported by $address';
      final sourceAr = address == null ? '' : ' من $address';
      add(
        'ICMP error$source: $failure. This is not proof the target answered.',
        'ظهر خطأ ICMP$sourceAr: $failure. هذا لا يثبت أن الوجهة استجابت.',
      );
    }
    if (targetKey != null && echoes.containsKey(targetKey)) {
      add(
        'The target returned an echo reply from $target. That does not prove an application port works.',
        'استلم الاختبار ردّ الصدى من الوجهة $target. هذا لا يثبت أن منفذ التطبيق يعمل.',
      );
    } else if (echoes.isNotEmpty) {
      final senders = echoes.values.join(', ');
      add(
        'Echo reply shown from $senders; the pasted evidence does not confirm an echo from the requested address.',
        'ظهر ردّ الصدى من $senders؛ لا تثبت المخرجات وجود رد من العنوان المطلوب.',
      );
    }
    if (sent != null && received != null) {
      add(
        'The pasted counters report $received of $sent received. Counters alone do not identify the responding device.',
        'تعرض العدادات استلام $received من $sent. لا تحدد العدادات وحدها الجهاز الذي أرسل الرد.',
      );
    } else if (percent != null) {
      add(
        'The device reports $percent% successful probes in this summary.',
        'يعرض الجهاز نسبة نجاح $percent% للمسابر في هذا الملخص.',
      );
    }
    if (timedOut ||
        (sent != null && received != null && received < sent) ||
        percent == 0) {
      if (timedOut ||
          (sent != null && sent > 0 && received == 0) ||
          percent == 0) {
        facts.add('ping_timeout');
      }
      add(
        'The output shows a timeout or loss. Check the source and destination, the gateway if relevant, and the return route. This does not identify the fault on its own.',
        'تُظهر المخرجات مهلة منتهية أو فقد حزم. تحقق من المصدر والوجهة والبوابة عند الحاجة ومسار العودة. لا تحدد هذه النتيجة العطل وحدها.',
      );
      next.add(
        vendor == 'Windows'
            ? 'tracert -d <destination>'
            : vendor == 'Linux'
            ? 'ip route get <destination> from <source>'
            : 'show ip route <destination>',
      );
    } else if (en.isEmpty) {
      add(
        'No reply lines and no packet counts were included. Paste the replies or sent/received summary.',
        'لا توجد أسطر رد أو عدادات حزم. أرسل الردود أو ملخص المرسل والمستلم.',
      );
    }
    return report();
  }
}
