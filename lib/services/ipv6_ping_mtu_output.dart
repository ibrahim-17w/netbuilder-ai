import 'dart:io';

/// Reads one English iputils IPv6 Echo transcript. Never runs the command.
abstract final class Ipv6PingMtuOutput {
  static final _header = RegExp(
    r'^PING\s+[^()\s]+\s*\(([^()\s]+)\)\s+(?:from\s+.+?\s+)?\s*(\d{1,5})\s+data bytes\s*$',
  );
  static final _ptb = RegExp(
    r'^From\s+(.+?)\s+icmp_seq=(\d{1,5})\s+Packet too big:\s+mtu[ :=]+(\d{1,10})\s*$',
    caseSensitive: false,
  );
  static final _local = RegExp(
    r'^(?:ping(?:6)?:\s+)?local error: message too long, mtu:\s*(\d{1,10})\s*$',
    caseSensitive: false,
  );
  static final _stop = RegExp(r'^---\s+.+\s+ping statistics\s+---$');
  static final _footer = RegExp(
    r'^(?:\d+ packets transmitted,|rtt |round-trip )',
  );
  static final _echo = RegExp(
    r'^\d+ bytes from\s+.+?\s+icmp_seq=(\d{1,5})\s+(?:ttl|hlim)=\d+\b.*$',
  );
  static bool _ipv6(String address) =>
      InternetAddress.tryParse(address.split('%').first)?.type ==
      InternetAddressType.IPv6;

  static String? reply(String raw, {required bool arabic}) {
    String say(String en, String ar) => arabic ? ar : en;
    final lines = raw
        .split('\n')
        .map((s) => s.trim())
        .where(
          (s) =>
              s.isNotEmpty &&
              !RegExp(r'^`{3}(?:text|console|bash)?$').hasMatch(s),
        )
        .toList();
    if (lines.length < 2 || lines.length > 125) return null;
    final starts = [
      for (var i = 0; i < lines.length; i++)
        if (lines[i].startsWith('PING ')) i,
    ];
    final introQuestion = RegExp(r'^.{1,160}[?؟]$');
    final commandLine = RegExp(r'^(?:\$\s*)?ping(?:6)?\s+[\w\s:%.\-]+$');
    if (starts.length != 1 || starts.single > 2) return null;
    final start = starts.single;
    if (start == 1 &&
        !introQuestion.hasMatch(lines.first) &&
        !commandLine.hasMatch(lines.first)) {
      return null;
    }
    if (start == 2 &&
        (!introQuestion.hasMatch(lines.first) ||
            !commandLine.hasMatch(lines[1]))) {
      return null;
    }
    final head = _header.firstMatch(lines[start]);
    if (head == null || !_ipv6(head[1]!)) return null;
    final data = int.parse(head[2]!);
    if (data > 65527) return null;
    final minimum = data + 48;
    final path = <int, Set<int>>{};
    final locals = <int>{};
    final delivered = <int>{};
    var footer = false;
    for (final line in lines.skip(start + 1)) {
      if (_stop.hasMatch(line)) {
        footer = true;
        continue;
      }
      if (footer) {
        if (!_footer.hasMatch(line)) return null;
        continue;
      }
      final hit = _ptb.firstMatch(line);
      final local = _local.firstMatch(line);
      final echo = _echo.firstMatch(line);
      if (hit != null) {
        final seq = int.parse(hit[2]!);
        if (seq > 65535) return null;
        final reporter = hit[1]!;
        final address =
            RegExp(r'\(([^()]+)\)$').firstMatch(reporter)?[1] ?? reporter;
        if (!_ipv6(address)) return null;
        path.putIfAbsent(seq, () => {}).add(int.parse(hit[3]!));
      } else if (local != null) {
        locals.add(int.parse(local[1]!));
      } else if (echo != null) {
        final seq = int.parse(echo[1]!);
        if (seq > 65535) return null;
        delivered.add(seq);
      } else {
        return null;
      }
    }
    if (path.isEmpty && locals.isEmpty) return null;
    final advertised = path.values.expand((s) => s).toSet().toList()..sort();
    final localValues = locals.toList()..sort();
    final out = [
      say(
        'IPv6 Echo data: $data bytes; the full unfragmented packet would be at least $minimum bytes including IPv6 and Echo headers, before any extension headers.',
        'بيانات فحص IPv6 Echo: $data بايت؛ حجم الحزمة الكاملة دون تجزئة $minimum بايت على الأقل مع ترويستي IPv6 وEcho، قبل أي ترويسات إضافية.',
      ),
      if (locals.isNotEmpty)
        say(
          'The sender reported a local size error (MTU field: ${localValues.join(', ')}). That alone is not proof of a new router response or where the limit originates.',
          'أبلغ المرسل عن خطأ حجم محلي (حقل MTU: ${localValues.join(', ')}). هذا وحده لا يثبت وصول رد جديد من موجّه أو مصدر الحد.',
        ),
    ];
    if (advertised.isNotEmpty) {
      final mtu = advertised.singleOrNull;
      if (path.keys.any(delivered.contains) ||
          delivered.isNotEmpty ||
          mtu == null) {
        out.add(
          say(
            'This run has mixed network evidence (advertised MTUs: ${advertised.join(', ')}). Keep results by sequence and check the path before assuming one limit.',
            'تتضمن هذه المحاولة أدلة متباينة (قيم MTU المعلنة: ${advertised.join(', ')}). افصل النتائج حسب رقم التسلسل قبل افتراض حد واحد.',
          ),
        );
      } else if (mtu < 1280) {
        out.add(
          say(
            'A network Packet Too Big message reports $mtu bytes, below the IPv6 minimum of 1280. Do not use it to calculate a usable size.',
            'أبلغت الشبكة في Packet Too Big عن $mtu بايت، أقل من الحد الأدنى 1280 لـIPv6. لا تستخدمه لحساب حجم صالح.',
          ),
        );
      } else if (minimum <= mtu) {
        out.add(
          say(
            'The Packet Too Big message reports $mtu bytes, but the minimum calculated size does not exceed it. Inspect the quoted packet length and extension headers before inferring a cause.',
            'أبلغت رسالة Packet Too Big عن $mtu بايت، لكن الحد الأدنى للحجم المحسوب لا يتجاوزه. تحقق من طول الحزمة المقتبسة والترويسات الإضافية.',
          ),
        );
      } else {
        out.add(
          say(
            'Network Packet Too Big feedback reports $mtu bytes. The full unfragmented packet exceeds that by at least ${minimum - mtu} bytes. Without extension headers, no more than ${mtu - 48} bytes of Echo data fit that reported limit. That does not guarantee delivery.',
            'تعلن رسالة Packet Too Big من الشبكة عن $mtu بايت. تتجاوز الحزمة الكاملة دون تجزئة ذلك بـ ${minimum - mtu} بايت على الأقل. دون ترويسات إضافية، الحد هو ${mtu - 48} بايت من بيانات Echo. هذا لا يضمن الوصول.',
          ),
        );
      }
    }
    return out.join('\n');
  }
}
