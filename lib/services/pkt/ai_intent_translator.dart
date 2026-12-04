import 'dart:convert';

import '../pkt_analysis_chat.dart';

typedef IntentModelCaller =
    Future<String?> Function({
      required String systemPrompt,
      required String userPrompt,
    });

/// Optional zero-hallucination translator from free-form phrasing into a
/// canonical prompt validated strictly against [PktAnalysisChat.answer].
///
/// The model never returns CLI commands, IPs, passwords, or device edits of its
/// own: it proposes only a canonical intent string, which is checked for
/// zero-hallucination grounding and then executed deterministically.
class AiIntentTranslator {
  const AiIntentTranslator._();

  static const Map<String, Object?> responseSchema = {
    'type': 'object',
    'additionalProperties': false,
    'required': ['intent', 'canonicalPrompt', 'confidence'],
    'properties': {
      'intent': {
        'type': 'string',
        'enum': ['edit', 'goal', 'query', 'compound', 'unknown'],
      },
      'canonicalPrompt': {'type': 'string'},
      'confidence': {'type': 'number'},
    },
  };

  static final RegExp _ipv4Re = RegExp(r'\b\d{1,3}(?:\.\d{1,3}){3}\b');
  static final RegExp _deviceLikeRe = RegExp(
    r'\b(?:r|sw|pc|srv|ap|router|switch|server|laptop)\d+\b',
    caseSensitive: false,
  );
  static final RegExp _secretWordRe = RegExp(
    r'\b(?:password|passwd|pwd|secret|psk|key)\b\s*[:=]?\s*([^\s,;.]+)',
    caseSensitive: false,
  );

  static Future<({PktAnalysisReply reply, String canonicalPrompt})?>
  translateAndValidate({
    required String question,
    required Map<String, dynamic> analysis,
    required IntentModelCaller callModel,
    List<String> planIssueLines = const [],
    Map<String, dynamic>? previousAnalysis,
  }) async {
    final cleanQuestion = question.trim();
    if (cleanQuestion.isEmpty) return null;

    final devices = ((analysis['devices'] as List?) ?? const [])
        .whereType<Map>()
        .map((d) => Map<String, dynamic>.from(d))
        .toList();
    final ifaces = ((analysis['interfaces'] as List?) ?? const [])
        .whereType<Map>()
        .map((r) => Map<String, dynamic>.from(r))
        .toList();
    final findings = ((analysis['findings'] as List?) ?? const [])
        .whereType<Map>()
        .map((f) => Map<String, dynamic>.from(f))
        .toList();

    final knownDeviceLower = {
      for (final d in devices)
        if ('${d['name'] ?? ''}'.trim().isNotEmpty)
          '${d['name']}'.trim().toLowerCase(),
    };
    final knownIps = <String>{
      for (final m in _ipv4Re.allMatches(cleanQuestion)) m.group(0)!,
      for (final r in ifaces)
        if ('${r['ip'] ?? ''}'.trim().isNotEmpty) '${r['ip']}'.trim(),
    };
    final userSecrets = <String>{
      for (final m in _secretWordRe.allMatches(cleanQuestion))
        m.group(1)!.trim().toLowerCase(),
    };

    final compactContext = jsonEncode({
      'devices': [
        for (final d in devices.take(40))
          {
            'name': '${d['name'] ?? ''}',
            'type': '${d['type'] ?? ''}',
            if (d['vlans'] is List) 'vlans': d['vlans'],
            if (d['services'] is List) 'services': d['services'],
          },
      ],
      'interfaces': [
        for (final r in ifaces.take(60))
          {
            'device': '${r['device'] ?? ''}',
            'name': '${r['name'] ?? ''}',
            'ip': '${r['ip'] ?? ''}',
            'status': '${r['status'] ?? ''}',
          },
      ],
      'findingIds': [for (final f in findings.take(20)) '${f['id'] ?? ''}'],
    });

    const systemPrompt =
        'Translate the user request for an inspected Packet Tracer file into '
        'a canonical plain-English command that matches NetBuilder deterministic '
        'commands (examples: "give all PCs DHCP", "configure OSPF everywhere", '
        '"no shutdown all shut ports", "set R1 g0/0 to 10.0.0.1/24", '
        '"rename R1 to CoreR1", "show DHCP pools", "what changed?", '
        '"which ports are free?", "explain R1 config"). '
        'Return ONLY JSON matching {"intent": "edit|goal|query|compound|unknown", '
        '"canonicalPrompt": "...", "confidence": 0.0..1.0}. '
        'Never invent IPs, passwords, secrets, or device names not present in '
        'the topology or user request. If unsure, return intent="unknown".';

    final userPrompt =
        'Topology snapshot:\n$compactContext\n\nUser request:\n$cleanQuestion';

    String? rawResponse;
    try {
      rawResponse = await callModel(
        systemPrompt: systemPrompt,
        userPrompt: userPrompt,
      );
    } catch (_) {
      return null;
    }
    if (rawResponse == null || rawResponse.trim().isEmpty) return null;

    Map<String, dynamic> decoded;
    try {
      var jsonText = rawResponse.trim();
      final fence = RegExp(
        r'^```(?:json)?\s*([\s\S]*?)\s*```$',
        caseSensitive: false,
      ).firstMatch(jsonText);
      if (fence != null) {
        jsonText = fence.group(1)!.trim();
      }
      final parsed = jsonDecode(jsonText);
      if (parsed is! Map) return null;
      decoded = Map<String, dynamic>.from(parsed);
    } catch (_) {
      return null;
    }

    final intent = '${decoded['intent'] ?? ''}'.trim().toLowerCase();
    final canonicalPrompt = '${decoded['canonicalPrompt'] ?? ''}'.trim();
    final confidence = (decoded['confidence'] as num?)?.toDouble() ?? 0.0;

    if (intent == 'unknown' ||
        canonicalPrompt.isEmpty ||
        confidence < 0.7 ||
        canonicalPrompt.length > 400) {
      return null;
    }

    // Guard 1: never allow invented IPv4 addresses.
    for (final m in _ipv4Re.allMatches(canonicalPrompt)) {
      final ip = m.group(0)!;
      if (!knownIps.contains(ip)) return null;
    }

    // Guard 2: never allow invented secrets/passwords not given by the user.
    for (final m in _secretWordRe.allMatches(canonicalPrompt)) {
      final val = m.group(1)!.trim().toLowerCase();
      if (!userSecrets.contains(val)) return null;
    }

    // Guard 3: never allow invented numbered device names.
    final questionDeviceTokens = {
      for (final m in _deviceLikeRe.allMatches(cleanQuestion))
        m.group(0)!.toLowerCase(),
    };
    for (final m in _deviceLikeRe.allMatches(canonicalPrompt)) {
      final dev = m.group(0)!.toLowerCase();
      if (!knownDeviceLower.contains(dev) &&
          !questionDeviceTokens.contains(dev)) {
        return null;
      }
    }

    final executed = PktAnalysisChat.answer(
      canonicalPrompt,
      analysis,
      planIssueLines: planIssueLines,
      previousAnalysis: previousAnalysis,
    );
    if (executed == null) return null;

    final annotated = PktAnalysisReply(
      '_Interpreted as: "$canonicalPrompt"_\n\n${executed.text}',
      actionSummary: executed.actionSummary,
      fixes: executed.fixes,
      path: executed.path,
      name: executed.name,
    );
    return (reply: annotated, canonicalPrompt: canonicalPrompt);
  }
}
