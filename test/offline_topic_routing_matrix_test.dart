import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/offline_topic_registry.dart';

/// The routing matrix: every topic in [OfflineTopicRegistry] must still be
/// answered as itself.
///
/// The offline answer path is a long chain of matchers, and adding one corpus
/// entry can silently steal another topic's question (a cable question
/// answered by the router-vs-switch entry, a reload answered by the PoE
/// playbook). Pinning both the intent AND a phrase from the right answer
/// makes that theft a test failure instead of a plausible-looking wrong
/// answer.
void main() {
  test('the registry is well formed', () {
    expect(OfflineTopicRegistry.topics.length, greaterThan(20));
    final ids = <String>{};
    for (final topic in OfflineTopicRegistry.topics) {
      expect(topic.id.trim(), isNotEmpty);
      expect(ids.add(topic.id), isTrue, reason: 'duplicate id ${topic.id}');
      expect(topic.area.trim(), isNotEmpty, reason: topic.id);
      expect(topic.question.trim(), isNotEmpty, reason: topic.id);
      expect(topic.mustMention.trim(), isNotEmpty, reason: topic.id);
      expect(
        OfflineTopicRegistry.inArea(topic.area),
        contains(topic),
        reason: '${topic.id} is missing from its own area',
      );
    }
  });

  test('each topic keeps its own answer', () {
    final failures = <String>[];
    for (final topic in OfflineTopicRegistry.topics) {
      final reply = OfflineAssistantService.reply(
        rawText: topic.question,
        normalized: CasualEnglish.normalize(topic.question),
        target: 'packet-tracer',
      );
      if (reply.intent != topic.expectedIntent) {
        failures.add(
          '${topic.id}: intent ${reply.intent}, '
          'wanted ${topic.expectedIntent}',
        );
      }
      if (!reply.text.contains(topic.mustMention)) {
        final head = reply.text.length > 90
            ? '${reply.text.substring(0, 90)}...'
            : reply.text;
        failures.add(
          '${topic.id}: answer lacks "${topic.mustMention}" (got: $head)',
        );
      }
    }
    expect(failures, isEmpty, reason: failures.join('\n'));
  });
}
