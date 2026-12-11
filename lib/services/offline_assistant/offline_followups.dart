part of 'package:net_builder/services/offline_assistant_service.dart';

// Follow-up continuity: resuming the last answer, plan and addressing command
// renderers, and the short / plain / verify / retry versions of a topic.

/// What a follow-up is asking for, in a sentence: "the example", "the
/// commands", "the check".
String _followUpFocus(FollowUpKind kind) => switch (kind) {
  FollowUpKind.example => 'the example',
  FollowUpKind.commands => 'the commands',
  FollowUpKind.verify => 'the check',
  FollowUpKind.why => 'the explanation',
  FollowUpKind.aspect => 'that',
  FollowUpKind.longer => 'the detail',
  FollowUpKind.shorter || FollowUpKind.simpler => 'the shorter version',
  FollowUpKind.retry || FollowUpKind.tone || FollowUpKind.none => 'that',
};

/// The standing-lab tail appended to a gap/aspect answer, in the turn's
/// language. The device counts stay in [_labLine]'s English nouns (device
/// names and counts read that way in the Arabic replies too); the prose
/// around them follows the user, instead of an English tail landing under
/// an Arabic answer.
String _labTail(NetworkIntent plan, {bool arabic = false}) => arabic
    ? 'المختبر الحالي: ${_labLine(plan)}. سمِّ أحد أجهزته '
          '(مثلاً ${plan.nodes.first.name}) وسأشرح ما يفعله هناك بالضبط.'
    : 'Your lab on the table: ${_labLine(plan)}. Name one of '
          'its devices (for example ${plan.nodes.first.name}) and I\'ll '
          'explain exactly what it does there.';

/// [_continuity] in the turn's language: the definition lives in
/// offline_plan_answers.dart (not editable here), so its English opening
/// is swapped for the Arabic equivalent at the call sites instead of
/// leaking "For the lab you have planned (...):" above an Arabic answer.
String _localizedContinuity(
  NetworkIntent? plan,
  String t,
  List<ChatMessage> history, {
  bool arabic = false,
}) {
  final raw = _continuity(plan, t, history);
  if (raw.isEmpty || !arabic || plan == null) return raw;
  return 'بالنسبة للمختبر الذي خططته (${_labLine(plan)}):\n\n';
}

/// The gap answer followed by the standing lab, named device by device:
/// when the reply is still a question, the lab's own devices are ground
/// the reply does not name by itself.
AssistantReply _withLabLine(
  AssistantReply gap,
  NetworkIntent? plan, {
  bool arabic = false,
}) {
  if (plan == null || plan.nodes.isEmpty || gap.intent != 'missing') {
    return gap;
  }
  return AssistantReply(
    '${gap.text}\n\n${_labTail(plan, arabic: arabic)}',
    questions: gap.questions,
    quickReplies: gap.quickReplies,
    intent: gap.intent,
  );
}

/// What the words of an aspect follow-up answer by themselves ("and
/// vlans?" is the VLAN answer), or null when they only mean something
/// together with the topic before them. When the words name a kind of
/// device and a lab stands, the answer also points at the lab's own ones.
AssistantReply? _ownAnswer(
  String words, {
  NetworkIntent? plan,
  bool arabic = false,
}) {
  final text = words.trim();
  if (text.isEmpty) return null;
  final answer = OfflineKnowledge.answerFor(text);
  if (answer == null || answer.trim().isEmpty) return null;
  final reply = AssistantReply(
    answer.trim(),
    quickReplies: [..._followUpChips, 'Not what I meant?'],
    intent: 'howto',
  );
  if (plan == null || !_deviceKind.hasMatch(text.toLowerCase())) {
    return reply;
  }
  return AssistantReply(
    '${reply.text}\n\n${_labTail(plan, arabic: arabic)}',
    quickReplies: [
      for (final node in plan.nodes.take(4)) 'Explain ${node.name}',
      'Not what I meant?',
    ],
    intent: 'howto',
  );
}

/// "Still red" with nothing behind the last answer to continue.
const String _retryQuestion =
    'Then that did not clear it, and what you see now is the evidence. '
    'Three things decide the next step:\n'
    '1. What exactly is on screen or in the output - the colour, the '
    'message, the line that looks wrong.\n'
    '2. What changed since it last worked - a cable, a command, a restart, '
    'a new device.\n'
    '3. How wide it is - one device, one link, one VLAN, or everything.\n\n'
    'Tell me those and I\'ll take it from there.';

/// A follow-up turn, rendered against the topic of the answer before it.
///
/// The topic is not stored anywhere; it is read back out of the
/// conversation, the same way the user would: the last thing that was
/// asked, resolved again by the same readers that answered it. That keeps
/// the assistant stateless - a reopened conversation continues exactly
/// where it stopped, with nothing new to persist.
///
/// Returns null when the follow-up has nothing to continue (the last turn
/// was a greeting, a lab description or a question of the assistant's own),
/// so the turn is handled as an ordinary message.
AssistantReply? _resumeLastAnswer(
  String rawText, {
  required List<ChatMessage> history,
  required NetworkIntent? plan,
  required String target,
  bool arabic = false,
}) {
  final followUp = DialogueFollowup.read(rawText);
  if (followUp.isNone) return null;
  // "and 2 switches" continues a lab, not an answer: the planner owns it.
  if (DialogueFollowup.isCountedAspect(followUp)) return null;
  if (followUp.kind == FollowUpKind.tone) {
    // The chat stores a typed tone preference the way its message menu
    // does. This is only reached if it did not.
    return const AssistantReply('Got it.', intent: 'ack');
  }
  // "And vlans?" is the VLAN answer; "and rstp?" the RSTP one. Words that
  // answer by themselves are answered by themselves, whatever was said
  // before - but only when they really do: "and the timers?" does not.
  if (followUp.kind == FollowUpKind.aspect) {
    final own = _ownAnswer(followUp.aspect, plan: plan, arabic: arabic);
    if (own != null) {
      return arabic
          ? AssistantReply(
              '$_arabicLead\n\n${own.text}',
              questions: own.questions,
              quickReplies: own.quickReplies,
              intent: own.intent,
            )
          : own;
    }
    // "What is <something>?" looks like a continuation and is a whole
    // question. With no answer of its own it is handled as one, below.
    if (followUp.standalone) return null;
  }
  final last = _lastAnsweredAsk(history, current: rawText);
  if (last == null) {
    // No earlier answer to continue, but a lab on the table: "the
    // commands" are the lab's own. That answer was the plan dump. "Give me
    // an example" stays what it was - a question about which part.
    final wantsCommands = followUp.kind == FollowUpKind.commands;
    final commands = wantsCommands ? _planCommands(plan, target) : null;
    if (commands == null || !arabic) return commands;
    return AssistantReply(
      '$_arabicLead\n\n${commands.text}',
      questions: commands.questions,
      quickReplies: commands.quickReplies,
      intent: commands.intent,
    );
  }
  final bridgedLastAsk = ArabicNetworkingBridge.hasArabic(last.ask)
      ? ArabicNetworkingBridge.bridge(last.ask)
      : last.ask;
  final focus = _answerFocus(bridgedLastAsk);
  final tech = focus.tech;
  final playbook = focus.playbook;
  final String? rawBody = switch (followUp.kind) {
    FollowUpKind.shorter =>
      tech != null
          ? _shortVersion(tech)
          : playbook != null
          ? _shortPlaybook(playbook)
          : _condense(last.answer),
    FollowUpKind.simpler =>
      tech != null
          ? _plainVersion(tech)
          : playbook != null
          ? _shortPlaybook(playbook)
          : _condense(last.answer),
    FollowUpKind.longer =>
      tech != null
          ? NetworkingIntellect.renderAs(tech, 'what')
          : playbook != null
          ? NetworkingPlaybooks.render(playbook)
          : null,
    FollowUpKind.why =>
      tech == null ? null : NetworkingIntellect.renderAs(tech, 'why'),
    FollowUpKind.commands || FollowUpKind.example =>
      tech == null ? null : NetworkingIntellect.renderAs(tech, 'how'),
    FollowUpKind.verify =>
      tech == null || tech.verify.isEmpty ? null : _verifyVersion(tech),
    FollowUpKind.retry => _afterRetry(
      bridgedLastAsk,
      tech: tech,
      playbook: playbook,
    ),
    FollowUpKind.aspect => tech == null ? null : _aspectAnswer(followUp, tech),
    FollowUpKind.tone || FollowUpKind.none => null,
  };
  final arFallback = arabic && rawBody == null
      ? ArabicKnowledgeRenderer.renderFor(
          topicId: tech?.id ?? _concept(bridgedLastAsk),
          understood: bridgedLastAsk,
          rawText: last.ask,
        )
      : null;
  final body = rawBody ?? arFallback;
  if (body == null || body.trim().isEmpty) return null;
  return AssistantReply(
    arabic && arFallback == null ? '$_arabicLead\n\n$body' : body,
    quickReplies: [
      ..._resumeChips(followUp.kind, hasEntry: tech != null),
      ..._nextStepsFor(plan, help: true),
    ],
    intent: 'howto',
  );
}

/// "Give me the commands" with a lab on the table and no earlier answer to
/// continue: the commands are the lab's own, composed from its devices,
/// addressing and routing. Null when the plan carries nothing to compose.
AssistantReply? _planCommands(NetworkIntent? plan, String target) {
  if (plan == null || plan.nodes.isEmpty) return null;
  final routing = plan.routing.toLowerCase();
  final routingTopic = routing.contains('ospf')
      ? 'ospf'
      : routing.contains('eigrp')
      ? 'eigrp'
      : 'static';
  final sections = <String>[];
  for (final topic in [routingTopic, if (plan.vlans.length > 1) 'vlan']) {
    final section = _groundedSection(topic, plan, target);
    if (section != null && section.trim().isNotEmpty) sections.add(section);
  }
  final addressing = _addressingCommands(plan);
  if (addressing != null) sections.add(addressing);
  if (sections.isEmpty) return null;
  return AssistantReply(
    'The commands for the lab on the table (${_labLine(plan)}), built from '
    'its own devices and addressing:\n\n'
    '${sections.join('\n\n')}\n\n'
    'For one device, name it ("explain R1"). To change the design, say '
    'the change ("use OSPF").',
    quickReplies: _nextStepsFor(plan, help: true),
    intent: 'howto',
  );
}

/// The plan's addressing as configuration: every router interface with its
/// `ip address` line, and every host with the address, mask and gateway
/// it is given. Nothing is invented - only interfaces the plan addressed
/// appear.
String? _addressingCommands(NetworkIntent plan) {
  if (plan.addressing.isEmpty) return null;
  final kind = {
    for (final node in plan.nodes)
      node.name.toLowerCase(): node.type.toLowerCase(),
  };
  final routers = plan.addressing
      .where((a) => kind[a.node.toLowerCase()] == 'router')
      .toList();
  final hosts = plan.addressing
      .where(
        (a) =>
            kind[a.node.toLowerCase()] != 'router' &&
            kind[a.node.toLowerCase()] != 'switch' &&
            kind[a.node.toLowerCase()] != 'cloud',
      )
      .toList();
  final b = StringBuffer();
  if (routers.isNotEmpty) {
    var current = '';
    for (final a in routers.take(12)) {
      if (a.node.toLowerCase() != current) {
        current = a.node.toLowerCase();
        b
          ..writeln()
          ..writeln(current.toUpperCase());
      }
      final slash = a.ipCidr.indexOf('/');
      final ip = slash < 0 ? a.ipCidr : a.ipCidr.substring(0, slash);
      final prefix = slash < 0
          ? 24
          : int.tryParse(a.ipCidr.substring(slash + 1)) ?? 24;
      b
        ..writeln('interface ${a.iface}')
        ..writeln(' ip address $ip ${NetworkTools.prefixToMask(prefix)}')
        ..writeln(' no shutdown');
    }
  }
  if (hosts.isNotEmpty) {
    b
      ..writeln()
      ..writeln('Hosts (Desktop > IP Configuration):');
    for (final a in hosts.take(10)) {
      final slash = a.ipCidr.indexOf('/');
      final ip = slash < 0 ? a.ipCidr : a.ipCidr.substring(0, slash);
      final prefix = slash < 0
          ? 24
          : int.tryParse(a.ipCidr.substring(slash + 1)) ?? 24;
      final gateway = routers
          .where((r) => NetworkTools.sameSubnet(r.ipCidr, a.ipCidr))
          .firstOrNull;
      final gatewayIp = gateway == null
          ? ''
          : ' gateway ${gateway.ipCidr.split('/').first}';
      b.writeln(
        '- ${a.node}: $ip ${NetworkTools.prefixToMask(prefix)}$gatewayIp',
      );
    }
    if (hosts.length > 10) b.writeln('- ... and ${hosts.length - 10} more');
  }
  final text = b.toString().trim();
  return text.isEmpty ? null : text;
}

String _shortVersion(NetworkTech tech) {
  final b = StringBuffer()..writeln('In short: ${tech.summary}');
  if (tech.commands.trim().isNotEmpty) {
    b
      ..writeln()
      ..writeln('On the box:')
      ..write(_firstLines(tech.commands, 3));
  }
  b
    ..writeln()
    ..writeln()
    ..write('Say "more detail" for the full version.');
  return b.toString();
}

String _plainVersion(NetworkTech tech) {
  final b = StringBuffer()..writeln('In plain terms: ${tech.summary}');
  b.writeln();
  b.writeln('- Why it exists: ${tech.whenToUse}');
  if (tech.pitfalls.isNotEmpty) {
    b.writeln('- Where it bites: ${tech.pitfalls}');
  }
  if (tech.verify.isNotEmpty) {
    b.writeln('- How you can see it working: ${tech.verify}');
  }
  return b.toString().trimRight();
}

String _verifyVersion(NetworkTech tech) {
  final b = StringBuffer()..writeln('Check it, read-only:');
  b.writeln(tech.verify);
  if (tech.pitfalls.isNotEmpty) {
    b
      ..writeln()
      ..write(
        'If the check shows nothing, this is what usually hides '
        'behind it: ${tech.pitfalls}',
      );
  }
  return b.toString().trimRight();
}

String _shortPlaybook(DiagnosticPlaybook playbook) {
  final b = StringBuffer()
    ..writeln('${playbook.title}: ${_firstSentence(playbook.meaning)}')
    ..writeln();
  if (playbook.causes.isNotEmpty) b.writeln('- ${playbook.causes.first}');
  if (playbook.checks.isNotEmpty) {
    final check = playbook.checks.first;
    b.writeln('- Check: `${check.command}` - ${check.proves}.');
  }
  return b.toString().trimRight();
}

/// "Still red": the last answer did not fix it. The checks that separate
/// the causes are the next rung, and the next playbook that fits the same
/// report is the one after that.
String? _afterRetry(
  String ask, {
  required NetworkTech? tech,
  required DiagnosticPlaybook? playbook,
}) {
  if (playbook != null) {
    final b = StringBuffer(
      'So that did not clear it. Run these read-only checks and tell me '
      'what the first odd-looking one shows:',
    );
    b.writeln();
    b.writeln();
    for (final check in playbook.checks.take(4)) {
      b.writeln('- `${check.command}` - ${check.proves}.');
    }
    final understood = NetworkingLanguage.understand(
      CasualEnglish.canonical(ask.trim().toLowerCase()),
    );
    final next = KnowledgeIndex.search(
      understood,
      limit: 4,
      kind: KnowledgeKind.playbook,
    ).where((hit) => hit.id != playbook.id && hit.score >= 6).firstOrNull;
    if (next?.playbook != null) {
      b
        ..writeln()
        ..writeln(
          'If all of those look normal, **${next!.title}** is the next '
          'thing that fits: ${_firstSentence(next.playbook!.meaning)}',
        );
    }
    return b.toString().trimRight();
  }
  if (tech != null) {
    final b = StringBuffer(
      'Then the answer above was not the whole story. Check these, in '
      'order:',
    );
    b.writeln();
    if (tech.verify.isNotEmpty) b.writeln('- ${tech.verify}');
    if (tech.pitfalls.isNotEmpty) {
      b.writeln('- What usually hides behind it: ${tech.pitfalls}');
    }
    if (tech.commands.trim().isNotEmpty) {
      b.writeln('- The exact configuration, in case a line is missing:');
      b.write(_firstLines(tech.commands, 6));
    }
    b
      ..writeln()
      ..writeln()
      ..write('Tell me what you see and I\'ll narrow it down.');
    return b.toString().trimRight();
  }
  // Nothing behind the last answer to continue: the next step is what the
  // user sees now, and asking for it beats repeating the first answer.
  return _retryQuestion;
}

/// "And the timers?": the words added to the topic of the last answer. The
/// fact book is asked first, because a number or a short list is the whole
/// answer to "the timers" and the entry's full lesson is what the user
/// has just read; then the entry's own sentences about it; with neither,
/// the combined question goes through the ordinary readers.
String? _aspectAnswer(FollowUp followUp, NetworkTech tech) {
  final aspect = followUp.aspect;
  // Words that answer by themselves are their own question ("and vlans?").
  if (!followUp.combine && _answersAlone(aspect)) return null;
  final names = [tech.name.toLowerCase(), ...tech.aliases]
    ..sort((a, b) => b.length.compareTo(a.length));
  // "Is it secure?" is answered by what the entry says about
  // authentication and security, and by what is on by default.
  final asked = aspect == 'secure'
      ? const ['security', 'authentication', 'secure', 'default']
      : [aspect];
  for (final name in names) {
    for (final word in asked) {
      final fact = NetworkingFactBook.answer('$name $word');
      if (fact != null) return fact;
    }
  }
  final sentences = NetworkingIntellect.aspectSentences(tech, aspect);
  if (sentences != null) return sentences;
  final question = '${tech.name.toLowerCase()} $aspect';
  return NetworkingIntellect.answer(question)?.text ??
      OfflineKnowledge.answerFor(question) ??
      NetworkingIntellect.renderAs(tech, 'what');
}

bool _answersAlone(String aspect) =>
    NetworkingIntellect.answer(aspect) != null ||
    _concept(aspect) != null ||
    OfflineKnowledge.answerFor(aspect) != null;

/// The same answer in less space: its first paragraph and up to three of
/// its points. For an answer that did not come from one corpus entry.
String _condense(String text) {
  final out = <String>[];
  var points = 0;
  for (final line in text.split('\n')) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) {
      if (points >= 3) break;
      continue;
    }
    final point =
        trimmed.startsWith('- ') ||
        trimmed.startsWith('* ') ||
        RegExp(r'^\d+[.)]').hasMatch(trimmed);
    if (point) {
      if (points >= 3) break;
      points++;
    }
    out.add(trimmed);
    if (out.join('\n').length > 520) break;
  }
  final body = out.join('\n').trimRight();
  if (body.isEmpty) return '';
  return '$body\n\nSay "more detail" for the full version.';
}

String _firstLines(String text, int count) {
  final lines = text.trimRight().split('\n');
  return lines.take(count).join('\n');
}

/// The continuation chips offered after a follow-up was answered: every
/// kind but the one just used.
List<String> _resumeChips(FollowUpKind kind, {required bool hasEntry}) {
  if (!hasEntry) {
    return kind == FollowUpKind.shorter || kind == FollowUpKind.simpler
        ? const ['More detail']
        : const [];
  }
  const repeats = {
    FollowUpKind.why: 'Why?',
    FollowUpKind.commands: 'Give me the commands',
    FollowUpKind.example: 'Give me the commands',
    FollowUpKind.verify: 'How do I verify it?',
    FollowUpKind.shorter: 'Simpler',
    FollowUpKind.simpler: 'Simpler',
    FollowUpKind.longer: 'More detail',
  };
  return [
    for (final chip in _followUpChips)
      if (chip != repeats[kind]) chip,
  ];
}

AssistantReply? _englishPingReply(
  String text,
  NetworkIntent? plan,
  String target,
  List<ChatMessage> history,
) {
  final names = plan?.nodes.map((node) => node.name) ?? const <String>[];
  final userTurns = history.reversed
      .where((message) => message.isUser)
      .map((m) => m.text);
  final recent = EnglishNetworkingHelp.previousRequest(text, userTurns);
  final retry = EnglishNetworkingHelp.isRetry(text);
  final open = EnglishNetworkingHelp.isVaguePing(text);
  final askingForEndpoints =
      history.reversed
          .where((message) => !message.isUser && !message.isError)
          .firstOrNull
          ?.text
          .contains(EnglishNetworkingHelp.pingQuestion) ==
      true;
  final recentWasPing =
      recent != null && EnglishNetworkingHelp.mentionsPing(recent);
  final previousPair = recent == null
      ? null
      : EnglishNetworkingHelp.previousPingPair(recent, names, userTurns);
  final explicit = EnglishNetworkingHelp.namedPing(
    text,
    names,
    answeringPingQuestion: askingForEndpoints,
  );
  if (explicit == null &&
      !open &&
      !(retry && (recentWasPing || previousPair != null))) {
    return null;
  }

  var pair = explicit ?? previousPair;
  if (pair == null && plan != null && recentWasPing) {
    final previous = ReachabilityQuestion.parse(recent, plan);
    pair = previous == null
        ? EnglishNetworkingHelp.namedPing(recent, names)
        : (source: previous.from, destination: previous.to);
  }
  if (plan == null || pair == null) {
    return AssistantReply(
      EnglishNetworkingHelp.askForPingEndpoints(names),
      questions: [EnglishNetworkingHelp.pingQuestion],
      intent: 'clarify',
    );
  }
  final verdict = TopologyReasoner.explain(
    plan: plan,
    from: pair.source,
    to: pair.destination,
    target: target,
  );
  const followUp =
      'Does the ping time out, or does it say “Destination host unreachable”?';
  return AssistantReply(
    retry ? '${verdict.toText()}\n\n$followUp' : verdict.toText(),
    questions: retry ? const [followUp] : const [],
    quickReplies: verdict.quickReplies,
    intent: 'reachability',
    reachabilityVerdict: verdict,
  );
}
