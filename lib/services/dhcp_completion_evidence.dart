/// Read-only DHCPv4 initial lease negotiation (RFC 2131 sections 3.1, 4.3.2).
/// In particular a packet capture never proves that an endpoint bound a lease.
abstract final class DhcpCompletionEvidence {
  static const _prefix = 'dhcp lease trace:';
  static final _space = RegExp(r'\s+');
  static final _xid = RegExp(r'^0x[0-9a-f]{1,8}$');
  static final _mac = RegExp(r'^[0-9a-f]{2}(?::[0-9a-f]{2}){5}$');
  static final _octet = RegExp(r'^(0|[1-9][0-9]{0,2})$');
  static const _zero = '0.0.0.0';

  static Map<String, String>? _fields(
    Iterable<String> tokens,
    Set<String> keys,
  ) {
    final result = <String, String>{};
    for (final token in tokens) {
      final p = token.split('=');
      if (p.length != 2 ||
          p[1].isEmpty ||
          !keys.contains(p[0]) ||
          result.containsKey(p[0])) {
        return null;
      }
      result[p[0]] = p[1];
    }
    return result;
  }

  static int? _id(String? s) => s != null && _xid.hasMatch(s)
      ? int.parse(s.substring(2), radix: 16)
      : null;
  static bool _client(String? s) =>
      s != null &&
      _mac.hasMatch(s) &&
      s != '00:00:00:00:00:00' &&
      int.parse(s.substring(0, 2), radix: 16).isEven;
  static bool _host(String? val) {
    if (val == null) return false;
    final parts = val.split('.');
    if (parts.length != 4 ||
        parts.any((s) => !_octet.hasMatch(s) || int.parse(s) > 255)) {
      return false;
    }
    final n = int.parse(parts.first);
    return n > 0 && n < 224 && n != 127;
  }

  static int? _lease(String? value) {
    if (value == null || !RegExp(r'^[0-9]{1,10}$').hasMatch(value)) return null;
    final n = int.parse(value);
    return n > 0 && n <= 0xffffffff ? n : null;
  }

  static String? reply(String raw, {required bool arabic}) {
    final input = raw.trim();
    if (input.length < _prefix.length ||
        input.substring(0, _prefix.length).toLowerCase() != _prefix) {
      return null;
    }
    String t(String en, String ar) => arabic ? ar : en;
    String invalid() => t(
      'Cannot correlate this capture. Use one chronological DHCP lease trace with xid and chaddr in its heading and on every client/server row; check packet fields.',
      'تعذرت مطابقة الالتقاط. رتّب الرسائل زمنياً، وضع xid وchaddr في العنوان وفي كل سطر client أو server وتحقّق من حقول الحزمة.',
    );
    String conflict() => t(
      'Conflicting or out-of-order packets for this transaction. Provide one time-ordered exchange; no lease outcome inferred.',
      'توجد رسائل متعارضة أو غير مرتبة لهذه المعاملة. أرسل حزم تبادل واحد بترتيبها الزمني؛ لا يمكن استنتاج نتيجة الإيجار.',
    );
    if (input.length > 16384) return invalid();
    final lines = input
        .toLowerCase()
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (lines.length > 100) return invalid();
    final head = _fields(
      lines.first.substring(_prefix.length).trim().split(_space),
      {'xid', 'chaddr'},
    );
    final xid = _id(head?['xid']), mac = head?['chaddr'];
    if (xid == null || !_client(mac)) return invalid();
    final offers = <(String, String)>{};
    (String, String)? selection;
    var priorOffer = false,
        requestAtServer = false,
        otherReply = false,
        clientReply = false;
    var matchingRows = 0;
    String? decision;
    int? duration;
    for (final line in lines.skip(1)) {
      final p = line.split(_space);
      if (p.length < 4 || !{'client', 'server'}.contains(p[0])) {
        return invalid();
      }
      final kind = p[1].replaceFirst(RegExp(r'^dhcp'), '');
      final keys = switch (kind) {
        'discover' => <String>{},
        'offer' || 'ack' || 'nak' => {'server-id', 'yiaddr', 'lease'},
        'request' => {'server-id', 'requested-ip', 'ciaddr'},
        _ => null,
      };
      if (keys == null) return invalid();
      final f = _fields(p.skip(2), {'xid', 'chaddr', ...keys});
      final packetId = _id(f?['xid']);
      if (f == null || packetId == null || !_client(f['chaddr'])) {
        return invalid();
      }
      if (packetId != xid || f['chaddr'] != mac) continue;
      matchingRows++;
      final server = f['server-id'], addr = f['yiaddr'];
      final onClient = p[0] == 'client';
      if (kind == 'discover') {
        if (selection != null || decision != null) return conflict();
        continue;
      }
      if (kind == 'request') {
        final ip = f['requested-ip'];
        if (f['ciaddr'] != _zero || !_host(server) || !_host(ip)) {
          return t(
            'An initial SELECTING request needs ciaddr=0.0.0.0, selected server-id and requested-ip. Do not interpret renewal, rebinding or reboot as selecting an offer.',
            'يتطلّب طلب SELECTING الأولي ciaddr=0.0.0.0 ومعرّف الخادم المختار والعنوان المطلوب. لا يُفسّر التجديد أو إعادة الربط أو إعادة التشغيل على أنه اختيار عرض.',
          );
        }
        final pair = (server!, ip!);
        if ((selection != null && selection != pair) || decision != null) {
          return conflict();
        }
        // A late OFFER cannot explain the original REQUEST.
        if (selection == null) priorOffer = offers.contains(pair);
        selection = pair;
        requestAtServer |= !onClient;
        continue;
      }
      if (!_host(server)) return invalid();
      if (kind == 'offer') {
        if (!_host(addr) ||
            (f.containsKey('lease') && _lease(f['lease']) == null)) {
          return invalid();
        }
        offers.add((server!, addr!));
        continue;
      }
      if (selection == null) {
        return t(
          'ACK/NAK appears without a preceding matching SELECTING REQUEST. Capture the request first; the server choice and outcome are unknown.',
          'تظهر ACK/NAK دون طلب REQUEST مطابق سابق. التقط الطلب أولاً؛ لا يمكن إثبات الخادم المختار أو نتيجة الإيجار.',
        );
      }
      if (server != selection.$1) {
        otherReply = true;
        continue;
      }
      final lease = _lease(f['lease']);
      if (kind == 'ack' && (addr != selection.$2 || lease == null)) {
        return t(
          'The ACK does not support the requested lease. Verify yiaddr against requested-ip and a positive 32-bit lease (option 51). No success inferred.',
          'لا يثبت ACK الإيجار المطلوب. طابق yiaddr مع requested-ip وتحقّق من مدة إيجار موجبة من 32 بت (الخيار 51). لا يمكن إثبات النجاح.',
        );
      }
      if (kind == 'nak' && (addr != _zero || f.containsKey('lease'))) {
        return invalid();
      }
      if (decision != null && (decision != kind || duration != lease)) {
        return conflict();
      }
      decision = kind;
      duration = lease;
      clientReply |= onClient;
    }
    if (selection == null) {
      if (matchingRows == 0) {
        return t(
          'No packets match both xid and chaddr. No lease outcome inferred.',
          'لا توجد حزم تطابق xid وchaddr معاً. لا يمكن استنتاج نتيجة الإيجار.',
        );
      }
      return t(
        'No matching SELECTING REQUEST was observed. An OFFER alone does not identify the chosen server.',
        'لم يُرصد REQUEST مطابق في حالة SELECTING. لا يبيّن العرض وحده أي خادم اختاره العميل.',
      );
    }
    final (server, ip) = selection;
    final parts = <String>[
      t(
        'REQUEST selected $server for $ip.',
        'حدّد REQUEST الخادم $server للعنوان $ip.',
      ),
      if (priorOffer)
        t(
          'A matching prior OFFER was captured.',
          'رُصد عرض OFFER مطابق قبل الطلب.',
        )
      else
        t(
          'The matching prior OFFER was not captured.',
          'لم يُرصد عرض OFFER مطابق قبل الطلب.',
        ),
    ];
    if (decision == null) {
      parts.add(
        t('No matching ACK/NAK was observed.', 'لم يُرصد رد ACK/NAK مطابق.'),
      );
      if (otherReply) {
        parts.add(
          t(
            'A reply from a different server is not confirmation.',
            'لا يشكّل رد خادم آخر تأكيداً.',
          ),
        );
      }
      parts.add(
        requestAtServer
            ? t(
                'Check the selected server’s response capture.',
                'افحص التقاط الرد من الخادم المختار.',
              )
            : t(
                'Check whether the REQUEST reached the selected server.',
                'تحقّق ممّا إذا كان REQUEST قد وصل إلى الخادم المختار.',
              ),
      );
    } else {
      final where = clientReply
          ? t('client-side', 'بجانب العميل')
          : t('server-side only', 'بجانب الخادم فقط');
      if (decision == 'nak') {
        parts.add(
          t(
            'NAK observed ($where): the selected server rejected the request. Its cause is not shown.',
            'رُصد NAK ($where): رفض الخادم المختار الطلب. السبب غير ظاهر.',
          ),
        );
        parts.add(
          clientReply
              ? t(
                  'Check for subsequent client discovery.',
                  'تحقّق من الاستكشاف التالي لدى العميل.',
                )
              : t(
                  'Check whether the NAK reached the client.',
                  'تحقّق من وصول NAK إلى العميل.',
                ),
        );
      } else {
        final time = duration == 0xffffffff
            ? t('infinite', 'غير محدودة')
            : t('$duration s', '$duration ثانية');
        parts.add(
          t(
            'Matching ACK observed ($where); lease duration: $time.',
            'رُصد ACK مطابق ($where)؛ مدة الإيجار: $time.',
          ),
        );
        parts.add(
          clientReply
              ? t(
                  'Check the client’s installed address and lease state.',
                  'تحقّق من العنوان المثبّت وحالة الإيجار لدى العميل.',
                )
              : t(
                  'Capture on the client side, then verify its lease state.',
                  'التقط الرسائل بجانب العميل ثم افحص حالة الإيجار لديه.',
                ),
        );
        parts.add(
          t(
            'An ACK alone does not prove client acceptance.',
            'لا يثبت ACK وحده قبول العميل.',
          ),
        );
      }
    }
    return parts.join(' ');
  }
}
