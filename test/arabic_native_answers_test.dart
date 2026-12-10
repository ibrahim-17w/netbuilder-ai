import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/services/arabic_knowledge_renderer.dart';
import 'package:net_builder/services/arabic_networking_bridge.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/widgets/chat_markdown.dart';

void main() {
  AssistantReply ask(String text) => OfflineAssistantService.reply(
    rawText: text,
    normalized: CasualEnglish.normalize(text),
    target: 'packet-tracer',
  );

  bool containsBannedWall(String s) {
    final low = s.toLowerCase();
    for (final p in const [
      'offline material',
      'not in my',
      'not covered',
      'no saved knowledge',
      'cannot determine',
      'outside what',
      'could not answer',
      "i don't know",
      'خارج ما لدي',
      'لا أعرف',
    ]) {
      if (low.contains(p)) return true;
    }
    return false;
  }

  test('ArabicKnowledgeRenderer exposes 60+ native Arabic entries', () {
    expect(ArabicKnowledgeRenderer.entryCount, greaterThanOrEqualTo(60));
  });

  test('Arabic and dialectal networking queries return rich Arabic answers', () {
    final probes = <String, String>{
      'ما هو الـ OSPF وكيف أفعله': 'router ospf',
      'الراوتر ما يأخذ آي بي': '169.254',
      'في لان 20 ما يبنق على الترانك': 'vlan',
      'شلون اسوي نات بات على الراوتر': 'overload',
      'ازاي اعمل بورت سكيورتي': 'port-security',
      'بنج عالي وتقطيع في الشبكة': 'iperf3',
      'ما الفرق بين TCP و UDP': 'tcp',
      'النت فاصل ومفيش نت': 'ping',
      'كم عنوان صالح في /26': '62',
      'اشرح DHCP Snooping لحماية الشبكة': 'dhcp snooping',
      'كيف أضبط HSRP لتكرار البوابة؟': 'standby',
      'لماذا يظهر مثلث أحمر على الكابل؟': 'no shutdown',
      'كيف أفعّل SSH بدل Telnet؟': 'crypto key generate rsa',
      'ما هي واجهة SVI على سويتش الطبقة الثالثة؟': 'ip routing',
      'كيف يعمل تجميع الوصلات EtherChannel LACP؟': 'channel-group',
      'ما هو الـ MTU ولماذا تتوقف صفحات HTTPS؟': 'adjust-mss',
      'كيف أضبط ip helper-address لترحيل DHCP؟': 'helper-address',
      'ما هو الفرق بين SD-WAN و MPLS': 'mpls',
      'كيف أخطط شبكة لمستشفى صغير': 'vlan',
      'كيف أعمل تدقيق أمان لإعدادات السويتش والراوتر؟': 'password-encryption',
    };

    for (final entry in probes.entries) {
      final reply = ask(entry.key);
      expect(
        containsBannedWall(reply.text),
        isFalse,
        reason: 'banned wall in: ${entry.key}',
      );
      expect(
        ArabicNetworkingBridge.hasArabic(reply.text),
        isTrue,
        reason: 'expected Arabic prose for ${entry.key}: ${reply.text}',
      );
      expect(
        reply.text.toLowerCase(),
        contains(entry.value.toLowerCase()),
        reason: '${entry.key} -> ${reply.text}',
      );
      // Should not fall back to the English-only generic lead wrapper when
      // a native Arabic answer or native Arabic CompositionalFallback matches.
      expect(
        reply.text.contains('أوامر الشبكات وأدواتها باللغة الإنجليزية فقط'),
        isFalse,
        reason: 'expected native Arabic rendering for ${entry.key}',
      );
    }
  });

  test('ChatMarkdown.inline isolates inline CLI code in RTL Arabic text', () {
    const base = TextStyle(fontSize: 14);
    final arSpans = ChatMarkdown.inline(
      'نفّذ الأمر `show ip route` ثم تحقق',
      base,
    );
    final arCode = arSpans.whereType<TextSpan>().firstWhere(
      (s) => (s.style?.fontFamily) == 'monospace',
    );
    expect(arCode.text, '\u2066show ip route\u2069');

    // Pure LTR English paragraphs remain untouched byte-for-byte.
    final enSpans = ChatMarkdown.inline('Run `show ip route` now', base);
    final enCode = enSpans.whereType<TextSpan>().firstWhere(
      (s) => (s.style?.fontFamily) == 'monospace',
    );
    expect(enCode.text, 'show ip route');
  });
}
