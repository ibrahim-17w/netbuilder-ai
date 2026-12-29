import '../models/chat_message.dart';
import 'dhcp_lease_timeline.dart';
import 'route_counterfactual_evidence.dart';

enum _Family { routes, lease }

/// Rebuilds an explicitly scoped reasoning case from consecutive user turns.
/// Conclusions and model-authored text are never replayed as observations.
abstract final class ReasoningFollowup {
  static final _routePrefix = RegExp(
    r'^(?:for (?:those|these|the) routes|route follow-up|\u0644\u062a\u0644\u0643 \u0627\u0644\u0645\u0633\u0627\u0631\u0627\u062a)\s*:\s*(.*)$',
    caseSensitive: false,
  );
  static final _leasePrefix = RegExp(
    r'^(?:for (?:that|this|the) lease|dhcp follow-up|\u0644\u0630\u0644\u0643 \u0627\u0644\u0625\u064a\u062c\u0627\u0631)\s*:\s*(.*)$',
    caseSensitive: false,
  );
  static (_Family, String)? _correction(String raw) {
    final text = raw.trim();
    if (text.length > 400 || text.contains('\n')) return null;
    final route = _routePrefix.firstMatch(text);
    if (route != null) return (_Family.routes, route[1]!);
    final lease = _leasePrefix.firstMatch(text);
    if (lease != null) return (_Family.lease, lease[1]!);
    return null;
  }

  static ({String command, String text})? review(
    String raw, {
    required bool arabic,
    required List<ChatMessage> history,
  }) {
    final current = _correction(raw);
    if (current == null) return null;
    final (family, value) = current;
    const command = 'Reasoning follow-up';
    String say(String en, String ar) => arabic ? ar : en;
    final need = say(
      'I can only revise the active reasoning case in this chat. Paste fresh route candidates or a DHCP timeline first; I did not change your lab.',
      'يمكنني مراجعة الحالة النشطة في هذه المحادثة فقط. أرسل مسارات مرشّحة أو جدول DHCP حديثاً أولاً؛ لم أغيّر المختبر.',
    );
    final invalid = say(
      'I could not safely apply this correction to the active case. Use one explicit destination, next-hop state, failure scenario, observation time, or DHCP timer. For a new lease binding, paste a fresh timeline.',
      'تعذّر تطبيق التصحيح بأمان على الحالة الحالية. حدّد وجهة أو حالة قفزة أو فشلاً افتراضياً أو وقت ملاحظة أو مؤقّت DHCP واحداً. لإيجار جديد أرسل جدولاً جديداً.',
    );
    bool valid(String facts) {
      var accepted = false;
      String? answer;
      if (family == _Family.routes) {
        answer = RouteCounterfactualEvidence.reply(
          facts,
          arabic: arabic,
          onValid: () => accepted = true,
        );
      } else {
        answer = DhcpLeaseTimeline.reply(
          facts,
          arabic: arabic,
          onValid: () => accepted = true,
        );
      }
      return answer != null && accepted;
    }

    String? revise(String facts, String change) => family == _Family.routes
        ? RouteCounterfactualEvidence.revise(facts, change)
        : DhcpLeaseTimeline.revise(facts, change);

    final later = <String>[];
    String? facts;
    var examined = 0;
    for (final turn in history.reversed) {
      if (++examined > 30 || turn.isError) break;
      if (!turn.isUser) continue;
      if (turn.images.isNotEmpty) break;
      final prior = _correction(turn.text);
      if (prior != null) {
        if (prior.$1 != family) break;
        later.add(prior.$2);
        continue;
      }
      if (valid(turn.text)) facts = turn.text;
      break;
    }
    if (facts == null) return (command: command, text: need);
    for (final change in later.reversed) {
      final updated = revise(facts!, change);
      if (updated == null || !valid(updated)) {
        return (command: command, text: need);
      }
      facts = updated;
    }
    final updated = revise(facts!, value);
    if (updated == null || !valid(updated)) {
      return (command: command, text: invalid);
    }
    final result = family == _Family.routes
        ? RouteCounterfactualEvidence.reply(updated, arabic: arabic)!
        : DhcpLeaseTimeline.reply(updated, arabic: arabic)!;
    return (
      command: command,
      text:
          '${say('Recomputed from this chat’s corrected facts. No lab changes were made.', 'أعدت الحساب من الحقائق المصحّحة في هذه المحادثة؛ لم يتغيّر المختبر.')}\n$result',
    );
  }
}
