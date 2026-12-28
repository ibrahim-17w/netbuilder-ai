import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/contextual_quantitative.dart';
import 'package:net_builder/services/network_study.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

AssistantReply reply(String q, {NetworkIntent? plan}) =>
    OfflineAssistantService.reply(
      rawText: q,
      normalized: CasualEnglish.normalize(q),
      target: 'packet-tracer',
      plan: plan,
    );

void main() {
  test('longest matching prefix computes membership, not just prefix length', () {
    final matching = reply(
      'My route options are 198.51.100.0/24, 198.51.100.16/28, and 198.51.100.32/29. Which matches destination 198.51.100.22 best?',
    );
    expect(
      matching.text,
      allOf(
        contains('198.51.100.16/28'),
        contains('longest matching prefix'),
        contains('not a live forwarding check'),
      ),
    );
    expect(
      reply(
        'Which route matches destination 192.0.2.32: 198.51.100.0/24 or 203.0.113.128/25?',
      ).text,
      contains('None of the listed prefixes'),
    );
    expect(
      reply(
        'Which route gets traffic for 192.0.2.41 if these are installed: 192.0.2.0/24 plus a static 192.0.2.32/27 and an OSPF 192.0.2.32/27?',
      ).text,
      allOf(
        contains('192.0.2.32/27'),
        contains('cannot choose'),
        contains('same exact prefix'),
      ),
    );
    expect(
      reply(
        'عندي مسار ١٩٢.٠.٢.٠/٢٤ ومسار ١٩٢.٠.٢.٦٤/٢٦، أي مسار للوجهة ١٩٢.٠.٢.٧٢؟',
      ).text,
      allOf(contains('192.0.2.64/26'), contains('أطول بادئة مطابقة')),
    );
  });

  test('subtracts aligned overlapping ranges with no guessed mutations', () {
    final yes = reply(
      'Can 2 equal subnets of /28 fit inside 198.51.100.0/26 if 198.51.100.24 to 198.51.100.39 is reserved?',
    );
    expect(
      yes.text,
      allOf(
        contains('Yes'),
        contains('4 aligned /28 blocks'),
        contains('overlaps 2'),
        contains('leaving 2 available'),
      ),
    );
    final no = reply(
      'We have 203.0.113.0/26, but reserved 203.0.113.15-203.0.113.16. Would 3 /28 blocks fit inside the same block?',
    );
    expect(
      no.text,
      allOf(contains('No'), contains('leaving 2 available for 3 requested')),
    );
    expect(
      reply(
        'الكتلة ٢٠٣.٠.١١٣.٠/٢٧ والنطاق ٢٠٣.٠.١١٣.٨ إلى ٢٠٣.٠.١١٣.٢٤ محجوز. هل بتسع شبكتين /٢٨؟',
      ).text,
      allOf(contains('محجوز'), contains('0 كتل'), contains('/28')),
    );
    expect(
      ContextualQuantitative.planningAnswer(
        'Can two /28 subnets fit inside 198.51.100.0/26 with 203.0.113.0 to 203.0.113.19 reserved?',
      ),
      isNull,
      reason:
          'inconsistent parent and reserved range should not produce an exact allocation',
    );
  });

  test(
    'practical evidence for DNS service, cross-floor Wi-Fi and independent supplies',
    () {
      expect(
        reply(
          'DNS resolves our inventory app to two addresses. One listener seems dead; what should I measure if it only fails on some clients?',
        ).text,
        allOf(
          contains('expected service and port on each address'),
          contains('original hostname'),
        ),
      );
      expect(
        reply(
          'Even with strong Wi-Fi upstairs and downstairs, at lunch everyone is slow and the APs use the same channel. How do we check that before buying more APs?',
        ).text,
        allOf(
          contains('share airtime'),
          contains('channel utilization'),
          contains('client retries'),
        ),
      );
      expect(
        reply(
          'We have fiber in two racks and a different switch in each rack, but both plug into the same UPS. Can I still lose both paths after one failure?',
        ).text,
        allOf(
          contains('single power failure domain'),
          contains('PDU'),
          contains('independent'),
        ),
      );
      expect(
        reply(
          'بالطابقين في نفس القناة عالواي فاي، قوة الإشارة منيحة بس الاتصال بطيء كثير. كيف نتأكد من التداخل بين فوق وتحت؟',
        ).text,
        allOf(contains('إشغال القناة'), contains('إعادات الإرسال')),
      );
    },
  );

  test('keeps address families separate and will not intercept build requests', () {
    expect(
      reply(
        'My IPv4 DHCP lease expired just now but my IPv6 default route is visible. How is that possible if the DNS settings came with the lease?',
      ).text,
      allOf(contains('independent'), contains('Router Advertisements')),
    );
    for (final prompt in [
      'Could you build a /25 with two /27 subnets and keep 192.0.2.1 to 192.0.2.15 reserved?',
      'Please apply a route change so 192.0.2.64/26 wins over 192.0.2.0/24.',
      'Could you configure the APs upstairs to stop using the same channel as downstairs because of collisions?',
      'Can you delete one address from DNS so the second backend service is the only listener?',
    ]) {
      expect(
        NetworkStudy.specificContextualQuestion(prompt),
        isNull,
        reason: prompt,
      );
      expect(
        ContextualQuantitative.planningAnswer(prompt),
        isNull,
        reason: prompt,
      );
    }
  });
  test('read-only advice leaves the open design unchanged', () {
    const existing = NetworkIntent(projectName: 'Branch lab', routing: 'ospf');
    final snapshot = existing.toJson();
    for (final prompt in [
      'Which route would include destination 192.0.2.5: 192.0.2.0/24 or 192.0.2.0/26?',
      'Could 2 subnets of /28 fit inside 192.0.2.0/27 with 192.0.2.0 to 192.0.2.6 reserved?',
      'Do we need a UPS for the existing router and modem in our home?',
    ]) {
      final result = reply(prompt, plan: existing);
      expect(result.intent, anyOf('howto', 'advice'), reason: prompt);
      expect(result.repairedPlan, isNull);
      expect(result.repairedFixes, isEmpty);
      expect(existing.toJson(), equals(snapshot));
    }
  });
}
