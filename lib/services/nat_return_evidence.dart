import 'network_tools.dart';

typedef _Endpoint = ({String ip, int port});
typedef _Translation = ({
  String protocol,
  _Endpoint insideGlobal,
  _Endpoint insideLocal,
  _Endpoint outsideLocal,
  _Endpoint outsideGlobal,
});

/// Offline comparison of a specific IPv4 TCP/UDP flow with pasted Cisco IOS
/// XE NAT output. A translation entry is not packet or application evidence.
abstract final class NatReturnEvidence {
  static final _scope = RegExp(
    r'^NAT return review:\s*([\w.-]{1,48}) network=([\w.-]{1,48}) vrf=([\w.-]{1,48}) at=(\S+)$',
    caseSensitive: false,
  );
  static final _flow = RegExp(
    r'^Inside flow:\s*(tcp|udp) (\S+) -> (\S+) at=(\S+)$',
    caseSensitive: false,
  );
  static final _tableScope = RegExp(
    r'^NAT table:\s*network=([\w.-]{1,48}) at=(\S+)$',
    caseSensitive: false,
  );
  static final _tableCommand = RegExp(
    r'^([\w.-]{1,48})#\s*show ip nat translations(?: vrf ([\w.-]{1,48}))?$',
    caseSensitive: false,
  );
  static final _tableHeader = RegExp(
    r'^Pro\s+Inside global\s+Inside local\s+Outside local\s+Outside global$',
    caseSensitive: false,
  );
  static final _packet = RegExp(
    r'^(Outside|Inside) reply:\s*device=([\w.-]{1,48}) network=([\w.-]{1,48}) vrf=([\w.-]{1,48}) at=(\S+) (tcp|udp) (\S+) -> (\S+)$',
    caseSensitive: false,
  );
  static final _endpoint = RegExp(r'^([\d.]+):([1-9]\d{0,4})$');
  static final _otherEndpoint = RegExp(
    r'^\d{1,3}(?:\.\d{1,3}){3}(?::\d{1,5})?$',
  );
  static final _time = RegExp(r'^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$');
  static final _spaces = RegExp(r'\s+');
  static final _total = RegExp(
    r'^Total number of translations:\s*(\d+)$',
    caseSensitive: false,
  );
  static const _source =
      'https://www.cisco.com/c/en/us/td/docs/switches/lan/catalyst9600/software/release/17-9/command_reference/b_179_9600_cr/ip_addressing_services_commands.html';

  static DateTime? _instant(String raw) {
    if (!_time.hasMatch(raw)) return null;
    final at = DateTime.tryParse(raw);
    return at?.toIso8601String().replaceFirst('.000Z', 'Z') == raw ? at : null;
  }

  static bool _within(DateTime review, DateTime? observed) =>
      observed != null &&
      !observed.isAfter(review) &&
      review.difference(observed) <= const Duration(seconds: 60);

  static _Endpoint? _address(String raw) {
    final m = _endpoint.firstMatch(raw);
    if (m == null) return null;
    final addr = NetworkTools.ipToInt(m[1]!);
    final port = int.parse(m[2]!);
    if (addr == null || NetworkTools.intToIp(addr) != m[1] || port > 65535) {
      return null;
    }
    final first = addr >> 24;
    if (first == 0 || first == 127 || first >= 224) return null;
    return (ip: m[1]!, port: port);
  }

  static String _format(_Endpoint e) => '${e.ip}:${e.port}';

  static String? reply(String raw, {required bool arabic}) {
    String t(String en, String ar) => arabic ? ar : en;
    if (!raw.trimLeft().toLowerCase().startsWith('nat return review:')) {
      return null;
    }
    String guide() => t(
      'Use NAT return review: R1 network=lab vrf=BLUE at=<UTC>. Add Inside flow: tcp <inside-local-ip:port> -> <outside-local-ip:port> at=<UTC>, then NAT table: network=lab at=<UTC> and the full named R1#show ip nat translations vrf BLUE table. Use vrf=global with the unqualified command, or optionally add Outside reply: / Inside reply: with device=R1 network=lab vrf=BLUE at=<UTC> tcp <source> -> <destination>. Capture within one minute before or at the review time.',
      'أرسل المعاملة بتنسيق NAT return review مع تدفق Inside flow، وجدول NAT table من الجهاز وVRF نفسيهما، ولقطات Outside reply أو Inside reply عند توفرها ضمن دقيقة واحدة قبل وقت المراجعة.',
    );
    String tableUnknown() => t(
      'The NAT snapshot is ambiguous or incomplete. Provide one unfiltered, non-verbose table from the named device and the exact routing context, with all five columns. No mapping inferred.',
      'لقطة NAT غير مكتملة أو ملتبسة. أرسل جدولاً واحداً كاملاً غير مفصّل من الجهاز وVRF المحددين، بالأعمدة الخمسة كافة. لم يُستنتج أي تحويل.',
    );
    if (raw.length > 20000) return guide();
    final lines = raw
        .trim()
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.length < 5 || lines.length > 320) return guide();
    final scope = _scope.firstMatch(lines.first);
    final flow = _flow.firstMatch(lines[1]);
    final table = _tableScope.firstMatch(lines[2]);
    final command = _tableCommand.firstMatch(lines[3]);
    if (scope == null || flow == null || table == null) return guide();
    final router = scope[1]!, network = scope[2]!, vrf = scope[3]!;
    final now = _instant(scope[4]!);
    final began = _instant(flow[4]!);
    final tableAt = _instant(table[2]!);
    final source = _address(flow[2]!), destination = _address(flow[3]!);
    final protocol = flow[1]!.toLowerCase();
    if (now == null ||
        !_within(now, began) ||
        source == null ||
        destination == null ||
        source == destination) {
      return guide();
    }
    if (command == null || !_tableHeader.hasMatch(lines[4])) {
      return tableUnknown();
    }
    if (command[1]!.toLowerCase() != router.toLowerCase() ||
        table[1] != network ||
        !_within(now, tableAt) ||
        tableAt!.isBefore(began!) ||
        (vrf == 'global' ? command[2] != null : command[2] != vrf)) {
      return t(
        'The table is from a different device, network, VRF or time window. Don’t borrow a NAT mapping from another scope.',
        'جدول NAT من جهاز أو شبكة أو VRF أو فترة زمنية مختلفة؛ لا تستخدم تحويل جهة أخرى.',
      );
    }
    final translations = <_Translation>[];
    final packetLines = <String>[];
    var ignoredRows = 0, rowCount = 0;
    int? declaredCount;
    for (final line in lines.skip(5)) {
      if (RegExp(
        r'^(?:Outside|Inside) reply:',
        caseSensitive: false,
      ).hasMatch(line)) {
        packetLines.add(line);
        continue;
      }
      if (packetLines.isNotEmpty || declaredCount != null) {
        return tableUnknown();
      }
      final summary = _total.firstMatch(line);
      if (summary != null) {
        declaredCount = int.tryParse(summary[1]!);
        if (declaredCount == null) return tableUnknown();
        continue;
      }
      final row = line.split(_spaces);
      if (row.length != 5) return tableUnknown();
      final kind = row.first.toLowerCase();
      rowCount++;
      if (!const {'udp', 'tcp'}.contains(kind)) {
        if (!const {'icmp', '---'}.contains(kind) ||
            !row
                .skip(1)
                .every(
                  (value) => value == '---' || _otherEndpoint.hasMatch(value),
                )) {
          return tableUnknown();
        }
        ignoredRows++;
        continue;
      }
      final insideGlobal = _address(row[1]),
          insideLocal = _address(row[2]),
          outsideLocal = _address(row[3]),
          outsideGlobal = _address(row[4]);
      if (insideGlobal == null ||
          insideLocal == null ||
          outsideLocal == null ||
          outsideGlobal == null) {
        return tableUnknown();
      }
      translations.add((
        protocol: kind,
        insideGlobal: insideGlobal,
        insideLocal: insideLocal,
        outsideLocal: outsideLocal,
        outsideGlobal: outsideGlobal,
      ));
    }
    if (declaredCount != null && declaredCount != rowCount) {
      return tableUnknown();
    }
    final forward = translations
        .where(
          (r) =>
              r.protocol == protocol &&
              r.insideLocal == source &&
              r.outsideLocal == destination,
        )
        .toList();
    if (forward.isEmpty) {
      return t(
        'No exact $protocol translation for ${_format(source)} -> ${_format(destination)} in this pasted snapshot on $router / $vrf. This does not establish whether a mapping existed earlier or a reply was dropped.',
        'لا يوجد تحويل $protocol مطابق لـ ${_format(source)} -> ${_format(destination)} في هذه اللقطة على $router / $vrf. لا يثبت هذا ما إذا كان التحويل موجوداً سابقاً أو أن الرد أُسقط.',
      );
    }
    if (forward.length != 1) {
      return t(
        'Multiple translation rows match the inside flow; no unique mapping or return tuple inferred.',
        'تطابق عدة صفوف التدفق الداخلي؛ لا يمكن تحديد تحويل أو عنونة عودة فريدة.',
      );
    }
    final row = forward.single;
    final reverse = translations
        .where(
          (r) =>
              r.protocol == protocol &&
              r.insideGlobal == row.insideGlobal &&
              r.outsideGlobal == row.outsideGlobal,
        )
        .length;
    final outside =
        '${_format(row.outsideGlobal)} -> ${_format(row.insideGlobal)}';
    final inside =
        '${_format(row.outsideLocal)} -> ${_format(row.insideLocal)}';
    final out = [
      t(
        'Observed table on $router, network $network, VRF $vrf, at ${table[2]}:',
        'الجدول المرصود على $router، الشبكة $network، VRF $vrf، في ${table[2]}:',
      ),
      '$protocol ${_format(row.insideGlobal)} ${_format(row.insideLocal)} ${_format(row.outsideLocal)} ${_format(row.outsideGlobal)}',
      t(
        'Expected outside reverse tuple: $protocol $outside.',
        'عنونة العودة الخارجية المتوقعة: $protocol $outside.',
      ),
      if (reverse == 1)
        t(
          'Expected inside reverse tuple after translation: $protocol $inside.',
          'عنونة العودة الداخلية المتوقعة بعد التحويل: $protocol $inside.',
        )
      else
        t(
          'The outside reverse tuple matches more than one table row; the destination after reverse translation cannot be established uniquely.',
          'تطابق عنونة العودة الخارجية أكثر من صف؛ لا يمكن إثبات الوجهة الداخلية بعد التحويل.',
        ),
      if (ignoredRows > 0)
        t(
          '$ignoredRows address-only or non-TCP/UDP row(s) were not used.',
          'لم يُستخدم $ignoredRows من الصفوف بلا منافذ أو من بروتوكولات أخرى.',
        ),
    ];
    final packetChecks = <String, ({DateTime at, bool matches})>{};
    final repeated = <String>{};
    for (final line in packetLines) {
      final p = _packet.firstMatch(line);
      final at = p == null ? null : _instant(p[5]!);
      final from = p == null ? null : _address(p[7]!);
      final to = p == null ? null : _address(p[8]!);
      if (p == null ||
          !_within(now, at) ||
          at!.isBefore(began) ||
          from == null ||
          to == null ||
          p[2]!.toLowerCase() != router.toLowerCase() ||
          p[3] != network ||
          p[4] != vrf) {
        out.add(
          t(
            'One reply observation was not used: its fields, device, network, VRF or capture time did not match.',
            'لم يُستخدم أحد مشاهدات الرد: الحقول أو الجهاز أو الشبكة أو VRF أو وقت الالتقاط غير مطابقة.',
          ),
        );
        continue;
      }
      final side = p[1]!.toLowerCase();
      if (packetChecks.containsKey(side)) repeated.add(side);
      final matchProtocol = p[6]!.toLowerCase() == protocol;
      final matches =
          matchProtocol &&
          (side == 'outside'
              ? from == row.outsideGlobal && to == row.insideGlobal
              : from == row.outsideLocal && to == row.insideLocal);
      packetChecks[side] = (at: at, matches: matches);
    }
    final outsideReply = packetChecks['outside'],
        insideReply = packetChecks['inside'];
    for (final side in ['outside', 'inside']) {
      final seen = packetChecks[side],
          label = side == 'outside' ? 'الخارجية' : 'الداخلية';
      if (seen == null) continue;
      if (repeated.contains(side)) {
        out.add(
          t(
            'Multiple scoped $side reply rows; not used for a unique capture comparison.',
            'توجد عدة مشاهدات عودة $label؛ لم تُستخدم لمقارنة التقاط فريدة.',
          ),
        );
      } else if (seen.matches && (side == 'outside' || reverse == 1)) {
        out.add(
          t(
            'A matching reverse tuple is observed at the $side capture point.',
            'رُصدت عنونة عودة مطابقة عند نقطة الالتقاط $label.',
          ),
        );
      } else if (seen.matches) {
        out.add(
          t(
            'Matching inside tuple observed, but attribution to this ambiguous outside translation is not established.',
            'رُصدت عنونة داخلية مطابقة، لكن ارتباطها بهذا التحويل الخارجي الملتبس غير مثبت.',
          ),
        );
      } else {
        out.add(
          t(
            'The observed $side reply tuple does not match the expected protocol, endpoints and ports.',
            'لا تطابق عنونة الرد المرصودة $label البروتوكول والطرفين والمنافذ المتوقعة.',
          ),
        );
      }
    }
    if (outsideReply == null ||
        !outsideReply.matches ||
        repeated.contains('outside')) {
      out.add(
        t(
          'Next: check the named NAT device’s outside interface for the exact expected reverse tuple.',
          'التالي: افحص واجهة NAT الخارجية على الجهاز المحدد لعنونة العودة المطابقة.',
        ),
      );
    } else if (reverse != 1 ||
        insideReply == null ||
        !insideReply.matches ||
        repeated.contains('inside')) {
      out.add(
        t(
          'Next: verify a unique reverse mapping and compare the inside capture in the same network and VRF.',
          'التالي: تحقّق من فرادة التحويل العكسي وقارن التقاط الواجهة الداخلية في الشبكة وVRF نفسيهما.',
        ),
      );
    } else if (insideReply.at.isBefore(outsideReply.at)) {
      out.add(
        t(
          'The inside observation precedes the outside observation; these captures cannot establish a single packet crossing NAT.',
          'تسبق المشاهدة الداخلية المشاهدة الخارجية؛ لا تثبت اللقطتان عبور الحزمة نفسها عبر NAT.',
        ),
      );
    }
    out.add(
      t(
        'A NAT table entry does not prove a reply returned. Matching tuples at capture points do not prove packet identity, delivery to a host, or an application response.',
        'لا يثبت إدخال جدول NAT عودة الرد. تطابق العنونة في نقاط الالتقاط لا يثبت هوية الحزمة أو وصولها إلى المضيف أو رد التطبيق.',
      ),
    );
    out.add('${t('Source', 'المصدر')}: $_source');
    return out.join('\n');
  }
}
