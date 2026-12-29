/// Reads existing wpa_supplicant control-interface logs. Geometry, signal
/// estimates, scan candidates and config alone cannot establish roaming.
abstract final class WifiRoamEvidence {
  static final _head = RegExp(
    r'^Wi-Fi roam review:\s*client=([\w.-]{1,40}) interface=([\w.-]{1,28}) session=([\w.-]{1,40}) profile=(\d{1,8}) at=(\S+)$',
    caseSensitive: false,
  );
  static final _row = RegExp(
    r'^(\S+) ([\w.-]{1,40})/([\w.-]{1,28}) session=([\w.-]{1,40}) (?:<\d{1,2}>\s*)?(CTRL-EVENT-.+)$',
  );
  static final _connected = RegExp(
    r'^CTRL-EVENT-CONNECTED - Connection to ([0-9a-fA-F:]{17}) completed \[id=(\d{1,8})(?: id_str=[^\]\r\n]{0,64})?\]$',
  );
  static final _disconnected = RegExp(
    r'^CTRL-EVENT-DISCONNECTED bssid=([0-9a-fA-F:]{17}) reason=(\d{1,5})(?: locally_generated=[01])?$',
  );
  static final _time = RegExp(r'^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$');
  static final _mac = RegExp(r'^[0-9a-f]{2}(?::[0-9a-f]{2}){5}$');
  static const _nonAssociationEvents = {
    'CTRL-EVENT-SCAN-STARTED',
    'CTRL-EVENT-SCAN-RESULTS',
    'CTRL-EVENT-BSS-ADDED',
    'CTRL-EVENT-BSS-REMOVED',
    'CTRL-EVENT-SIGNAL-CHANGE',
  };

  static DateTime? _at(String raw) {
    if (!_time.hasMatch(raw)) return null;
    final t = DateTime.tryParse(raw);
    return t?.toIso8601String().replaceFirst('.000Z', 'Z') == raw ? t : null;
  }

  static bool _unicast(String mac) =>
      _mac.hasMatch(mac) &&
      mac != '00:00:00:00:00:00' &&
      int.parse(mac.substring(0, 2), radix: 16).isEven;

  static String? reply(String raw, {required bool arabic}) {
    String t(String en, String ar) => arabic ? ar : en;
    if (!raw.trimLeft().toLowerCase().startsWith('wi-fi roam review:')) {
      return null;
    }
    String guide() => t(
      'Use Wi-Fi roam review: client=<name> interface=<wlan> session=<same-daemon-run> profile=<id> at=<UTC>. Paste ordered control-interface lines prefixed with <UTC> <client>/<interface> session=<same-daemon-run>, followed by the original CTRL-EVENT text. Include the completed connection before and after the suspected move.',
      'استخدم Wi-Fi roam review: client=<name> interface=<wlan> session=<same-daemon-run> profile=<id> at=<UTC>. رتّب سطور واجهة التحكم الممهورة بـ UTC والعميل والواجهة ومعرّف جلسة الخدمة، وألصق نص CTRL-EVENT الأصلي قبل الانتقال وبعده.',
    );
    if (raw.length > 12000) return guide();
    final lines = raw
        .trim()
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (lines.length > 80) return guide();
    final head = _head.firstMatch(lines.first);
    final now = _at(head?[5] ?? '');
    if (head == null || now == null) return guide();
    final ordered = <({DateTime at, String bssid, bool connected})>[];
    var ignored = 0;
    var boundary = false;
    DateTime? previous;
    for (final line in lines.skip(1)) {
      final row = _row.firstMatch(line);
      if (row == null) return guide();
      final at = _at(row[1]!);
      if (at == null ||
          row[2] != head[1] ||
          row[3] != head[2] ||
          at.isAfter(now) ||
          now.difference(at) > const Duration(minutes: 2)) {
        ignored++;
        continue;
      }
      if (row[4] != head[3]) {
        boundary = true;
        continue;
      }
      if (previous != null && at.isBefore(previous)) {
        return t(
          'The scoped event rows are out of order. No BSSID transition was inferred.',
          'الأحداث ضمن النطاق غير مرتبة زمنياً؛ لم يُستنتج انتقال بين نقطتي وصول.',
        );
      }
      previous = at;
      final event = row[5]!;
      if (_nonAssociationEvents.contains(event.split(' ').first)) {
        ignored++;
        continue;
      }
      final connected = _connected.firstMatch(event),
          disconnected = _disconnected.firstMatch(event);
      if (connected == null && disconnected == null ||
          (connected != null &&
              int.parse(connected[2]!) != int.parse(head[4]!))) {
        boundary = true;
        continue;
      }
      final mac = (connected ?? disconnected)![1]!.toLowerCase();
      if (!_unicast(mac)) return guide();
      ordered.add((at: at, bssid: mac, connected: connected != null));
    }
    if (boundary ||
        ordered.length > 3 ||
        (ordered.length == 3 && ordered[1].connected)) {
      return t(
        'A daemon/profile change, unsupported association event or extra transitions make this sequence ambiguous. Supply a single complete sequence from one supplicant session.',
        'وجود تغيير في الجلسة أو الملف أو حدث ارتباط غير مدعوم أو عدة انتقالات يجعل التسلسل ملتبساً. أرسل تسلسلاً واحداً كاملاً من جلسة واحدة.',
      );
    }
    if (ordered.length < 2 ||
        !ordered.first.connected ||
        !ordered.last.connected ||
        (ordered.length == 3 && ordered[1].bssid != ordered.first.bssid)) {
      return t(
        'No verified change of BSSID: need a completed connection before and after for the same client, interface and profile, with any disconnect matched to the previous BSSID. Scan/candidate events are not association evidence.',
        'لم يثبت تغيير BSSID: يلزم حدث اتصال مكتمل قبل الانتقال وبعده للعميل والواجهة والملف أنفسهم، مع مطابقة أي انقطاع لـ BSSID السابق. أحداث المسح ليست أدلة ارتباط.',
      );
    }
    final from = ordered.first.bssid, to = ordered.last.bssid;
    final out = [
      t(
        'Observed completed connections for ${head[1]}/${head[2]}, profile ${head[4]}: $from -> $to.',
        'اتصالات مكتملة مرصودة للعميل ${head[1]}/${head[2]}، الملف ${head[4]}: $from -> $to.',
      ),
      if (from != to)
        t(
          'The client changed BSSID within this profile. This does not distinguish seamless roaming from a reconnect.',
          'غيّر العميل BSSID ضمن هذا الملف. لا يميّز ذلك بين التجوال السلس وإعادة الاتصال.',
        )
      else
        t(
          'Both completions name the same BSSID; this is not evidence of a move to another AP.',
          'يشير حدثا الاكتمال إلى BSSID نفسه؛ هذا لا يثبت الانتقال إلى نقطة وصول أخرى.',
        ),
    ];
    if (ordered.length == 3) {
      final seconds = ordered.last.at.difference(ordered[1].at).inSeconds;
      out.add(
        seconds == 0
            ? t(
                'DISCONNECTED and CONNECTED occur in the same logged second; no finer interval can be measured.',
                'سُجّل الانقطاع والاتصال في الثانية نفسها؛ لا يمكن قياس فاصل أدق.',
              )
            : t(
                'Reported disconnect-to-connected interval: $seconds seconds. This is not measured traffic downtime.',
                'الفاصل بين الانقطاع والاتصال في السجل: $seconds ثانية. لا يقيس ذلك مدة تعطل حركة البيانات.',
              ),
      );
    } else {
      out.add(
        t(
          'No disconnect was shown between these completion events; the excerpt does not prove no interruption.',
          'لم يظهر انقطاع بين الحدثين؛ لا يثبت المقتطف استمرار الاتصال دون انقطاع.',
        ),
      );
    }
    if (ignored > 0) {
      out.add(
        t(
          '$ignored scan or off-scope row(s) were not used.',
          'لم يُستخدم $ignored من أحداث المسح أو السطور خارج النطاق.',
        ),
      );
    }
    out.add(
      t(
        'To check experience, compare timestamped traffic tests on the same client. These events do not establish a roam trigger, 802.11r use, or coverage.',
        'لفحص تجربة الاستخدام، قارن اختبارات مرور مؤرخة من العميل نفسه. لا تحدد هذه الأحداث سبب التجوال أو استخدام 802.11r أو التغطية.',
      ),
    );
    out.add(
      '${t('Source', 'المصدر')}: https://mail.w1.fi/wpa_supplicant/devel/ctrl_iface_page.html',
    );
    return out.join('\n');
  }
}
