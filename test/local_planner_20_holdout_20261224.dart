// These tests and probes print what they measure; the output is the result.
// ignore_for_file: avoid_print
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  test('independent novice audit emits evidence; judge separately', () async {
    for (final (id, family, prompt) in [
      (
        "1EN",
        "models",
        "Use three Catalyst 2950 switches, 4 PCs, and a router.",
      ),
      ("1AR", "models", "بدّي ٣ سويتشات Catalyst 2950 و٤ كمبيوترات مع راوتر."),
      ("2EN", "models", "Buld me a lab with 2 Cisco 3560 switches and 5 pcs."),
      ("2AR", "models", "اعمل لاب بـ٢ سويتش Cisco 3560 و٥ كمبيوترات."),
      (
        "3EN",
        "shift",
        "Build our small bakery's network: 18 staff across shifts share 7 wired PCs. Add 2 wired printers.",
      ),
      (
        "3AR",
        "shift",
        "اعمل شبكة للمخبز: ١٨ موظف بورديات بيتشاركوا ٧ كمبيوترات سلكية، وضيف طابعتين سلك.",
      ),
      (
        "4EN",
        "shift",
        "Make a plan for a clinic. On 3 shifts, 27 workers use the same 9 wired PCs and 1 wired printer.",
      ),
      (
        "4AR",
        "shift",
        "خطط للعيادة. فيها ٢٧ موظف على ٣ ورديات والكل بيستخدم نفس ٩ كمبيوترات سلك وطابعة سلك وحدة.",
      ),
      (
        "5EN",
        "parallel",
        "Set up a network with 5 PCs in Payroll and 3 in Support.",
      ),
      ("5AR", "parallel", "ركّب شبكة فيها ٥ كمبيوترات بالحسابات و٣ بالدعم."),
      (
        "6EN",
        "parallel",
        "Build a network with 9 computers in Studio and 4 in Workshop.",
      ),
      ("6AR", "parallel", "اعمل شبكة فيها ٩ كمبيوترات بالاستديو و٤ بالورشة."),
      (
        "7EN",
        "clarify",
        "Build the netwrk for my shop. It's three rooms and 14 workers. I don't know how many computers yet.",
      ),
      (
        "7AR",
        "clarify",
        "اعملي الشبكة للمحل، ٣ غرف و١٤ عامل، ما بعرف قديش آلات بدنا.",
      ),
      (
        "8EN",
        "clarify",
        "Please build a small office network for 19 workers on two floors; we still haven't chosen the PCs.",
      ),
      (
        "8AR",
        "clarify",
        "ابني شبكة لمكتب ١٩ موظف بطابقين، لسا ما اخترنا الكمبيوترات.",
      ),
      (
        "9EN",
        "explicit",
        "Please build a simple shop network with 7 PCs and 1 switch.",
      ),
      (
        "9AR",
        "explicit",
        "ابني شبكة بسيطة للمحل فيها ٧ كمبيوترات وسويتش واحد.",
      ),
      (
        "10EN",
        "explicit",
        "I need a small network with 4 PCs, one router, and one switch.",
      ),
      ("10AR", "explicit", "بدي شبكة صغيرة فيها ٤ كمبيوترات وراوتر وسويتش."),
    ]) {
      final response = OfflineAssistantService.reply(
        rawText: prompt,
        normalized: CasualEnglish.normalize(prompt),
        target: 'Packet Tracer',
      );
      final plan = family == 'clarify'
          ? null
          : await NetworkIntent.parseSimpleAsync('offline-chat', prompt);
      final counts = <String, int>{};
      for (final node in plan?.nodes ?? <NetNode>[]) {
        counts[node.type] = (counts[node.type] ?? 0) + 1;
      }
      print(
        'HOLDOUT ${jsonEncode({'id': id, 'family': family, 'intent': response.intent, 'reply': response.text, 'questions': response.questions, 'inventory': counts, 'switches': plan?.nodes.where((n) => n.type == 'switch').map((n) => n.model).toList(), 'planPrompts': plan?.prompts.map((p) => p.id).toList()})}',
      );
    }
  });
}
