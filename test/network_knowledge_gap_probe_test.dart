import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/network_study.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  test('replays twelve real phrasing gaps against the actual offline chat engine', () {
    final cases = <(String, String)>[
      (
        "special-evidence-evpn-df",
        "How should an EVPN multihoming designated forwarder handle a single-active attachment during a maintenance handoff?",
      ),
      (
        "special-evidence-gpon-ranging",
        "Why does a GPON optical network terminal fail ranging but show usable optical receive power?",
      ),
      (
        "special-evidence-srv6-dt46",
        "Explain SRv6 End.DT46 decapsulation and which routing table is used next.",
      ),
      (
        "special-evidence-ptp-transparent",
        "What is the evidence that a PTP transparent clock increments correctionField rather than becoming a new timing master?",
      ),
      (
        "special-evidence-nbiot-dlms",
        "Why do DLMS smart meter traffic counters rise after changing the NB-IoT paging cycle?",
      ),
      (
        "special-evidence-fc-slow-shared",
        "Describe Fibre Channel slow-drain credit starvation when multiple ports share a buffer pool.",
      ),
      (
        "special-evidence-pd-renew",
        "Why does an IPv6 delegated prefix rotate when my router restarts but the WAN link-local address stays the same?",
      ),
      (
        "special-evidence-docsis-profile",
        "How should a CableLabs DOCSIS upstream profile change show up in corrected codewords versus channel utilization?",
      ),
      (
        "managed-endpoint-lease-identifier",
        "Why does a DHCP lease survive an Ethernet dock change only when the DHCP client identifier stays the same?",
      ),
      (
        "campus-single-trunk-return-path",
        "Why can a router on a stick need the frame to go back through the same trunk between two endpoints in different VLANs?",
      ),
      (
        "managed-endpoint-lease-identifier",
        "كيف أعرف إذا كان منفذ المحول للجهاز أو قاعدة التوصيل هو الذي حدّد عنوان العميل في DHCP؟",
      ),
      (
        "sim-saved-path-vs-runtime-icmp",
        "كيف أميّز بين نتيجة محاكاة مسار الحزمة وبين اختبار ping حقيقي داخل Packet Tracer؟",
      ),
    ];
    final arabic = RegExp(r'[\u0621-\u064a]');
    for (final (id, q) in cases) {
      final entry = NetworkStudy.entries.firstWhere((e) => e.id == id);
      final reply = OfflineAssistantService.reply(
        rawText: q,
        normalized: CasualEnglish.normalize(q),
        target: 'packet-tracer',
      );
      expect(reply.intent, 'howto', reason: q);
      expect(
        reply.text,
        contains(arabic.hasMatch(q) ? entry.arabic : entry.english),
        reason: q,
      );
    }
  });
}
