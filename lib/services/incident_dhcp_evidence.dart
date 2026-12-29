import '../models/chat_message.dart';
import 'targeted_evidence_check.dart';

/// Reads bounded same-chat user observations, not assistant text or saved notes.
abstract final class IncidentDhcpEvidence {
  static final _head = RegExp(
    r'^DHCP incident:\s*([\w.-]{1,40})\s+transaction=([\w.-]{1,40})\s+'
    r'path=([\w./:-]{1,80})\s+at=(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ)$',
    caseSensitive: false,
  );
  static const _values = {
    'trunk': {'forwarding', 'blocked', 'unknown'},
    'selected pool': {'has-room', 'exhausted', 'unknown'},
    'server view': {
      'unknown',
      'no-matching-discover',
      'matched-discover',
      'matched-offer',
    },
  };

  static ({String command, String text})? reply(
    String raw, {
    required bool arabic,
    required List<ChatMessage> history,
  }) {
    String say(String en, String ar) => arabic ? ar : en;
    const command = 'DHCP incident evidence';
    final beginning = raw.trimLeft();
    if (!beginning.toLowerCase().startsWith('dhcp incident:')) return null;
    final guide = say(
      'Start with DHCP incident: <id> transaction=<client-and-exchange-id> path=<device/interface/VLAN> at=<UTC timestamp>. Then add one or more lines: Trunk:, Selected pool:, Server view:. Reuse the same IDs only for matching observations from this chat.',
      'ابدأ بـ DHCP incident: ثم معرّف الحادثة والمعاملة والمسار والوقت UTC. أضف سطور Trunk: أو Selected pool: أو Server view:. لا تكرر المعرفات إلا عند مطابقة الأدلة في هذه المحادثة.',
    );
    final current = _read(raw);
    if (current == null) return (command: command, text: guide);
    final chosen = <String, ({String value, DateTime at})>{};
    final conflicts = <String>{};
    void add(_Incident observation) {
      for (final field in observation.fields.entries) {
        final old = chosen[field.key];
        if (old == null || observation.at.isAfter(old.at)) {
          chosen[field.key] = (value: field.value, at: observation.at);
          conflicts.remove(field.key);
        } else if (observation.at == old.at && old.value != field.value) {
          conflicts.add(field.key);
        }
      }
    }

    add(current);
    var examined = 0;
    for (final turn in history.reversed) {
      if (++examined > 24 || turn.isError) break;
      if (!turn.isUser) continue;
      final prior = _read(turn.text);
      // Do not cross unrelated user turns or a new incident boundary.
      if (prior == null ||
          prior.identity != current.identity ||
          prior.at.isAfter(current.at)) {
        break;
      }
      if (current.at.difference(prior.at).inMinutes >= 10) break;
      add(prior);
    }
    String selected(String key) =>
        conflicts.contains(key) ? 'unknown' : chosen[key]?.value ?? 'unknown';
    final facts =
        '''
DHCP next evidence:
Transaction: incident
Evidence transaction: incident
Trunk: ${selected('trunk')}
Selected pool: ${selected('selected pool')}
Server view: ${selected('server view')}
''';
    final next = TargetedEvidenceCheck.reply(facts, arabic: arabic)!;
    return (
      command: command,
      text: [
        say(
          'Incident ${current.identity.$1}: using matching user observations in this chat, less than ten minutes apart.',
          'الحادثة ${current.identity.$1}: استخدام مشاهدات المستخدم المطابقة في هذه المحادثة بفاصل أقل من عشر دقائق.',
        ),
        for (final key in _values.keys)
          if (conflicts.contains(key))
            say(
              '$key: conflicting observations at the same timestamp; not used.',
              '$key: أدلة متعارضة في الوقت نفسه؛ لم تُستخدم.',
            )
          else if (chosen[key] case final item?)
            '$key: ${item.value} (${item.at.toIso8601String()})',
        next,
      ].join('\n'),
    );
  }

  static _Incident? _read(String raw) {
    if (raw.length > 1600) return null;
    final lines = raw
        .trim()
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.length < 2 || lines.length > 4) return null;
    final h = _head.firstMatch(lines.first);
    final at = DateTime.tryParse(h?[4] ?? '');
    if (h == null ||
        at == null ||
        at.toIso8601String().replaceFirst('.000Z', 'Z') != h[4]) {
      return null;
    }
    final fields = <String, String>{};
    for (final line in lines.skip(1)) {
      final m = RegExp(r'^([a-zA-Z ]+):\s*([a-zA-Z-]+)$').firstMatch(line);
      final key = m?[1]?.toLowerCase();
      final value = m?[2]?.toLowerCase();
      if (key == null ||
          value == null ||
          fields.containsKey(key) ||
          !(_values[key]?.contains(value) ?? false)) {
        return null;
      }
      fields[key] = value;
    }
    return _Incident((h[1]!, h[2]!, h[3]!), at, fields);
  }
}

class _Incident {
  final (String, String, String) identity;
  final DateTime at;
  final Map<String, String> fields;
  const _Incident(this.identity, this.at, this.fields);
}
