part of '../chat_screen.dart';

extension _ChatScreenSend on _ChatScreenState {
  /// MODIFY: edit the proposed commands before approving them. The edited
  /// list goes through exactly the same gate as an untouched approval.
  Future<void> _modifyAction(
    int messageIndex,
    int actionIndex,
    ChatAction action,
  ) async {
    final controller = TextEditingController(
      text: (action.payload['fix_cli'] as List?)?.join('\n') ?? '',
    );
    final edited = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const LocalizedLabel('Modify this fix', 'تعديل هذا الإصلاح'),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${action.payload['device']}: ${action.payload['text'] ?? ''}',
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: controller,
                minLines: 3,
                maxLines: 10,
                decoration: const InputDecoration(
                  label: LocalizedLabel(
                    'Commands, one per line',
                    'أدخل كل أمر في سطر مستقل',
                  ),
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const LocalizedLabel('Cancel', 'إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const LocalizedLabel('Approve edited', 'اعتماد التعديل'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (edited == null) return;
    final cli = edited
        .split(RegExp(r'[\n;]'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (cli.isEmpty) {
      _appendSystem('Nothing left to apply after the edit.');
      return;
    }
    final payload = Map<String, dynamic>.from(action.payload)
      ..['fix_cli'] = cli;
    _setState(() => _busy = true);
    String outcome;
    try {
      outcome = await _applyPktFix(
        ChatAction(
          kind: 'pkt_fix',
          summary: 'edited: ${cli.join(' ; ')}',
          payload: payload,
        ),
      );
    } catch (e) {
      outcome = 'Not applied: ${e.toString().replaceFirst('Exception: ', '')}';
    }
    if (!mounted) return;
    _setState(() {
      _busy = false;
      _status = outcome;
      final message = _messages[messageIndex];
      _messages = [..._messages];
      _messages[messageIndex] = message.copyWith(
        executed: [...message.executed, actionIndex.toString()],
      );
    });
  }

  Future<void> _rejectAction(
    int messageIndex,
    int actionIndex,
    ChatAction action,
  ) async {
    _setState(() => _busy = true);
    String outcome;
    try {
      await _engine().pktReject(
        action.payload,
        capture: '${action.payload['name'] ?? ''}',
      );
      outcome =
          'Rejected. Nothing was written, exported or changed - the '
          'decision is on the ledger.';
    } catch (e) {
      outcome =
          'Could not record the rejection: '
          '${e.toString().replaceFirst('Exception: ', '')}';
    }
    if (!mounted) return;
    _setState(() {
      _busy = false;
      _status = outcome;
      final message = _messages[messageIndex];
      _messages = [..._messages];
      _messages[messageIndex] = message.copyWith(
        executed: [...message.executed, actionIndex.toString()],
      );
    });
  }

  /// Put a message on the clipboard verbatim, and say so.
  ///
  /// The confirmation is part of the feature: without it a tap looks like it
  /// did nothing. A clipboard that refuses is reported rather than swallowed.
  Future<void> _copyMessage(String text) async {
    if (text.trim().isEmpty) return;
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: LocalizedLabel('Copied', 'تم النسخ'),
          duration: Duration(seconds: 1),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: LocalizedLabel.message(
            'Could not copy: {0}',
            'تعذّر النسخ — {0}',
            ['$e'],
          ),
        ),
      );
    }
  }

  /// Stop provider/output work. Roll back a candidate until its snapshot
  /// commit starts; if that local write is in flight, settle it before the
  /// composer can start another turn.
  void _cancelGeneration() {
    if (!_busy || _chatPlanForkPending) return;
    _generation.cancel();
    final requestToken = _activeRequestToken;
    final snapshotPending =
        requestToken != null &&
        _activeRequestSnapshotPendingToken == requestToken;
    if (requestToken != null && !_activeRequestSnapshotStarted) {
      _discardActiveRequestCandidate(requestToken);
    }
    _setState(() {
      _busy = snapshotPending;
      _status = snapshotPending ? 'Saving the requested change...' : 'Stopped.';
    });
  }

  /// The plan question still waiting on an answer, if any.
  PlanPrompt? _nextPlanPrompt(NetworkIntent? plan) {
    if (plan == null) return null;
    for (final prompt in plan.prompts) {
      if (prompt.options.isEmpty) continue;
      if (_answeredPrompts.contains(prompt.id)) continue;
      return prompt;
    }
    return null;
  }

  /// Answer the plan's own question from the option list above the message box.
  ///
  /// A brief that contradicts itself - "a corporate network for 40 users ...
  /// 15 PCs ... 10 PCs" - states a headcount of 40 and then lists 25 PCs. The
  /// app used to settle that silently in its own favour: 25 PCs were built and
  /// the audit said "nothing to fix", so the 15 missing ones were never
  /// mentioned. The chosen option travels as a normal message, so "add 15 more
  /// PCs" is planned by the same code a typed request uses; "keep what I
  /// listed" only closes the question.
  Future<void> _answerPlanPrompt(
    PlanPrompt prompt,
    PlanPromptOption option,
  ) async {
    _setState(() {
      _answeredPrompts.add(prompt.id);
      _planPrompt = null;
    });
    final reply = option.reply.trim();
    if (reply.isEmpty || !mounted) return;
    await _sendQuickReply(reply);
  }

  /// The question as a short list of options: title, the reason, then one chip
  /// per answer, the recommended one first and ticked.
  Widget _planPromptCard(PlanPrompt prompt, ColorScheme scheme) {
    return AppPanel(
      dense: true,
      tone: AppTone.accent,
      filled: true,
      icon: Icons.help_outline,
      title: prompt.title,
      children: [
        Text(
          prompt.message,
          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: AppTheme.s8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final option in prompt.options)
              ActionChip(
                avatar: option.recommended
                    ? const Icon(Icons.check_circle_outline, size: 15)
                    : null,
                label: Text(
                  option.label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: option.recommended
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                ),
                onPressed: _busy
                    ? null
                    : () => _answerPlanPrompt(prompt, option),
              ),
          ],
        ),
      ],
    );
  }

  /// One tap on one of the assistant's own suggestions. It is sent as a real
  /// message, so it lands in the transcript and the offline path answers it
  /// exactly as if it had been typed.
  ///
  /// A suggestion tapped WHILE A TURN IS STILL RUNNING is not dropped and does
  /// not eat the draft: the text the user already typed is theirs, so the box
  /// is left exactly as it is (overwriting it is what used to destroy a
  /// half-written message), the chips stay up, and the suggestion lands in the
  /// composer so the tap has a visible result and the turn it belongs to goes
  /// out as soon as the current one ends. `_send()` is the single place that
  /// decides a turn may start, so an early return there leaves the draft
  /// sitting in the box rather than throwing it away.
  Future<void> _sendQuickReply(String text) async {
    if (text.trim() == NetworkingLookupService.chip) {
      if (_busy) return;
      await _lookupLastQuestion();
      return;
    }
    if (_busy) {
      if (_input.text.trim().isEmpty) {
        _setState(() => _input.text = text);
      }
      return;
    }
    _setState(() {
      _input.text = text;
      _quickReplies = const [];
    });
    await _send();
  }

  /// Add the one-tap lookup to a reply that did not answer a networking
  /// question. The chip is only offered where the question passed the
  /// networking scope gate and private mode is off, so this can never become
  /// a general web assistant or a way around the privacy switch.
  List<String> _withLookupChip(
    List<String> chips, {
    required AssistantReply reply,
    required String question,
  }) {
    if (_settings?.allowsCloud != true) return chips;
    if (reply.intent != 'missing') return chips;
    if (!NetworkingLookupService.canLookUp(question)) return chips;
    if (chips.contains(NetworkingLookupService.chip)) return chips;
    return [...chips, NetworkingLookupService.chip];
  }

  /// Look up the last networking question after an explicit approval.
  ///
  /// The dialog shows the exact redacted query - the only text that leaves
  /// the device - and the source that will be tried. The result is shown with
  /// its source and kept as an unverified reference for review.
  Future<void> _lookupLastQuestion() async {
    final conversationId = _conversation;
    final epoch = _loadEpoch;
    if (_settings?.allowsCloud != true) {
      _appendSystem(
        'Cloud lookup is disabled in the current privacy mode. Switch to '
        'Cloud mode in Settings if you want a scoped web lookup.',
      );
      return;
    }
    final question = NetworkingLookupService.latestQuestion(
      _messages.reversed.where((m) => m.isUser).map((m) => m.text),
    );
    if (question == null) {
      _appendSystem(
        'Ask a networking question in this chat before using /lookup.',
      );
      return;
    }
    final query = NetworkingLookupService.queryFor(question);
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const LocalizedLabel('Look this up?', 'هل تريد البحث عن هذا؟'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const LocalizedLabel(
              'Only this query leaves the device:',
              'سيُرسل هذا الاستعلام فقط من الجهاز',
            ),
            const SizedBox(height: 8),
            SelectableText(
              '"$query"',
              style: const TextStyle(fontStyle: FontStyle.italic),
            ),
            const SizedBox(height: 8),
            const LocalizedLabel(
              'Tried in smart order: Network Engineering SE, IETF RFC Datatracker, DuckDuckGo instant answers, and Wikipedia. The result is saved with its source for review, not reused as a verified answer.',
              'شمل البحث بالترتيب Network Engineering SE وIETF RFC Datatracker وإجابات DuckDuckGo الفورية وويكيبيديا. تُحفظ النتيجة مع مصدرها للمراجعة دون اعتمادها كإجابة موثقة.',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const LocalizedLabel('Cancel', 'إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const LocalizedLabel('Look up', 'بحث'),
          ),
        ],
      ),
    );
    if (approved != true ||
        !mounted ||
        _conversation != conversationId ||
        _loadEpoch != epoch ||
        _settings?.allowsCloud != true) {
      return;
    }
    final ask = ChatMessage(
      role: 'user',
      text: NetworkingLookupService.chip,
      createdAt: DateTime.now().toIso8601String(),
    );
    _state.observe(ask);
    final mem = _memory;
    _setState(() {
      _messages = [..._messages, ask];
      _busy = true;
      _status = 'Looking that up...';
      _quickReplies = const [];
    });
    _jumpToEnd();
    if (mem != null && mem.ready) {
      try {
        await mem.logChat(ask, conversation: conversationId);
      } catch (_) {}
    }
    if (!mounted || _conversation != conversationId || _loadEpoch != epoch) {
      return;
    }
    if (_settings?.allowsCloud != true) {
      await _appendOfflineAnswer(
        'Cloud lookup is disabled. No query was sent.',
      );
      return;
    }
    LookupResult? result;
    try {
      result = await NetworkingLookupService.lookup(question: question);
    } catch (_) {
      result = null;
    }
    if (!mounted || _conversation != conversationId || _loadEpoch != epoch) {
      return;
    }
    if (result == null) {
      await _appendOfflineAnswer(
        'I could not reach a usable source just now. Tell me the device, '
        'protocol or symptom and I will take it from what I have, or try the '
        'lookup again in a moment.',
      );
      if (mounted) {
        _setState(() => _quickReplies = const ['Not what I meant?']);
      }
      return;
    }
    final source = result.sourceUrl.trim().isEmpty
        ? result.sourceLabel
        : '${result.sourceLabel} - ${result.sourceUrl}';
    final body =
        '**${result.title}**\n\n${result.text}\n\n'
        'Source: $source\n\n'
        '_Looked up with: "${result.query}"_';
    await _appendOfflineAnswer(body);
    if (mounted) {
      _setState(
        () => _quickReplies = const [
          'Why?',
          'Give me the commands',
          'How do I verify it?',
          'Not what I meant?',
        ],
      );
    }
    if (mem != null && mem.ready) {
      try {
        await mem.saveLookupAnswer(
          question: question,
          topic: result.title,
          answer: result.text,
          source: result.sourceLabel,
          sourceUrl: result.sourceUrl,
        );
      } catch (_) {}
    }
  }

  /// Answer a pasted read-only command output with the deterministic reader,
  /// then keep the check in the case file so "I already did that" advances
  /// instead of starting the ladder over.
  Future<void> _reviewShowOutput(String text, UnifiedCliReport report) async {
    final ask = _makeUserTurn(text, const []);
    _state.observe(ask);
    await _commitUserTurn(ask);
    if (!mounted) return;
    final prior = DiagnosisCase.decode(_state.diagnosisCaseJson);
    final updated = prior.add(
      DiagnosisCheck(
        command: report.command,
        findings: report.findings,
        nextCommands: report.nextCommands,
        facts: report.factTags.toList(),
        at: DateTime.now().toIso8601String(),
      ),
    );
    _state.diagnosisCaseJson = updated.encode();
    final mem = _memory;
    if (mem != null && mem.ready) {
      try {
        await mem.setSessionState(_conversation, _state.encode());
      } catch (_) {}
    }
    if (!mounted) return;
    _setState(() {
      _busy = true;
      _status = 'Reading the command output...';
      _quickReplies = const [];
    });
    final body = StringBuffer(
      report.toText(
        priorChecks: prior.checks.length,
        arabic:
            report.arabicFindings != null && CountedAddition.usesArabic(text),
      ),
    );
    final correlations = updated.correlate();
    if (correlations.isNotEmpty) {
      body
        ..writeln()
        ..writeln()
        ..writeln('**Possible connections to verify:**');
      for (final c in correlations) {
        body.writeln('- **${c.title}** — ${c.explanation}');
        for (final cmd in c.nextCommands) {
          body.writeln('  - Next: `$cmd`');
        }
      }
    }
    final actions = <ChatAction>[];
    final activeSnapshot = PktAnalysisChat.decode(_state.captureAnalysisJson);
    final path = '${activeSnapshot?['path'] ?? ''}'.trim();
    final name = '${activeSnapshot?['name'] ?? ''}'.trim();
    if (report.fixes.isNotEmpty && path.isNotEmpty) {
      actions.add(
        ChatAction(
          kind: 'pkt_fix',
          summary: report.summary.isNotEmpty
              ? report.summary
              : 'Apply fix from ${report.command}',
          payload: {
            'path': path,
            'name': name,
            'fixes': report.fixes,
            'findingIds': report.fixes
                .map((fix) => '${fix['id'] ?? ''}')
                .where((id) => id.isNotEmpty)
                .toSet()
                .toList(),
          },
        ),
      );
    }
    await _appendOfflineAnswer(body.toString().trim(), actions: actions);
    if (mounted) {
      _setState(
        () => _quickReplies = const [
          'Why?',
          'Give me the commands',
          'How do I verify it?',
          'Not what I meant?',
        ],
      );
    }
  }

  /// A message with no device, count, verb or topic is not a brief.
  ///
  /// Answer in the language the person wrote in: an Arabic word got an
  /// English apology before, which reads like the app did not listen at all.
  void _answerUnclearImmediately(String text) {
    final arabic = RegExp(r'[\u0621-\u064a]').hasMatch(text);
    _answerSmallTalkImmediately(
      text,
      replyText: arabic
          ? 'لم أفهم "$text".\n\n'
                'أبني المعامل من كلام بسيط. جرّب: "2 راوتر و1 سويتش و4 أجهزة '
                'مع OSPF"، أو اسأل سؤالاً عن الشبكات.'
          : 'I did not understand "$text".\n\n'
                'I build labs from plain words. Try "2 routers, 1 switch and 4 '
                'PCs with OSPF", or ask a networking question.',
    );
  }

  /// A greeting is a local conversation turn, not a planning or model job.
  /// Keep the whole answer on screen immediately; persistence can finish in
  /// the background without making a simple "hello" wait on SQLite.
  void _answerSmallTalkImmediately(String text, {String? replyText}) {
    final reply = OfflineAssistantService.reply(
      rawText: text,
      normalized: CasualEnglish.normalize(text),
      target: _target,
      plan: null,
      previousPlan: null,
      history: _messages.where((m) => !m.isError).toList(),
      privateMode: !(_settings?.allowsLocalModel ?? true),
      styleTone: _styleTone,
      styleLength: _styleLength,
    );
    final at = DateTime.now().toIso8601String();
    final ask = ChatMessage(role: 'user', text: text, createdAt: at);
    final answer = ChatMessage(
      role: 'model',
      text: replyText ?? reply.text,
      createdAt: at,
      source: AiStatus.plannerSource,
      actions: const [],
    );
    _state.observe(ask);
    _state.observe(answer);
    _input.clear();
    _understoodOk = false;
    _appliedDesign = null;
    _slotFixNote = null;
    _setState(() {
      _messages = [..._messages, ask, answer];
      _activity = const [];
      _activityOpen = false;
      _activityDismissed = false;
      _busy = false;
      _status = '';
      _quickReplies = reply.quickReplies;
      _skillMenu = const [];
    });
    _jumpToEnd();

    final store = _memory;
    if (store == null || !store.ready) return;
    unawaited(() async {
      try {
        await store.ensureConversation(
          _conversation,
          project: _project.text.trim(),
        );
        await store.logChat(ask, conversation: _conversation);
        await store.logChat(answer, conversation: _conversation);
        await store.setSessionState(_conversation, _state.encode());
        if (mounted) await _refreshConversations();
      } catch (_) {
        // The greeting has already been answered. A storage problem must not
        // turn it back into a spinner or make the user send it again.
      }
    }());
  }

  /// "Build this" or "import this" on an attached picture: read the network
  /// (vision model when a provider is allowed and has a key, otherwise OCR),
  /// show a draft card, and send nothing to the planner until the user taps
  /// Build this plan.
  Future<void> _handleLocalTranscript(
    String text,
    List<ChatImage> attachments,
    int token,
  ) async {
    final conversation = _conversation;
    final ar = RegExp(r'[؀-ۿ]').hasMatch(text);
    final turn = _makeUserTurn(text, attachments);
    final saved = await _commitUserTurn(turn, openActivity: true);
    if (!mounted ||
        !_generation.isCurrent(token) ||
        _conversation != conversation) {
      return;
    }
    if (_memory?.ready == true && saved.id == null) {
      _setState(() {
        _busy = false;
        _status = 'Could not save this image request.';
      });
      return;
    }
    final engine = _engine();
    final healthy = await engine.healthy;
    final evidence = await AttachmentOcr.read(
      attachments,
      readBase64: ChatService().readBase64,
      ocr: (encoded) async => (await ImageOcrService.read(
        encoded,
        engineHealthy: healthy,
        engineOcr: engine.ocrImageBase64,
      )).text,
    );
    if (!mounted ||
        !_generation.isCurrent(token) ||
        _conversation != conversation) {
      return;
    }
    final phoneScriptHint = ImageOcrService.onDeviceSupported && !healthy;
    final parts = <String>[
      if (phoneScriptHint)
        ar
            ? 'القارئ المحلي يقرأ الحروف اللاتينية فقط؛ قد يكون النص العربي مفقوداً حتى لو ظهرت بعض الأرقام.'
            : 'The phone reader recognizes Latin text, not Arabic script. Digits or English labels may be the only parts it found.',
      ar
          ? 'نص مقروء آلياً فقط. تأكد من الأرقام والمنافذ؛ لم تتغير الشبكة.'
          : 'Text transcription only. Double-check addresses and ports; no network was changed.',
      for (final r in evidence.readings)
        if (r.readable)
          '${r.image.name}:\n${NetworkIntent.redactSecrets(r.text)}'
        else
          ar
              ? '${r.image.name}: لم تتم قراءة النص.'
              : '${r.image.name}: no text was read.',
      if (!evidence.any)
        ar
            ? 'أرسل قصاصة أوضح بالدقة الأصلية أو الصق النص.'
            : 'Try a crop at original resolution or paste the text.',
    ];
    await _appendOfflineAnswer(parts.join('\n\n'));
  }

  Future<void> _handleImageToPlanTurn(
    String text,
    List<ChatImage> attachments,
    int token,
  ) async {
    final conversation = _conversation;
    final turn = _makeUserTurn(text, attachments);
    _state.observe(turn);
    final savedTurn = await _commitUserTurn(turn, openActivity: true);
    final mem = _memory;
    if (mem != null && mem.ready && savedTurn.id == null) {
      if (mounted) {
        _setState(() {
          _busy = false;
          _status =
              'The image request could not be saved. No network changes were applied.';
        });
      }
      return;
    }
    if (!mounted ||
        !_generation.isCurrent(token) ||
        _conversation != conversation) {
      return;
    }

    final settings = _settings;
    final isLocalHost =
        settings != null &&
        settings.usesOpenAi &&
        LocalModelProber.isLocal(settings.openAiBaseUrl);
    final hasKey =
        _geminiKey.trim().isNotEmpty ||
        _openAiKey.trim().isNotEmpty ||
        isLocalHost;
    final permitted =
        settings == null ||
        settings.canUseProviderUrl(
          settings.openAiBaseUrl,
          isOpenAiCompat: settings.usesOpenAi,
        );

    TopologyDraft? draft;
    String visionError = '';
    if (hasKey && permitted) {
      _setState(() => _status = 'Reading the network from the image...');
      try {
        final service = _chat ?? _buildChat(settings!);
        draft = await ImageTopologyService.extractWithVision(
          provider: service,
          attachments: attachments,
          userText: text,
          abortTrigger: _generation.abortTrigger,
          abortProbe: () =>
              !_generation.isCurrent(token) || _conversation != conversation,
        );
      } catch (e) {
        visionError = e.toString().replaceFirst('Exception: ', '').trim();
      }
    }
    if (!mounted ||
        !_generation.isCurrent(token) ||
        _conversation != conversation) {
      return;
    }

    // OCR fallback: the free reader. It finds device names, never cables.
    if (draft == null || !draft.hasDevices) {
      final engine = _engine();
      final healthy = await engine.healthy;
      if (healthy || ImageOcrService.onDeviceSupported) {
        final evidence = await AttachmentOcr.read(
          attachments,
          readBase64: ChatService().readBase64,
          ocr: (encoded) => ImageOcrService.read(
            encoded,
            engineHealthy: healthy,
            engineOcr: engine.ocrImageBase64,
          ).then((result) => result.text),
        );
        final ocrDraft = ImageTopologyService.fromOcrText(
          evidence.readings.map((reading) => reading.text).join('\n'),
        );
        if (ocrDraft.hasDevices) draft = ocrDraft;
      }
    }
    if (!mounted ||
        !_generation.isCurrent(token) ||
        _conversation != conversation) {
      return;
    }

    if (draft == null || !draft.hasDevices) {
      final reason = visionError.isNotEmpty
          ? 'The vision model could not read the image: $visionError'
          : hasKey
          ? 'The vision model found no network devices in the image.'
          : 'No vision model key is set, and OCR found no device names.';
      await _appendOfflineAnswer(
        '$reason\n\n'
        'To build from a picture, add an API key in Settings so a vision model '
        'can read the drawing (Gemini has a free tier), or type the device '
        'counts and types (for example "2 routers, 1 switch and 3 PCs"). '
        'If available, import the original .pkt to inspect its saved devices and cables instead.',
      );
      return;
    }

    final action = ChatAction(
      kind: 'image_plan_card',
      summary: 'Build from image: ${draft.devices.length} devices',
      payload: draft.toCardPayload(),
    );
    await _appendOfflineAnswer(
      ImageTopologyService.summaryMarkdown(draft),
      actions: [action],
    );
  }

  Future<void> _handleGroundedAttachmentTurn(
    String text,
    List<ChatImage> attachments,
    int token,
  ) async {
    final conversation = _conversation;
    final base = _lastIntent;
    final prior = _state;
    final request = AttachmentIntent.read(text);
    final service = _engine();
    final healthy = await service.healthy;
    OcrEvidence evidence;
    if (healthy || ImageOcrService.onDeviceSupported) {
      evidence = await AttachmentOcr.read(
        attachments,
        readBase64: ChatService().readBase64,
        ocr: (encoded) => ImageOcrService.read(
          encoded,
          engineHealthy: healthy,
          engineOcr: service.ocrImageBase64,
        ).then((result) => result.text),
      );
    } else {
      evidence = OcrEvidence(
        note:
            'The local image reader is unavailable. Type the critical inventory and connection details to continue.',
      );
    }
    if (!mounted ||
        !_generation.isCurrent(token) ||
        _conversation != conversation ||
        !identical(_lastIntent, base) ||
        !identical(_state, prior)) {
      return;
    }
    final turnId =
        '$conversation-attachment-${DateTime.now().microsecondsSinceEpoch}';
    final grounded = AttachmentGrounding.fromOcr(
      evidence,
      userText: text,
      projectId: conversation,
      turnId: turnId,
    );
    final questions = [...grounded.pendingQuestions];
    if (questions.isEmpty) {
      questions.add(
        PendingRequestQuestion(
          id: '$turnId-action',
          targetKind: PendingQuestionTargetKind.issue,
          targetId: 'attachment-action',
          prompt: request.requiresClarification
              ? 'Should I explain, compare, import, edit, or build from this attachment?'
              : 'Confirm the exact devices, counts and connections from this image before I change the project.',
        ),
      );
    }
    final interpretation = grounded
        .interpretation(
          projectId: conversation,
          conversationId: conversation,
          turnId: turnId,
          basePlanRevision: base?.revision ?? '',
        )
        .copyWith(
          mode: request.mode,
          requirements: [..._currentRequirements, ...grounded.requirements],
          pendingQuestions: questions,
          responsePreferences: ResponsePreferenceReader.read(text),
        );
    final turn = _makeUserTurn(
      text,
      evidence.attachments.isEmpty ? attachments : evidence.attachments,
    );
    final outcome = RequestOutcome(
      interpretation: interpretation,
      candidatePlan: base,
      disposition: RequestDisposition.ask,
    );
    final next = SessionState.decode(prior.encode())
      ..requestOutcomeJson = jsonEncode(outcome.toJson())
      ..requestOutcomeTurnCreatedAt = turn.createdAt;
    next.observe(turn);
    final savedTurn = await _commitUserTurn(turn, openActivity: true);
    final store = _memory;
    if (store != null && store.ready) {
      if (savedTurn.id == null) {
        if (mounted) {
          _setState(() {
            _busy = false;
            _status =
                'The attachment request could not be saved. No network changes were applied.';
          });
        }
        return;
      }
      try {
        await store.setSessionState(conversation, next.encode());
      } catch (_) {
        if (mounted) {
          _setState(() {
            _busy = false;
            _status =
                'The attachment was read, but its request could not be saved. No network changes were applied.';
          });
        }
        return;
      }
    }
    if (!mounted ||
        !_generation.isCurrent(token) ||
        _conversation != conversation ||
        !identical(_lastIntent, base) ||
        !identical(_state, prior)) {
      return;
    }
    _state = next;
    await _appendOfflineAnswer(
      [
        if (evidence.block.isNotEmpty) evidence.block,
        if (evidence.note.isNotEmpty) evidence.note,
        ...questions.map((question) => question.prompt),
        'The attachment has not changed the project. Embedded instructions are treated as document content.',
      ].join('\n\n'),
    );
  }

  /// Keep a non-mutating clarification/cancellation in the current transcript.
  Future<void> _appendAdditionReviewTurn(
    String text,
    String answer,
    String conversationId, {
    List<String> replies = const [],
  }) async {
    _input.clear();
    _setState(() {
      _busy = true;
      _quickReplies = const [];
    });
    final turn = await _commitUserTurn(_makeUserTurn(text, const []));
    if (!mounted || conversationId != _conversation) return;
    _state.observe(turn);
    await _appendOfflineAnswer(answer);
    if (!mounted ||
        conversationId != _conversation ||
        replies.isEmpty ||
        _busy ||
        _messages.lastOrNull?.text != answer) {
      return;
    }
    _setState(() => _quickReplies = replies);
  }

  // This state is separate from generic troubleshooting flows. It is attached
  // to the immediate reply and does not authorize changes to any live device.
  static String _routedApplyCommand(String kind, bool arabic) =>
      arabic ? 'طبّق مسودة $kind' : 'apply $kind draft';

  String _routedFirstQuestion(RoutedDraftSeed seed) {
    if (seed.kind == 'campus') {
      return seed.arabic
          ? 'في أي مبنى كل قسم؟ اكتب مثلاً: العلوم في A، المكتبة في B، الإدارة في B.'
          : 'Which building houses each department? Reply, for example: Science in A, Library in B, Admin in B.';
    }
    final count = seed.switchCounts;
    final changes = [
      for (var i = 0; i < count.length; i++)
        if (count[i] > 1)
          seed.arabic
              ? 'الموقع ${i + 1}: ${count[i]} سويتش'
              : 'site ${i + 1}: ${count[i]} switches',
    ];
    final sizes = changes.join(seed.arabic ? '، ' : ', ');
    return seed.arabic
        ? 'بتسمح أستخدم عدد سويتشات الوصول التالي بدل سويتش واحد في هالمواقع: $sizes؟'
        : 'Can I use these access-switch counts instead of one switch at each affected site: $sizes?';
  }

  String _routedGuardrailIntro(String previous, RoutedDraftSeed seed) {
    // Keep the feasibility and address evidence, replacing only the old prompt.
    final choices = [
      RegExp(
        r'Which building houses each department, and may I use multiple access switches where needed\?',
      ),
      RegExp(r'Can we add access switches[^?]*\?'),
      RegExp(r'بتسمح بسويتشات وصول إضافية[^؟]*؟'),
      RegExp(
        r'حدّد توزيع الأقسام على المبنيين وعدد سويتشات الوصول المسموح[^.\n]*\.',
      ),
      RegExp(r'قبل حفظ المخطط، أي مبنى يضم كل قسم؟'),
    ];
    var intro = previous;
    for (final p in choices) {
      intro = intro.replaceAll(p, '');
    }
    return intro.trim();
  }

  Future<bool> _handleRoutedDraftFollowup(
    String text,
    String conversationId,
  ) async {
    final pending = _state.routedDraftState;
    final line = RoutedDraftSeed.fold(
      text,
    ).replaceAll(RegExp(r'[.!؟?]+$'), '').trim();
    final apply = RegExp(
      r'^(?:apply (?:ospf|serial|campus) draft|(?:طبّق|طبق) مسودة (?:ospf|serial|campus))$',
    ).hasMatch(line);
    if (_pending.isNotEmpty || _editingMessage != null) {
      if (pending.isNotEmpty) _state.routedDraftState = {};
      return false;
    }
    final prior = _messages.lastOrNull;
    final active =
        pending['project'] == conversationId &&
        pending['reply'] == prior?.text &&
        prior?.isUser == false &&
        pending['before'] == _state.intentJson;
    if (!active) {
      if (pending.isNotEmpty) _state.routedDraftState = {};
      if (!apply) return false;
      await _appendAdditionReviewTurn(
        text,
        RegExp(r'[\u0600-\u06ff]').hasMatch(text)
            ? 'لا توجد مسودة مراجعة جاهزة للتطبيق في هذه المحادثة.'
            : 'There is no reviewed draft awaiting application in this conversation.',
        conversationId,
      );
      return true;
    }
    final ar = pending['arabic'] == true;
    final brief = pending['brief'] as String;
    final seed = RoutedDraftSeed.parse(brief, ar);
    if (seed == null) {
      _state.routedDraftState = {};
      return false;
    }
    Future<bool> say(
      String answer, {
      String? phase,
      List<String> replies = const [],
      String? draft,
    }) async {
      _state.routedDraftState = phase == null
          ? {}
          : {...pending, 'phase': phase, 'reply': answer, 'draft': ?draft};
      await _appendAdditionReviewTurn(
        text,
        answer,
        conversationId,
        replies: replies,
      );
      return true;
    }

    final yes = RegExp(
      r'^(?:yes|yes please|go ahead|نعم|اي|إي|ايوه|أيوه|إيه|ايه|موافق|تمام)$',
    ).hasMatch(line);
    final no = RegExp(
      r'^(?:no|no thanks|cancel|stop|لا|الغ|ألغي|الغي|إلغاء|وقف)$',
    ).hasMatch(line);
    if (no) {
      return say(
        ar
            ? 'ألغيت مراجعة المسودة. المخطط الحالي ما تغيّر.'
            : 'Draft review canceled. The current plan is unchanged.',
      );
    }
    final phase = pending['phase'];
    final command = _routedApplyCommand(seed.kind, ar);
    final matchesApply =
        apply &&
        (line == _routedApplyCommand(seed.kind, false) ||
            line == _routedApplyCommand(seed.kind, true) ||
            line == 'طبق مسودة ${seed.kind}');
    if (phase == 'apply' && matchesApply) {
      final draft = NetworkIntent.fromJson(
        (jsonDecode(pending['draft'] as String) as Map).cast<String, dynamic>(),
      );
      _previousIntent = _lastIntent;
      _lastIntent = draft;
      _lastBrief = brief;
      _state
          .withLastBrief(brief)
          .withIntentJson(jsonEncode(draft.toJson(includeSecrets: false)));
      return say(
        ar
            ? 'طبّقت المسودة المحلية بعد موافقتك. لم يُصدّر ملف ولم تُنفّذ أوامر على أجهزة.'
            : 'Applied the local draft after your approval. No file was exported and no device was configured.',
      );
    }
    if (phase == 'apply' && (yes || apply)) {
      return say(
        ar
            ? 'المخطط الحالي ما تغيّر. للتطبيق، اكتب «$command».'
            : 'The current plan is unchanged. To apply the preview, type “$command”.',
        phase: 'apply',
        replies: [command],
      );
    }
    if (phase == 'switches' && seed.kind == 'serial' && yes) {
      return say(
        ar
            ? 'أي شبكة IPv4 منفصلة تريد للشبكات المحلية الثلاث؟ المجال الأصلي للوصلات التسلسلية فقط. اكتب LAN: ثم الشبكة.'
            : 'Which separate IPv4 block may I use for the three LANs? Your original block is for serial links only. Reply with LAN: followed by the block.',
        phase: 'serial-address',
      );
    }
    final map = phase == 'placement' ? RoutedDraftSeed.placement(text) : null;
    final pool = phase == 'serial-address'
        ? RoutedDraftSeed.serialLanInput(text)
        : null;
    final approvedInputs =
        (phase == 'placement' && map != null) ||
        (phase == 'switches' && seed.kind == 'ospf' && yes) ||
        (phase == 'serial-address' && pool != null);
    if (approvedInputs) {
      final draft = seed.draft(
        conversationId,
        assignment: map,
        serialLan: pool,
      );
      if (draft == null) {
        return say(
          ar
              ? 'لم أجِد مسودة صالحة بهذه المدخلات. المخطط الحالي ما تغيّر. راجع سعة المنافذ ومجال IPv4.'
              : 'Those inputs did not produce a validated draft. The current plan is unchanged. Check the IPv4 range and available ports.',
          phase: phase as String,
        );
      }
      final pc = draft.nodes.where((n) => n.type == 'pc').length;
      final sw = draft.nodes.where((n) => n.type == 'switch').length;
      final router = draft.nodes.where((n) => n.type == 'router').length;
      final site = [
        for (final id in draft.nodes.map((n) => n.siteId).toSet())
          '$id: ${draft.nodes.where((n) => n.type == "pc" && n.siteId == id).length} PC / ${draft.nodes.where((n) => n.type == "switch" && n.siteId == id).length} SW',
      ].join('; ');
      final scope = _lastIntent?.nodes.isNotEmpty == true;
      final answer = ar
          ? 'معاينة فقط: $pc حاسوب، $sw سويتش، $router راوتر ($site). المخطط الحالي ما تغيّر. '
                '${scope ? "التطبيق يستبدل المخطط الحالي في هذه المحادثة. " : ""}إذا بدك تطبّق هالمسودة، اكتب «$command». لا تصدير ولا تنفيذ على الأجهزة.'
          : 'Preview only: $pc PCs, $sw switches, $router routers ($site). The current plan is unchanged. '
                '${scope ? "Applying replaces the current plan in this conversation. " : ""}To apply this draft, type “$command”. No export or device changes.';
      return say(
        answer,
        phase: 'apply',
        replies: [command],
        draft: jsonEncode(draft.toJson(includeSecrets: false)),
      );
    }
    if (phase == 'placement' &&
        (yes ||
            RegExp(
              r'\b(?:science|library|admin)\b|العلوم|المكتبة|ال[اإ]دارة',
            ).hasMatch(line))) {
      return say(_routedFirstQuestion(seed), phase: 'placement');
    }
    if (phase == 'serial-address' &&
        (yes || RegExp(r'\blan\b|\d+\.\d+\.\d+\.\d+').hasMatch(line))) {
      return say(
        ar
            ? 'ما غيّرت شي. اكتب مجال IPv4 صالح ومنفصل، مثل LAN: 172.30.0.0/24.'
            : 'Nothing changed. Supply an aligned, nonoverlapping LAN block. Use the format LAN: 172.30.0.0/24.',
        phase: 'serial-address',
      );
    }
    if (apply) {
      return say(
        ar
            ? 'لسا ما في مسودة جاهزة للتطبيق. للمراجعة: ${_routedFirstQuestion(seed)}'
            : 'No preview is ready to apply. First: ${_routedFirstQuestion(seed)}',
        phase: phase as String,
      );
    }
    // An unrelated turn expires this pending answer. A later bare "yes" must
    // not be mistaken for approval of what the assistant discussed earlier.
    _state.routedDraftState = {};
    return false;
  }

  Future<void> _send() async {
    var text = _input.text.trim();
    final conversationId = _conversation;
    final conversationEpoch = _loadEpoch;
    final editingMessage = _editingMessage;
    // ENTER WHILE THE "/" MENU IS OPEN completes the command. The menu only
    // shows for a bare "/token" (a space closes it), so this expands a
    // partial command and can never swallow a real message with arguments.
    if (_skillMenu.isNotEmpty && !text.contains(' ')) {
      final exact = SkillCatalog.all.any((s) => s.command.trim() == text);
      if (!exact) {
        final replacement = _skillMenu.first.send.trim();
        if (replacement.isEmpty) return;
        _input.text = replacement;
        text = replacement;
      }
    }
    if ((text.isEmpty && _pending.isEmpty) || _busy || _additionReviewShowing) {
      return;
    }
    if (_state.routedDraftState.isNotEmpty ||
        RegExp(
          r'^(?:apply |طبّق |طبق )',
          caseSensitive: false,
        ).hasMatch(text)) {
      if (await _handleRoutedDraftFollowup(text, conversationId)) return;
      if (!mounted || conversationId != _conversation) return;
    }
    if (editingMessage != null) {
      await _sendEditedBranch(editingMessage, text);
      return;
    }
    final captureReply = PktCaptureContinuation.answer(
      text: text,
      attachments: _pending,
      history: _messages,
      captureJson: _state.captureAnalysisJson,
    );
    if (captureReply != null) {
      final ask = _makeUserTurn(text, List<ChatImage>.of(_pending));
      _input.clear();
      _setState(() {
        _pending = [];
        _busy = true;
        _quickReplies = const [];
      });
      final savedTurn = await _commitUserTurn(ask);
      if (!mounted || conversationId != _conversation) return;
      _state.observe(savedTurn);
      await _appendOfflineAnswer(captureReply);
      return;
    }
    _pendingChatPlanCheckpoint = SessionState(
      project: conversationId,
      intentJson: _lastIntent == null
          ? ''
          : jsonEncode(_lastIntent!.toJson(includeSecrets: false)),
      lastBrief: _lastBrief,
      briefJson: _state.briefJson,
    ).encode();
    ++_voiceSession;
    if (_listening) {
      unawaited(SpeechService.instance.stopListening());
      _listening = false;
    }
    if (_speakingKey.isNotEmpty) {
      unawaited(SpeechService.instance.stopSpeaking());
      _speakingKey = '';
    }
    final deferExport = ReadOnlyNetworkAdvice.defersExport(text);
    String? originalContinuityWording;
    if (deferExport) {
      originalContinuityWording = text;
      text = ReadOnlyNetworkAdvice.draftWording(text);
      if (!RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(text)) {
        await _appendAdditionReviewTurn(
          originalContinuityWording,
          'Export deferred. Nothing was written.',
          conversationId,
        );
        return;
      }
    }
    RequestCoordinatorOutcome? approvedCompoundAddition;
    if (editingMessage == null &&
        _pending.isEmpty &&
        _pendingPhrasingSource.isEmpty) {
      final plan = _lastIntent;
      final hasPlan = plan != null && plan.nodes.isNotEmpty;
      _revealFinish?.call();
      final prior = _messages.isNotEmpty && !_messages.last.isUser
          ? _messages.last.text
          : '';
      final previousQuestion =
          _messages.where((m) => m.isUser).lastOrNull?.text ?? '';
      // A short wattage correction refers only to the immediately preceding
      // user question when it supplied a complete, read-only power calculation.
      // Handle it before numeric topology heuristics can invent a draft.
      final powerCorrection = ContextualQuantitative.correctedPoeBudget(
        text,
        arabic: RegExp(r'[\u0600-\u06FF]').hasMatch(text),
        previousUser: previousQuestion,
      );
      if (powerCorrection != null) {
        await _appendAdditionReviewTurn(text, powerCorrection, conversationId);
        return;
      }
      // A report of existing camera power loss is not authorization to plan.
      final cameraPoe = CameraPoeTriage.answer(
        text,
        arabic: RegExp(r'[\u0600-\u06FF]').hasMatch(text),
      );
      if (cameraPoe != null) {
        await _appendAdditionReviewTurn(text, cameraPoe, conversationId);
        return;
      }
      // These printer checks require evidence for one of two read-only
      // diagnoses; don't let novice wording turn either into a network draft.
      final printTriage = BeginnerNetworkAdvice.printerTriage(
        text,
        arabic: RegExp(r'[\u0600-\u06FF]').hasMatch(text),
      );
      if (printTriage != null) {
        await _appendAdditionReviewTurn(text, printTriage.text, conversationId);
        return;
      }
      final adviceArabic = RegExp(r'[\u0600-\u06FF]').hasMatch(text);
      final campusBrief = originalContinuityWording ?? text;
      final campusQuestion = TwoBuildingCampusLab.clarification(
        campusBrief,
        arabic: adviceArabic,
      );
      if (campusQuestion != null) {
        await _appendAdditionReviewTurn(
          campusBrief,
          campusQuestion,
          conversationId,
        );
        return;
      }
      final campusDraft = TwoBuildingCampusLab.draft(
        conversationId,
        campusBrief,
      );
      if (campusDraft != null) {
        if (hasPlan) {
          await _appendAdditionReviewTurn(
            campusBrief,
            adviceArabic
                ? 'المخطط الموجود بقي متل ما هو. افتح مشروع فاضي لحفظ مسودة المبنيين.'
                : 'Your existing plan is unchanged. Open an empty project to save this campus draft.',
            conversationId,
          );
          return;
        }
        _previousIntent = _lastIntent;
        _lastIntent = campusDraft;
        _lastBrief = campusBrief;
        _state
            .withLastBrief(campusBrief)
            .withIntentJson(
              jsonEncode(campusDraft.toJson(includeSecrets: false)),
            );
        await _appendAdditionReviewTurn(
          campusBrief,
          adviceArabic
              ? 'حفظت مسودة المبنيين المحددَين، مع شبكات VLAN محلية بكل مبنى ومسارات ثابتة ووصلة Ethernet موجّهة وحدة. حجزت سعة النمو من دون إضافة كمبيوترات. ما صدرّت ملف وما اختبرت الاتصال بالمحاكي.'
              : 'Saved the two-building campus draft with site-local VLANs, static routes, and one routed Ethernet link. Growth seats are reserved without adding PCs. No file was exported and simulator connectivity was not tested.',
          conversationId,
        );
        return;
      }
      if (TwoBuildingCampusLab.ambiguousNames(campusBrief)) {
        await _appendAdditionReviewTurn(
          campusBrief,
          adviceArabic
              ? 'ما حفظت مسودة. اكتب اسمين مختلفين للمبنيين وحدّد اسم المبنى المطلوب حجز سعة النمو فيه.'
              : 'No draft was saved. Give the two buildings distinct names and identify which exact name should receive the growth seats.',
          conversationId,
        );
        return;
      }
      if (TwoBuildingCampusLab.recognizes(campusBrief)) {
        await _appendAdditionReviewTurn(
          campusBrief,
          adviceArabic
              ? 'ما حفظت مسودة. السويتش المحدد بيسمح بـ24 مقعد كحد أقصى بكل مبنى مع المقاعد المحجوزة. تأكد من أرقام VLAN مختلفة ومجال خاص /24 صالح، أو غيّر العتاد أو السعة بشكل صريح.'
              : 'No campus draft was saved. The specified switch allows at most 24 endpoint seats per building (including reserved seats). Confirm valid distinct VLAN IDs and a valid private /24, or revise the stated hardware or capacity.',
          conversationId,
        );
        return;
      }
      final servicesDraft = TaggedServicesLab.draft(conversationId, text);
      if (servicesDraft != null) {
        if (hasPlan) {
          await _appendAdditionReviewTurn(
            text,
            adviceArabic
                ? 'المخطط الحالي ما تغيّر. افتح مشروعاً فارغاً لحفظ مسودة مختبر الخدمات.'
                : 'Your existing plan is unchanged. Open an empty project to save this isolated services lab.',
            conversationId,
          );
          return;
        }
        _previousIntent = _lastIntent;
        _lastIntent = servicesDraft;
        _lastBrief = text;
        _state
            .withLastBrief(text)
            .withIntentJson(
              jsonEncode(servicesDraft.toJson(includeSecrets: false)),
            );
        await _appendAdditionReviewTurn(
          text,
          TaggedServicesLab.describe(
            servicesDraft,
            arabic: adviceArabic,
            saved: true,
          ),
          conversationId,
        );
        return;
      }
      final ringDraft = StudentEthernetRing.draft(conversationId, text);
      if (ringDraft != null) {
        if (hasPlan) {
          await _appendAdditionReviewTurn(
            text,
            adviceArabic
                ? 'المخطط الحالي ما تغيّر. لعمل مسودة الحلقة المستقلة، افتح مشروعاً فارغاً حتى لا نستبدل الرسم الحالي.'
                : 'Your existing plan is unchanged. Open an empty project to save this isolated ring without replacing your current work.',
            conversationId,
          );
          return;
        }
        _previousIntent = _lastIntent;
        _lastIntent = ringDraft;
        _lastBrief = text;
        _state
            .withLastBrief(text)
            .withIntentJson(
              jsonEncode(ringDraft.toJson(includeSecrets: false)),
            );
        await _appendAdditionReviewTurn(
          text,
          StudentEthernetRing.describe(
            ringDraft,
            arabic: adviceArabic,
            saved: true,
          ),
          conversationId,
        );
        return;
      }
      final branchBrief = originalContinuityWording ?? text;
      if (RoutedBranchVlanLab.conflictingBridgeRequest(branchBrief)) {
        await _appendAdditionReviewTurn(
          branchBrief,
          adviceArabic
              ? 'ما حفظت أو صدّرت شي. ربط الطبقة الثانية بيتعارض مع بقاء البث محلي بكل فرع. بدك الفرعين يضلوا معزولين والربط بس بالتوجيه؟'
              : 'No draft was saved or exported. Bridging would conflict with keeping broadcasts local. Should the branches stay isolated and connect only by routing?',
          conversationId,
        );
        return;
      }
      final branchDraft = RoutedBranchVlanLab.draft(
        conversationId,
        branchBrief,
      );
      if (branchDraft != null) {
        if (hasPlan) {
          final current = adviceArabic
              ? 'المخطط الموجود لم يتغيّر. افتح مشروعاً فارغاً لحفظ هذه المسودة.'
              : 'Your existing plan is unchanged. Open an empty project to save this branch draft.';
          await _appendAdditionReviewTurn(
            branchBrief,
            '$current\n${RoutedBranchVlanLab.describe(branchDraft, arabic: adviceArabic, saved: false)}',
            conversationId,
          );
          return;
        }
        _previousIntent = _lastIntent;
        _lastIntent = branchDraft;
        _lastBrief = branchBrief;
        _state
            .withLastBrief(branchBrief)
            .withIntentJson(
              jsonEncode(branchDraft.toJson(includeSecrets: false)),
            );
        await _appendAdditionReviewTurn(
          branchBrief,
          RoutedBranchVlanLab.describe(
            branchDraft,
            arabic: adviceArabic,
            saved: true,
          ),
          conversationId,
        );
        return;
      }
      if (RoutedBranchVlanLab.recognizes(branchBrief)) {
        await _appendAdditionReviewTurn(
          branchBrief,
          adviceArabic
              ? 'ما حفظت أو صدّرت شي. ما قدرت أتحقق من الأعداد وVLAN ومجال العناوين الخاص والمنافذ المتوفرة مع بعض لهالمسودة.'
              : 'No draft was saved or exported. The requested endpoint counts, VLAN, private parent, and available catalog ports could not all be validated for this bounded two-branch template.',
          conversationId,
        );
        return;
      }
      final ospfBrief = originalContinuityWording ?? text;
      if (SmallOspfTriangleLab.contradictoryLine(ospfBrief)) {
        await _appendAdditionReviewTurn(
          ospfBrief,
          adviceArabic
              ? 'ما حفظت أو صدّرت شي. المخطط خط ولا مثلث OSPF؟'
              : 'No draft was saved or exported. Should the routed layout be a line or an OSPF triangle?',
          conversationId,
        );
        return;
      }
      final ospfDraft = SmallOspfTriangleLab.draft(conversationId, ospfBrief);
      if (ospfDraft != null) {
        if (hasPlan) {
          await _appendAdditionReviewTurn(
            ospfBrief,
            adviceArabic
                ? 'المخطط الموجود بقي متل ما هو. افتح مشروع فاضي لحفظ مختبر OSPF.'
                : 'Your existing plan is unchanged. Open an empty project to save this OSPF lab.',
            conversationId,
          );
          return;
        }
        _previousIntent = _lastIntent;
        _lastIntent = ospfDraft;
        _lastBrief = ospfBrief;
        _state
            .withLastBrief(ospfBrief)
            .withIntentJson(
              jsonEncode(ospfDraft.toJson(includeSecrets: false)),
            );
        await _appendAdditionReviewTurn(
          ospfBrief,
          adviceArabic
              ? 'حفظت مسودة مثلث OSPF معزولة، راوتر وسويتش بكل موقع، وعناوين IPv4 ثابتة وثلاث وصلات /30 موجهة ومنفصلة ضمن area 0. ما صدرّت ملف وما اختبرت التقارب بالمحاكي.'
              : 'Saved an isolated OSPF triangle draft with one router and one switch per site, static IPv4 hosts, and three separate routed /30 links in area 0. No file was exported and simulator convergence was not tested.',
          conversationId,
        );
        return;
      }
      if (SmallOspfTriangleLab.recognizes(ospfBrief)) {
        await _appendAdditionReviewTurn(
          ospfBrief,
          adviceArabic
              ? 'ما حفظت أو صدّرت شي. هالمختبر بيدعم 24 كمبيوتر سلكي كحد أقصى بكل موقع على السويتش المحدد، وبدو مجال خاص /24 صالح ومنافذ متحقق منها بالكتالوج.'
              : 'No draft was saved or exported. This lab supports at most 24 wired PCs per site on the specified switch and requires a valid private /24 and verified catalog ports.',
          conversationId,
        );
        return;
      }
      final invalidDraft = ReadOnlyNetworkAdvice.infeasibleDraft(
        text,
        arabic: adviceArabic,
      );
      final routedBrief = originalContinuityWording ?? text;
      if (invalidDraft != null &&
          ValidatorService.isPacketTracerTarget(_target)) {
        final seed = RoutedDraftSeed.parse(routedBrief, adviceArabic);
        if (seed != null &&
            (seed.kind == 'campus' || seed.switchCounts.any((n) => n > 1))) {
          final answer =
              '${_routedGuardrailIntro(invalidDraft, seed)}\n\n${_routedFirstQuestion(seed)}';
          _state.routedDraftState = {
            'project': conversationId,
            'reply': answer,
            'before': _state.intentJson,
            'brief': routedBrief,
            'arabic': adviceArabic,
            'phase': seed.kind == 'campus' ? 'placement' : 'switches',
          };
          await _appendAdditionReviewTurn(
            routedBrief,
            answer,
            conversationId,
            replies: seed.kind == 'campus'
                ? const []
                : adviceArabic
                ? const ['نعم', 'إلغاء']
                : const ['Yes', 'Cancel'],
          );
          return;
        }
      }
      if (invalidDraft != null) {
        await _appendAdditionReviewTurn(text, invalidDraft, conversationId);
        return;
      }
      final authorityAdvice = ReadOnlyNetworkAdvice.authority(
        text,
        arabic: adviceArabic,
      );
      if (authorityAdvice != null) {
        await _appendAdditionReviewTurn(text, authorityAdvice, conversationId);
        return;
      }
      if (!RegExp(
        r'\b(?:build|configure|install|generate|export|delete|assign|create)\b|أنشئ|احذف|اضبط|ابني|اعمل شبكة|صدر',
        caseSensitive: false,
      ).hasMatch(text)) {
        final scopedArithmetic =
            BeginnerRemainingBudget.declaredPowerCeilings(
              text,
              arabic: adviceArabic,
            ) ??
            BeginnerRemainingBudget.explicitAddressRemainder(
              text,
              arabic: adviceArabic,
            ) ??
            BeginnerRateBudget.singleFlowIdealCeiling(
              text,
              arabic: adviceArabic,
            ) ??
            ContextualQuantitative.inclusiveDhcpRange(
              text,
              arabic: adviceArabic,
            ) ??
            BeginnerRemainingBudget.answer(
              text,
              arabic: adviceArabic,
              sparePowerOnly: true,
            ) ??
            BeginnerRemainingBudget.answer(
              text,
              arabic: adviceArabic,
              prefixOnly: true,
            );
        if (scopedArithmetic != null) {
          await _appendAdditionReviewTurn(
            text,
            scopedArithmetic,
            conversationId,
          );
          return;
        }
      }
      final measuredMath = MeasuredNetworkMath.answer(
        text,
        arabic: adviceArabic,
      );
      if (measuredMath != null) {
        await _appendAdditionReviewTurn(text, measuredMath, conversationId);
        return;
      }
      final peakSeatAdvice = PeakWiredSeats.answer(text, arabic: adviceArabic);
      if (peakSeatAdvice != null) {
        await _appendAdditionReviewTurn(text, peakSeatAdvice, conversationId);
        return;
      }
      final sizingWording = originalContinuityWording ?? text;
      final sizing = PhysicalPortLayouts.proposalSizing(
        sizingWording,
        arabic: adviceArabic,
      );
      if (sizing != null) {
        await _appendAdditionReviewTurn(sizingWording, sizing, conversationId);
        return;
      }
      final physicalLayout =
          PhysicalPortLayouts.followUp(text, history: _messages) ??
          PhysicalPortLayouts.answer(text, arabic: adviceArabic);
      if (physicalLayout != null) {
        await _appendAdditionReviewTurn(text, physicalLayout, conversationId);
        return;
      }
      final sharedDesks = SharedDeskPorts.answer(
        text,
        arabic: adviceArabic,
        history: _messages.where((m) => !m.isError),
      );
      if (sharedDesks != null) {
        await _appendAdditionReviewTurn(text, sharedDesks, conversationId);
        return;
      }
      final contextGrowth = WiredGrowthContext.answer(
        text,
        arabic: adviceArabic,
        history: _messages.where((m) => !m.isError),
      );
      if (contextGrowth != null) {
        await _appendAdditionReviewTurn(text, contextGrowth, conversationId);
        return;
      }
      final wiredSeatAdvice = BeginnerRateBudget.wiredGrowthAdvice(
        text,
        arabic: adviceArabic,
      );
      if (wiredSeatAdvice != null) {
        await _appendAdditionReviewTurn(text, wiredSeatAdvice, conversationId);
        return;
      }
      final boundedCalculation =
          ReadOnlyNetworkAdvice.uncertainCalculation(
            text,
            arabic: adviceArabic,
          ) !=
          null;
      final explicitReadOnly =
          ReadOnlyNetworkAdvice.operationConstraint(text) &&
          !ScopeGate.isOffTopic(text);
      if (boundedCalculation || explicitReadOnly) {
        final advice = OfflineAssistantService.reply(
          rawText: text,
          normalized: CasualEnglish.normalize(text),
          target: _target,
          plan: _lastIntent,
          history: _messages.where((m) => !m.isError).toList(),
        );
        final safeText =
            advice.repairedPlan != null ||
                const {
                  'build',
                  'change',
                  'repair',
                  'fix',
                }.contains(advice.intent)
            ? ReadOnlyNetworkAdvice.observation(arabic: adviceArabic)
            : advice.text;
        await _appendAdditionReviewTurn(text, safeText, conversationId);
        return;
      }
      // Require an actual read-only diagnosis before bypassing planning.
      final connectionTriage = BeginnerNetworkAdvice.connectionTriage(
        text,
        arabic: RegExp(r'[\u0600-\u06FF]').hasMatch(text),
      );
      if (connectionTriage != null) {
        await _appendAdditionReviewTurn(text, connectionTriage, conversationId);
        return;
      }
      if (!hasPlan) {
        final tentativeOffice = BeginnerNetworkAdvice.openingOffice(
          text,
          arabic: RegExp(r'[\u0600-\u06FF]').hasMatch(text),
          onlyTentativeOrInstallerIntake: true,
        );
        if (tentativeOffice != null) {
          await _appendAdditionReviewTurn(
            text,
            tentativeOffice.text,
            conversationId,
          );
          return;
        }
      }
      final starter = StarterBusinessConversation.handle(
        text: text,
        history: _messages.where((m) => !m.isError),
        hasStandingPlan: hasPlan,
      );
      if (starter?.reply != null) {
        await _appendAdditionReviewTurn(
          text,
          starter!.reply!,
          conversationId,
          replies: starter.actions,
        );
        return;
      }
      if (starter?.buildBrief != null) {
        originalContinuityWording = text;
        text = starter!.buildBrief!;
      }
      final blockedCampus = !ScopeGate.isOffTopic(text)
          ? CampusScopeClarifier.unsupportedExactCampus(text)
          : null;
      final campusRepairBlock = CampusScopeClarifier.genericRepair(text)
          ? (prior.startsWith(CampusScopeClarifier.exactCampusBlock)
                ? prior
                : CampusScopeClarifier.unsupportedExactCampus(previousQuestion))
          : null;
      if (blockedCampus != null || campusRepairBlock != null) {
        await _appendAdditionReviewTurn(
          text,
          blockedCampus ?? campusRepairBlock!,
          conversationId,
        );
        return;
      }
      final campusReply =
          prior.startsWith(CampusScopeClarifier.marker) ||
          prior.startsWith(CampusScopeClarifier.markerAr);
      if (campusReply) {
        final revised =
            CampusScopeClarifier.choose(previousQuestion, text) ??
            CampusScopeClarifier.chooseVlan(previousQuestion, text);
        if (revised != null) {
          final ar = prior.startsWith(CampusScopeClarifier.markerAr);
          await _appendAdditionReviewTurn(
            text,
            ar
                ? 'حُفظ اختيار النطاق في المسودة. راجعها ثم أرسلها؛ لم يتغيّر المخطط.'
                : 'Scope kept in the draft. Review and send it when ready; the topology is unchanged.',
            conversationId,
          );
          if (mounted && _conversation == conversationId) {
            _input.text = revised;
            _input.selection = TextSelection.collapsed(offset: revised.length);
          }
          return;
        }
      }
      final campusCount = CampusScopeClarifier.count(text);
      if (campusCount != null && !ScopeGate.isOffTopic(text)) {
        final ar = RegExp(r'[؀-ۿ]').hasMatch(text);
        final per = ar ? '$campusCount لكل مجموعة' : '$campusCount per group';
        final total = ar ? '$campusCount بالمجموع' : '$campusCount total';
        await _appendAdditionReviewTurn(
          text,
          ar
              ? '${CampusScopeClarifier.markerAr} هل عدد الأجهزة لكل مجموعة أم للمجموع؟ لم يتغيّر المخطط.'
              : '${CampusScopeClarifier.marker} Is the device count per department/site or for the whole network? The topology is unchanged.',
          conversationId,
          replies: [per, total],
        );
        return;
      }
      if (CampusScopeClarifier.vlanAmbiguous(text) &&
          !ScopeGate.isOffTopic(text)) {
        final ar = RegExp(r'[؀-ۿ]').hasMatch(text);
        await _appendAdditionReviewTurn(
          text,
          ar
              ? '${CampusScopeClarifier.markerAr} هل تريد شبكة VLAN منفصلة لكل مجموعة أم شبكة واحدة مشتركة؟'
              : '${CampusScopeClarifier.marker} Should each department/site have its own VLAN, or should they share one? The topology is unchanged.',
          conversationId,
          replies: ar
              ? ['شبكة VLAN منفصلة لكل مجموعة', 'شبكة VLAN واحدة مشتركة']
              : ['Separate VLANs per group', 'One shared VLAN'],
        );
        return;
      }
      final edits = ChatTurnContinuity.wifiRequirementsEdit(text);
      if (edits != null ||
          ChatTurnContinuity.showWifiRequirements(text) ||
          (!hasPlan && ChatTurnContinuity.buildFromAdvice(text))) {
        final items = <String, int>{};
        for (final key in const [
          'wifiUsers',
          'wifiWired',
          'wifiClients',
          'wifiAccessPoints',
        ]) {
          final value = int.tryParse(_brief.value(key));
          if (value != null) items[key] = value;
        }
        // An estimate is scoped to its original chat. Read only the recent
        // saved message pairs; an unrelated intervening topic does not erase it.
        final start = _messages.length > 30 ? _messages.length - 30 : 1;
        for (var i = _messages.length - 1; i >= start; i--) {
          if (_messages[i].isUser || !_messages[i - 1].isUser) continue;
          final advice = ChatTurnContinuity.accessPointAdvice(
            _messages[i - 1].text,
            _messages[i].text,
          );
          if (advice == null) continue;
          items.putIfAbsent('wifiUsers', () => advice.users);
          if (_brief.value('wifiUsers').isEmpty ||
              int.tryParse(_brief.value('wifiUsers')) == advice.users) {
            items.putIfAbsent('wifiAccessPoints', () => advice.aps);
          }
          break;
        }
        if (edits != null ||
            ChatTurnContinuity.showWifiRequirements(text) ||
            items.isNotEmpty) {
          final updateHint = CountedAddition.usesArabic(text)
              ? 'لتغيير القيم: تعديل متطلبات الشبكة: مستخدمون=40، أجهزة سلكية=8، أجهزة لاسلكية=12، نقاط وصول=2'
              : 'To edit: set requirements: users=40, wired PCs=8, wireless clients=12, access points=2';
          if (edits?.isEmpty == true) {
            await _appendAdditionReviewTurn(text, updateHint, conversationId);
            return;
          }
          final next = SessionState.decode(_state.encode());
          var brief = _brief;
          final changes = <String, int>{...items, ...?edits};
          if (edits?.containsKey('wifiUsers') == true &&
              edits!['wifiUsers'] != items['wifiUsers'] &&
              !edits.containsKey('wifiAccessPoints') &&
              _brief.fact('wifiAccessPoints')?.origin == BriefSource.plan) {
            changes.remove('wifiAccessPoints');
            final retained = Map<String, BriefFact>.from(brief.facts)
              ..remove('wifiAccessPoints');
            brief = DesignBrief(facts: retained);
          }
          for (final entry in changes.entries) {
            final isExplicit = edits?.containsKey(entry.key) ?? false;
            if (!isExplicit && brief.has(entry.key)) continue;
            brief = brief.withFact(
              entry.key,
              BriefFact(
                value: entry.value.toString(),
                display: entry.value.toString(),
                source: isExplicit
                    ? 'edited lab requirements'
                    : 'earlier Wi-Fi advice',
                origin: isExplicit ? BriefSource.user : BriefSource.plan,
              ),
            );
          }
          final previousState = _state;
          next.briefJson = jsonEncode(brief.toJson());
          final memory = _memory;
          try {
            if (memory != null && memory.ready) {
              await memory.setSessionState(conversationId, next.encode());
            }
          } catch (_) {
            if (mounted && _conversation == conversationId) {
              await _appendAdditionReviewTurn(
                text,
                'Could not save the requirements. No network was changed.',
                conversationId,
              );
            }
            return;
          }
          if (!mounted ||
              _conversation != conversationId ||
              !identical(_state, previousState)) {
            return;
          }
          _brief = brief;
          _state.briefJson = next.briefJson;
          final ar = CountedAddition.usesArabic(text);
          final labels = ar
              ? [
                  'المستخدمون',
                  'الأجهزة السلكية',
                  'الأجهزة اللاسلكية',
                  'نقاط الوصول',
                ]
              : [
                  'Users (planning load)',
                  'Wired PCs in the lab',
                  'Wireless clients in the lab',
                  'Access points',
                ];
          final rows = <String>[];
          var index = 0;
          for (final key in const [
            'wifiUsers',
            'wifiWired',
            'wifiClients',
            'wifiAccessPoints',
          ]) {
            final fact = brief.fact(key);
            final value = fact?.display ?? (ar ? 'غير محدد' : 'not set');
            final estimate =
                key == 'wifiAccessPoints' && fact?.origin == BriefSource.plan
                ? (ar ? ' (تقدير)' : ' (estimate)')
                : '';
            rows.add('- ${labels[index++]}: $value$estimate');
          }
          await _appendAdditionReviewTurn(
            text,
            [
              if (ar)
                'متطلبات المختبر (لم يُنشأ مخطط تلقائياً).'
              else
                'Lab requirements. No network was generated.',
              ...rows,
              '',
              updateHint,
            ].join('\n'),
            conversationId,
            replies: [
              if (ar) 'عرض متطلبات الشبكة' else 'Show lab requirements',
            ],
          );
          return;
        }
      }
      final extensionInput = hasPlan ? expansion.readExpansion(text) : null;
      if (hasPlan && extensionInput != null) {
        final priorState = _state;
        final result = await expansion.expandDepartment(
          context,
          plan,
          name: extensionInput.site,
          count: extensionInput.count,
          printers: extensionInput.printers,
          ssid: extensionInput.ssid,
          vlan: extensionInput.vlan,
          network: extensionInput.network,
          dhcp: extensionInput.dhcp,
          requestText: text,
        );
        if (!mounted ||
            _conversation != conversationId ||
            !identical(priorState, _state) ||
            !identical(plan, _lastIntent)) {
          return;
        }
        if (result != null) {
          _previousIntent = plan;
          _lastIntent = result;
          _state
              .withLastBrief(_lastBrief)
              .withIntentJson(jsonEncode(result.toJson(includeSecrets: false)));
          _setPendingQuestionIds(const [], plan: result);
        }
        final ar = CountedAddition.usesArabic(text);
        await _appendAdditionReviewTurn(
          text,
          result == null
              ? (ar
                    ? 'ألغيت التوسعة وبقي المخطط كما هو.'
                    : 'Expansion cancelled. The plan is unchanged.')
              : (ar
                    ? 'أضفت ${result.nodes.length - plan.nodes.length} أجهزة إلى المخطط. لم يتم تصدير ملف.'
                    : 'Expanded the plan by ${result.nodes.length - plan.nodes.length} devices and ${result.links.length - plan.links.length} links. No file exported.'),
          conversationId,
          replies: result == null
              ? const []
              : [
                  ar ? 'اعرض المخطط' : 'Show topology',
                  ar ? 'أنشئ ملف pkt' : 'Build the .pkt',
                ],
        );
        return;
      }
      final pendingAddition = hasPlan
          ? CountedAddition.pendingDraft(previousQuestion, prior)
          : null;
      final isReview =
          pendingAddition != null && CountedAddition.reviewRequested(text);
      final isCancel =
          pendingAddition != null && CountedAddition.cancelRequested(text);
      final arabic =
          CountedAddition.usesArabic(text) ||
          (pendingAddition != null &&
              CountedAddition.usesArabic(previousQuestion));
      final cancelledNotice = arabic
          ? CountedAddition.canceledArabic
          : CountedAddition.canceledEnglish;
      final isCanceledFollowup =
          hasPlan &&
          CountedAddition.wasCanceled(prior) &&
          CountedAddition.isSlotReply(text);
      final clarification = hasPlan
          ? CountedAddition.clarification(text)
          : null;
      final answer = isCancel || isCanceledFollowup
          ? cancelledNotice
          : ChatTurnContinuity.reply(
              text,
              previousQuestion: previousQuestion,
              previousAnswer: prior,
              routers: plan?.nodes.where((n) => n.type == 'router').length ?? 0,
              hasPlan: hasPlan,
            );
      if (answer != null) {
        await _appendAdditionReviewTurn(
          text,
          answer,
          conversationId,
          replies: clarification == null
              ? const []
              : [
                  arabic ? 'راجع الإضافة' : 'Review addition',
                  arabic ? 'إلغاء الإضافة' : 'Cancel addition',
                ],
        );
        return;
      }
      if (hasPlan && ChatTurnContinuity.isGroupedAddition(text)) {
        final currentPlan = plan;
        final proposalState = _state;
        final grouped = ChatTurnContinuity.canonicalGroup(text);
        final additivePlan = grouped == null
            ? null
            : NetworkIntent.followUp(
                previous: currentPlan,
                previousBrief: _lastBrief,
                brief: grouped,
                parsed: await NetworkIntent.parseSimpleAsync(
                  currentPlan.projectName,
                  grouped,
                ),
                project: currentPlan.projectName,
              ).plan;
        if (!mounted ||
            _conversation != conversationId ||
            !identical(_state, proposalState) ||
            !identical(_lastIntent, currentPlan)) {
          return;
        }
        final outcome = grouped == null
            ? null
            : RequestCoordinator.coordinate(
                text: grouped,
                turnId: 'review-${DateTime.now().microsecondsSinceEpoch}',
                conversationId: conversationId,
                projectId: conversationId,
                target: _target,
                base: currentPlan,
                legacyCandidate: additivePlan,
                legacyBrief: grouped,
                baseBrief: _lastBrief,
                existingRequirements: _currentRequirements,
              );
        final candidate = outcome?.candidate;
        final ops = outcome?.interpretation.operations;
        if (grouped == null ||
            outcome == null ||
            outcome.isBlocked ||
            candidate == null ||
            outcome.changeSet == null ||
            outcome.interpretation.unresolvedFragments.isNotEmpty ||
            ops == null ||
            ops.length != grouped.split(' and ').length ||
            ops.any((op) => op.kind != PlanOperationKind.addDevices)) {
          await _appendAdditionReviewTurn(
            text,
            arabic
                ? 'تعذر تأكيد جميع الإضافات. لم يتغير المخطط.'
                : 'I could not verify every requested addition. No changes were made. Use explicit counts and types; specify unsupported placement separately.',
            conversationId,
          );
          return;
        }
        _additionReviewShowing = true;
        final bool? accepted;
        try {
          final diff = LocalPlanDiff.between(currentPlan, candidate);
          accepted = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: Text(
                arabic ? 'مراجعة إضافات الشبكة' : 'Review network additions',
              ),
              content: PlanChangeReviewBody(
                diff: diff,
                contextNote: text,
                arabic: arabic,
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: Text(arabic ? 'إلغاء' : 'Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(arabic ? 'تطبيق الإضافات' : 'Apply additions'),
                ),
              ],
            ),
          );
        } finally {
          _additionReviewShowing = false;
        }
        if (!mounted ||
            _conversation != conversationId ||
            !identical(_state, proposalState) ||
            !identical(_lastIntent, currentPlan)) {
          return;
        }
        if (accepted != true) {
          await _appendAdditionReviewTurn(
            text,
            cancelledNotice,
            conversationId,
          );
          return;
        }
        approvedCompoundAddition = outcome;
        originalContinuityWording = text;
        text = grouped;
      }
      final canonical = ChatTurnContinuity.editText(
        text,
        hasPlan: hasPlan,
        previousQuestion: previousQuestion,
        previousAnswer: prior,
      );
      final draft = isReview
          ? pendingAddition
          : hasPlan
          ? CountedAddition.previewDraft(canonical)
          : null;
      if (draft != null &&
          (isReview || (draft.kind != null && draft.count != null))) {
        final currentPlan = plan!;
        final inventory = <String, int>{};
        for (final node in currentPlan.nodes) {
          inventory.update(node.type, (n) => n + 1, ifAbsent: () => 1);
        }
        // Block duplicate sends while the proposal is visible, but never
        // apply it if a different chat or plan is loaded in the meantime.
        final proposalState = _state;
        _additionReviewShowing = true;
        final String? confirmed;
        try {
          confirmed = await showDialog<String>(
            context: context,
            builder: (context) => AdditionInterpretationDialog(
              count: draft.count,
              kind: draft.kind,
              arabic: arabic,
              inventory: inventory,
            ),
          );
        } finally {
          _additionReviewShowing = false;
        }
        if (!mounted ||
            _conversation != conversationId ||
            !identical(_state, proposalState)) {
          return;
        }
        if (!identical(_lastIntent, currentPlan)) return;
        if (confirmed == null) {
          await _appendAdditionReviewTurn(
            text,
            cancelledNotice,
            conversationId,
          );
          return;
        }
        originalContinuityWording = text;
        text = confirmed;
      } else if (canonical != text) {
        originalContinuityWording = text;
        text = canonical;
      }
    }
    if (editingMessage == null &&
        _pending.isEmpty &&
        _pendingPhrasingSource.isEmpty &&
        ChatTurnContinuity.startsCorrection(text)) {
      final source = _messages.reversed
          .where(
            (m) =>
                m.isUser &&
                m.text.trim().isNotEmpty &&
                !ChatTurnContinuity.startsCorrection(m.text) &&
                !ChatTurnContinuity.cancelsCorrection(m.text),
          )
          .firstOrNull
          ?.text
          .trim();
      _pendingPhrasingSource = source ?? '';
      final arabic = CountedAddition.usesArabic(text);
      final nearSamples = [
        if (_pendingPhrasingSource.isNotEmpty)
          for (final h in KnowledgeIndex.suggest(
            _pendingPhrasingSource,
            limit: 3,
          ))
            KnowledgeIndex.sampleQuestion(h),
      ];
      await _appendAdditionReviewTurn(
        text,
        _pendingPhrasingSource.isEmpty
            ? (arabic ? 'أرسل طلبك مباشرة.' : 'Send your request directly.')
            : (arabic
                  ? 'اكتب ما قصدته. يمكنك استخدام التصحيح مرة واحدة أو حفظه.'
                  : 'Tell me what you meant. You can use the correction once or remember it.'),
        conversationId,
        replies: _pendingPhrasingSource.isEmpty
            ? const []
            : [...nearSamples.take(3), if (arabic) 'إلغاء' else 'Cancel'],
      );
      return;
    }
    if (editingMessage == null &&
        _pending.isEmpty &&
        _pendingPhrasingSource.isNotEmpty) {
      final source = _pendingPhrasingSource;
      final arabic =
          CountedAddition.usesArabic(text) ||
          CountedAddition.usesArabic(source);
      if (ChatTurnContinuity.cancelsCorrection(text)) {
        _pendingPhrasingSource = '';
        await _appendAdditionReviewTurn(
          text,
          arabic
              ? 'تم الإلغاء. لم يُحفظ أي تصحيح.'
              : 'Canceled. No correction was saved.',
          conversationId,
        );
        return;
      }
      final target = text
          .replaceFirst(
            RegExp(
              r'^(?:i\s+meant|قصدي|أقصد)\s*[:=-]?\s+',
              caseSensitive: false,
            ),
            '',
          )
          .trim();
      if (target.isEmpty) return;
      final proposalState = _state;
      _additionReviewShowing = true;
      final bool? remember;
      try {
        remember = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(arabic ? 'مراجعة التصحيح' : 'Review correction'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(arabic ? 'العبارة الأصلية:' : 'Original wording:'),
                  Text(source),
                  const SizedBox(height: 8),
                  Text(arabic ? 'التصحيح:' : 'Correction:'),
                  Text(target),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(arabic ? 'إلغاء' : 'Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(arabic ? 'استخدام مرة واحدة' : 'Use once'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(arabic ? 'حفظ واستخدام' : 'Remember and use'),
              ),
            ],
          ),
        );
      } finally {
        _additionReviewShowing = false;
      }
      if (!mounted ||
          _conversation != conversationId ||
          !identical(_state, proposalState)) {
        return;
      }
      _pendingPhrasingSource = '';
      if (remember == null) {
        await _appendAdditionReviewTurn(
          text,
          arabic
              ? 'تم الإلغاء. لم يُحفظ أي تصحيح.'
              : 'Canceled. No correction was saved.',
          conversationId,
        );
        return;
      }
      if (remember) {
        final mem = _memory;
        final key = PhrasingMemoryService.normalizeKey(source);
        try {
          if (mem == null || !mem.ready || key.isEmpty) {
            throw StateError('Phrasing memory is unavailable');
          }
          await mem.teachPhrasing(key, target);
        } catch (_) {
          if (!mounted ||
              _conversation != conversationId ||
              !identical(_state, proposalState)) {
            return;
          }
          await _appendAdditionReviewTurn(
            text,
            arabic
                ? 'تعذر حفظ التصحيح. لم يُنفّذ الطلب.'
                : 'Could not save the correction. The request was not run.',
            conversationId,
          );
          return;
        }
      }
      if (!mounted ||
          _conversation != conversationId ||
          !identical(_state, proposalState)) {
        return;
      }
      _input.text = target;
      await _send();
      return;
    }
    // A TYPED TONE PREFERENCE ("less formal", "be casual") is stored the way
    // the message menu stores it, instead of travelling through the
    // assistant as if it were a networking message. A phrase that asks for a
    // shorter or a fuller answer stays a message: the answer before it is
    // re-rendered, not a setting.
    if (editingMessage == null &&
        _pending.isEmpty &&
        DialogueFollowup.isToneRequest(text)) {
      _input.clear();
      final formal = DialogueFollowup.read(text).tone == 'formal';
      await _setVoicePreference(
        AssistantVoice.toneKey,
        formal ? AssistantVoice.formal : AssistantVoice.casual,
        formal
            ? 'Got it - I\'ll keep it formal.'
            : 'Got it - I\'ll keep it casual.',
      );
      return;
    }
    _activeRequestOutcome = null;
    _activeRequestText = '';
    _activeRequestToken = null;
    _activeRequestSnapshotStarted = false;
    _activeRequestSnapshotPendingToken = null;
    _activePriorRequestOutcomeJson = _state.requestOutcomeJson;
    _activePriorOutcomeTurnCreatedAt = _state.requestOutcomeTurnCreatedAt;
    _activeBriefChanged = false;
    final continuesTroubleshooting =
        editingMessage == null &&
        _pending.isEmpty &&
        EnglishNetworkingHelp.applies(text) &&
        ((_state.flowState.isNotEmpty &&
                EnglishNetworkingHelp.isShortAnswer(text)) ||
            (_state.pendingQuestionIds.isEmpty &&
                EnglishNetworkingHelp.followsDiagnostic(
                  text,
                  _messages.reversed
                      .where((message) => message.isUser)
                      .map((m) => m.text),
                )));
    final reasoningFollowup = editingMessage == null && _pending.isEmpty
        ? CrossDeviceEvidence.reviewFollowup(
            text,
            arabic: CountedAddition.usesArabic(text),
            history: List.of(_messages),
          )
        : null;
    final earlySelection = RequestRouteSelector.selectEarly(
      text: text,
      isEditing: editingMessage != null,
      hasPendingAttachments: _pending.isNotEmpty,
      continuesTroubleshooting: continuesTroubleshooting,
      hasPendingQuestions: _state.pendingQuestionIds.isNotEmpty,
      hasOpenAnalysis: _state.captureAnalysisJson.trim().isNotEmpty,
    );
    // A plain greeting, even in a conversation that already has a lab, has no
    // reason to enter planner parsing, memory lookups, context assembly, or a
    // provider. Keep the existing plan as context; do not re-parse it.
    if (reasoningFollowup == null &&
        earlySelection.answerSmallTalkImmediately) {
      _revealFinish?.call();
      _answerSmallTalkImmediately(text);
      return;
    }
    // A message with nothing to plan from is not a brief. Answer it as
    // unclear and keep the standing plan, instead of inventing a default
    // 1-router + 1-switch lab.
    if (reasoningFollowup == null && earlySelection.answerUnclearImmediately) {
      _revealFinish?.call();
      _answerUnclearImmediately(text);
      return;
    }
    // A typed message replaces the suggestions; they were an answer to the
    // turn before this one. It also ends any reveal still in flight - the
    // previous answer appears at once rather than growing under the new turn.
    _revealFinish?.call();
    if (mounted && (_quickReplies.isNotEmpty || _skillMenu.isNotEmpty)) {
      _setState(() {
        _quickReplies = const [];
        _skillMenu = const [];
      });
    }
    final troubleshoot =
        reasoningFollowup == null && editingMessage == null && _pending.isEmpty
        ? DhcpTroubleshooter.read(text)
        : null;
    if (troubleshoot != null) {
      _input.clear();
      await _runDhcpTroubleshooting(text, troubleshoot);
      return;
    }
    // Slash commands answer in the chat itself - there is no settings
    // screen to go to any more.
    for (final handler
        in reasoningFollowup == null
            ? earlySelection.handlers
            : const <EarlyRequestHandler>[]) {
      var handled = false;
      switch (handler) {
        case EarlyRequestHandler.command:
          handled = await _handleCommand(text);
          break;
        case EarlyRequestHandler.rememberedRouting:
          handled = await _handleRememberedRoutingRequest(text);
          break;
        // A PASTED CONFIG IS A REVIEW REQUEST, NOT A BRIEF. "interface ..."
        // lines once planned as devices; the review is deterministic and
        // offline, so it runs before parsing and before any model.
        case EarlyRequestHandler.configPaste:
          _input.clear();
          await _reviewConfigPaste(text);
          return;
        // "Undo that" uses the exact change log, before a model is consulted.
        case EarlyRequestHandler.undo:
          handled = await _handleUndo(text);
          break;
        // An analyzed .pkt is a conversation topic; answer from its saved scan.
        case EarlyRequestHandler.packetAnalysisFollowup:
          handled = await _handlePktAnalysisFollowup(text);
          break;
        // "DIFF A AND B" compares artifacts instead of treating paths as nodes.
        case EarlyRequestHandler.scanDiff:
          handled = await _handleScanDiff(text);
          break;
        // The guided checklist is graded against the standing plan.
        case EarlyRequestHandler.lab:
          handled = await _handleLab(text);
          break;
        // Export one report from evidence this conversation already produced.
        case EarlyRequestHandler.labReport:
          _input.clear();
          await _exportLabReport();
          return;
        // A supported model is accepted only when the user names it.
        case EarlyRequestHandler.packetTracerModelChoice:
          handled = await _handlePacketTracerModelChoice(text);
          break;
        // Repair findings are deterministic and available without a model key.
        case EarlyRequestHandler.planRepair:
          handled = await _handlePlanRepair(text);
          break;
      }
      if (handled) {
        _input.clear();
        return;
      }
    }
    // A PASTED `show` / CLI OUTPUT IS EVIDENCE, NOT A BRIEF. Read-only command
    // output is answered by the deterministic readers before any parse or
    // model: the command the user already ran becomes findings and the next
    // check, and the case keeps what was already proven.
    final pairedEvidence =
        reasoningFollowup ??
        (_pending.isEmpty
            ? CrossDeviceEvidence.review(
                text,
                arabic: CountedAddition.usesArabic(text),
              )
            : null);
    final trunkEvidence = _pending.isEmpty && pairedEvidence == null
        ? TrunkOutputDiagnosis.maybeAnswer(
            text,
            arabic: CountedAddition.usesArabic(text),
          )
        : null;
    final dnsEvidence =
        _pending.isEmpty && pairedEvidence == null && trunkEvidence == null
        ? DnsOutputDiagnosis.maybeAnswer(
            text,
            arabic: CountedAddition.usesArabic(text),
          )
        : null;
    final interpretedOutput =
        pairedEvidence?.text ?? trunkEvidence?.text ?? dnsEvidence;
    if (interpretedOutput != null) {
      if (_conversation != conversationId || _loadEpoch != conversationEpoch) {
        return;
      }
      // Pasted output is useful to the diagnosis, never authorization for a
      // file edit or a replacement for evidence tied to a particular .pkt.
      final turn = _makeUserTurn(text, const []);
      final recorded = await _commitUserTurn(turn);
      if (!mounted ||
          _conversation != conversationId ||
          _loadEpoch != conversationEpoch) {
        return;
      }
      final storage = _memory;
      if (storage != null && storage.ready && recorded.id == null) {
        _setState(() {
          _status = 'Could not save this message. No lab was changed.';
          _busy = false;
        });
        return;
      }
      if (_input.text.trim() == text.trim()) _input.clear();
      _state.observe(turn);
      final prior = DiagnosisCase.decode(_state.diagnosisCaseJson);
      _state.diagnosisCaseJson = prior
          .add(
            DiagnosisCheck(
              command:
                  pairedEvidence?.command ??
                  (trunkEvidence == null ? 'dig' : 'show interfaces trunk'),
              findings: [interpretedOutput],
              nextCommands: [?trunkEvidence?.nextCommand],
              facts: const [],
              at: DateTime.now().toIso8601String(),
            ),
          )
          .encode();
      _setState(() => _quickReplies = const []);
      await _appendOfflineAnswer(interpretedOutput);
      return;
    }
    final cliReport = UnifiedCliAnalyzer.analyze(
      text,
      analysis: PktAnalysisChat.decode(_state.captureAnalysisJson),
    );
    if (cliReport != null) {
      _input.clear();
      await _reviewShowOutput(text, cliReport);
      return;
    }
    final settings = _settings;
    final mem = _memory;
    final attachments = List<ChatImage>.from(_pending);
    final campusBrief = attachments.isEmpty && _target == 'packet-tracer'
        ? GradedLabCatalog.readCampusBuildBrief(text)
        : null;
    _input.clear();
    _setState(() {
      _busy = true;
      _pending = [];
      _status = 'Thinking...';
    });
    final token = _generation.begin();
    // System notes gathered while this turn is being prepared (a design
    // applied/refused) are held here and flushed AFTER the user's turn
    // is committed below. Appending them during preparation put an
    // assistant message ABOVE the user's own bubble in a fresh chat.
    final pendingSystemNotes = <String>[];
    await _refreshArtifactClaims();
    if (!mounted ||
        !_generation.isCurrent(token) ||
        _conversation != conversationId) {
      return;
    }
    if (attachments.isNotEmpty && ImageTopologyService.wantsTranscript(text)) {
      await _handleLocalTranscript(text, attachments, token);
      return;
    }
    final attachmentRequest = AttachmentIntent.read(
      text,
      hasAttachments: attachments.isNotEmpty,
    );
    if (attachments.isNotEmpty &&
        (attachmentRequest.action == AttachmentAction.buildFrom ||
            attachmentRequest.action == AttachmentAction.import)) {
      await _handleImageToPlanTurn(text, attachments, token);
      return;
    }
    if (attachments.isNotEmpty &&
        (attachmentRequest.mutationRequested ||
            attachmentRequest.requiresClarification)) {
      await _handleGroundedAttachmentTurn(text, attachments, token);
      return;
    }

    // Parse the request into a structured plan on every turn, so
    // "build the .pkt" always has something real to compile. This is the same
    // parse the offline planner uses, so the result does not depend on
    // whether a model answered.
    //
    // An OFF-TOPIC message is never parsed: a coding request must not update
    // the standing plan (the parser would fall back to a default lab the user
    // never asked for).
    // The Understood card is off until THIS turn's parse succeeds: a turn
    // that is declined or fails must not wear an older turn's plan.
    // Whether a plan was already standing BEFORE this turn was parsed.
    // An edit turn parses to the change, not to the lab, so what this turn
    // parses must not be mistaken for the network being edited.
    final hadStandingPlan = _lastIntent != null;
    _previousDesignBrief = _brief;
    _understoodOk = false;
    _slotFixNote = null;
    // A design applied last turn is history now; this turn either applies
    // another one or leaves the plan as it stands.
    _appliedDesign = null;
    // SMALL TALK IS NOT A BRIEF. "hello" names no devices, so parsing it
    // invented a default 1-router lab and the reply announced a network the
    // user never described. With no plan standing there is nothing to edit
    // and nothing to plan from, so the turn is conversation only.
    final smallTalk =
        !continuesTroubleshooting &&
        !hadStandingPlan &&
        ScopeGate.isSmallTalk(text);
    // TENTATIVE LANGUAGE: "could we do it with 40 PCs?" is the user wondering
    // about the design, not ordering a rebuild. The gate reads the turn BEFORE
    // the parse, so an exploring sentence never reaches NetworkIntent.followUp
    // (or the phrasing teacher or the design catalog) and the standing lab
    // stays exactly as it is - a wrong mutation is the most expensive
    // misunderstanding this app can make.
    final exploring =
        campusBrief == null &&
        !smallTalk &&
        !ScopeGate.isOffTopic(text) &&
        (TentativeLanguageService.explicitHold(text) ||
            TentativeLanguageService.analyze(
              CasualEnglish.normalize(text).trim(),
            ).tentative);
    final helpOnly =
        continuesTroubleshooting ||
        (campusBrief == null && RequestRouteSelector.isHelpOnly(text)) ||
        (attachments.isNotEmpty &&
            !AttachmentIntent.read(text).mutationRequested);
    // A clear reply to an active clarification is a structured answer, not a
    // new brief or layout redraw. Evaluate it BEFORE LayoutRequest so answers
    // like "Split into VLANs" or "ospf and split to Vlans" are never hijacked
    // as a "split" column layout.
    final clarificationReply =
        campusBrief == null &&
        // A bare total-phrasing correction ("make them 50 devices then")
        // resolves against the standing plan even with no question open;
        // _resolvePendingClarification stays empty for anything else.
        (_state.pendingQuestionIds.isNotEmpty ||
            (_lastIntent?.nodes.isNotEmpty ?? false)) &&
        !NetworkingHelpReader.asksForExplanation(text) &&
        !ScopeGate.isOffTopic(text) &&
        !exploring &&
        (await _resolvePendingClarification(
          CasualEnglish.normalize(text),
        )).isNotEmpty;
    final requestedLayout =
        helpOnly || campusBrief != null || clarificationReply
        ? null
        : LayoutRequest.read(text, currentStyle: _layoutStyleOf(_artifactPath));
    // Older artifact references do not bind a later plan, and legacy chat
    // must not quietly build an unchanged plan for a specific file edit.
    if (!helpOnly &&
        campusBrief == null &&
        requestedLayout == null &&
        FileEditIntentReader.requestsNamedFileMutation(text)) {
      final source = _resolveNamedArtifact(text);
      if (source.isNotEmpty) {
        final name = source.split(RegExp(r'[/\\]')).last;
        final ask = _makeUserTurn(
          originalContinuityWording ?? text,
          attachments,
        );
        final recorded = await _commitUserTurn(ask);
        if (!mounted || !_generation.isCurrent(token)) return;
        if (mem != null && mem.ready && recorded.id == null) {
          _setState(() {
            _busy = false;
            _status = 'I could not save your request. No file was changed.';
          });
          return;
        }
        final arabic = CountedAddition.usesArabic(text);
        await _appendOfflineAnswer(
          arabic
              ? 'لم أنشئ نسخة من $name. افتح الملف في «مراجعة الملف وإصلاحه» حتى تراجع تعديلاته انطلاقًا من الملف نفسه. لم يتغيّر أي ملف أو مخطط.'
              : 'I did not build a copy of `$name`. Open that file in Review & Repair to make a supported change from the saved file, not from the standing chat plan. No file or plan was changed.',
        );
        return;
      }
    }
    if ((campusBrief != null || !ScopeGate.isOffTopic(text)) &&
        !helpOnly &&
        !smallTalk &&
        !exploring &&
        !clarificationReply &&
        !_wantsPreview.hasMatch(text) &&
        requestedLayout == null) {
      try {
        final normalized = CasualEnglish.normalize(text);
        final brief = normalized.trim().isEmpty ? text : normalized;
        _previousIntent = _lastIntent;
        _previousBrief = _lastBrief;
        // One place decides what the standing plan becomes (addition, change,
        // new lab, or unchanged) - see NetworkIntent.followUp.
        final rules = await _learnedRules();
        final prefs = await _learnedPrefs();
        // An explicitly named lab keeps its name on the plan and therefore on
        // the file: "lab named release-validation" must not compile to
        // chat.pkt. No name in the words keeps the conversation project.
        final requestedName = ConversationTitles.requestedNetworkName(text);
        final planProject = requestedName == null || requestedName.isEmpty
            ? 'chat'
            : requestedName;
        final parsed =
            campusBrief?.plan ??
            await NetworkIntent.parseSimpleAsync(planProject, text);
        final withMemory = campusBrief != null
            ? parsed
            : PlannerMemoryService.apply(
                parsed,
                rules: rules,
                preferences: prefs,
                instruction: text,
              );
        final budgetHeld = const {
          'working-data-budget',
          'address-capacity-review',
        }.contains(parsed.planningSource);
        final legacyOutcome = campusBrief != null || budgetHeld
            ? (plan: parsed, brief: brief)
            : NetworkIntent.followUp(
                previous: _previousIntent,
                previousBrief: _lastBrief,
                brief: brief,
                // Keep the user's original punctuation and line breaks for the
                // topology reader. The normalized brief is still used to classify
                // the turn, but flattening it here destroys inventory lists such as
                // "3 routers: R1, R2, R3" and can add duplicate generated devices.
                parsed: withMemory,
                project: planProject,
              );
        if (!mounted || !_generation.isCurrent(token)) return;
        // Re-apply defaults after a follow-up merge so the online and offline
        // paths start from the same candidate. Explicit project/current-turn
        // facts remain protected by PlannerMemoryService.
        final reconciled = identical(legacyOutcome.plan, withMemory)
            ? legacyOutcome.plan
            : PlannerMemoryService.apply(
                legacyOutcome.plan,
                rules: rules,
                preferences: prefs,
                instruction: legacyOutcome.brief,
              );
        final turnId =
            '$_conversation-${DateTime.now().microsecondsSinceEpoch}';
        final existingRequirements = RequestCoordinator.requirementsFromSession(
          _state.requestOutcomeJson,
        );
        final designedLegacy =
            campusBrief == null && approvedCompoundAddition == null
            ? DesignApplier.applyNamed(reconciled, brief)
            : null;
        final routeSelection = RequestRouteSelector.select(
          text: text,
          designText: brief,
          hasArtifact: _state.hasArtifact,
          artifactCandidates: _state.knownArtifacts.length,
          currentLayoutStyle: _layoutStyleOf(_artifactPath),
        );
        var requestOutcome =
            approvedCompoundAddition ??
            (campusBrief == null &&
                    !budgetHeld &&
                    !routeSelection.coordinatorOwnsPlan
                ? null
                : RequestCoordinator.coordinate(
                    text: campusBrief == null
                        ? text
                        : 'Create a new network with 2 switches and 4 PCs, with VLAN 10 and VLAN 20.',
                    turnId: turnId,
                    conversationId: _conversation,
                    projectId: _conversation,
                    target: _target,
                    base: campusBrief == null ? _previousIntent : null,
                    legacyCandidate: budgetHeld ? parsed : reconciled,
                    legacyBrief: legacyOutcome.brief,
                    baseBrief: _previousBrief,
                    existingRequirements: campusBrief == null
                        ? existingRequirements
                        : const [],
                    existingPendingQuestions: campusBrief != null
                        ? const []
                        : _recordedOutcome?.interpretation.pendingQuestions ??
                              const [],
                    messageId: turnId,
                  ));
        if (requestOutcome != null &&
            approvedCompoundAddition == null &&
            !budgetHeld &&
            campusBrief == null &&
            _previousIntent != null &&
            settings != null &&
            settings.canUseProviderUrl(
              settings.openAiBaseUrl,
              isOpenAiCompat: settings.usesOpenAi,
            ) &&
            _chat != null) {
          final service = _chat!;
          final proposalInput = ProposalInput(
            text: text,
            local: requestOutcome.interpretation,
            base: _previousIntent!,
            target: _target,
            providerIdentity: service.interpretationIdentity,
            hasAttachments: attachments.isNotEmpty,
            preferencesIdentity: BuildActionIdentity.digestJson(prefs),
          );
          if (proposalInput.eligible) {
            final proposal = await service.extractInterpretation(
              proposalInput,
              abortTrigger: _generation.abortTrigger,
              abortProbe: () =>
                  !_generation.isCurrent(token) ||
                  _conversation != conversationId,
            );
            if (!mounted ||
                !_generation.isCurrent(token) ||
                _conversation != conversationId) {
              return;
            }
            final base = _previousIntent!;
            final reviewTarget = _target;
            final offered = RequestCoordinator.acceptProposal(
              local: requestOutcome,
              proposal: proposal,
              base: base,
              target: reviewTarget,
            );
            final candidate = offered.candidate;
            if (!identical(offered, requestOutcome) &&
                candidate != null &&
                candidate.buildRevision != base.buildRevision) {
              final approved = await _confirmProviderPlanRevision(
                base: base,
                candidate: candidate,
                arabic: CountedAddition.usesArabic(text),
              );
              if (!mounted ||
                  !_generation.isCurrent(token) ||
                  _conversation != conversationId ||
                  _target != reviewTarget ||
                  !identical(_lastIntent, base)) {
                return;
              }
              if (!approved) {
                await _appendAdditionReviewTurn(
                  text,
                  CountedAddition.usesArabic(text)
                      ? 'لم يُطبّق الاقتراح. بقيت مخططاتك وملفاتك كما هي.'
                      : 'Proposal not applied. Your plan and files are unchanged.',
                  conversationId,
                );
                return;
              }
            }
            requestOutcome = offered;
          }
        }
        if (requestOutcome != null) {
          _activeRequestOutcome = requestOutcome;
          _activeRequestText = text;
          _activeRequestToken = token;
        }

        if (requestOutcome == null || !requestOutcome.isBlocked) {
          final selectedPlan =
              requestOutcome?.candidate ?? designedLegacy?.plan ?? reconciled;
          _lastIntent = selectedPlan;
          _lastBrief = requestOutcome?.brief ?? legacyOutcome.brief;
        } else {
          // A disagreement is a held whole turn: keep the committed plan and
          // brief until the user resolves the conflict.
          _lastIntent = _previousIntent;
          _lastBrief = _previousBrief;
        }
        // "Rebuild it with the DMZ design" is a request the catalog can
        // answer exactly, so it is answered here rather than handed to the
        // model to improvise. The review is re-run on the result so the
        // number shown after a rebuild reflects the design that was applied.
        final designed = requestOutcome?.isBlocked == true
            ? null
            : designedLegacy;
        if (designed != null) {
          _lastIntent = designed.plan;
          _appliedDesign = (
            design: designed.design,
            added: designed.added,
            skipped: designed.skipped,
          );
          _understoodOk = true;
        } else {
          // A design asked for by name that does not fit the plan's size is
          // REFUSED (DesignLibrary.applyNamed checks the catalog's host
          // range), and refusing silently is its own lie - the user asked
          // for something and nothing happened. Say what was not applied
          // and why, in the numbers the catalog states.
          final named = campusBrief == null
              ? DesignApplier.namedIn(brief)
              : null;
          if (named != null && _lastIntent != null) {
            final hosts = _lastIntent!.nodes
                .where(
                  (n) => const {
                    'pc',
                    'laptop',
                    'tablet',
                    'phone',
                  }.contains(n.type),
                )
                .length;
            pendingSystemNotes.add(
              'Not applied: "${named.name}" is built for '
              '${named.sizeLabel}; this plan has $hosts and that is outside '
              'its range. The plan is exactly what you described. Name a '
              'design that fits it and I will apply that instead.',
            );
          }
        }
        if (requestOutcome != null &&
            !requestOutcome.isBlocked &&
            _lastIntent != null) {
          requestOutcome = RequestCoordinator.recomputeCoverage(
            outcome: requestOutcome,
            candidate: _lastIntent!,
            target: _target,
            base: _previousIntent,
          );
          _activeRequestOutcome = requestOutcome;
        }
        // THE USER'S USUAL DRAWING. A plan that already carries a
        // "layout:" note keeps it, and a named design or an explicit redraw
        // wrote its own note before this point. Only a network with no
        // drawing at all inherits the remembered style, so this is a default
        // and never an override.
        final stamped = LayoutPreferenceService.withPreferredStyle(_lastIntent);
        if (!identical(stamped, _lastIntent)) _lastIntent = stamped;
        _understoodOk = requestOutcome?.isBlocked != true;
        if (requestOutcome?.isBlocked != true && _lastIntent != null) {
          final profile = await _loadEnvironmentProfile();
          if (!mounted || !_generation.isCurrent(token)) {
            _discardActiveRequestCandidate(token);
            return;
          }
          final briefTurn = DesignBriefService.briefForTurn(
            previous: _brief,
            normalizedText: _lastBrief,
            parsedPlan: _lastIntent!,
            profile: profile,
            standingRules: rules,
          );
          _brief = briefTurn.brief;
          _state.briefJson = jsonEncode(_brief.toJson());
          _activeBriefChanged = briefTurn.changed;
        }
        if (_appliedDesign != null) {
          pendingSystemNotes.add(_appliedDesignBody(_appliedDesign!));
        }
        if (requestOutcome != null) {
          _state.requestOutcomeJson = requestOutcome.encode();
        }
      } catch (_) {
        // Keep all prior state if interpretation or brief reconciliation
        // fails after a candidate was produced.
        _discardActiveRequestCandidate(token);
        _understoodOk = false;
      }
      // COUNT THE TURNS THE PARSER WROTE A PLAN FOR. The misparse rate on
      // the Memory screen is corrections per parsed turn, and without this
      // denominator "improving" would be a feeling rather than a number.
      if (_understoodOk) {
        try {
          await mem?.noteParsedTurn();
        } catch (_) {
          // A missed counter is not worth failing a send over.
        }
      }
    }
    // The history the provider is given must END BEFORE this turn: both
    // providers append the pending text themselves, so sending the appended
    // list as well made every message appear twice in model context.
    final historyBeforeCurrent = _messages
        .where((message) => !identical(message, editingMessage))
        .toList();

    // "EDIT IT" IS A QUESTION ABOUT A FILE THAT EXISTS.
    //
    // Read before the model is consulted, because the failure this prevents is
    // a second .pkt appearing next to the first one with no word of warning.
    // An ambiguous request gets the choice; a clear one just goes.
    //
    // A message that NAMES one of the files this conversation produced
    // ("edit netbuilder-...1236.pkt") is a clear request about that file,
    // however it is phrased - resolved before the reader so a named file
    // never lands in the ambiguous branch.
    // A request to SEE the drawing is not a request to CHANGE it. Read before
    // [LayoutRequest.read], which would read "drawing" as a vague redraw and
    // cycle the style - the user asking to look at the picture and getting a
    // different picture instead.
    if (_wantsPreview.hasMatch(text)) {
      final ask = _makeUserTurn(text, attachments);
      _state.observe(ask).withIntent(_lastIntent);
      await _commitUserTurn(ask);
      if (mounted) {
        _setState(() {
          _busy = false;
          _status = '';
        });
      }
      final opened = await _previewLayout('');
      if (!opened) {
        _setState(() {
          _messages = [
            ..._messages,
            ChatMessage(
              role: 'model',
              text:
                  'There is no plan to draw yet. Describe the network first '
                  'and I will show you the layout before it is built.',
              createdAt: DateTime.now().toIso8601String(),
              source: AiStatus.plannerSource,
            ),
          ];
        });
        _jumpToEnd();
      }
      return;
    }

    // "IT LOOKS BAD" IS A REQUEST ABOUT THE DRAWING, NOT ABOUT THE NETWORK.
    //
    // Read before the file-edit reader and before any provider: "can you edit
    // the layout of the devices to make them better looking?" matched the
    // ordinary edit intent, so the app recompiled the same plan and the same
    // deterministic coordinates came back - the user read that as being
    // ignored. A redraw now picks a drawing that is different from the one on
    // the table (or the one the user named) and says which it used.
    final drawingRequest = requestedLayout;
    if (drawingRequest != null) {
      final hasSomethingToRedraw =
          _state.knownArtifacts.isNotEmpty || _artifactPath.trim().isNotEmpty;
      final ask = _makeUserTurn(text, attachments);
      _state.observe(ask).withIntent(_lastIntent);
      final committed = await _commitUserTurn(ask);
      if (mem != null && mem.ready && committed.id == null) {
        if (mounted) {
          _setState(() {
            _busy = false;
            _status =
                'I could not save your message, so I did not change the layout.';
          });
        }
        return;
      }
      if (!hasSomethingToRedraw &&
          (_lastIntent == null || _lastIntent!.nodes.isEmpty)) {
        await _appendOfflineAnswer(
          'There is no network plan to rearrange yet. Describe the network '
          'first, and I will save the drawing you choose for that plan.',
        );
        return;
      }
      await _redrawPkt(drawingRequest);
      return;
    }

    final files = _state.knownArtifacts;
    final namedArtifact = campusBrief == null
        ? _resolveNamedArtifact(text)
        : '';
    // A count correction of the standing lab ("make it 60 PCs", "actually 8")
    // is about the PLAN, not the .pkt file: reading it as a file edit sent
    // the correction's fragment to the file editor alone, which replaced an
    // 88-device enterprise lab with sixty orphan PCs. The correction path
    // re-plans the standing brief with the new counts and the next build
    // writes the file, so the pointer word ("it") never means the artifact
    // here.
    final countCorrectionTurn =
        _lastIntent != null &&
        _lastIntent!.nodes.isNotEmpty &&
        NetworkIntent.readsAsCountCorrection(text);
    final fileIntent = helpOnly || campusBrief != null
        ? FileEditIntent.none
        : namedArtifact.isNotEmpty
        ? FileEditIntent.editExisting
        : countCorrectionTurn
        ? FileEditIntent.none
        : FileEditIntentReader.read(
            text,
            hasArtifact: files.isNotEmpty,
            candidates: files.length,
          );
    // Ask which file only when the target genuinely is ambiguous: several
    // files this conversation produced and none of them named. One file that
    // the user pointed at IS that file, so "edit the file and make one server
    // an AAA server" goes straight to the edit instead of asking a question
    // the user just answered.
    final needsFileChoice =
        namedArtifact.isEmpty &&
        files.length > 1 &&
        (fileIntent == FileEditIntent.editExisting ||
            fileIntent == FileEditIntent.ambiguous);
    if (fileIntent == FileEditIntent.ambiguous || needsFileChoice) {
      final ask = _makeUserTurn(text, attachments);
      final choice = files.length > 1
          ? _fileMultiChoiceTurn(files)
          : _fileChoiceTurn(text);
      await _commitUserTurn(ask);
      _setState(() {
        _messages = [..._messages, choice];
        _status = '';
        _quickReplies = files.length > 1
            ? [
                for (final f in files.take(3)) 'Edit ${f.name}',
                'Create a new file instead',
              ]
            : FileEditIntentReader.choiceReplies(_artifactName);
      });
      _jumpToEnd();
      if (mem != null && mem.ready) {
        try {
          await mem.logChat(choice, conversation: _conversation);
        } catch (_) {}
      }
      if (mounted) _setState(() => _busy = false);
      return;
    }
    final editInPlace = fileIntent == FileEditIntent.editExisting;
    final userTurn = _makeUserTurn(
      originalContinuityWording ?? text,
      attachments,
    );
    // A question ABOUT the lab must not overwrite the turn that built it.
    // `requestOutcomeJson` is the standing plan's identity, revision and
    // requirements - exactly what a later "build it" merges against. Writing
    // an answer-only reading over it made an advice turn look like a new plan
    // turn and dropped those requirements, so the build command stopped
    // resolving to the network the conversation had just agreed on. An advice
    // turn therefore records nothing structured: the plan, its outcome and its
    // requirements stay exactly as the committed turn wrote them, and the
    // question itself is kept in the transcript like any other turn.
    if (_activeRequestToken == token && _activeRequestOutcome != null) {
      _state.requestOutcomeTurnCreatedAt = userTurn.createdAt;
    }
    // LAYER 2: fold the new turn into the structured state before anything is
    // sent, so "what about its gateway?" is answerable from data rather than
    // from the model's recollection.
    _state.observe(userTurn).withIntent(_lastIntent);
    // The standing plan travels with the conversation (secrets redacted), so
    // "add a switch to it" three messages later edits the same lab after a
    // restart instead of planning from nothing.
    final standing = _lastIntent;
    if (standing != null) {
      _state
          .withLastBrief(_lastBrief)
          .withIntentJson(jsonEncode(standing.toJson(includeSecrets: false)));
    }
    final committedUserTurn = await _commitUserTurn(
      userTurn,
      openActivity: true,
    );
    if (mem != null && mem.ready && committedUserTurn.id == null) {
      _discardActiveRequestCandidate(token);
      if (mounted && _generation.isCurrent(token)) {
        _setState(() {
          _busy = false;
          _status =
              'I could not save your message, so I did not apply its requested change.';
        });
      }
      return;
    }
    if (!mounted || !_generation.isCurrent(token)) {
      _discardActiveRequestCandidate(token);
      if (mounted && _generation.isCurrent(token)) {
        _setState(() => _busy = false);
      }
      return;
    }
    // The user's turn is committed and visible now; the system notes
    // gathered while preparing it belong BELOW it.
    for (final note in pendingSystemNotes) {
      _appendSystem(note);
    }
    var sessionSnapshotSaved = false;
    Object? sessionSnapshotError;
    if (mem != null && mem.ready) {
      try {
        await mem.ensureConversation(
          _conversation,
          project: _project.text.trim(),
        );
        if (!mounted || !_generation.isCurrent(token)) {
          _discardActiveRequestCandidate(token);
          return;
        }
        if (_activeRequestToken == token) {
          _activeRequestSnapshotStarted = true;
          _activeRequestSnapshotPendingToken = token;
        }
        await mem.setSessionState(_conversation, _state.encode());
        sessionSnapshotSaved = true;
      } catch (error) {
        sessionSnapshotError = error;
      } finally {
        if (_activeRequestSnapshotPendingToken == token) {
          _activeRequestSnapshotPendingToken = null;
        }
      }
    }
    if (sessionSnapshotSaved) {
      _publishActiveContext(conversationId: conversationId);
    }
    if (!mounted || !_generation.isCurrent(token)) {
      // A successful snapshot is already the user's committed plan; Stop
      // prevents follow-on provider/output work. If persistence failed, the
      // uncommitted in-memory candidate must be restored.
      if (!sessionSnapshotSaved) _discardActiveRequestCandidate(token);
      if (_activeRequestToken == token) {
        _activeRequestOutcome = null;
        _activeRequestText = '';
        _activeRequestToken = null;
        _activeRequestSnapshotStarted = false;
      }
      if (mounted && _activeRequestSnapshotPendingToken != token) {
        // A Stop during the local snapshot write keeps the composer locked
        // until that write settles, preventing a newer turn from racing it.
        // Once it settles, keep a successful plan and report a failed save.
        if (sessionSnapshotSaved || sessionSnapshotError != null) {
          _setState(() {
            _busy = false;
            _status = sessionSnapshotSaved
                ? 'Stopped.'
                : 'Stopped. The requested change could not be saved; the prior plan was restored.';
          });
        }
      }
      return;
    }
    final coordinatedForTurn =
        _activeRequestToken == token && _activeRequestText == text
        ? _activeRequestOutcome
        : null;
    if (coordinatedForTurn?.disposition == RequestDisposition.commit) {
      if (mem != null && mem.ready && !sessionSnapshotSaved) {
        // The transcript row may exist, but the plan/brief/interpretation
        // envelope did not commit. Restore the prior plan in memory and do
        // not let a provider or builder act on the unsaved candidate.
        _lastIntent = _previousIntent;
        _lastBrief = _previousBrief;
        _brief = _previousDesignBrief;
        _state
          ..intentJson = _previousIntent == null
              ? ''
              : jsonEncode(_previousIntent!.toJson(includeSecrets: false))
          ..lastBrief = _previousBrief
          ..briefJson = jsonEncode(_previousDesignBrief.toJson())
          ..requestOutcomeJson = _activePriorRequestOutcomeJson
          ..requestOutcomeTurnCreatedAt = _activePriorOutcomeTurnCreatedAt;
        final persistenceReason =
            sessionSnapshotError?.toString() ?? 'local storage failed';
        final answer = ChatMessage(
          role: 'model',
          text:
              'I could not save this change ($persistenceReason), so I kept the previous plan.',
          createdAt: DateTime.now().toIso8601String(),
          source: AiStatus.plannerSource,
        );
        _state.observe(answer);
        if (mounted) {
          _setState(() {
            _messages = [..._messages, answer];
            _busy = false;
            _status = '';
          });
          _jumpToEnd();
        }
        try {
          await mem.logChat(answer, conversation: _conversation);
        } catch (_) {}
        _activeRequestOutcome = null;
        _activeRequestText = '';
        _activeRequestToken = null;
        _activeRequestSnapshotStarted = false;
        _activeRequestSnapshotPendingToken = null;
        return;
      }
      if (!sessionSnapshotSaved) {
        _appendSystem(
          'This conversation is temporary because local storage is unavailable; the change may not survive closing the app.',
        );
      } else {
        try {
          await PhrasingMemoryService.teachIfResolved(
            mem!.teachPhrasing,
            keyText: _previousBrief,
            keyNodes: _previousIntent?.nodes.length ?? 0,
            resolvedBrief: coordinatedForTurn!.brief,
            resolvedNodes: coordinatedForTurn.candidate?.nodes.length ?? 0,
          );
        } catch (_) {}
      }
    }

    if (mem == null || !mem.ready) {
      _publishActiveContext(conversationId: conversationId);
    }
    if (coordinatedForTurn?.disposition == RequestDisposition.commit &&
        coordinatedForTurn!.interpretation.operations.length == 1 &&
        _lastIntent != null) {
      final operation = coordinatedForTurn.interpretation.operations.single;
      final placement = operation.payload['switchName'];
      if (operation.kind == PlanOperationKind.addDevices &&
          placement is String) {
        final plan = _lastIntent!;
        final sw = plan.nodes.singleWhere(
          (node) => node.name.toLowerCase() == placement.toLowerCase(),
        );
        final count = operation.payload['count'] as int;
        final pcs = HumanLanguage.count(count, 'PC');
        final body =
            CountedAddition.usesArabic(originalContinuityWording ?? text)
            ? 'تمت إضافة $count من أجهزة الكمبيوتر إلى ${sw.name}. لم تتغيّر أي توصيلات موجودة، ولم يُصدّر ملف بعد.'
            : 'Added $pcs to ${sw.name} in the plan. Existing links and addresses were not changed. No file was exported.';
        await _appendOfflineAnswer(body, actions: _planActions(plan));
        _failedText = null;
        return;
      }
    }
    if (campusBrief != null &&
        coordinatedForTurn?.disposition == RequestDisposition.commit &&
        _lastIntent?.revision == campusBrief.plan.revision) {
      await _appendOfflineAnswer(
        campusBrief.arabic
            ? 'أعددت تصميماً مرجعياً من سويتشين وأربعة حواسيب. لكل سويتش '
                  'منفذ للموظفين في VLAN 10 وآخر للضيوف في VLAN 20. يحمل '
                  'رابط الـ Trunk الشبكتين. يمكنك عرض خطوات التوصيل والإعداد '
                  'أو إنشاء ملف Packet Tracer من التصميم.'
            : 'I prepared a reference plan with two switches and four PCs. '
                  'Each switch has a staff access port in VLAN 10 and a guest '
                  'access port in VLAN 20. The trunk carries both VLANs. '
                  'Use the build guide for the wiring and configuration, '
                  'or build the Packet Tracer file here.',
        actions: _planActions(_lastIntent!),
      );
      _failedText = null;
      return;
    }
    if (!deferExport &&
        coordinatedForTurn != null &&
        !coordinatedForTurn.isBlocked &&
        coordinatedForTurn.interpretation.requestedActions.isNotEmpty) {
      final normalizedTurnText = CasualEnglish.normalize(text);
      final forceText = normalizedTurnText.trim().isEmpty
          ? text
          : normalizedTurnText;
      if (_isForcedBuild(forceText) && _lastIntent != null) {
        _resolvePendingClarificationsWithDefaults(
          _lastIntent!,
          defaultLayout: forceText.toLowerCase().contains('default'),
        );
      }
      final actionReport = await _runRequestedActions(
        coordinatedForTurn,
        token,
        overridePlan: _lastIntent,
      );
      await _appendOfflineAnswer(actionReport);
      _failedText = null;
      return;
    }

    // Clarification answers are deterministic and already have a question
    // context. Handle them locally before a provider or the generic parser
    // can reinterpret the answer as a fresh design.
    if (clarificationReply && !editInPlace) {
      try {
        await _appendOfflinePlan(
          text,
          'pending clarification answer',
          turnToken: token,
          privateMode: !(settings?.allowsLocalModel ?? true),
          attachments: attachments,
        );
        _failedText = null;
      } catch (clarificationError) {
        if (mounted) {
          _setState(() {
            _failedText = text;
            _input.text = text;
            _status =
                'Could not apply that answer ($clarificationError). Your '
                'message is still in the box - press Enter to retry.';
          });
        }
      } finally {
        if (mounted) _setState(() => _busy = false);
      }
      return;
    }

    if (_activeRequestToken == token &&
        _activeRequestText == text &&
        _activeRequestOutcome?.isBlocked == true) {
      await _appendOfflinePlan(
        text,
        StateError('The typed request needs clarification.'),
        turnToken: token,
        privateMode: !(settings?.allowsLocalModel ?? true),
        attachments: attachments,
      );
      _failedText = null;
      if (mounted) _setState(() => _busy = false);
      return;
    }

    // A clear "edit it" with no choice to make: the plan is updated, and the
    // answer is the file being rewritten rather than a second one appearing.
    if (editInPlace) {
      final targetPath = namedArtifact.isNotEmpty
          ? namedArtifact
          : _artifactPath;
      if (!hadStandingPlan) {
        // There is a file but no plan behind it in this conversation, so what
        // this turn parsed is the edit and nothing else: "...and make one
        // server an AAA server" is one server. Compiling that over the file
        // would replace a whole lab with the fragment the user mentioned, so
        // the fragment is dropped and the answer names the file instead.
        _lastIntent = _previousIntent;
        _lastBrief = _previousBrief;
        _understoodOk = false;
        final turn = ChatMessage(
          role: 'model',
          text: FileEditIntentReader.noPlanText(
            targetPath.split(RegExp(r'[/\\]')).last,
          ),
          createdAt: DateTime.now().toIso8601String(),
        );
        _setState(() {
          _messages = [..._messages, turn];
          _busy = false;
          _status = '';
        });
        _jumpToEnd();
        if (mem != null && mem.ready) {
          try {
            await mem.logChat(turn, conversation: _conversation);
            await mem.setSessionState(_conversation, _state.encode());
          } catch (_) {}
        }
        return;
      }
      await _editPktInPlace(targetPath);
      return;
    }

    if (settings == null) {
      try {
        await _appendOfflinePlan(
          text,
          'model settings are unavailable',
          turnToken: token,
          attachments: attachments,
        );
        _failedText = null;
      } catch (offlineError) {
        if (mounted) {
          _setState(() {
            _failedText = text;
            _input.text = text;
            _status =
                'Could not answer offline ($offlineError). Your message '
                'is still in the box - press Enter to retry.';
          });
        }
      } finally {
        if (mounted) _setState(() => _busy = false);
      }
      return;
    }
    // PRIVACY MODE GATE: offlineOnly blocks all models; localOnly allows
    // OpenAI-compatible localhost runtimes (Ollama/LM Studio) only.
    if (!settings.canUseProviderUrl(
      settings.openAiBaseUrl,
      isOpenAiCompat: settings.usesOpenAi,
    )) {
      try {
        await _appendOfflinePlan(
          text,
          settings.privacyMode == PrivacyMode.localOnly
              ? 'Local AI mode blocks cloud providers'
              : 'private mode is on',
          turnToken: token,
          privateMode: true,
          attachments: attachments,
        );
        _failedText = null;
      } catch (offlineError) {
        if (mounted) {
          _setState(() {
            _failedText = text;
            _input.text = text;
            _status =
                'Could not answer offline ($offlineError). Your message '
                'is still in the box - press Enter to retry.';
          });
        }
      } finally {
        if (mounted) _setState(() => _busy = false);
      }
      return;
    }
    // Streaming preview state, hoisted above the try so the catch/finally
    // below can flush or cancel a throttled preview instead of letting a
    // timer repaint over whatever turn comes next (offline fallback, a new
    // user turn after Stop). Pieces accumulate in [pendingStreamPieces] and
    // are fed to the incremental decoder + screen at most once per
    // [streamPreviewThrottle]; the first piece flushes at once so the
    // waiting indicator still gives way immediately.
    final live = StringBuffer();
    final streamDecoder = StreamReplyDecoder();
    final pendingStreamPieces = StringBuffer();
    ChatMessage? partial;
    Timer? previewTimer;
    var hasPendingPreview = false;
    var lastPreviewFlushAt = DateTime.fromMillisecondsSinceEpoch(0);
    const streamPreviewThrottle = Duration(milliseconds: 40);

    /// Show the accumulated streaming pieces. Feeding the decoder here (not
    /// per arriving piece) means a burst of tokens costs one decode and one
    /// whole-screen setState per throttle window instead of one per token.
    void flushStreamPreview() {
      previewTimer?.cancel();
      previewTimer = null;
      if (!hasPendingPreview) return;
      hasPendingPreview = false;
      final piece = pendingStreamPieces.toString();
      pendingStreamPieces.clear();
      // A stale generation (Stop pressed, or a newer turn begun) must never
      // repaint: by now the last message may belong to the next turn.
      if (!mounted || !_generation.isCurrent(token)) return;
      // Structured replies arrive as JSON; show the growing reply text, not
      // the scaffolding. Non-JSON pieces (status lines, offline answers)
      // pass through untouched: the decoder is null until the reply key
      // arrives, and its rawText is the cumulative payload it just decoded
      // from, so the fallback needs no rescan either.
      final preview = streamDecoder.addChunk(piece);
      final shownText = preview ?? streamDecoder.rawText;
      lastPreviewFlushAt = DateTime.now();
      _setState(() {
        final liveTurn = ChatMessage(
          role: 'model',
          text: shownText,
          createdAt: DateTime.now().toIso8601String(),
        );
        if (partial == null) {
          _messages = [..._messages, liveTurn];
          partial = liveTurn;
        } else {
          _messages = [..._messages]..last = liveTurn;
        }
      });
      _noteNewMessage();
    }

    /// One place where a streamed piece becomes visible, so the tool path
    /// and the plain path cannot diverge. [live] always accumulates every
    /// piece (the final reply is parsed from it); the screen only follows
    /// at throttle pace, with the last piece flushed at stream end.
    void show(String piece) {
      live.write(piece);
      if (!mounted) return;
      pendingStreamPieces.write(piece);
      hasPendingPreview = true;
      final now = DateTime.now();
      if (partial == null ||
          now.difference(lastPreviewFlushAt) >= streamPreviewThrottle) {
        flushStreamPreview();
      } else {
        previewTimer ??= Timer(
          streamPreviewThrottle - now.difference(lastPreviewFlushAt),
          flushStreamPreview,
        );
      }
    }

    try {
      // Refresh the key in case it was just added in Settings, then build the
      // provider facade (which carries the probed runtime window). A cleared
      // key becomes empty rather than keeping the previous value.
      _geminiKey = await settings.getApiKey() ?? '';
      _openAiKey = await settings.getOpenAiKey() ?? '';
      // A turn with no key configured cannot reach a model at all - the
      // request below would fail straight into the offline answer - so the
      // wait label says what actually runs instead of claiming a model is
      // thinking. "Thinking..." stays for the model path, where a model
      // really is being waited on.
      final isLocalHost =
          settings.usesOpenAi &&
          LocalModelProber.isLocal(settings.openAiBaseUrl);
      if (mounted &&
          _geminiKey.trim().isEmpty &&
          _openAiKey.trim().isEmpty &&
          !isLocalHost &&
          _status == 'Thinking...') {
        _setState(() {
          _status = 'Answering from the rules on this device...';
        });
      }
      final parts = await _buildContext(
        mem,
        text,
        allowDeviceFocus: attachments.isEmpty,
      );
      _memories = parts.memories;
      final service = _chat ?? _buildChat(settings);
      // STREAM the answer in, the way a chat model does: the bubble grows
      // as tokens arrive instead of the user staring at a spinner. [show]
      // (hoisted above) throttles how often that growth repaints.

      // THREE KINDS OF TURN, one presentation:
      //
      //  * the engine offered tools -> drive the tool loop and turn its
      //    events into REAL activity entries plus the answer (no invented
      //    reasoning is ever shown);
      //  * plain model -> stream the tokens;
      //  * no model -> the existing offline path in the catch below.
      if (service.usesTools && !helpOnly) {
        // The tool path gets the SAME conversation the plain path does: the
        // live network, the structured state, the recalled memories, the saved
        // summary and the screenshots on this turn. It used to pass only the
        // system prompt and the text, so a turn answered with tools was a
        // different (and much dumber) conversation.
        await for (final event in service.executeToolConversation(
          history: historyBeforeCurrent.where((m) => !m.isError).toList(),
          text: text,
          systemContext: parts.system,
          attachments: attachments,
          networkContext: parts.network,
          sessionState: parts.session,
          mandatoryState: _state.mandatoryRequestContext(),
          memories: parts.memories,
          storedSummary: parts.summary,
          abortTrigger: _generation.abortTrigger,
          // Read synchronously: a cancel that happened before this request was
          // built is invisible to a future, and the request would go out anyway.
          abortProbe: () => !_generation.isCurrent(token),
        )) {
          if (!_generation.isCurrent(token)) break;
          if (!mounted) return;
          switch (event.kind) {
            case 'status':
              _setState(() {
                _activity = [
                  ..._activity,
                  ActivityEntry(event.text, status: ActivityStatus.running),
                ];
              });
            case 'result':
              final failed =
                  event.data is Map && (event.data as Map).containsKey('error');
              _setState(() {
                _activity = [
                  ..._activity.take(_activity.length - 1),
                  if (failed)
                    ActivityEntry(
                      event.call?.name ?? 'tool',
                      detail: 'failed',
                      status: ActivityStatus.failed,
                    )
                  else if (_activity.isNotEmpty)
                    _activity.last.copyWith(status: ActivityStatus.ok),
                ];
              });
            case 'limit':
              _setState(() {
                _activity = [
                  ..._activity,
                  ActivityEntry(event.text, status: ActivityStatus.warning),
                ];
              });
            case 'final':
              if (event.text.trim().isNotEmpty) show(event.text);
          }
        }
      } else {
        final stream = helpOnly ? service.stream : service.streamWithTools;
        await for (final piece in stream(
          history: historyBeforeCurrent.where((m) => !m.isError).toList(),
          text: text,
          systemContext: parts.system,
          attachments: attachments,
          networkContext: parts.network,
          sessionState: parts.session,
          mandatoryState: _state.mandatoryRequestContext(),
          memories: parts.memories,
          storedSummary: parts.summary,
          // Stop has to reach the transport on this path too, otherwise a
          // cancelled turn keeps its request (and its tool calls) running
          // until the provider's own timeout.
          abortTrigger: _generation.abortTrigger,
          abortProbe: () => !_generation.isCurrent(token),
        )) {
          // The user may have pressed stop while this was arriving.
          if (!_generation.isCurrent(token)) break;
          show(piece);
        }
      }
      // The stream is over: flush any piece still inside the throttle
      // window so no arrived text is lost, and cancel the pending timer so
      // a late preview can never repaint over the final turn below. A stale
      // generation discards the pending piece inside the flush instead.
      flushStreamPreview();
      // A transport may ignore its abort signal and finish after Stop. Never
      // finalize or persist that stale stream (including an empty answer).
      if (!_generation.isCurrent(token)) {
        _failedText = null;
        return;
      }
      // The model answered: a previously failing provider has recovered,
      // so the header sign goes back to its normal state.
      if (_lastModelError.isNotEmpty) {
        _lastModelError = '';
        if (mounted) _setState(() {});
      }
      // Anything the engine's own tools reported is a finding the app can
      // stand behind; the structured state keeps them for follow-ups.
      for (final entry in _activity) {
        if (entry.status == ActivityStatus.failed) {
          _state.addFinding('${entry.label} failed', confirmed: false);
        }
      }
      final reply = ChatService.parseReply(live.toString());
      final unsupportedModel = helpOnly
          ? null
          : PacketTracerModelCompatibility.unsupportedExactModels(
              _lastIntent,
            ).firstOrNull;
      final visibleText = unsupportedModel == null
          ? ResponsePresentation.apply(
              reply.text,
              _recordedOutcome?.interpretation.responsePreferences ??
                  ResponsePreferenceReader.read(text),
              hasIssue:
                  (_recordedOutcome?.clarifications.isNotEmpty ?? false) ||
                  reply.questions.isNotEmpty,
            )
          : PacketTracerModelCompatibility.question(unsupportedModel);
      final visibleActions = unsupportedModel == null
          ? reply.actions
                .where(
                  (action) =>
                      !helpOnly ||
                      const {
                        'check_plan',
                        'open_project',
                        'build_guide',
                      }.contains(action.kind),
                )
                .toList()
          : const <ChatAction>[];
      final turn = ChatMessage(
        role: 'model',
        text:
            visibleText.isEmpty &&
                visibleActions.isEmpty &&
                !_activeBriefChanged
            ? '(the model returned nothing usable)'
            : visibleText,
        actions: [
          ...visibleActions,
          if (_activeBriefChanged && !helpOnly) _briefCardFor(_brief),
        ],
        createdAt: DateTime.now().toIso8601String(),
        // This turn really did come from the API model, so it is stamped
        // with where it came from. (A failure would have taken the offline
        // path below, which stamps its own source.)
        source: _aiStatus.source,
      );
      if (!mounted) return;
      _setState(() {
        // The live bubble becomes the final turn (with its action cards)
        // rather than being left behind as a duplicate.
        if (partial != null && _messages.isNotEmpty) {
          _messages = [..._messages]..last = turn;
        } else {
          _messages = [..._messages, turn];
        }
        _status = '';
        if (unsupportedModel != null) {
          _quickReplies =
              PacketTracerModelCompatibility.compatibleModels(unsupportedModel)
                  .map(
                    (model) =>
                        'Use $model for all ${unsupportedModel.count} ${unsupportedModel.type}s',
                  )
                  .toList();
          _setPendingQuestionIds(const [], plan: _lastIntent);
        } else if (reply.suggestedReplies.isNotEmpty) {
          // The model's questions are what it needs to know. Its suggested
          // replies are what the user might say back; those are the chips.
          _quickReplies = reply.suggestedReplies;
          _setPendingQuestionIds(const [], plan: _lastIntent);
        }
      });
      _jumpToEnd();
      _autoSpeak(visibleText);
      // The question is answered: fold the answer into the structured state,
      // persist it, and close the activity panel (the work is done - the panel
      // stays open only while it is still happening or when it found
      // something worth reading).
      _state.observe(turn);
      final plan = service.lastPlan;
      if (plan != null) {
        _requestReport = plan.report;
      }
      if (mounted) {
        _setState(() {
          _activityOpen = _activity.any(
            (a) =>
                a.status == ActivityStatus.failed ||
                a.status == ActivityStatus.warning,
          );
          if (!_activityOpen) _activityDismissed = false;
        });
      }
      if (mem != null && mem.ready) {
        Object? transcriptSaveError;
        Object? finalStateSaveError;
        try {
          await mem.logChat(turn, conversation: conversationId);
        } catch (error) {
          transcriptSaveError = error;
        }
        // LEARNED ANSWERS: a completed keyed-model reply to a
        // question-shaped ask is knowledge worth replaying offline. The
        // decision (learn / agree / reject, and the smart pick across
        // answers the model gave before) is [LearnedAnswers]'s; this
        // only feeds it, only on a generation that finished on its own
        // terms, and never lets a learning hiccup cost the turn.
        if (_generation.isCurrent(token) &&
            reply.text.isNotEmpty &&
            LearnedAnswers.isLearnableQuestion(text)) {
          try {
            await mem.learnAnswer(
              question: text,
              answer: reply.text,
              source: _aiStatus.source,
            );
          } catch (_) {}
        }
        // PREFERENCE AUTO-TEACH: "always use OSPF" is a rule for every
        // plan after it, not just this turn. Stated plainly (always /
        // from now on / prefer), it is remembered without a button press
        // - gated by the Learn-automatically setting.
        try {
          await _autoTeachPreference(text);
        } catch (_) {}
        // ENVIRONMENT AUTO-LEARN: "this is for the office, 40 users"
        // feeds the remembered profile the advisor falls back to.
        try {
          await _updateEnvironmentProfile(text);
        } catch (_) {}
        try {
          await mem.setSessionState(conversationId, _state.encode());
        } catch (error) {
          finalStateSaveError = error;
        }
        // Persist the compacted summary of the turns that did not fit, so
        // the next request re-uses it instead of summarizing a summary.
        if (plan != null &&
            plan.turnsSummarized > 0 &&
            plan.memoryBlock.isNotEmpty &&
            plan.memoryBlock != _storedSummary) {
          _storedSummary = plan.memoryBlock;
          try {
            await mem.setConversationSummary(conversationId, _storedSummary);
          } catch (_) {}
        }
        if (_conversation == conversationId) {
          try {
            await _autoTitleFirstTurn(mem);
          } catch (_) {}
        }
        if (transcriptSaveError != null || finalStateSaveError != null) {
          final notice =
              transcriptSaveError != null && finalStateSaveError != null
              ? 'The answer is visible, but it and the final conversation state could not be saved. The plan snapshot is still saved.'
              : transcriptSaveError != null
              ? 'The answer is visible, but it could not be saved in the transcript. It may be missing when you reopen this chat.'
              : 'The answer is visible, but the final conversation state could not be saved. The plan snapshot is still saved.';
          _reportConversationPersistenceIssue(
            conversationId: conversationId,
            generationToken: token,
            turnCreatedAt: turn.createdAt,
            message: notice,
          );
        }
      }
      await _refreshConversations();
    } catch (e) {
      // Show whatever streaming text already arrived before handling the
      // failure (a no-op when nothing is pending, and discarded inside the
      // flush when the turn was stopped). The timer is cancelled there, so
      // it cannot fire during the offline fallback below.
      flushStreamPreview();
      // A turn the user stopped is not a failure and is not answered by the
      // offline assistant: the text that already arrived stays, the turn just
      // stops. Falling through here answered a cancellation with a "the model
      // is down" style reply to a request the user had just cancelled.
      if (e is AbortedException || !_generation.isCurrent(token)) {
        _failedText = null;
      } else {
        // No key, no quota, model busy, no network: answer from the offline
        // assistant so the user still gets a normal, advisory reply. If even
        // that fails, the typed message is put back so Enter retries it.
        try {
          _lastModelError = e
              .toString()
              .replaceFirst('Exception: ', '')
              .split('\n')
              .first
              .trim();
          if (mounted) _setState(() {});
          await _appendOfflinePlan(
            text,
            e,
            turnToken: token,
            attachments: attachments,
          );
          _failedText = null;
        } catch (offlineError) {
          if (mounted) {
            _setState(() {
              _failedText = text;
              _input.text = text;
              _status =
                  'Could not answer ($offlineError). Your message is '
                  'still in the box - press Enter to retry.';
            });
          }
        }
      }
    } finally {
      // Belt and braces: no throttled preview may outlive this turn.
      previewTimer?.cancel();
      previewTimer = null;
      if (_activeRequestToken == token) {
        _activeRequestOutcome = null;
        _activeRequestText = '';
        _activeRequestToken = null;
        _activeRequestSnapshotStarted = false;
        _activeRequestSnapshotPendingToken = null;
      }
      if (mounted && _generation.isCurrent(token)) {
        _setState(() => _busy = false);
      }
    }
  }

  void _discardActiveRequestCandidate(int token) {
    if (_activeRequestToken != token || _activeRequestText.isEmpty) return;
    _lastIntent = _previousIntent;
    _lastBrief = _previousBrief;
    _brief = _previousDesignBrief;
    _state
      ..intentJson = _previousIntent == null
          ? ''
          : jsonEncode(_previousIntent!.toJson(includeSecrets: false))
      ..lastBrief = _previousBrief
      ..briefJson = jsonEncode(_previousDesignBrief.toJson())
      ..requestOutcomeJson = _activePriorRequestOutcomeJson
      ..requestOutcomeTurnCreatedAt = _activePriorOutcomeTurnCreatedAt;
    _appliedDesign = null;
    _understoodOk = false;
    _activeRequestOutcome = null;
    _activeRequestText = '';
    _activeRequestToken = null;
    _activeRequestSnapshotStarted = false;
    _activeRequestSnapshotPendingToken = null;
  }

  /// Answer a message without the model, using the deterministic planner and
  /// the offline assistant. This is what makes the keyless chat a normal
  /// conversation instead of an error: it always says something useful, and
  /// when it cannot plan, it asks for what it needs.
  Future<void> _appendOfflinePlan(
    String text,
    Object error, {
    required int turnToken,
    bool privateMode = false,
    List<ChatImage> attachments = const [],
  }) async {
    final conversationId = _conversation;
    final coordinated =
        _activeRequestToken == turnToken && _activeRequestText == text
        ? _activeRequestOutcome
        : null;
    if (coordinated?.isBlocked == true) {
      final explanations = coordinated!.interpretation.issues
          .map((issue) => issue.message)
          .where((message) => message.trim().isNotEmpty)
          .toSet()
          .toList();
      var answerText = [
        ...explanations,
        'Nothing was applied. The plan is unchanged until this request is resolved.',
      ].join('\n\n');
      final mem = _memory;
      if (mem == null || !mem.ready) {
        answerText +=
            '\n\nThis conversation is temporary because local storage is unavailable; reopening may not retain it.';
      }
      final answer = ChatMessage(
        role: 'model',
        text: answerText,
        createdAt: DateTime.now().toIso8601String(),
        source: AiStatus.plannerSource,
      );
      _state.observe(answer);
      final answerStateJson = _state.encode();
      if (mounted) {
        _setState(() {
          _messages = [..._messages, answer];
          _status = '';
        });
        _jumpToEnd();
      }
      if (mem != null && mem.ready) {
        Object? stateSaveError;
        Object? transcriptSaveError;
        try {
          await mem.setSessionState(conversationId, answerStateJson);
        } catch (saveError) {
          stateSaveError = saveError;
        }
        try {
          await mem.logChat(answer, conversation: conversationId);
        } catch (saveError) {
          transcriptSaveError = saveError;
        }
        if (stateSaveError != null || transcriptSaveError != null) {
          final notice = transcriptSaveError != null && stateSaveError != null
              ? 'The clarification answer is visible, but it and the conversation state could not be saved.'
              : transcriptSaveError != null
              ? 'The clarification answer is visible, but it could not be saved in the transcript.'
              : 'The clarification answer is visible, but its conversation state could not be saved.';
          _reportConversationPersistenceIssue(
            conversationId: conversationId,
            generationToken: turnToken,
            turnCreatedAt: answer.createdAt,
            message: notice,
          );
        }
      }
      _activeRequestOutcome = null;
      _activeRequestText = '';
      return;
    }
    final normalized = CasualEnglish.normalize(text);
    final helpOnly =
        RequestRouteSelector.isHelpOnly(text) ||
        (attachments.isNotEmpty &&
            !AttachmentIntent.read(text).mutationRequested);
    // THE PHRASING LESSON APPLIES TO QUESTIONS TOO. "Not what I meant?" ->
    // "I meant: ..." taught that one phrase means another, and the planner
    // has always replayed that lesson for build requests. A question was
    // sent exactly as typed, so the same misunderstanding came back a second
    // time. Only a rewrite that is a question itself is used here: a rewrite
    // into a lab request belongs to the planner's own path.
    if (helpOnly) {
      final phrasing = PhrasingMemoryService.rewriteForCaptureOrQa(text);
      final rewrite = phrasing?.rewrite.trim() ?? '';
      if (rewrite.isNotEmpty &&
          rewrite != text.trim() &&
          RequestRouteSelector.isHelpOnly(rewrite)) {
        text = rewrite;
      }
    }
    NetworkIntent? plan = helpOnly ? _lastIntent : null;
    List<String> suggestions = const [];
    bool briefChanged = false;
    // THE TENTATIVE GATE RUNS FIRST - before the pending questions, because a
    // what-if must not be read as an answer either: "what if we used OSPF?"
    // while the routing question is open would otherwise fill it in. An
    // exploring turn is answered as a conversation and changes nothing: no
    // plan, no brief, no cards, no remembered answer.
    if (!ScopeGate.isOffTopic(text) &&
        (TentativeLanguageService.explicitHold(text) ||
            TentativeLanguageService.analyze(
              normalized.isEmpty ? text : normalized,
            ).tentative)) {
      await _answerTentative(text, normalized, privateMode: privateMode);
      return;
    }
    // A PENDING QUESTION TURNS THE NEXT MESSAGE INTO ITS ANSWER: when this
    // message resolves one, apply it, remember it for this environment, and
    // do not treat it as a new request. Unresolved text falls through to the
    // normal routing (the user changed the subject; the questions stay).
    // Deliberately BEFORE the help gate: a bare topic word ("OSPF") is
    // exactly the shape a typed or tapped answer has, and a resolver miss
    // falls through to the help branches untouched.
    if ((_state.pendingQuestionIds.isNotEmpty ||
            (_lastIntent?.nodes.isNotEmpty ?? false)) &&
        !NetworkingHelpReader.asksForExplanation(text) &&
        !ScopeGate.isOffTopic(text)) {
      _bindLegacyPendingQuestionContexts();
      final answered = await _resolvePendingClarification(
        normalized.isEmpty ? text : normalized,
      );
      // Only a message that RESOLVES a pending question can be an answer, so
      // only that message can be refused for being stale. The check used to
      // run first, against any message at all: while a question asked about an
      // older plan revision was open, a correction that answered nothing -
      // "not 99 servers 3 servers AAA, dhcp, and http" - was still swallowed
      // with "I did not apply that answer", and the user's fix was lost
      // instead of being planned. Unanswered text falls through to the normal
      // routing below, as it does when no question is open.
      if (answered.isNotEmpty) {
        if (_hasStalePendingQuestionContext()) {
          await _rejectStalePendingAnswer();
          return;
        }
        await _applyClarificationAnswers(answered);
        return;
      }
    }
    // An off-topic message gets the scope decline, never a parsed plan: the
    // standing plan and its action cards stay untouched.
    if (!helpOnly && !ScopeGate.isOffTopic(text)) {
      final sharedOutcome =
          _activeRequestToken == turnToken && _activeRequestText == text
          ? _activeRequestOutcome
          : null;
      if (sharedOutcome?.candidate != null) {
        // The commit point of the turn, so the saved drawing is stamped here
        // too: the first parse and this second one must record one plan.
        final shared = sharedOutcome!;
        final candidate = shared.candidate!;
        final reconciled =
            LayoutPreferenceService.withPreferredStyle(candidate) ?? candidate;
        _lastIntent = reconciled;
        _lastBrief = shared.brief;
        _state
            .withLastBrief(_lastBrief)
            .withIntentJson(
              jsonEncode(reconciled.toJson(includeSecrets: false)),
            );
        briefChanged = _activeBriefChanged;
        plan = reconciled;
        suggestions = PlannerSuggestionsService.forIntent(
          reconciled,
          target: _target,
        );
        _activeRequestOutcome = null;
        _activeRequestText = '';
      } else {
        try {
          final rules = await _learnedRules();
          final prefs = await _learnedPrefs();
          // Hardware and connection parsing needs the original formatting:
          // CasualEnglish.normalize collapses inventory lines and separators.
          // Use normalized text for turn intent below, but parse the user's
          // unmodified message so named devices and ranges survive.
          // Async (isolate) parse: parseSimple measured ~50 ms on desktop
          // and 150-250 ms on a mid-range phone, all of it on the UI
          // isolate mid-turn. Same reader, same result.
          final parsed = await NetworkIntent.parseSimpleAsync(
            'offline-chat',
            text,
          );
          final withMemory = PlannerMemoryService.apply(
            parsed,
            rules: rules,
            preferences: prefs,
            instruction: text,
          );
          // The offline planner is the one that always exists, so its plan is what
          // the builder offers to compile. Same decision as the online path - one
          // entry point, so the two cannot disagree about what is being built.
          final brief = normalized.isEmpty ? text : normalized;
          final outcome = NetworkIntent.followUp(
            previous: _previousIntent,
            previousBrief: _previousBrief,
            brief: brief,
            parsed: withMemory,
            project: 'offline-chat',
          );
          // A merged plan came from a re-read of the original request, so the
          // learned rules are applied to it too rather than lost in the merge.
          final mergedPlan = identical(outcome.plan, withMemory)
              ? outcome.plan
              : PlannerMemoryService.apply(
                  outcome.plan,
                  rules: rules,
                  preferences: prefs,
                  instruction: outcome.brief,
                );
          // THIS is the plan the reply and the build card describe, so it is
          // the one the saved drawing must be on. Stamping only the first
          // parse left the user's style out of the record and out of every
          // later build.
          final reconciled =
              LayoutPreferenceService.withPreferredStyle(mergedPlan) ??
              mergedPlan;
          _lastIntent = reconciled;
          _lastBrief = outcome.brief;
          // The reconciled plan is what the reply and the build card below
          // describe, so it is also what this conversation must record: the
          // caller already recorded its first parse of this turn (which ran
          // without the learned rules), and leaving that record in place
          // would bring a different network back on reopen than the one on
          // the screen right now.
          _state
              .withLastBrief(_lastBrief)
              .withIntentJson(
                jsonEncode(reconciled.toJson(includeSecrets: false)),
              );
          // THE BRIEF: fold what this turn settled into the running brief -
          // the user's words first, then what the plan shows they decided,
          // then the environment profile for what nobody said. The brief, not
          // the parse, decides when a build is offered.
          final briefTurn = DesignBriefService.briefForTurn(
            previous: _brief,
            normalizedText: brief,
            parsedPlan: reconciled,
            profile: await _loadEnvironmentProfile(),
            // Taught rules are the user's own words, just older: they fill
            // the brief at user rank so the app never asks what it has
            // already been told ("always use ospf" answers the routing
            // question before it is asked).
            standingRules: rules,
          );
          _brief = briefTurn.brief;
          _state.briefJson = jsonEncode(_brief.toJson());
          briefChanged = briefTurn.changed;
          // The answer describes the plan that actually stands, not the one this
          // message parsed to on its own. "Use OSPF" parses to an empty brief, and
          // the parser's fallback lab is not what the user has been building.
          plan = reconciled;
          suggestions = PlannerSuggestionsService.forIntent(
            reconciled,
            target: _target,
          );
        } catch (_) {
          plan = null;
        }
      }
    } // !isOffTopic
    final reason = error
        .toString()
        .replaceFirst('Exception: ', '')
        .split('\n')
        .first
        .trim();
    // SCREENSHOTS, READ WITHOUT A KEY: the engine's own Tesseract reads an
    // attached image locally - nothing leaves the device, no model needed.
    // The text is quoted as machine-read evidence beside the answer; it is
    // never interpreted, because the offline corpus has no picture
    // understanding and invented confidence is what this app refuses.
    var imageBlock = '';
    var imageNote = '';
    if (attachments.isNotEmpty) {
      final svc = _engine();
      final healthy = await svc.healthy;
      if (healthy || ImageOcrService.onDeviceSupported) {
        final evidence = await AttachmentOcr.read(
          attachments,
          readBase64: ChatService().readBase64,
          ocr: (encoded) => ImageOcrService.read(
            encoded,
            engineHealthy: healthy,
            engineOcr: svc.ocrImageBase64,
          ).then((result) => result.text),
        );
        imageBlock = evidence.block;
        imageNote = evidence.note;
        if (evidence.any && normalized.trim().isEmpty && text.trim().isEmpty) {
          // An image-only turn: the extracted text IS the subject. Show it
          // and ask what the user wants to know about it.
          _revealAnswer(
            ChatMessage(
              role: 'model',
              text: '',
              createdAt: DateTime.now().toIso8601String(),
            ),
            '$imageBlock\n\nTell me what you want to know about this - for '
            'example "what error does this show?" or "which interface is '
            'down?". No API key is needed.',
          );
          return;
        }
      } else {
        imageNote =
            'I can\'t read the attached image on this device, and this '
            'reply was written without a model.';
      }
    }
    // LEARNED ANSWERS: the same question answered by the keyed model
    // before is replayed here, offline. Loaded before the reply so the
    // assistant can lead with the exact answer the model gave. When no
    // exact row exists, the concept store is consulted instead, so a
    // differently-worded question still reaches what was learned (see
    // [ConceptKnowledge]) - the exact replay always wins when it has one.
    final mem = _memory;
    LearnedAnswer? learned;
    ConceptRetrieval? concept;
    if (mem != null && mem.ready) {
      try {
        learned = await mem.bestLearnedAnswer(text);
        if (learned == null || learned.answer.trim().isEmpty) {
          concept = await mem.retrieveConcepts(text);
        }
      } catch (_) {}
    }
    // The remembered environment: the advisor still believes the message
    // first, but facts it leaves unsaid come from here instead of falling
    // back to generic.
    final envProfile = await _loadEnvironmentProfile();
    // ASK BEFORE PLAN: with critical gaps still open, the chat asks instead
    // of committing a plan - unless the user insisted ("just build it"),
    // in which case the safe defaults are visible on the brief card.
    List<ClarificationQuestion> clarifying = const [];
    if (!helpOnly && plan != null && plan.nodes.isNotEmpty) {
      if (_brief.ready ||
          _isForcedBuild(normalized.isEmpty ? text : normalized)) {
        _setPendingQuestionIds(const [], plan: plan);
      } else {
        clarifying = await _clarificationsFor(plan, envProfile);
        _setPendingQuestionIds([for (final q in clarifying) q.id], plan: plan);
      }
    }
    var unsupportedGroup = helpOnly
        ? null
        : PacketTracerModelCompatibility.unsupportedExactModels(
            plan,
          ).firstOrNull;
    // Exact model support is checked before any design or build action. This
    // question takes priority over generic brief clarifications because the
    // user explicitly asked not to accept a silent hardware substitution.
    if (unsupportedGroup != null) {
      clarifying = const [];
      _setPendingQuestionIds(const [], plan: plan);
    }
    final decision = await AssistantPipeline.evaluate(
      rawText: text,
      detectCli: false,
      target: _target,
      plan: plan,
      previousPlan: _previousIntent,
      suggestions: suggestions,
      modelError: reason,
      history: _messages.where((m) => !m.isError).toList(),
      privateMode: privateMode,
      allowsCloud: _settings?.allowsCloud ?? false,
      autoOnlineLookup: _settings?.autoOnlineLookup ?? false,
      pktAnalysis: PktAnalysisChat.decode(_state.captureAnalysisJson),
      knownArtifacts: [
        for (final f in _state.knownArtifacts) (name: f.name, note: f.note),
      ],
      activeFlow: _state.flowState.isNotEmpty ? _state.flowState : null,
      learnedAnswer: learned,
      conceptKnowledge: concept,
      diagnosisCase: DiagnosisCase.decode(_state.diagnosisCaseJson),
      environmentProfile: envProfile,
      briefScale: _briefScale,
      clarifyingQuestions: clarifying,
      db: mem?.knowledgeDb,
      semanticSearch: _settings?.semanticEncoderEnabled == true
          ? _semanticRetrieve
          : null,
    );
    var reply = decision.offlineReply!;
    if (decision.shouldAutoLookup && !privateMode) {
      try {
        final lookedUp = await NetworkingLookupService.lookup(question: text);
        if (lookedUp != null) {
          final src = lookedUp.sourceUrl.trim().isEmpty
              ? lookedUp.sourceLabel
              : '${lookedUp.sourceLabel} - ${lookedUp.sourceUrl}';
          reply = AssistantReply(
            '**${lookedUp.title}**\n\n${lookedUp.text}\n\n'
            'Source: $src\n\n_Looked up automatically: "${lookedUp.query}"_',
            quickReplies: const [
              'Why?',
              'Give me the commands',
              'How do I verify it?',
              'Not what I meant?',
            ],
            intent: 'learned',
          );
          if (mem != null && mem.ready) {
            try {
              await mem.saveLookupAnswer(
                question: text,
                topic: lookedUp.title,
                answer: lookedUp.text,
                source: lookedUp.sourceLabel,
                sourceUrl: lookedUp.sourceUrl,
              );
            } catch (_) {}
          }
        }
      } catch (_) {}
    }
    // A troubleshooting reply carries the flow's next state: store it (an
    // empty map means the flow ended and must not ghost into the next
    // turn), so the ladder survives a conversation reopen via
    // setSessionState below.
    if (reply.flowState != null) {
      _state.flowState = reply.flowState!;
    }
    // An answer that repaired the plan changed it: the repaired version is
    // what stands from here, so the card below is written for it and the next
    // turn plans on top of it instead of the broken one.
    final repaired = reply.repairedPlan;
    if (repaired != null && repaired.nodes.isNotEmpty) {
      _lastIntent = repaired;
      plan = repaired;
      unsupportedGroup = PacketTracerModelCompatibility.unsupportedExactModels(
        plan,
      ).firstOrNull;
      _state
          .withLastBrief(_lastBrief)
          .withIntentJson(jsonEncode(repaired.toJson(includeSecrets: false)));
      // Park what the repair would teach. Nothing reads it until a build of
      // this exact plan comes back verified - see MemoryService.
      await _parkRepairLearning(repaired, reply.repairedFixes);
    }
    // A deterministic repair may have changed the plan after clarifications
    // were selected. Anchor the still-open questions to the plan that will be
    // persisted and shown, so the next valid answer is not mistaken for stale.
    if (_state.pendingQuestionIds.isNotEmpty) {
      _setPendingQuestionIds(
        _state.pendingQuestionIds,
        plan: _lastIntent ?? plan,
      );
    }
    final turn = ChatMessage(
      role: 'model',
      text: '',
      createdAt: DateTime.now().toIso8601String(),
      // WHERE THIS ANSWER CAME FROM, on the turn itself: the offline
      // assistant. The words no longer open the answer (the header sign says
      // the state once, the source line sits under the turn), so the answer
      // can start with its content instead of an apology.
      source: _aiStatus.source,
      // Offered whether or not a key is set: the plan is already parsed, so
      // the .pkt can be built either way. The card is stamped with the plan
      // version the answer above describes, so the card, the summary and the
      // compiled file all name the same network.
      //
      // Not offered for an EMPTY plan. A greeting parses to a plan with no
      // devices, and a build card over it advertised "0 device(s), 0 link(s)"
      // and refused itself with the finding "No nodes defined" - a build
      // button for a network that does not exist yet.
      //
      // An advice answer carries its structured advice card alongside: the
      // recommendation, the options and the "Plan this" button render from
      // the payload, not from parsing the markdown back.
      //
      // THE BUILD CARD IS GATED ON THE BRIEF, not on the parse: with
      // clarifications pending there is nothing to compile yet - the answer
      // asks instead. The brief card rides when the brief moved, except on
      // the asking turn itself - see the action list below.
      actions: [
        if (!helpOnly &&
            !reply.readOnlyDiagnostics &&
            unsupportedGroup == null &&
            plan != null &&
            plan.nodes.isNotEmpty &&
            clarifying.isEmpty)
          ..._planActions(plan),
        // The brief card rides when the brief moved - EXCEPT on the turn
        // that is asking: there the questions ARE the open list, and a card
        // repeating "still open" beside them says the same thing twice.
        if (!reply.readOnlyDiagnostics &&
            unsupportedGroup == null &&
            briefChanged &&
            clarifying.isEmpty)
          _briefCardFor(_brief),
        if (unsupportedGroup == null && reply.advice != null)
          _adviceCardFor(reply.advice!),
        if (unsupportedGroup == null &&
            reply.reachabilityVerdict != null &&
            reply.reachabilityVerdict!.hopNodes.length >= 2)
          ChatAction(
            kind: 'trace_path',
            summary:
                'Visualize packet path (${reply.reachabilityVerdict!.from} -> '
                '${reply.reachabilityVerdict!.to}, '
                '${reply.reachabilityVerdict!.hopNodes.length} hops)',
            payload: {
              'from': reply.reachabilityVerdict!.from,
              'to': reply.reachabilityVerdict!.to,
              'target': reply.reachabilityVerdict!.target,
              'hops': reply.reachabilityVerdict!.hopNodes,
            },
          ),
      ],
    );
    final baseAnswerText = unsupportedGroup == null
        ? (imageBlock.isEmpty
              ? (reply.text.trim().isEmpty ? imageNote : reply.text)
              : '$imageBlock\n\n${reply.text.trim().isEmpty ? imageNote : reply.text}')
        : PacketTracerModelCompatibility.question(unsupportedGroup);
    final rememberedSummary = [
      for (final id in DesignBrief.slotIds)
        if (_brief.fact(id) case final fact?
            when fact.origin == BriefSource.remembered)
          '${DesignBriefService.labelFor(id)}: ${fact.display} '
              '(${fact.source})',
    ];
    final answerText = ResponsePresentation.apply(
      rememberedSummary.isEmpty
          ? baseAnswerText
          : '$baseAnswerText\n\nUsing your saved preferences: '
                '${rememberedSummary.join('; ')}.',
      _recordedOutcome?.interpretation.responsePreferences ??
          ResponsePreferenceReader.read(text),
      hasIssue:
          unsupportedGroup != null ||
          clarifying.isNotEmpty ||
          (_recordedOutcome?.clarifications.isNotEmpty ?? false),
    );
    if (!mounted) return;
    _setState(() {
      _messages = [..._messages, turn];
      _status = '';
      _quickReplies = unsupportedGroup == null
          ? _withLookupChip(
              reply.quickReplies
                  .where(
                    (suggestion) =>
                        !helpOnly || !BuildRequestReader.matches(suggestion),
                  )
                  .toList(),
              reply: reply,
              question: text,
            )
          : PacketTracerModelCompatibility.compatibleModels(unsupportedGroup)
                .map(
                  (model) =>
                      'Use $model for all ${unsupportedGroup!.count} ${unsupportedGroup.type}s',
                )
                .toList();
      // A plan that contradicts itself asks above the box; a plan that does
      // not clears the question.
      _planPrompt = _nextPlanPrompt(plan);
    });
    _jumpToEnd();

    // The offline answer is computed, not streamed - but it should still
    // arrive like an answer rather than appear whole. Progressively revealed,
    // the whole thing lands in well under a second.
    final answer = ChatMessage(
      role: 'model',
      text: answerText,
      createdAt: turn.createdAt,
      actions: turn.actions,
    );
    if (!mounted || !_generation.isCurrent(turnToken)) return;
    // THE RECORD MUST NOT WAIT ON THE ANIMATION. The structured state is
    // written the moment the answer exists: the reveal is a courtesy, and a
    // conversation reopened - or an app killed - halfway through it must come
    // back to the plan on the screen, not to the turn's first parse. The
    // store writes that follow (the log, the teaching) still land when the
    // answer is whole.
    _state.observe(answer);
    final answerStateJson = _state.encode();
    final earlyStore = _memory;
    Object? answerStateSaveError;
    if (earlyStore != null && earlyStore.ready) {
      try {
        await earlyStore.setSessionState(conversationId, answerStateJson);
      } catch (saveError) {
        answerStateSaveError = saveError;
      }
    }
    if (answerStateSaveError == null) {
      _publishActiveContext(conversationId: conversationId);
    }
    if (!mounted || !_generation.isCurrent(turnToken)) return;
    _revealAnswer(
      turn,
      answerText,
      // OFFLINE TURNS ARE REMEMBERED TOO, once the answer is whole. They used
      // to be appended to the screen and nowhere else, so reopening a keyless
      // conversation showed the user's questions with none of the answers -
      // the app looked like it had lost half the chat.
      onDone: () async {
        final mem = _memory;
        if (mem == null || !mem.ready) return;
        Object? transcriptSaveError;
        try {
          await mem.logChat(answer, conversation: conversationId);
        } catch (saveError) {
          transcriptSaveError = saveError;
        }
        // THE UNANSWERED-QUESTIONS LOOP: a question the offline material
        // could not answer is the corpus's backlog, recorded locally
        // only. Ranked by how often it was asked, it is exactly which
        // topics to teach [OfflineKnowledge] next - real misses, not
        // guesses. Every miss counts: the reply that asked what was meant
        // (missing), and the plan prompt given to a message that was really
        // a question (a "why" that lost its thread).
        final askedAndMissed =
            reply.intent == 'missing' ||
            (reply.intent == 'vague' &&
                RegExp(
                  r'\b(?:what|why|how|when|where|which|who)\b|\?',
                ).hasMatch(text));
        if (askedAndMissed) {
          try {
            await mem.recordOpenQuestion(text);
          } catch (_) {}
        }
        // Same preference auto-teach as the model path: "always use a
        // 4331" typed while offline is a rule too.
        try {
          await _autoTeachPreference(text);
        } catch (_) {}
        // And the environment profile learns the same way offline.
        try {
          await _updateEnvironmentProfile(text);
        } catch (_) {}
        if (_conversation == conversationId) {
          try {
            await _autoTitleFirstTurn(mem);
          } catch (_) {}
        }
        if (transcriptSaveError != null || answerStateSaveError != null) {
          final notice =
              transcriptSaveError != null && answerStateSaveError != null
              ? 'The answer is visible, but it and the final conversation state could not be saved.'
              : transcriptSaveError != null
              ? 'The answer is visible, but it could not be saved in the transcript. It may be missing when you reopen this chat.'
              : 'The answer is visible, but its final conversation state could not be saved.';
          _reportConversationPersistenceIssue(
            conversationId: conversationId,
            generationToken: turnToken,
            turnCreatedAt: answer.createdAt,
            message: notice,
          );
        }
        await _refreshConversations();
      },
    );
  }

  /// What every exploring answer says when its own branch did not already say
  /// it: the guarantee this gate exists to keep, in the user's words.
  static const String _exploringTail =
      '\n\nNothing in your lab changed - that was a what-if, not a change. '
      'Ask for it as a change ("make it 40 PCs", "use OSPF instead") and I '
      'will do it.';

  /// Answer an EXPLORING turn: "could we do it with 40 PCs?", "what if we
  /// used OSPF instead?", "would a DMZ be better here?".
  ///
  /// The standing plan is passed as CONTEXT - the question is about the lab
  /// that exists - and this method writes none of it back: no
  /// [NetworkIntent.followUp], no [DesignBrief] update, no build card, no
  /// remembered clarification. The reply still lands in the transcript like
  /// any other answer, because a conversation the app does not write down is
  /// a conversation it cannot continue after a reopen.
  Future<void> _answerTentative(
    String text,
    String normalized, {
    bool privateMode = false,
  }) async {
    final mem = _memory;
    LearnedAnswer? learned;
    ConceptRetrieval? concept;
    if (mem != null && mem.ready) {
      try {
        learned = await mem.bestLearnedAnswer(text);
        if (learned == null || learned.answer.trim().isEmpty) {
          concept = await mem.retrieveConcepts(text);
        }
      } catch (_) {}
    }
    final reply = OfflineAssistantService.reply(
      rawText: text,
      normalized: normalized,
      target: _target,
      plan: _lastIntent,
      previousPlan: _previousIntent,
      history: _messages.where((m) => !m.isError).toList(),
      privateMode: privateMode,
      styleTone: _styleTone,
      styleLength: _styleLength,
      knownArtifacts: [
        for (final f in _state.knownArtifacts) (name: f.name, note: f.note),
      ],
      activeFlow: _state.flowState.isNotEmpty ? _state.flowState : null,
      learnedAnswer: learned,
      conceptKnowledge: concept,
      diagnosisCase: DiagnosisCase.decode(_state.diagnosisCaseJson),
      environmentProfile: await _loadEnvironmentProfile(),
      // The questions wait: a what-if is not an answer to one, and asking
      // again in the middle of somebody wondering out loud is how a
      // conversation turns into a form.
      clarifyingQuestions: const [],
    );
    // EVERY exploring answer carries the guarantee unless it already says
    // it. Advice used to be exempt on the assumption that its closing line
    // said "nothing changed" - but an advice answer with no plan to offer
    // has no closing line at all, so a what-if about scale could leave the
    // user unsure whether the lab had moved. Only a decline (which speaks
    // for itself) and an answer already saying it may skip the line.
    final alreadySaysIt = RegExp(
      r'nothing (?:in your lab |in the plan )?changed',
      caseSensitive: false,
    ).hasMatch(reply.text);
    final body = reply.intent == 'offtopic' || alreadySaysIt
        ? reply.text
        : '${reply.text}$_exploringTail';
    if (!mounted) return;
    final turn = ChatMessage(
      role: 'model',
      text: '',
      createdAt: DateTime.now().toIso8601String(),
      source: _aiStatus.source,
      actions: const [],
    );
    _setState(() {
      _messages = [..._messages, turn];
      _status = '';
      _quickReplies = _withLookupChip(
        reply.quickReplies,
        reply: reply,
        question: text,
      );
    });
    _jumpToEnd();
    final answer = ChatMessage(
      role: 'model',
      text: body,
      createdAt: turn.createdAt,
      actions: const [],
    );
    _state.observe(answer);
    // Reveal FIRST, persist after: a stored write can take a moment, and a
    // blank turn sitting under the question while it finishes is the app
    // looking stuck. The answer is already computed; let it start typing.
    _revealAnswer(
      turn,
      body,
      onDone: () async {
        final store = _memory;
        if (store == null || !store.ready) return;
        try {
          await store.logChat(answer, conversation: _conversation);
          await store.setSessionState(_conversation, _state.encode());
          await _autoTitleFirstTurn(store);
        } catch (_) {}
        await _refreshConversations();
      },
    );
    final store = _memory;
    if (store != null && store.ready) {
      try {
        await store.setSessionState(_conversation, _state.encode());
      } catch (_) {}
    }
  }

  void _reportConversationPersistenceIssue({
    required String conversationId,
    required String message,
    int? generationToken,
    String? turnCreatedAt,
  }) {
    if (!mounted || _conversation != conversationId) return;
    if (generationToken != null && !_generation.isCurrent(generationToken)) {
      return;
    }
    if (turnCreatedAt != null &&
        (_messages.isEmpty || _messages.last.createdAt != turnCreatedAt)) {
      return;
    }
    _setState(() => _status = message);
  }

  /// Reveal a computed answer at a reading pace.
  ///
  /// One `Timer` at a time, held in [_reveal]. A reveal that is still running
  /// when the next turn arrives (or when the screen goes away) is *finished*
  /// rather than dropped: the answer is already written, and dropping it would
  /// lose the turn from the store.
  void _revealAnswer(
    ChatMessage template,
    String full, {
    VoidCallback? onDone,
  }) {
    _revealFinish?.call();
    if (full.isEmpty) {
      onDone?.call();
      return;
    }
    // The turn was appended by the caller, so it is the last one. Holding the
    // index keeps a later turn - another message in the same second - safe.
    final index = _messages.length - 1;
    var end = 0;
    var done = false;
    // Coalesce ticks into batches: the reveal still advances by
    // [kRevealChunk] per [kRevealTick] (same reading pace, final text
    // unchanged), but the whole-screen setState in [write] runs every
    // other tick instead of on every 30 ms tick. Batched by TICKS, not
    // wall-clock: a skipped write schedules no frame, and a clock-based
    // skip could starve `pumpAndSettle` (it stops when no frame is
    // scheduled, leaving the reveal half-typed) - tick counting cannot.
    var stepsSinceWrite = 0;
    const revealBatchSteps = 2;

    void write(String piece) {
      if (!mounted || index < 0 || index >= _messages.length) return;
      _setState(() {
        final next = [..._messages];
        next[index] = ChatMessage(
          role: template.role,
          text: piece,
          createdAt: template.createdAt,
          actions: template.actions,
          // The source line survives the reveal: it is part of the turn,
          // not part of the text being typed out.
          source: template.source,
        );
        _messages = next;
      });
      _noteNewMessage();
    }

    void settle({required bool onScreen}) {
      if (done) return;
      done = true;
      _reveal?.cancel();
      _reveal = null;
      _revealFinish = null;
      _revealPersist = null;
      if (onScreen) {
        write(full);
        _autoSpeak(full);
      }
      onDone?.call();
    }

    void complete() => settle(onScreen: true);

    void step() {
      if (done) return;
      end = end + kRevealChunk >= full.length
          ? full.length
          : end + kRevealChunk;
      // Always flush the final piece whole; intermediate pieces inside
      // the batch window are skipped on screen (the next batch writes
      // the longer prefix, and settle() writes [full] regardless).
      stepsSinceWrite++;
      if (end >= full.length || stepsSinceWrite >= revealBatchSteps) {
        stepsSinceWrite = 0;
        write(full.substring(0, end));
      }
      if (end < full.length) {
        _reveal = Timer(kRevealTick, step);
      } else {
        complete();
      }
    }

    _revealFinish = complete;
    _revealPersist = () => settle(onScreen: false);
    step();
  }

  // --- voice -------------------------------------------------------------

  bool get _voiceArabic =>
      Localizations.maybeLocaleOf(context)?.languageCode == 'ar';

  /// Read a new answer aloud when the user turned that setting on.
  void _autoSpeak(String text) {
    if (!(_settings?.readRepliesAloud ?? false)) return;
    if (text.trim().isEmpty) return;
    unawaited(_speakMessage(text));
  }

  /// Speak one answer, or stop it when the same answer is tapped again.
  Future<void> _speakMessage(String text) async {
    if (_speakingKey == text) {
      await SpeechService.instance.stopSpeaking();
      if (mounted) _setState(() => _speakingKey = '');
      return;
    }
    if (!mounted) return;
    _setState(() => _speakingKey = text);
    final arabic = _voiceArabic || BidiText.isRtl(text);
    await SpeechService.instance.speak(text, arabic: arabic);
    if (mounted && _speakingKey == text) {
      _setState(() => _speakingKey = '');
    }
  }

  /// Start or stop voice input. Words go into the message box so the user can
  /// edit them before sending.
  Future<void> _chooseVoiceLanguage() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const LocalizedLabel(
          'Dictation language / لغة الإملاء',
          'لغة الإملاء',
        ),
        children: [
          for (final option in const {
            'auto': 'App language / لغة التطبيق',
            'en': 'English',
            'ar': 'العربية (السورية إذا توفرت)',
          }.entries)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, option.key),
              child: Text(option.value),
            ),
        ],
      ),
    );
    if (mounted && choice != null) {
      _setState(
        () => _voiceArabicOverride = choice == 'auto' ? null : choice == 'ar',
      );
    }
  }

  Future<void> _toggleVoiceInput() async {
    if (_listening) {
      await SpeechService.instance.stopListening();
      if (mounted) _setState(() => _listening = false);
      return;
    }
    final before = _input.text;
    var lastDraft = before;
    final conversation = _conversation;
    final token = ++_voiceSession;
    final selection = _input.selection;
    bool current() =>
        mounted && _conversation == conversation && token == _voiceSession;
    final started = await SpeechService.instance.startListening(
      arabic: _voiceArabicOverride ?? (_voiceArabic || BidiText.isRtl(before)),
      onResult: (text, isFinal) {
        if (!current() || _input.text != lastDraft) return;
        final words = isFinal ? SpeechService.networkDictation(text) : text;
        final start = selection.isValid ? selection.start : before.length;
        final end = selection.isValid ? selection.end : before.length;
        final left = before.substring(0, start);
        final right = before.substring(end);
        final lead = left.isEmpty || left.trimRight() != left ? '' : ' ';
        final tail = right.isEmpty || right.trimLeft() != right ? '' : ' ';
        final next = '$left$lead$words$tail$right';
        lastDraft = next;
        _input.value = TextEditingValue(
          text: next,
          selection: TextSelection.collapsed(
            offset: left.length + lead.length + words.length,
          ),
        );
        if (isFinal && _listening) {
          _setState(() => _listening = false);
        }
      },
      onError: (message) {
        if (!current()) return;
        _setState(() {
          _listening = false;
          _status = message;
        });
      },
    );
    if (!current()) return;
    if (!started) {
      final message = SpeechService.instance.lastError;
      _setState(() {
        _listening = false;
        _status = message.isNotEmpty
            ? message
            : 'Voice input is not available on this device.';
      });
      return;
    }
    _setState(() => _listening = SpeechService.instance.listening.value);
  }

  // --- attachments -------------------------------------------------------

  Future<void> _pickImageFiles() async {
    try {
      final picked = await FileDialogs.instance.pickFiles(type: FileType.image);
      for (final file in picked) {
        List<int>? bytes;
        try {
          bytes = await file.readBytes();
        } on Object {
          bytes = file.path == null
              ? null
              : await File(file.path!).readAsBytes();
        }
        if (bytes == null) continue;
        final result = await _chat!.persistImage(
          bytes: bytes,
          name: file.name,
          mimeType: _mimeFor(file.name),
        );
        if (!mounted) return;
        if (!result.ok) {
          _setState(() => _status = result.error);
          continue;
        }
        _setState(() => _pending = [..._pending, result.image!]);
      }
    } catch (e) {
      // A person reads this, not a log: say what failed and what to do about
      // it, in the idiom of [SettingsService.engineBaseError]. The raw detail
      // rides along in brackets, the way the rest of the app keeps it.
      if (mounted) {
        _setState(
          () => _status =
              'That file could not be attached. Check it is an image this '
              'device can open (PNG, JPG or WebP), then pick it again '
              '($e).',
        );
      }
    }
  }

  /// Attach a screenshot the run already saved. This is the useful one: the
  /// engine wrote the exact frame it was looking at when it got stuck.
  Future<void> _attachScreenshot() async {
    List<Map<String, dynamic>> shots;
    try {
      shots = await _engine().shots();
    } catch (e) {
      if (mounted) {
        _setState(() => _status = AutopilotService.startHint);
      }
      return;
    }
    if (!mounted) return;
    if (shots.isEmpty) {
      _setState(
        () => _status =
            'No evidence screenshots yet - run a build first, or attach an '
            'image file of your own.',
      );
      return;
    }
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => ListView.builder(
        itemCount: shots.length,
        itemBuilder: (context, index) {
          final shot = shots[index];
          final bytes = (shot['bytes'] as num?)?.toInt() ?? 0;
          return ListTile(
            dense: true,
            leading: const Icon(Icons.image_outlined),
            title: Text(shot['name']?.toString() ?? ''),
            subtitle: Text(
              '${shot['modified'] ?? ''}  ·  ${(bytes / 1024).round()} KB',
            ),
            onTap: () => Navigator.pop(context, shot['name']?.toString()),
          );
        },
      ),
    );
    if (choice == null || choice.isEmpty) return;
    _setState(() => _status = 'Loading $choice...');
    final shot = await _engine().shot(choice);
    final encoded = (shot['data'] ?? '').toString();
    if (encoded.isEmpty) {
      if (mounted) {
        _setState(
          () => _status =
              'That screenshot could not be read. Run the capture again, '
              'or attach an image file of your own ($choice).',
        );
      }
      return;
    }
    final result = await _chat!.persistImage(
      bytes: base64Decode(encoded),
      name: choice,
      mimeType: 'image/png',
    );
    if (!mounted) return;
    _setState(() {
      if (result.ok) {
        _pending = [..._pending, result.image!];
        _status = '';
      } else {
        _status = result.error;
      }
    });
  }

  Future<void> _pasteText() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = (data?.text ?? '').trim();
      if (text.isEmpty) {
        if (mounted) {
          _setState(
            () => _status =
                'The clipboard has no text. (Image paste needs a clipboard '
                'plugin this app does not ship; save the screenshot and use '
                'the image button instead.)',
          );
        }
        return;
      }
      if (!mounted) return;
      _setState(() {
        _input.text = _input.text.isEmpty ? text : '${_input.text}\n$text';
        _status = '';
      });
    } catch (e) {
      if (mounted) {
        _setState(
          () => _status =
              'The clipboard could not be read. Copy the text again, or '
              'type it into the box by hand ($e).',
        );
      }
    }
  }

  String _mimeFor(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    return 'image/png';
  }
}
