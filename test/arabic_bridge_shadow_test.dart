import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/arabic_networking_bridge.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/knowledge_index.dart';
import 'package:net_builder/services/networking_language.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/semantic_intent_normalizer.dart';

/// SHADOW comparison: append-bridging (production today) vs replace-in-place
/// bridging, over the golden benchmark's Arabic categories (prompts copied
/// byte-exact from golden_understanding_benchmark_test.dart; keywords are
/// the English alternatives those cases already accept).
///
/// Both variants run the qa-mode pipeline stages around their bridge, then
/// the offline assistant. A case passes when the reply matches any of its
/// keywords. The test prints the per-category table and asserts replace
/// never scores below append: the measured basis for (or against) switching
/// TextNormalizationPipeline to bridgeReplace.
class _ShadowCase {
  final String category;
  final String prompt;
  final List<String> keywords;
  const _ShadowCase({
    required this.category,
    required this.prompt,
    required this.keywords,
  });
}

String _understood(String raw, String Function(String) bridgeFn) {
  final bridged = bridgeFn(raw);
  final semantic = SemanticIntentNormalizer.normalize(
    bridged,
    keepQuestionMark: true,
  );
  final canonical = semantic.isEmpty
      ? CasualEnglish.normalize(bridged)
      : semantic;
  final lower = canonical.trim().toLowerCase();
  final canonQa = CasualEnglish.canonical(lower);
  return KnowledgeIndex.correctTypos(NetworkingLanguage.understand(canonQa));
}

bool _passes(
  _ShadowCase c,
  String Function(String) bridgeFn,
  NetworkIntent plan,
) {
  final reply = OfflineAssistantService.reply(
    rawText: c.prompt,
    normalized: _understood(c.prompt, bridgeFn),
    target: 'packet-tracer',
    plan: plan,
    previousPlan: plan,
  );
  final text = reply.text.toLowerCase();
  return c.keywords.any((k) => RegExp(k, caseSensitive: false).hasMatch(text));
}

void main() {
  final plan = NetworkIntent.parseSimple(
    'office',
    '2 routers, 1 switch, 4 pcs',
  );
  const cases = <_ShadowCase>[
    _ShadowCase(
      category: 'native-ar',
      prompt: 'ما هو VLAN ولماذا نستخدمه؟',
      keywords: ['vlan'],
    ),
    _ShadowCase(
      category: 'native-ar',
      prompt: 'ما الفرق بين OSPF و EIGRP؟',
      keywords: ['ospf', 'eigrp'],
    ),
    _ShadowCase(
      category: 'native-ar',
      prompt: 'كيف يعمل بروتوكول DHCP؟',
      keywords: ['dhcp'],
    ),
    _ShadowCase(
      category: 'native-ar',
      prompt: 'ما هو BGP وأين يُستخدم؟',
      keywords: ['bgp'],
    ),
    _ShadowCase(
      category: 'native-ar',
      prompt: 'اشرح NAT و PAT في الشبكات',
      keywords: ['nat', 'pat'],
    ),
    _ShadowCase(
      category: 'native-ar',
      prompt: 'ما هي واجهة SVI على سويتش الطبقة الثالثة؟',
      keywords: ['svi', 'interface vlan'],
    ),
    _ShadowCase(
      category: 'native-ar',
      prompt: 'كيف يمنع STP الحلقات في السويتشات؟',
      keywords: ['stp', 'spanning'],
    ),
    _ShadowCase(
      category: 'native-ar',
      prompt: 'ما هي قوائم التحكم ACL وكيف تُطبق؟',
      keywords: ['acl'],
    ),
    _ShadowCase(
      category: 'native-ar',
      prompt: 'ما هو VPN IPsec وكيف يؤمّن الربط؟',
      keywords: ['vpn', 'ipsec'],
    ),
    _ShadowCase(
      category: 'native-ar',
      prompt: 'ما وظيفة DNS في الشبكة؟',
      keywords: ['dns'],
    ),
    _ShadowCase(
      category: 'native-ar',
      prompt: 'قارن بين TCP و UDP',
      keywords: ['tcp', 'udp'],
    ),
    _ShadowCase(
      category: 'native-ar',
      prompt: 'كيف نقسم الشبكة Subnetting؟',
      keywords: ['subnet'],
    ),
    _ShadowCase(
      category: 'native-ar',
      prompt: 'ما فائدة EtherChannel و LACP؟',
      keywords: ['etherchannel', 'lacp'],
    ),
    _ShadowCase(
      category: 'native-ar',
      prompt: 'ما هو Port Security في سيسكو؟',
      keywords: ['port.security', 'mac'],
    ),
    _ShadowCase(
      category: 'native-ar',
      prompt: 'ما هي جودة الخدمة QoS ولماذا تهم الصوت؟',
      keywords: ['qos'],
    ),
    _ShadowCase(
      category: 'mixed-ar',
      prompt: 'شلون اسوي في لان على السويتش؟',
      keywords: ['vlan', 'switchport'],
    ),
    _ShadowCase(
      category: 'mixed-ar',
      prompt: 'ازاي اضبط سبنت لشبكة مكتب؟',
      keywords: ['subnet'],
    ),
    _ShadowCase(
      category: 'mixed-ar',
      prompt: 'الجهاز ياخذ 169.254 وما يشبك بالنت',
      keywords: [r'169\.254', 'apipa', 'dhcp'],
    ),
    _ShadowCase(
      category: 'mixed-ar',
      prompt: 'لماذا يظهر مثلث أحمر على الكابل؟',
      keywords: ['no shutdown'],
    ),
    _ShadowCase(
      category: 'mixed-ar',
      prompt: 'لمبة السويتش برتقالية ولا تمرر بيانات',
      keywords: ['stp', 'spanning'],
    ),
    _ShadowCase(
      category: 'mixed-ar',
      prompt: 'بنج عالي وتقطيع في المكالمات الصوتية',
      keywords: ['qos'],
    ),
    _ShadowCase(
      category: 'mixed-ar',
      prompt: 'الراوتر ما يأخذ آي بي من DHCP',
      keywords: ['dhcp', 'helper'],
    ),
    _ShadowCase(
      category: 'mixed-ar',
      prompt: 'بورت سكيورتي قفل المنفذ err-disabled',
      keywords: ['trunk', 'vlan', 'native'],
    ),
  ];

  test('replace-in-place bridging never trails append-bridging', () {
    final report = StringBuffer()..writeln('');
    var appendPass = 0;
    var replacePass = 0;
    final byCat = <String, List<int>>{};
    for (final c in cases) {
      final a = _passes(c, ArabicNetworkingBridge.bridge, plan);
      final r = _passes(c, ArabicNetworkingBridge.bridgeReplace, plan);
      if (a) appendPass++;
      if (r) replacePass++;
      final row = byCat.putIfAbsent(c.category, () => [0, 0, 0]);
      row[0]++;
      if (a) row[1]++;
      if (r) row[2]++;
      if (a != r) {
        report.writeln(
          '  DIFF [${c.category}] append=$a replace=$r -> ${c.prompt}',
        );
      }
    }
    for (final entry in byCat.entries) {
      report.writeln(
        '  ${entry.key.padRight(22)} append ${entry.value[1]}/${entry.value[0]}'
        '  replace ${entry.value[2]}/${entry.value[0]}',
      );
    }
    report.writeln(
      '  TOTAL append=$appendPass replace=$replacePass of ${cases.length}',
    );
    // ignore: avoid_print
    print(report.toString());

    expect(
      replacePass,
      greaterThanOrEqualTo(appendPass),
      reason: 'replace-in-place must not trail append (see table above)',
    );
    for (final entry in byCat.entries) {
      expect(
        entry.value[2],
        greaterThanOrEqualTo(entry.value[1]),
        reason: 'category ${entry.key} regressed under replace',
      );
    }
  });

  test('fault reports: replace never trails append', () {
    const faults = <String>[
      'الخط كله احمر',
      'جهازي ما يحصل على عنوان',
      'مافي اتصال بالانترنت',
      'السويتش ما يوزع عناوين',
      'pc ما في ping',
      'البينج ما يشتغل',
      'الراوتر يفصل كل شوي',
      'ما اقدر اشبك على السويتش',
    ];
    var appendPass = 0;
    var replacePass = 0;
    for (final prompt in faults) {
      bool faultPass(String Function(String) bridgeFn) {
        final reply = OfflineAssistantService.reply(
          rawText: prompt,
          normalized: _understood(prompt, bridgeFn),
          target: 'packet-tracer',
          plan: plan,
          previousPlan: plan,
        );
        return reply.text.trim().isNotEmpty &&
            reply.intent != 'build' &&
            !reply.text.contains("Here's the lab");
      }

      final a = faultPass(ArabicNetworkingBridge.bridge);
      final r = faultPass(ArabicNetworkingBridge.bridgeReplace);
      if (a) appendPass++;
      if (r) replacePass++;
      if (a != r) {
        // ignore: avoid_print
        print('  FAULT-DIFF append=$a replace=$r -> $prompt');
      }
    }
    // ignore: avoid_print
    print(
      '  faults append=$appendPass replace=$replacePass of ${faults.length}',
    );
    expect(
      replacePass,
      greaterThanOrEqualTo(appendPass),
      reason: 'fault reports regressed under replace-in-place',
    );
  });

  test('bridgeReplace is idempotent', () {
    for (final c in cases) {
      final once = ArabicNetworkingBridge.bridgeReplace(c.prompt);
      expect(
        ArabicNetworkingBridge.bridgeReplace(once),
        once,
        reason: c.prompt,
      );
    }
  });
}
