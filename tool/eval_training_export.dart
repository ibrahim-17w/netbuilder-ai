// ignore_for_file: avoid_print
//
// Export-log regression evaluation harness.
//
// Run via:
//   flutter test --no-pub tool/eval_training_export.dart
// or evaluate a specific export file via:
//   EVAL_EXPORT_PATH="C:\path\to\export.json" flutter test --no-pub tool/eval_training_export.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/models/design_brief.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/clarification_service.dart';
import 'package:net_builder/services/layout_intent.dart';
import 'package:net_builder/services/networking_intellect.dart';
import 'package:net_builder/services/nlu/slots.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/pkt_analysis_chat.dart';

class EvalViolation {
  final String conversation;
  final String turn;
  final String rule;
  final String detail;

  const EvalViolation({
    required this.conversation,
    required this.turn,
    required this.rule,
    required this.detail,
  });

  @override
  String toString() => '[$conversation] $rule on "$turn": $detail';
}

List<EvalViolation> evaluateExportJson(String rawJson) {
  final decoded = jsonDecode(rawJson);
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('Export root must be a JSON object.');
  }
  final conversations = (decoded['conversations'] as List?) ?? const [];
  final violations = <EvalViolation>[];

  for (final rawConv in conversations) {
    if (rawConv is! Map) continue;
    final conv = Map<String, dynamic>.from(rawConv);
    final convTitle = '${conv['title'] ?? conv['id'] ?? 'conversation'}';
    final stateJsonRaw = '${conv['stateJson'] ?? ''}'.trim();
    Map<String, dynamic>? captureAnalysis;
    if (stateJsonRaw.isNotEmpty) {
      try {
        final stateMap = jsonDecode(stateJsonRaw);
        if (stateMap is Map) {
          final cap = '${stateMap['captureAnalysisJson'] ?? ''}'.trim();
          if (cap.isNotEmpty) {
            final capDecoded = jsonDecode(cap);
            if (capDecoded is Map) {
              captureAnalysis = Map<String, dynamic>.from(capDecoded);
            }
          }
        }
      } catch (_) {}
    }

    final messages = (conv['messages'] as List?) ?? const [];
    NetworkIntent? standingPlan;
    var standingBrief = '';
    final history = <ChatMessage>[];

    for (final rawMsg in messages) {
      if (rawMsg is! Map) continue;
      final role = '${rawMsg['role'] ?? ''}';
      final text = '${rawMsg['text'] ?? ''}'.trim();
      final msg = ChatMessage(
        role: role,
        text: text,
        createdAt: '${rawMsg['createdAt'] ?? ''}',
      );
      if (role != 'user' || text.isEmpty) {
        history.add(msg);
        continue;
      }

      final normalized = CasualEnglish.normalize(text);
      final lower = text.toLowerCase();

      // Rule 1: VLAN / routing answers without layout nouns must not hijack layout as "split".
      final asksVlanOrRoutingOnly =
          RegExp(r'\b(?:vlans?|subnets?|ospf|eigrp|bgp)\b').hasMatch(lower) &&
          !RegExp(
            r'\b(?:layout|drawing|diagram|canvas|columns?|rows?)\b',
          ).hasMatch(lower);
      if (asksVlanOrRoutingOnly) {
        final layout = LayoutRequest.read(text);
        if (layout != null && layout.style == 'split') {
          violations.add(
            EvalViolation(
              conversation: convTitle,
              turn: text,
              rule: 'layout-split-hijack',
              detail: 'LayoutRequest.read returned split layout.',
            ),
          );
        }
      }

      // Rule 2: Numeric password digits must never inflate device counts.
      if (RegExp(r'\b(?:password|pass|secret)\s*:?\s*\d+').hasMatch(lower)) {
        final slots = BriefSlotPipeline.extract('eval', text);
        final credNumbers = RegExp(
          r'\b(?:password|pass|secret)\s*(?:is\s+|[:=]\s*)?(\d+)',
        ).allMatches(lower).map((m) => int.tryParse(m.group(1)!) ?? 0).toSet();
        if (credNumbers.any((n) => n >= 10 && slots.count('server') >= n)) {
          violations.add(
            EvalViolation(
              conversation: convTitle,
              turn: text,
              rule: 'credential-digit-as-device-count',
              detail: 'Server count inflated to ${slots.count('server')}.',
            ),
          );
        }
      }

      // Rule 3: Config how-to questions without fault symptoms must not hit fault playbooks.
      final asksConfigHowTo =
          RegExp(
            r'^\s*(?:how\s+(?:do|to|can)\s+(?:i|we)|configure|enable|set\s*up)\b',
          ).hasMatch(lower) &&
          !RegExp(
            r'\b(?:stuck|down|fail|cannot|not\s+working|broken|red|error|issue|problem|violation|shutting|troubleshoot|fix)\b',
          ).hasMatch(lower);
      if (asksConfigHowTo) {
        final intellect = NetworkingIntellect.answer(normalized);
        if (intellect != null &&
            intellect.text.toLowerCase().contains(
              'port security is shutting the port',
            )) {
          violations.add(
            EvalViolation(
              conversation: convTitle,
              turn: text,
              rule: 'config-howto-playbook-hijack',
              detail: 'Returned fault playbook instead of config steps.',
            ),
          );
        }
      }

      // Maintain standing plan & test OfflineAssistantService.reply invariants.
      final parsed = NetworkIntent.parseSimple('eval', text);
      if (standingPlan == null) {
        if (parsed.nodes.isNotEmpty) {
          standingPlan = parsed;
          standingBrief = text;
        }
      } else {
        final out = NetworkIntent.followUp(
          previous: standingPlan,
          previousBrief: standingBrief,
          brief: normalized.isEmpty ? text : normalized,
          parsed: parsed,
          project: 'eval',
        );
        standingPlan = out.plan;
        standingBrief = out.brief;
      }

      // Rule 4: OfflineAssistantService.reply must never produce "and and".
      final clarifications = standingPlan == null
          ? const <ClarificationQuestion>[]
          : ClarificationService.neededFor(
              brief: const DesignBrief(),
              plan: standingPlan,
              rememberedQuestionIds: const {},
              instruction: text,
            );
      final reply = OfflineAssistantService.reply(
        rawText: text,
        normalized: normalized,
        target: 'packet-tracer',
        plan: standingPlan,
        history: history,
        clarifyingQuestions: clarifications,
      );
      if (RegExp(r'\band\s+and\b', caseSensitive: false).hasMatch(reply.text)) {
        violations.add(
          EvalViolation(
            conversation: convTitle,
            turn: text,
            rule: 'double-and-prose',
            detail: 'Reply contained duplicate "and and".',
          ),
        );
      }

      // Rule 5: Contextual lab follow-ups with a standing plan must not hit _missingReply.
      if (standingPlan != null &&
          RegExp(
            r'^(?:how\s+(?:to|do\s+i)\s+fix\s+(?:the\s+)?lab|what\s+(?:should|do)\s+i\s+do\s+with\s+it)[?.!؟\s]*$',
          ).hasMatch(lower)) {
        if (reply.text.toLowerCase().contains('not in my offline material')) {
          violations.add(
            EvalViolation(
              conversation: convTitle,
              turn: text,
              rule: 'contextual-lab-missing-reply',
              detail: 'Returned offline material gap for standing lab.',
            ),
          );
        }
      }

      // Exercise capture Q&A when snapshot exists.
      if (captureAnalysis != null) {
        PktAnalysisChat.answer(text, captureAnalysis);
      }

      history.add(msg);
    }
  }
  return violations;
}

void main() {
  final overridePath = Platform.environment['EVAL_EXPORT_PATH']?.trim() ?? '';
  final defaultCandidates = <String>[
    if (overridePath.isNotEmpty)
      overridePath
    else ...[
      r'c:\Users\L\Downloads\Telegram Desktop\netbuilder-training-export-2026-12-04-0054.json',
      r'c:\Users\L\Downloads\Telegram Desktop\netbuilder-training-export-2026-12-03-1833.json',
    ],
  ];

  test('evaluates available training exports with zero rule violations', () {
    var evaluated = 0;
    for (final path in defaultCandidates) {
      final file = File(path);
      if (!file.existsSync()) continue;
      evaluated++;
      final violations = evaluateExportJson(file.readAsStringSync());
      print('Evaluated $path -> ${violations.length} violation(s)');
      for (final v in violations) {
        print('  - $v');
      }
      expect(violations, isEmpty, reason: 'Regressions found in $path');
    }
    if (overridePath.isNotEmpty) {
      expect(evaluated, greaterThan(0));
    }
  });
}
