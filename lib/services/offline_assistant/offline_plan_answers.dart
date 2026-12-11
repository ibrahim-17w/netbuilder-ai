part of 'package:net_builder/services/offline_assistant_service.dart';

// Plan answers: the plan inventory and change descriptions, the repair entry
// points, next-step chips and the one-line lab summary.

/// The half of a two-intent turn that no answer branch speaks: the lab
/// the user described while asking their question.
///
/// Two states, two different things to say. A brief that is still missing
/// critical scale is not a lab yet, so the note carries the questions and
/// says it is not planned; a brief that is ready says so and names the
/// words that build it. Either way it is ONE line at the end of a real
/// answer - the question stays the point of the reply.
///
/// The lab is named with [_labLine], the same rendering the ack, change and
/// "nothing changed" replies use, so a lab reads one way wherever the chat
/// mentions it.
String _briefNote(NetworkIntent? plan, List<ClarificationQuestion> clarifying) {
  if (plan == null || plan.nodes.isEmpty) return '';
  final described = _labLine(plan);
  if (described.isEmpty) return '';
  if (clarifying.isNotEmpty) {
    final asks = [
      for (final q in clarifying)
        if (q.question.trim().isNotEmpty) q.question.trim(),
    ];
    return asks.isEmpty
        ? 'You\'re also describing a lab with $described. It\'s not '
              'planned yet - tell me the rest and I\'ll plan it.'
        : 'You are also describing a lab with $described, which I have not '
              'planned yet: ${asks.join(' ')}';
  }
  return 'You are also describing a lab with $described - say "build the '
      '.pkt" and I\'ll compile it offline.';
}

/// The ask-before-plan reply: the questions, the way out ("just build
/// it"), and quick replies that are the answers themselves. The plan
/// already parsed - it just is not being committed in this reply.
AssistantReply _clarifyReply(
  List<ClarificationQuestion> questions,
  String opening,
  bool arabic, {
  NetworkIntent? plan,
}) {
  final localized = [
    for (final question in questions)
      ClarificationService.localize(question, arabic: arabic),
  ];
  final b = StringBuffer();
  if (opening.isNotEmpty) b.writeln('$opening\n\n');
  if (plan != null && plan.nodes.isNotEmpty) {
    final description = _naturalizeLastComma(_labLine(plan));
    b
      ..writeln(
        arabic
            ? 'سجّلت الأجهزة المذكورة: $description.'
            : 'I have noted $description.',
      )
      ..writeln();
  }
  b
    ..writeln(
      arabic
          ? 'أحتاج توضيحاً قبل تثبيت الخطة.'
          : questions.length == 1
          ? '**One quick thing before I plan this:**'
          : '**Two quick things before I plan this:**',
    )
    ..writeln();
  for (var i = 0; i < questions.length; i++) {
    b.writeln('${i + 1}. ${localized[i].question}');
  }
  b
    ..writeln()
    ..writeln(
      arabic
          ? 'أجب عن المطلوب؛ لم أغيّر الشبكة أو أبنِ ملفاً.'
          : 'Tap an answer, or say "just build it" and I\'ll use safe '
                'defaults for what is still open. Nothing is compiled until you '
                'say so.',
    );
  return AssistantReply(
    b.toString().trim(),
    // Chip order serves the composer's 4-chip cap: the FIRST question's
    // answers, then the way out, then the rest. The second question is
    // fully readable in the text and becomes the next turn's chips once
    // the first is answered - the ack loop carries the conversation.
    quickReplies: [
      if (localized.isNotEmpty) ...localized.first.quickReplies,
      if (!arabic) 'Just build it with defaults',
      for (final q in localized.skip(1)) ...q.quickReplies,
    ],
    intent: 'clarify',
  );
}

/// The findings that would be baked into the file, computed with the same
/// validator call and the same target the build card uses, so this service
/// and the card can never disagree about whether a plan is buildable.
/// Validated on the offline path: the canonical builder compiles the plan
/// to a file (up to the 120-device offline bound), and the tighter live
/// placement bound is a dispatch-time concern, not a plan defect - gating
/// advice on it dead-ended every 51-120 device plan behind a refusal.
List<ValidationIssue> _blocking(NetworkIntent plan, String target) {
  try {
    return ValidatorService.validate(
      plan,
      target: target,
      offlineBuild: true,
    ).where((i) => i.blocks).toList();
  } catch (_) {
    return const [];
  }
}

/// What a tap could say next. Only things the offline path can act on, so a
/// tap never dead-ends.  A plan with findings that block the build does not
/// offer the build: the chip would only lead back to a refusal.
List<String> _nextStepsFor(
  NetworkIntent? plan, {
  bool building = false,
  List<ValidationIssue> blocked = const [],
  bool help = false,
}) {
  if (plan == null || plan.nodes.isEmpty) return const [];
  return [
    if (!help && blocked.isEmpty) 'Build the .pkt',
    'Show me the build instructions',
    if (!help && plan.routing != 'ospf') 'Use OSPF for routing',
    if (!help && plan.routing == 'ospf') 'Use static routing instead',
  ];
}

/// Explain the blockers on the plan without changing it. This is used by
/// the build card's "What should I change?" button and by equivalent
/// questions typed into chat.
AssistantReply _oaExplainPlanRepair({
  required NetworkIntent? plan,
  required String target,
  List<String> pendingQuestionIds = const [],
}) {
  if (plan == null || plan.nodes.isEmpty) {
    return const AssistantReply(
      'There\'s no plan to check yet.',
      intent: 'fix',
    );
  }
  final blocking = _blocking(plan, target);
  if (blocking.isEmpty) {
    if (pendingQuestionIds.isNotEmpty) {
      final questions = <ClarificationQuestion>[
        for (final id in pendingQuestionIds)
          ?ClarificationService.questionById(id),
      ];
      final prompts = questions.isEmpty
          ? 'the pending design question(s)'
          : questions.map((q) => '"${q.question}"').join(' ');
      final quickReplies = <String>[
        'Just build it with defaults',
        for (final q in questions) ...q.quickReplies,
      ].take(5).toList();
      return AssistantReply(
        'Nothing structural blocks this plan, but the Build card is waiting '
        'for your answer to $prompts.\n\n'
        'Reply with your choice (or say "just build it with defaults") to '
        'unlock the Build button.',
        quickReplies: quickReplies,
        intent: 'clarify',
      );
    }
    return AssistantReply(
      'Nothing in this plan blocks the build. If an older build card is '
      'still disabled, it belongs to an earlier plan version; ask me to '
      'build the current plan for a fresh card.',
      intent: 'fix',
    );
  }

  final repair = PlanRepairService.repair(plan, target: target);
  final overLimit =
      ValidatorService.isPacketTracerTarget(target) &&
      plan.nodes.length > ValidatorService.packetTracerOfflineMaxDevices;
  final b = StringBuffer();
  if (overLimit) {
    b
      ..writeln(
        'This plan has ${plan.nodes.length} devices, but the offline '
        'Packet Tracer builder is limited to '
        '${ValidatorService.packetTracerOfflineMaxDevices} devices. It is '
        '${plan.nodes.length - ValidatorService.packetTracerOfflineMaxDevices} '
        'over that limit, so cable or IP repairs cannot make it buildable. '
        '(Live placement in Packet Tracer itself is recommended at '
        '${ValidatorService.packetTracerMaxDevices} or fewer.)',
      )
      ..writeln(
        'I won\'t remove or replace devices without your choice. Tell me '
        'the intended total and counts by device type, and which unsupported '
        'models to replace or remove.',
      );
  } else if (repair.changes.isNotEmpty) {
    b
      ..writeln(
        'I can safely fix ${HumanLanguage.count(repair.changes.length, 'issue')} '
        'without changing the requested device types. Say "fix the plan" '
        'to apply them.',
      )
      ..writeln()
      ..writeln('The rest need a decision from you:');
  } else {
    b.writeln(
      'I can\'t fix these automatically - each one needs a choice from you:',
    );
  }
  b.writeln();
  for (final issue in blocking.take(5)) {
    b.writeln('- ${HumanLanguage.finding(issue.severity, issue.message)}');
  }
  if (blocking.length > 5) {
    b.writeln('- ...and ${blocking.length - 5} more.');
  }
  final remedy = _remedyFor(blocking, plan: plan);
  if (remedy.isNotEmpty) {
    b
      ..writeln()
      ..writeln(remedy);
  }
  return AssistantReply(
    b.toString().trimRight(),
    // Oversized plans may still have a safe local credential repair. Keep
    // the action available when the repair pass found one; applying it does
    // not pretend to clear the independent size/model blockers.
    quickReplies: [
      if (overLimit)
        'Make them ${ValidatorService.packetTracerOfflineMaxDevices} devices',
      if (repair.changes.isNotEmpty) 'Fix the plan',
    ],
    intent: 'fix',
  );
}

/// The answer to a repair request: run the deterministic repair pass over
/// the standing plan, say exactly what changed, and - when the pass could
/// not clear everything by itself - say which findings are left and that
/// they need a decision from the user.
///
/// Public because the chat runs this same path BEFORE it consults a model,
/// so "fix the plan" behaves identically with and without a key.
AssistantReply _oaFixPlan({
  required NetworkIntent? plan,
  required String target,
  List<String> suggestions = const [],
  String opening = '',

  /// The user asked for the build in the same message ("...then build").
  /// The wording then promises what happens next instead of asking for the
  /// click that was already given.
  bool andBuild = false,

  /// When named, the repair runs ONLY the passes for these fix kinds: the
  /// per-finding "Apply this fix" cards each promise one change, and a
  /// single-kind tap must not drag every other repair along with it.
  Set<String>? only,
}) {
  if (plan == null || plan.nodes.isEmpty) {
    return AssistantReply(
      _join(
        opening,
        'There\'s no plan to fix yet. Describe the lab - for example '
        '"2 routers, 2 switches and 15 PCs with OSPF" - and I\'ll plan it '
        'and clear any finding that comes up.',
      ),
      quickReplies: _exampleReplies,
      intent: 'fix',
    );
  }
  final blocking = _blocking(plan, target);
  if (blocking.isEmpty) {
    // The plan is clean, so the only thing that can still be wrong is the
    // CARD: it was written for an earlier revision of this same network
    // (a build card whose button says "Fix the plan first" for a plan with
    // nothing wrong with it). The fresh card on this reply is what replaces
    // it, so say that instead of pretending to repair something.
    final b = StringBuffer()
      ..writeln(
        'This plan is clean - the checks found nothing that would end up '
        'in the .pkt (${_labLine(plan)}).',
      )
      ..writeln()
      ..writeln(
        andBuild
            ? 'Nothing to repair, so I\'m compiling it as it stands: the '
                  '.pkt is written offline, with no Packet Tracer and no API '
                  'key.'
            : 'If you pressed Build on an older card, that card was written '
                  'for an earlier version of this network. The card on this '
                  'reply matches the plan you can see now, so it builds that.',
      );
    if (suggestions.isNotEmpty) {
      b
        ..writeln()
        ..writeln('Worth knowing:')
        ..writeln('- ${suggestions.first}');
    }
    return AssistantReply(
      _join(opening, b.toString().trimRight()),
      quickReplies: _nextStepsFor(plan),
      intent: 'fix',
      repairedPlan: plan,
    );
  }

  final repair = PlanRepairService.repair(plan, target: target);
  final b = StringBuffer();
  final remedy = _remedyFor(repair.remaining, plan: plan);
  final overLimit =
      ValidatorService.isPacketTracerTarget(target) &&
      plan.nodes.length > ValidatorService.packetTracerOfflineMaxDevices;
  if (repair.changes.isEmpty) {
    if (overLimit) {
      b
        ..writeln(
          andBuild
              ? 'I didn\'t build or change this plan. It has '
                    '${plan.nodes.length} devices, above the '
                    '${ValidatorService.packetTracerOfflineMaxDevices}-device '
                    'offline build limit (live placement recommends '
                    '${ValidatorService.packetTracerMaxDevices} or fewer).'
              : 'I left this plan unchanged: it has ${plan.nodes.length} '
                    'devices, above the '
                    '${ValidatorService.packetTracerOfflineMaxDevices}-device '
                    'offline build limit (live placement recommends '
                    '${ValidatorService.packetTracerMaxDevices} or fewer). '
                    'Cable and IP repairs can\'t clear that.',
        )
        ..writeln(
          'I won\'t guess which devices to remove or replace. Tell me the '
          'intended total and counts by device type, plus what to do with '
          'models the bundled templates can\'t build.',
        )
        ..writeln()
        ..writeln('What is still blocking it:');
    } else {
      b
        ..writeln(
          andBuild
              ? 'I didn\'t build it, and I can\'t repair these from here - '
                    'each one needs a choice only you can make:'
              : 'I can\'t repair these from here - each one needs a choice '
                    'only you can make:',
        )
        ..writeln();
    }
    for (final issue in repair.remaining.take(6)) {
      b.writeln('- ${HumanLanguage.finding(issue.severity, issue.message)}');
    }
    if (repair.remaining.length > 6) {
      b.writeln('- ...and ${repair.remaining.length - 6} more.');
    }
    if (remedy.isNotEmpty) {
      b
        ..writeln()
        ..writeln(remedy);
    }
    b
      ..writeln()
      ..writeln(
        'Tell me what to change - for example "move the branch onto '
        '192.168.20.0/24", "add another switch", or "use 192.168.30.0/24" '
        '- and I\'ll plan it in and run the checks again.',
      );
  } else {
    b.writeln('Fixed ${HumanLanguage.count(repair.changes.length, 'issue')}:');
    for (final change in repair.changes.take(8)) {
      b.writeln('- $change');
    }
    if (repair.changes.length > 8) {
      b.writeln('- ...and ${repair.changes.length - 8} more.');
    }
    b.writeln();
    if (repair.remaining.isEmpty) {
      b.writeln(
        andBuild
            ? 'The plan is buildable now (${_labLine(repair.plan)}), so I\'m '
                  'compiling it into a .pkt - offline, no Packet Tracer and '
                  'no API key.'
            : 'The plan is buildable now (${_labLine(repair.plan)}). Press '
                  '"Build the .pkt" below and I compile the whole lab '
                  'offline - no Packet Tracer, no API key.',
      );
    } else {
      b
        ..writeln(
          andBuild
              ? 'I didn\'t build it: these findings would end up in the '
                    '.pkt and they need your call:'
              : 'These still block the build and need your call:',
        )
        ..writeln();
      if (overLimit) {
        b.writeln(
          'The local repair is complete, but the plan still has '
          '${repair.plan.nodes.length} devices, above the '
          '${ValidatorService.packetTracerOfflineMaxDevices}-device offline '
          'build limit. The file remains blocked until you choose the '
          'intended total and device counts, and what to do with unsupported '
          'models.',
        );
        b.writeln();
      }
      for (final issue in repair.remaining.take(6)) {
        b.writeln('- ${HumanLanguage.finding(issue.severity, issue.message)}');
      }
      if (remedy.isNotEmpty) {
        b
          ..writeln()
          ..writeln(remedy);
      }
      b
        ..writeln()
        ..writeln(
          'Tell me how you want them handled and I\'ll fix the rest - the '
          'build follows by itself once nothing is left.',
        );
    }
  }
  return AssistantReply(
    _join(opening, b.toString().trimRight()),
    quickReplies: overLimit
        ? ['Make them ${ValidatorService.packetTracerOfflineMaxDevices} devices']
        : _nextStepsFor(repair.plan, blocked: repair.remaining),
    intent: 'fix',
    repairedPlan: repair.plan,
    repairedFixes: repair.fixes,
  );
}

final RegExp _missingAccountRule = RegExp(
  r'^(\S+)\s+(\S+)\s+rule has an account missing username or password',
);

/// What is left to say for the findings the repair pass could NOT clear.
///
/// The generic examples "fix the plan" otherwise offers are the wrong
/// advice for a missing credential: no amount of topology talk adds a
/// password, and a user who kept saying "fix the plan" was told to move
/// subnets instead of being told the one thing the app needs from them. The
/// same is true of the other classes the app cannot decide on its own - how
/// many ports a switch needs, which VLANs to create - so each one is named
/// with the sentence that settles it.
String _remedyFor(List<ValidationIssue> issues, {NetworkIntent? plan}) {
  final logins = <String>[];
  final extra = <String>[];
  void addLogin(String label) {
    if (!logins.contains(label)) logins.add(label);
  }

  void addRemedy(String remedy) {
    if (!extra.contains(remedy)) extra.add(remedy);
  }

  for (final issue in issues) {
    final m = _missingAccountRule.firstMatch(issue.message);
    if (m != null) {
      addLogin('${m.group(1)!} (${m.group(2)!.toUpperCase()})');
      continue;
    }
    // The same gap said the other way round: the server exists and holds no
    // account at all, which is the shape a profile-based brief lands in.
    if (issue.message.contains('has no AAA login yet')) {
      final server = plan?.security.aaaServer?.trim() ?? '';
      addLogin(server.isEmpty ? 'the AAA server' : '$server (AAA)');
      continue;
    }
    if (issue.message.contains('has no addressing entry')) {
      addRemedy(
        'a device with no address needs a LAN to take one from: say which '
        'subnet it is on, or ask me to add the switch it belongs to',
      );
      continue;
    }
    if (issue.message.contains('has only') && issue.message.contains('ports')) {
      addRemedy(
        'a switch with more cables than ports needs another switch: say '
        '"add another switch" (or name a bigger model - a 3560 has 24 '
        'FastEthernet plus 4 GigabitEthernet) and I plan it in',
      );
      continue;
    }
    if (issue.message.contains('Inter-VLAN routing') ||
        issue.message.contains('VLAN')) {
      addRemedy(
        'VLAN work needs the VLAN list: say "VLANs 10, 20 and 30" and I '
        'create them and put the ports in them',
      );
    }
  }
  final b = StringBuffer();
  if (logins.isNotEmpty) {
    // The repair now clears this one, so the advice changes with it: ask
    // for the repair instead of dictating a sentence. The sentence used to
    // be given as the ONLY way the finding could clear, and it cleared
    // nothing - no phrasing with "AAA username", "aaa client name" or "add
    // username" turns into an account, so a user who followed it exactly
    // pressed Fix again forever.
    b.writeln(
      'Press "Fix the plan" below and I write a placeholder account on '
      '${logins.join(', ')} and report it in the same answer - then change '
      'it to a real one before you rely on it.',
    );
  }
  for (final remedy in extra) {
    if (b.isNotEmpty) b.writeln();
    b.writeln('$remedy.');
  }
  return b.toString().trimRight();
}

/// A short question asked while a plan exists is a follow-up about that plan,
/// not a fresh start - say so, the way a person keeping notes would.
String _continuity(NetworkIntent? plan, String t, List<ChatMessage> history) {
  if (plan == null || plan.nodes.isEmpty || history.isEmpty) return '';
  final words = t.split(_oaWhitespace).where((w) => w.isNotEmpty).length;
  if (words > 6) return '';
  return 'For the lab you have planned (${_labLine(plan)}):\n\n';
}

/// The plan in one clause, using plurals a person would use.
String _labLine(NetworkIntent plan) {
  String many(int n, String one, String plural) =>
      '$n ${n == 1 ? one : plural}';
  int count(String type) => plan.nodes.where((n) => n.type == type).length;
  final bits = <String>[
    if (count('router') > 0) many(count('router'), 'router', 'routers'),
    if (count('switch') > 0) many(count('switch'), 'switch', 'switches'),
    if (count('pc') > 0) many(count('pc'), 'PC', 'PCs'),
    if (count('server') > 0) many(count('server'), 'server', 'servers'),
    if (plan.vlans.isNotEmpty) 'VLANs ${plan.vlans.join(', ')}',
    if (plan.routing != 'static') plan.routing.toUpperCase(),
    if (plan.security.requested) 'security controls',
  ];
  return bits.isEmpty
      ? HumanLanguage.count(plan.nodes.length, 'device')
      : HumanLanguage.list(bits);
}

final RegExp _changeVerb = RegExp(
  r'\b(add|adding|change|changing|set|update|remove|delete|rename|convert|replace|switch it|make it|turn it|modify)\b',
);
final RegExp _deviceCount = RegExp(
  r'\d+\s*(routers?|switches|switch|pcs?|servers?|laptops?|printers?|firewalls?)',
);

/// A WH-word, anywhere in the sentence. [_howtoShaped] only looks at the
/// START of the message, which is why "2 routers and 4 switches, what is
/// the best colour for the cable" read as a build request and the question
/// in the middle of it went unanswered.
final RegExp _whWord = RegExp(
  r'\b(what|why|how|which|where|who|whose|when)\b',
  caseSensitive: false,
);

/// Devices and protocols that make a short message a topic ("and vlans?")
/// rather than an opener ("hmm") - and that mark an identity opener
/// wearing a network question ("what can you do about the OSPF
/// adjacency") as a real question. One list, so both readers agree.
final RegExp _deviceWords = RegExp(
  r'\b(router|routers|switch|switches|pc|pcs|server|servers|laptop|'
  r'laptops|printer|printers|firewall|ap|wifi|wireless|vlan|vlans|ospf|'
  r'eigrp|bgp|subnet|subnets|network|networks|lab|labs|office|site|'
  r'sites|dhcp|dns|aaa|vpn|acl|tacacs|nat|rip|isis|bgp|phone|phones|'
  r'camera|cameras|ip phone|wireless router|access point)\b',
);

/// Networking words the device list above misses, but that still say
/// "this is a network question" to the identity guard: PAT, the internet
/// itself, interfaces, neighbours.
final RegExp _networkWords = RegExp(
  r'\b(internet|pat|interfaces?|gateways?|wans?|lans?|spanning|'
  r'adjacency|adjacencies|neighbou?rs?|ethernet|packet tracer|ios|cli)\b',
);

final RegExp _useChange = RegExp(
  r'\buse\s+(?:ospf|eigrp|bgp|rip|static|a\s+\d|'
  r'\d{1,3}(?:\.\d{1,3}){3})',
);

bool _isChange(String t) {
  if (t.isEmpty) return false;
  // "After adding an ACL the network broke" reports a fault that followed a
  // change; it is not an instruction to add one.
  if (FaultReport.isReport(t)) return false;
  // "add 2 routers" is a build request, not a change to an existing plan.
  if (_deviceCount.hasMatch(t)) return false;
  // "how do I change the hostname?" asks HOW it is done; it is not an
  // instruction to change the standing plan.
  if (_howtoShaped(t)) {
    return false;
  }
  // "use ospf" / "use a 4331" / "use 192.168.30.0/24" are instructions to
  // change the standing plan - they are literally the phrasings the
  // app's own suggestion chips and examples use. Without this clause
  // they fell to the build answer, whose change-delta line happened to
  // carry the news; with the plan-aware composer on that path, the
  // change must be claimed here first.
  final useChange = _useChange.hasMatch(t);
  return _changeVerb.hasMatch(t) || useChange;
}

/// A question about HOW something is done rather than an instruction:
/// the shape check the concept reader and the plan-aware rescue both
/// apply before a device count can mean "build brief".
bool _howtoShaped(String t) =>
    t.startsWith('how ') ||
    t.startsWith('what ') ||
    t.startsWith('where ') ||
    t.startsWith('which ') ||
    t.startsWith('why ') ||
    t.endsWith('?');

final RegExp _fixVerb = RegExp(
  r'^(fix|repair|solve|resolve|correct|mend|clear)\b',
);
final RegExp _fixTarget = RegExp(
  r'\b(plan|it|them|these|those|this|everything|all|errors?|findings?|'
  r'problems?|issues?|duplicates?|conflicts?|warnings?|blockers?|network|'
  r'lab)\b',
);

final RegExp _questionLead = RegExp(
  r'^(how|what|why|when|where|which|who|is|are|does|do)\b',
);

final RegExp _politeLead = RegExp(
  r'^(?:can|could|would|will|please|kindly)\s+(?:you\s+)?',
);

final RegExp _trailingPunct = RegExp(r'[?.!,;\u061f\u060c\s]+$');

final RegExp _bareFixVerb = RegExp(
  r'^(fix|repair|solve|resolve|correct|mend|clear)$',
);

/// True when the message is an INSTRUCTION to repair the standing plan
/// rather than a question about repair.
///
/// This is the reader behind the reported "I told it in the chat to fix the
/// plan and it didn't": "fix" was not a change verb, so the message fell
/// through to the build branch and the answer described the same broken plan
/// again. Public because the chat runs the same test before it consults a
/// model, so the behaviour does not depend on whether a key is set.
bool _oaLooksLikeRepairRequest(String text) {
  var t = text.trim().toLowerCase();
  if (t.isEmpty) return false;
  // "how do I fix an OSPF neighbour?" asks how, and "why is it broken?"
  // asks why: neither is an instruction to change this plan.
  if (_questionLead.hasMatch(t)) {
    return false;
  }
  // "Can you fix the plan?" is a request, however politely it is phrased.
  t = t.replaceFirst(_politeLead, '');
  t = t.replaceAll(_trailingPunct, '');
  if (!_fixVerb.hasMatch(t)) return false;
  // "fix 2 routers" is a build request, not a repair of what stands.
  if (_deviceCount.hasMatch(t)) return false;
  // A bare verb, or a verb with the thing it repairs named.
  return _fixTarget.hasMatch(t) || _bareFixVerb.hasMatch(t);
}

/// True for a question asking what is stopping the current plan from being
/// built. Keep this separate from [looksLikeRepairRequest]: asking for an
/// explanation must not mutate the plan or get parsed as a new lab.
bool _oaAsksHowToFixPlan(String text) {
  final t = text.trim().toLowerCase();
  if (t.isEmpty) return false;
  return RegExp(
    r'\bwhat\s+(?:(?:do|should|must)\s+i\s+)?(?:need\s+to\s+)?'
    r'(?:change|choose|select)\b.*\b(?:fix|build|unblock|clear)\b|'
    r'\bwhat\s+is\s+(?:blocking|stopping)\s+(?:the\s+)?(?:build|plan)\b|'
    r'\bwhy\s+(?:can\s*not|can.t|won.t)\s+i\s+build\b',
  ).hasMatch(t);
}

bool _isFix(String t) => _oaLooksLikeRepairRequest(t);

final RegExp _thenBuild = RegExp(
  r'\b(then|and|then\s+please|after\s+that|afterwards|after)\b[^.]{0,20}?'
  r'\b(build|compile|generate|produce|write|create|make)\b',
);

final RegExp _buildIt = RegExp(
  r'\b(build|compile|generate|produce|write)\s+(it|that|them|the\s+'
  r"(?:file|\.?pkt|lab|network))\b",
);

/// True when a repair request also asks for the BUILD in the same breath:
/// "fix every finding you got then build", "repair the plan and compile it".
///
/// Without this the sentence was answered literally - the app repaired the
/// plan and then waited for a second click on a card the user had already
/// asked for, which is what "fix every finding then build is still a no-op"
/// was describing. The repair runs first either way; this only decides
/// whether the build follows it without being asked twice.
bool _oaAsksToBuildAfterRepair(String text) {
  if (!_oaLooksLikeRepairRequest(text)) return false;
  final t = text.toLowerCase();
  return _thenBuild.hasMatch(t) || _buildIt.hasMatch(t);
}

/// The findings that would withhold a build for [plan], with the same
/// validator call and target the build card uses. Public so the chat can ask
/// "did the repair clear it?" and act on the answer (build now, or say what
/// is still in the way) without duplicating the gate.
List<ValidationIssue> _oaBlockingFindings(
  NetworkIntent plan, {
  String target = 'packet-tracer',
}) => _blocking(plan, target);

String _buildAnswer(
  NetworkIntent plan,
  List<String> suggestions,
  String originalAsk, {
  String opening = '',
  NetworkIntent? previousPlan,
  String target = 'packet-tracer',
  int seed = 0,
  String tone = '',
  bool concise = false,
}) {
  final routers = plan.nodes.where((n) => n.type == 'router').length;
  final switches = plan.nodes.where((n) => n.type == 'switch').length;
  final statedTotal = _statedDeviceTotal(originalAsk);
  final counts = <String, int>{};
  for (final node in plan.nodes) {
    counts[node.type] = (counts[node.type] ?? 0) + 1;
  }
  final types = counts.keys.toList()..sort(_byDeviceOrder);
  final parts = <String>[
    for (final type in types)
      HumanLanguage.count(counts[type]!, _deviceLabel(type)),
  ];

  final sb = StringBuffer();
  // A capability the offline service model cannot deliver is stated in the
  // answer that describes the plan, not only in a ledger card: the GUI
  // stress run asked for Active Directory and DHCP failover and got a lab
  // description that never said either was unsupported.
  final unsupported = UnsupportedServiceCapabilities.namedIn(originalAsk);
  if (unsupported.isNotEmpty) {
    sb
      ..writeln(
        'I can plan the hardware, but not '
        '${HumanLanguage.list(unsupported)}: this is not implemented by '
        'the offline service model or the Packet Tracer server generator, '
        'and the plan below does not claim it.',
      )
      ..writeln();
  }
  if (opening.trim().isNotEmpty) {
    sb
      ..writeln(opening)
      ..writeln();
  }
  // What changed since the last turn, so a follow-up reads as a continuation
  // of one conversation rather than a fresh description of a lab. The
  // opener is one of a few equivalent wordings, picked by the same
  // conversation seed as the rest of the chat's variety.
  final delta = NetworkIntent.planChangeSummary(previousPlan, plan);
  if (delta.isNotEmpty) {
    sb
      ..writeln(
        '${_pick(const ["Here's what changed:", 'Since last time:', 'I updated it:'], seed)} $delta.',
      )
      ..writeln();
  }
  // The total is stated as well as the breakdown, so the number the user
  // reads here is the same number the build card and the .pkt report. A
  // summary that only listed the parts left nothing to compare against a
  // card that said "2 device(s), 0 link(s)".
  //
  // Before describing the plan, check the counts the user actually wrote. A
  // typo-heavy brief that the parser mangled used to get "Here's the lab"
  // over the OLD plan - confidently wrong about how many PCs were asked
  // for. A mismatch is now said out loud instead of hidden in a plan dump.
  final countNotes = <String>[];
  final hedged = RegExp(
    r'\beach\b|\bper\b|\bevery\b|\bat least\b|\bminimum\b|\bup to\b|'
    r'\bmax(?:imum)?\b|\bmore than\b',
    caseSensitive: false,
  ).hasMatch(originalAsk);
  if (!hedged) {
    for (final entry in _statedCounts(originalAsk).entries) {
      final have = counts[entry.key] ?? 0;
      if (have != entry.value) {
        countNotes.add(
          '${entry.value} ${_deviceLabel(entry.key)} asked, $have in the plan',
        );
      }
    }
  }
  final askedRouting = RegExp(
    r'\b(ospf|eigrp|bgp|rip)\b',
    caseSensitive: false,
  ).firstMatch(originalAsk)?.group(1)?.toLowerCase();
  if (askedRouting != null && plan.routing.toLowerCase() != askedRouting) {
    countNotes.add('$askedRouting asked, the plan runs ${plan.routing}');
  }
  if (countNotes.isNotEmpty) {
    sb
      ..writeln(
        'Heads up: your brief and the plan on the table disagree '
        '(${countNotes.join('; ')}). I did not silently change either one - '
        'confirm the counts before building.',
      )
      ..writeln();
  }
  sb.writeln(
    "Here's the lab: ${parts.isEmpty ? 'no devices' : HumanLanguage.list(parts)}"
    ' — ${HumanLanguage.count(plan.nodes.length, 'device')} in total.',
  );
  if (statedTotal != null && statedTotal != plan.nodes.length) {
    sb.writeln(
      "Your brief says $statedTotal devices but this plan has "
      '${plan.nodes.length}. I haven\'t guessed which to drop - confirm the '
      'counts before building.',
    );
  }
  // A brief that named only servers gets the gear a person would draw to
  // connect them. Say so: three extra devices appearing without a word is
  // as confusing as the blocked build it replaced.
  final addedGear = <String>[
    for (final node in plan.nodes)
      if (node.type == 'router') node.name,
    for (final node in plan.nodes)
      if (node.type == 'switch') node.name,
  ];
  final mentionsGear = RegExp(
    r'\b(?:routers?|switches?)\b',
    caseSensitive: false,
  ).hasMatch(originalAsk);
  if (!mentionsGear &&
      addedGear.isNotEmpty &&
      plan.nodes.any((node) => node.type == 'server')) {
    final router = plan.security.aaaRouter;
    sb.writeln(
      'I added ${HumanLanguage.list(addedGear)} to connect them'
      '${plan.security.aaa && router != null ? '; the AAA logins are '
                'applied on $router' : ''}.',
    );
  }
  sb.writeln(_inventoryLine(plan));
  // Link count and routing share one sentence so the numbers in this
  // paragraph match the build card and the .pkt report without a revision
  // hash the user cannot check.
  sb.writeln(
    '${HumanLanguage.count(plan.links.length, 'link')}'
    '${plan.routing.trim().isEmpty ? '' : ', running ${plan.routing.toLowerCase() == 'static' ? 'static routing' : plan.routing.toUpperCase()}'}.',
  );
  if (plan.addressing.isNotEmpty) {
    sb.writeln(
      'Addressing: ${plan.addressing.take(6).map((a) => '${a.node} ${a.iface} is ${a.ipCidr}').join(', ')}'
      '${plan.addressing.length > 6 ? ' ...' : ''}',
    );
  }
  // Which server does what, in one line. A brief that names roles and a
  // count can be read two ways ("2 servers ... and an HTTP server"); this
  // shows the reading the plan took, so a wrong guess is visible and easy
  // to correct instead of hiding behind a device count.
  final serverRoles = <String>[
    for (final node in plan.nodes)
      if (node.type == 'server' && node.services.isNotEmpty)
        '${node.name} runs ${_serviceSentence(node.services)}',
  ];
  if (serverRoles.isNotEmpty) {
    // Four is as many as fits in a readable sentence; a big server farm
    // says how many more it has instead of running on for a paragraph.
    final shown = serverRoles.take(4).toList();
    final extra = serverRoles.length - shown.length;
    sb.writeln(
      'Server roles: ${HumanLanguage.list(shown)}'
      '${extra > 0 ? ', plus $extra more' : ''}.',
    );
  }
  final advice = <String>[];
  if (plan.routing == 'static' && routers > 1) {
    advice.add(
      '- With more than one router, OSPF is usually easier than '
      'hand-written static routes - say "use ospf" to switch.',
    );
  }
  if (switches > 1) {
    // Advice has to describe the plan that will actually be built: telling
    // the user to trunk a link that is not in the plan sends them looking
    // for a cable that does not exist.
    final switchNames = plan.nodes
        .where((n) => n.type == 'switch')
        .map((n) => n.name.toLowerCase())
        .toSet();
    final trunk = plan.links.any(
      (l) =>
          switchNames.contains(l.a.toLowerCase()) &&
          switchNames.contains(l.b.toLowerCase()),
    );
    if (trunk) {
      advice.add(
        '- Make the switch-to-switch cable a trunk and leave the '
        'device ports as access ports.',
      );
    } else {
      advice.add(
        '- The switches are not cabled to each other in this plan, '
        'so there is no trunk yet - say "add a trunk between the '
        'switches" and I\'ll add the link as well as the config.',
      );
    }
  }
  if (!plan.security.requested) {
    advice.add(
      '- If this is a secure/graded lab, add port security on the '
      'user ports plus an ACL or VPN - I can plan those too.',
    );
  }
  // A "shorter answers" preference drops the suggestions block - the lab
  // description and the build path stay; the unsolicited extras go. The
  // blocking findings never go: they are the reason the build button is
  // off, and a warning is never trimmed for style.
  if (advice.isNotEmpty && !concise) {
    sb.writeln();
    sb.writeln(
      _pick(const [
        'Worth doing:',
        'While you are at it:',
        'Two thoughts:',
      ], seed),
    );
    for (final line in advice) {
      sb.writeln(line);
    }
  }
  // The findings that hold the build card back, stated as the same list the
  // card shows, so the advice and the disabled button tell one story.
  final blocking = _blocking(plan, target);
  if (blocking.isNotEmpty) {
    sb.writeln();
    sb.writeln('Fix these first:');
    for (final issue in blocking.take(6)) {
      sb.writeln('- ${HumanLanguage.finding(issue.severity, issue.message)}');
    }
    if (blocking.length > 6) {
      sb.writeln('- ...and ${blocking.length - 6} more.');
    }
  } else if (suggestions.isNotEmpty && !concise) {
    sb.writeln();
    sb.writeln('Worth knowing:');
    for (final s in suggestions.take(6)) {
      sb.writeln('- $s');
    }
  }
  sb.writeln();
  if (blocking.isNotEmpty) {
    // Saying "press Build" here while the card below refuses to build is
    // the dead end the user reported. Name the blocker and the way out.
    if (ValidatorService.isPacketTracerTarget(target) &&
        plan.nodes.length > ValidatorService.packetTracerOfflineMaxDevices) {
      sb.writeln(
        'One size limit is in the way: this app can\'t build more than '
        '${ValidatorService.packetTracerOfflineMaxDevices} devices '
        '(the offline builder limit; live placement in Packet Tracer '
        'itself is recommended at '
        '${ValidatorService.packetTracerMaxDevices} or fewer). Tell '
        'me which device counts and unsupported models to keep - repeating '
        '"fix the plan" won\'t clear it.',
      );
    } else {
      sb.writeln(
        'The build button stays off until those are cleared. Tell me what '
        'to change, or edit the plan in the network inspector, and it '
        'unlocks.',
      );
    }
    return sb.toString();
  }
  sb.writeln(
    concise
        ? '"Build the .pkt" below compiles this plan offline and reports '
              'what the read-back verified.'
        : _pickTone(
            tone,
            const [
              'When you\'re ready, press "Build the .pkt" on this reply. It '
                  'compiles the plan into a real file offline - no Packet '
                  'Tracer and no API key - and I\'ll report what the '
                  'read-back verified.',
              'Happy with it? "Build the .pkt" below compiles the file on '
                  'this device and reports what the read-back verified.',
              'Say the word or press "Build the .pkt" and I\'ll write the '
                  'file offline, then check it matches this plan.',
            ],
            seed,
            casual: const [
              'Good to go? Hit "Build the .pkt" and I\'ll write the file '
                  'right here, then tell you exactly what checked out.',
              'Whenever you\'re happy - "Build the .pkt" below, and I\'ll '
                  'report what the read-back verified.',
            ],
            formal: const [
              'When ready, press "Build the .pkt" below; the file is '
                  'compiled offline and the read-back result is reported.',
              'Approve with "Build the .pkt" - the file is written on this '
                  'device and verified by read-back.',
            ],
          ),
  );
  return sb.toString();
}

int? _statedDeviceTotal(String text) {
  if (text.trim().isEmpty) return null;
  final patterns = [
    RegExp(
      r'\b(\d{1,4})[-\s]*devices?\s+'
      r'(?:design|lab|network|topology)\b',
      caseSensitive: false,
    ),
    RegExp(
      r'\b(?:exactly|total\s+of)\s+(\d{1,4})\s+devices?\b',
      caseSensitive: false,
    ),
    RegExp(
      r'\b(\d{1,4})\s+devices?\s+(?:in\s+total|overall|in\s+all)\b',
      caseSensitive: false,
    ),
  ];
  for (final pattern in patterns) {
    final match = pattern.firstMatch(text);
    final value = int.tryParse(match?.group(1) ?? '');
    if (value != null && value > 0) return value;
  }
  return null;
}

/// Per-kind counts the user wrote ("2 routers and 10 PCs"), so a plan that
/// does not match them can say so instead of being described as if it did.
/// Only explicit ASCII numbers before a device word count; hedged wording
/// ("each", "at least") is filtered by the caller.
Map<String, int> _statedCounts(String text) {
  if (text.trim().isEmpty) return const {};
  const units = <String, String>{
    'router': r'routers?|rtrs?',
    'switch': r'switches|switch|swtich(?:es)?|swtiches?',
    'pc': r'pcs?|computers?',
    'server': r'servers?',
    'firewall': r'firewalls?',
    'laptop': r'laptops?',
    'printer': r'printers?',
    'phone': r'phones?',
    'accesspoint': r'access\s*points?|aps?',
  };
  final out = <String, int>{};
  for (final entry in units.entries) {
    final match = RegExp(
      '\\b(\\d{1,3})\\s*(?:x\\s*)?(?:${entry.value})\\b',
      caseSensitive: false,
    ).firstMatch(text);
    final value = int.tryParse(match?.group(1) ?? '');
    if (value != null && value >= 0) out[entry.key] = value;
  }
  return out;
}

/// Keep an inventory readable when a malformed or stress-test plan is far
/// larger than the Packet Tracer builder can accept. Small labs still show
/// every exact name, so ordinary plans retain their useful detail.
String _inventoryLine(NetworkIntent plan) {
  if (plan.nodes.length <= ValidatorService.packetTracerMaxDevices) {
    return 'Devices: ${plan.nodes.map((n) => n.name).join(', ')}.';
  }
  final byType = <String, List<String>>{};
  for (final node in plan.nodes) {
    byType.putIfAbsent(node.type, () => <String>[]).add(node.name);
  }
  final entries = byType.entries.toList()
    ..sort((a, b) => b.value.length.compareTo(a.value.length));
  final groups = <String>[];
  for (final entry in entries.take(10)) {
    final names = entry.value.take(4).join(', ');
    final more = entry.value.length > 4
        ? ', plus ${entry.value.length - 4} more'
        : '';
    groups.add(
      '${HumanLanguage.pluralize(_deviceLabel(entry.key))} '
      '(${entry.value.length}): $names$more',
    );
  }
  final extraTypes = entries.length > 10
      ? '; ${entries.length - 10} more device types omitted'
      : '';
  return 'By type: ${groups.join('; ')}$extraTypes.';
}

String _serviceSentence(List<String> services) => HumanLanguage.list([
  for (final service in services) DomainVocabulary.serviceRoleLabel(service),
]);

/// The words a person uses for a device type, singular.
const _deviceLabels = <String, String>{
  'router': 'router',
  'switch': 'switch',
  'pc': 'PC',
  'server': 'server',
  'printer': 'printer',
  'wireless': 'access point',
  'phone': 'IP phone',
  'laptop': 'laptop',
  'firewall': 'firewall',
  'cloud': 'cloud',
  'wlc': 'wireless controller',
  'tablet': 'tablet',
  'smartphone': 'smartphone',
  'hub': 'hub',
  'modem': 'modem',
  'cable-modem': 'cable modem',
  'meraki-server': 'Meraki server',
  'iot': 'IoT device',
  'mcu': 'MCU',
};

String _deviceLabel(String type) {
  final key = type.trim().toLowerCase();
  final known = _deviceLabels[key];
  if (known != null) return known;
  final spaced = type.replaceAll(RegExp(r'[-_]+'), ' ').trim();
  return spaced.isEmpty ? 'device' : spaced;
}

/// The order a lab is normally described in: the gear that carries the
/// network first, then what is plugged into it.
const _deviceOrder = <String>[
  'router',
  'switch',
  'pc',
  'server',
  'printer',
  'wireless',
  'phone',
  'laptop',
  'firewall',
  'cloud',
  'wlc',
  'tablet',
  'smartphone',
];

int _byDeviceOrder(String a, String b) {
  final ai = _deviceOrder.indexOf(a);
  final bi = _deviceOrder.indexOf(b);
  if (ai != bi) {
    if (ai < 0) return 1;
    if (bi < 0) return -1;
    return ai.compareTo(bi);
  }
  return a.compareTo(b);
}

/// A question about the standing plan's own inventory - its devices, links
/// or addressing - answered from the plan itself.
String? _planInventoryAnswer(String t, NetworkIntent plan) {
  if (RegExp(
    r'\b(?:show|list|what|which)\s+(?:are\s+the\s+)?devices\b',
  ).hasMatch(t)) {
    final b = StringBuffer()
      ..writeln(
        '**Devices in `${plan.projectName}` (${plan.nodes.length} total)**',
      )
      ..writeln();
    for (final node in plan.nodes.take(40)) {
      final model = node.model == null || node.model!.isEmpty
          ? ''
          : ' · ${node.model}';
      b.writeln('- `${node.name}` (${node.type}$model)');
    }
    if (plan.nodes.length > 40) {
      b.writeln('- …and ${plan.nodes.length - 40} more devices.');
    }
    return b.toString().trimRight();
  }
  if (RegExp(
    r'\b(?:show|list|what)\s+(?:are\s+the\s+)?(?:links|connections|cables)\b',
  ).hasMatch(t)) {
    if (plan.links.isEmpty) {
      return 'No links are defined in `${plan.projectName}` yet.';
    }
    final b = StringBuffer()
      ..writeln(
        '**Links in `${plan.projectName}` (${plan.links.length} total)**',
      )
      ..writeln();
    for (final link in plan.links.take(40)) {
      b.writeln('- `${link.a}` ${link.aIf} <-> `${link.b}` ${link.bIf}');
    }
    if (plan.links.length > 40) {
      b.writeln('- …and ${plan.links.length - 40} more links.');
    }
    return b.toString().trimRight();
  }
  if (RegExp(
    r'\b(?:show|list|what)\s+(?:are\s+the\s+)?(?:ips?|ip\s+addresses|interfaces|addressing)\b',
  ).hasMatch(t)) {
    final dhcpNodes = [
      for (final node in plan.nodes)
        if ((node.serviceRules['addressing'] as Map?)?['mode'] == 'dhcp')
          node.name,
    ];
    if (plan.addressing.isEmpty && dhcpNodes.isEmpty) {
      return 'No IP addressing entries are recorded in `${plan.projectName}` yet.';
    }
    final b = StringBuffer()
      ..writeln('**Addressing in `${plan.projectName}`**')
      ..writeln();
    for (final addr in plan.addressing.take(40)) {
      b.writeln('- `${addr.node}` ${addr.iface}: `${addr.ipCidr}`');
    }
    if (plan.addressing.length > 40) {
      b.writeln('- …and ${plan.addressing.length - 40} more addresses.');
    }
    if (dhcpNodes.isNotEmpty) {
      b.writeln(
        '- DHCP clients (${dhcpNodes.length}): ${dhcpNodes.join(', ')}',
      );
    }
    return b.toString().trimRight();
  }
  final askedDevice = PlanDeviceExplainer.namedDevice(t, plan);
  if (askedDevice != null &&
      RegExp(
        r'\b(?:tell\s+me\s+about|describe|inspect|explain|what\s+is|what\s+are|gateway|ip\b|configured|details|info)\b',
      ).hasMatch(t)) {
    return PlanDeviceExplainer.explain(plan, askedDevice);
  }
  return null;
}
