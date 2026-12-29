import 'network_tools.dart';

/// Runs an explicitly bounded route thought experiment, not live forwarding.
abstract final class RouteCounterfactualEvidence {
  static const _ip = r'\d{1,3}(?:\.\d{1,3}){3}';
  static final _start = RegExp(
    r'^(?:routing candidates|candidate routes)\s*:$',
    caseSensitive: false,
  );
  static final _row = RegExp(
    '^($_ip)/(\\d{1,2})\\s+via\\s+($_ip|Null0)'
    r'\s+(?:AD|distance)\s*[:=]?\s*(\d{1,3})'
    r'(?:\s+(ready|usable|reachable|down|unresolved|unavailable|unknown))?$',
    caseSensitive: false,
  );
  static final _question = RegExp(
    r'^(?:destinations?|targets?)\s*[:=]\s*(.+)$',
    caseSensitive: false,
  );
  static final _change = RegExp(
    '^(?:if\\s+(?:next hop\\s+)?($_ip)\\s+(?:fails|goes down|drops|is unavailable)|'
    '(?:without|withdraw)\\s+($_ip))'
    r'\s*[?.]?$',
    caseSensitive: false,
  );
  static final _word = RegExp('^$_ip\$');
  static final _commands = RegExp(
    r'^(?:please\s+)?(?:apply|configure|delete|install|push|deploy|build|change)\b',
    caseSensitive: false,
  );

  static String? revise(String raw, String correction) {
    final lines = raw
        .split('\n')
        .map((line) => line.trim())
        .where(
          (line) => line.isNotEmpty && !line.startsWith('\u0060\u0060\u0060'),
        )
        .toList();
    final i = lines.indexWhere(_start.hasMatch);
    if (i < 0) return null;
    final facts = lines.sublist(i + 1);
    if (_question.hasMatch(correction)) {
      facts.removeWhere(_question.hasMatch);
      facts.add(correction);
    } else if (_change.hasMatch(correction) ||
        RegExp(
          r'^no (?:hypothetical )?failure$',
          caseSensitive: false,
        ).hasMatch(correction)) {
      facts.removeWhere(_change.hasMatch);
      if (_change.hasMatch(correction)) facts.add(correction);
    } else {
      final update = RegExp(
        '^(?:next hop\\s+)?($_ip)\\s+(?:is\\s+)?(?:now\\s+)?'
        r'(ready|usable|reachable|down|unresolved|unavailable|unknown)[.!]?$',
        caseSensitive: false,
      ).firstMatch(correction);
      if (update == null) return null;
      var changed = false;
      for (var j = 0; j < facts.length; j++) {
        final row = _row.firstMatch(facts[j]);
        if (row == null || row[3] != update[1]) continue;
        facts[j] =
            '${row[1]}/${row[2]} via ${row[3]} AD ${row[4]} ${update[2]}';
        changed = true;
      }
      if (!changed) return null;
    }
    return [lines[i], ...facts].join('\n');
  }

  static String? reply(
    String raw, {
    required bool arabic,
    void Function()? onValid,
  }) {
    if (raw.length > 12000 || !raw.contains('\n')) return null;
    final lines = raw
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty && !s.startsWith('\u0060\u0060\u0060'))
        .toList();
    final index = lines.indexWhere(_start.hasMatch);
    if (index < 0 ||
        (index != 0 &&
            (index != 1 ||
                !(lines.first.endsWith('?') ||
                    lines.first.endsWith('\u061f')) ||
                _commands.hasMatch(lines.first)))) {
      return null;
    }
    String say(String en, String ar) => arabic ? ar : en;
    final hint = say(
      'Use Routing candidates: then one line per IPv4 candidate: '
          '<prefix> via <next hop or Null0> AD <number> ready|unresolved|unknown. '
          'Add Destinations: <IPv4>, and optionally If <next hop> fails. '
          'Omitted reachability is unknown, not ready.',
      'ابدأ بـ Routing candidates: ثم سطر لكل مسار: '
          '<prefix> via <next hop or Null0> AD <number> ready|unresolved|unknown. '
          'أضف Destinations: <IPv4> ويمكن إضافة If <next hop> fails. '
          'عدم ذكر قابلية الوصول يعني أنها مجهولة.',
    );
    final rows = <_Candidate>{};
    final targets = <String>{};
    String? withdrawn;
    for (final line in lines.skip(index + 1)) {
      final item = _row.firstMatch(line);
      if (item != null) {
        final network = item[1]!;
        final bits = int.parse(item[2]!);
        final value = _address(network);
        final hop = item[3]!.toLowerCase() == 'null0' ? 'Null0' : item[3]!;
        final distance = int.parse(item[4]!);
        if (bits > 32 ||
            distance > 255 ||
            value == null ||
            value % (1 << (32 - bits)) != 0 ||
            (hop != 'Null0' && !_unicast(hop))) {
          return hint;
        }
        final availability = switch (item[5]?.toLowerCase()) {
          'ready' || 'usable' || 'reachable' => _Availability.ready,
          'down' || 'unresolved' || 'unavailable' => _Availability.down,
          _ => _Availability.unknown,
        };
        final row = (
          prefix: '$network/$bits',
          bits: bits,
          hop: hop,
          distance: distance,
          availability: availability,
        );
        if (rows.any(
          (r) =>
              r.prefix == row.prefix &&
              r.hop == row.hop &&
              r.distance == row.distance &&
              r.availability != row.availability,
        )) {
          return say(
            'The same candidate has conflicting reachability facts. Confirm its state before comparing routes.',
            'حالة المسار المرشّح متعارضة. تحقّق من قابلية الوصول قبل مقارنة المسارات.',
          );
        }
        rows.add(row);
      } else if (_question.firstMatch(line) case final dest?) {
        final pieces = dest[1]!.split(RegExp(r'\s*(?:,|،|\band\b)\s*'));
        for (final target in pieces) {
          if (!_unicast(target)) return hint;
          targets.add(target);
        }
      } else if (_change.firstMatch(line) case final change?) {
        if (withdrawn != null) return hint;
        withdrawn = change[1] ?? change[2];
        if (!_unicast(withdrawn!)) return hint;
      } else {
        return hint;
      }
    }
    if (rows.isEmpty ||
        rows.length > 64 ||
        targets.isEmpty ||
        targets.length > 8 ||
        (withdrawn != null && rows.every((r) => r.hop != withdrawn))) {
      return hint;
    }
    final out = [
      say(
        'Candidate selection: reject unusable routes and AD 255; compare AD only within the same prefix. '
            'Forwarding then uses the most specific installed match.',
        'اختيار المسار: استبعد غير القابل للاستخدام وAD 255، وقارن AD داخل البادئة نفسها فقط. '
            'ثم يعتمد التمرير على أطول بادئة مثبّتة مطابقة.',
      ),
    ];

    void evaluate(String? removed) {
      out.add(
        removed == null
            ? say('Current candidates:', 'المسارات المرشّحة حالياً:')
            : say('If $removed fails:', 'إذا تعطّلت القفزة $removed:'),
      );
      for (final destination in targets) {
        final ranked =
            rows
                .where(
                  (r) =>
                      r.hop != removed &&
                      r.distance < 255 &&
                      r.availability != _Availability.down &&
                      NetworkTools.contains(r.prefix, destination),
                )
                .toList()
              ..sort((a, b) {
                final n = b.bits.compareTo(a.bits);
                if (n != 0) return n;
                final distance = a.distance.compareTo(b.distance);
                return distance != 0 ? distance : a.hop.compareTo(b.hop);
              });
        final possible = <_Candidate>[];
        var locked = false;
        for (var i = 0; i < ranked.length;) {
          final start = i++;
          while (i < ranked.length &&
              ranked[i].bits == ranked[start].bits &&
              ranked[i].distance == ranked[start].distance) {
            i++;
          }
          final tier = ranked.sublist(start, i);
          possible.addAll(tier);
          if (tier.any((r) => r.availability == _Availability.ready)) {
            locked = true;
            break;
          }
        }
        final results = {
          for (final r in possible)
            '${r.prefix} via ${r.hop} (AD ${r.distance})'
                '${r.hop == 'Null0' ? say(' [discard]', ' [إسقاط]') : ''}',
        };
        if (results.isEmpty) {
          out.add(
            '$destination: ${say('no eligible match in the supplied candidates.', 'لا يوجد مسار مطابق مؤهّل ضمن الخيارات المعطاة.')}',
          );
        } else if (results.length == 1 && locked) {
          out.add('$destination: ${results.single}.');
        } else {
          final noRoute = locked
              ? ''
              : say(
                  '; no eligible route is also possible',
                  '؛ وقد لا يتوفر أي مسار مؤهّل',
                );
          out.add(
            '$destination: ${say('not uniquely determined', 'لا يمكن تحديد مسار وحيد')} '
            '(${results.join('; ')}$noRoute).',
          );
        }
      }
    }

    onValid?.call();
    evaluate(null);
    if (withdrawn != null) evaluate(withdrawn);
    out.add(
      say(
        'These are consequences of the supplied facts, assuming other candidates stay unchanged. '
            'A tie does not prove ECMP. Verify actual next-hop state and forwarding separately.',
        'هذه نتائج المعطيات فقط مع ثبات المسارات الأخرى. لا يثبت التعادل توزيع الحمل ECMP. '
            'تحقّق من حالة القفزة التالية والتمرير فعلياً على حدة.',
      ),
    );
    return out.join('\n');
  }

  static int? _address(String value) {
    if (!_word.hasMatch(value) ||
        value.split('.').any((v) => v.length > 1 && v.startsWith('0'))) {
      return null;
    }
    return NetworkTools.ipToInt(value);
  }

  static bool _unicast(String value) {
    final n = _address(value);
    return n != null && n >> 24 > 0 && n >> 24 != 127 && n >> 24 < 224;
  }
}

enum _Availability { ready, down, unknown }

typedef _Candidate = ({
  String prefix,
  int bits,
  String hop,
  int distance,
  _Availability availability,
});
