import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/network_study.dart';
import 'package:net_builder/services/network_study_exam_evidence.dart';

void main() {
  final batch = networkStudyExamEvidence;
  final ids = batch.map((entry) => entry.id).toSet();

  test('23 sourced insights, rather than separate language copies', () {
    expect(batch, hasLength(23));
    expect(ids, hasLength(23));
    expect(batch.map((entry) => entry.english).toSet(), hasLength(23));
    expect(batch.map((entry) => entry.arabic).toSet(), hasLength(23));
    expect(
      NetworkStudy.entries.where((entry) => ids.contains(entry.id)),
      unorderedEquals(batch),
    );
    expect(
      batch.every((entry) => entry.sourceLabel?.isNotEmpty == true),
      isTrue,
    );
  });

  test(
    'each entry resolves through exact or contextual English and Arabic retrieval',
    () {
      for (final entry in batch) {
        final en = 'Explain ${entry.title}';
        final ar = 'اشرح ${entry.titleAr}';
        expect(NetworkStudy.exactEntry(en)?.id, entry.id, reason: en);
        expect(NetworkStudy.exactEntry(ar)?.id, entry.id, reason: ar);
        expect(NetworkStudy.explainExact(en, arabic: false), entry.english);
        expect(NetworkStudy.explainExact(ar, arabic: true), entry.arabic);
        final enQuery = 'Why does ${entry.aliases.first} matter in this lab?';
        final arQuery = 'هل ${entry.aliases[2]} مهم في هذا المختبر؟';
        expect(NetworkStudy.find(enQuery)?.id, entry.id, reason: enQuery);
        expect(NetworkStudy.find(arQuery)?.id, entry.id, reason: arQuery);
      }
    },
  );

  test('retrieval preserves the distinguishing worked numbers and state', () {
    final dhcp = NetworkStudy.answer(
      'How does dhcp capacity gateway already excluded count work?',
      arabic: false,
    );
    expect(dhcp, contains('10 remain'));
    final ipv6 = NetworkStudy.answer(
      'Explain 256 lan prefixes from slash 56?',
      arabic: false,
    );
    expect(ipv6, contains('256'));
    expect(ipv6, contains('00ff'));
    final area = NetworkStudy.answer(
      'Tell me: ospf numeric dotted area id?',
      arabic: false,
    );
    expect(area, contains('0.0.1.0 would instead be 256'));
    final forwarding = NetworkStudy.answer(
      'What does ospf /25 static /24 mean?',
      arabic: false,
    );
    expect(forwarding, contains('/25 forwards'));
  });

  test(
    'entries do not turn ambiguous build or unrelated requests into study answers',
    () {
      for (final line in [
        'Build two switches with a trunk and VLAN 32.',
        'Explain a stronger latte flavour',
        'Set interface status on a live router',
      ]) {
        expect(NetworkStudy.find(line), isNull, reason: line);
      }
    },
  );
}
