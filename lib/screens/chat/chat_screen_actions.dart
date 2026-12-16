part of '../chat_screen.dart';

extension _ChatScreenActions on _ChatScreenState {
  // --- approving an action ----------------------------------------------

  Future<void> _runAction(int messageIndex, int actionIndex) async {
    if (!mounted || _busy) return;
    final message = _messages[messageIndex];
    final action = message.actions[actionIndex];
    final mem = _memory;
    _setState(() => _busy = true);
    String outcome;
    try {
      switch (action.kind) {
        case 'save_rule':
          final rule = (action.payload['rule'] ?? '').toString().trim();
          if (mem == null || !mem.ready) {
            outcome = 'Memory is not ready, so nothing was saved.';
            break;
          }
          if (rule.isEmpty) {
            outcome = 'That rule was empty.';
            break;
          }
          final targets = (action.payload['targets'] ?? 'all')
              .toString()
              .trim();
          await mem.addRule(rule, targets: targets.isEmpty ? 'all' : targets);
          outcome = 'Rule saved - the planner will use it from now on.';
          break;
        case 'save_preference':
          final key = (action.payload['key'] ?? '').toString().trim();
          if (mem == null || !mem.ready) {
            outcome = 'Memory is not ready, so nothing was saved.';
            break;
          }
          if (key.isEmpty) {
            outcome = 'That preference had no name.';
            break;
          }
          await mem.setPref(key, (action.payload['value'] ?? '').toString());
          outcome = 'Preference saved.';
          break;
        case 'paste_cli':
        case 'config_pcs':
          outcome = await _startSidecarFix(action);
          // A change that was accepted is recorded as a structured
          // transaction BEFORE anything else can happen, so "undo that" later
          // has an exact answer instead of a guess.
          if (!outcome.toLowerCase().startsWith('failed') &&
              !outcome.toLowerCase().startsWith('nothing')) {
            await _recordChanges(action);
          }
          break;
        case 'run_control':
          outcome = await _runControl(action);
          break;
        case 'pkt_fix':
          outcome = await _applyPktFix(action);
          break;
        case 'pkt_undo':
          outcome = await _undoPktFix(action);
          break;
        case 'pkt_scan':
          final scanPath = '${action.payload['path'] ?? ''}';
          if (scanPath.isEmpty) {
            outcome = 'That card has no file path.';
            break;
          }
          await _scanPkt(scanPath, '${action.payload['name'] ?? scanPath}');
          outcome = 'Re-analyzed.';
          break;
        case 'pkt_import_plan':
          outcome = await _importScannedPlan(action);
          break;
        case 'pkt_open':
          final openPath = '${action.payload['path'] ?? ''}';
          if (openPath.isEmpty) {
            outcome = 'That card has no file path.';
            break;
          }
          // Smart route: Packet Tracer when the machine has it, the
          // built-in viewer when it does not - so the card works honestly
          // on machines the label could not know about when it was written.
          final openResult = await _openPktArtifact(
            openPath,
            buildWarnings: [
              for (final warning
                  in (action.payload['warnings'] as List? ?? const []))
                warning.toString(),
            ],
          );
          outcome = openResult.message;
          break;
        case 'pkt_export':
          outcome = await _exportBuiltPkt(action);
          break;
        case 'layout_preview':
          final opened = await _previewLayout(
            '${action.payload['style'] ?? ''}',
          );
          outcome = opened ? '' : 'There is no plan to preview yet.';
          break;
        case 'trace_path':
          final tracePlan = _lastIntent;
          if (tracePlan == null || tracePlan.nodes.isEmpty) {
            outcome = 'There is no topology plan open to trace.';
            break;
          }
          final traceFrom = '${action.payload['from'] ?? ''}'.trim();
          final traceTo = '${action.payload['to'] ?? ''}'.trim();
          final traceTarget = '${action.payload['target'] ?? ''}'.trim();
          final verdict = TopologyReasoner.explain(
            plan: tracePlan,
            from: traceFrom,
            to: traceTo,
            target: traceTarget,
          );
          if (!mounted) {
            outcome = '';
            break;
          }
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => TopologyPreviewScreen(
                intent: tracePlan,
                initialTrace: verdict,
                chatProjectKey: _conversation,
              ),
            ),
          );
          outcome = '';
          break;
        case 'build_guide':
          outcome = await _showBuildGuide(action);
          break;
        case 'pkt_generate':
          await _buildPktFromPlan(action);
          outcome = '';
          break;
        case 'pkt_edit':
          final target = '${action.payload['path'] ?? _artifactPath}';
          if (target.trim().isEmpty) {
            outcome = 'That card has no file to edit.';
            break;
          }
          if (_artifactPath.trim().isNotEmpty &&
              !_samePath(target, _artifactPath)) {
            outcome =
                'That file is not the one this conversation produced, so I am '
                'not overwriting it.';
            break;
          }
          await _editPktInPlace(target);
          outcome = '';
          break;
        case 'ledger':
          outcome = await _showLedger();
          break;
        case 'open_project':
          final project = (action.payload['project'] ?? '').toString().trim();
          if (project.isEmpty) {
            outcome = 'No project name in that action.';
            break;
          }
          widget.onOpenProject?.call(project);
          outcome = 'Opened $project for review.';
          break;
        case 'check_plan':
          // Read-only: the same validator a build runs, on the plan this
          // conversation holds. Nothing is changed here.
          final checkedPlan = _lastIntent;
          if (checkedPlan == null || checkedPlan.nodes.isEmpty) {
            outcome = 'No plan is on the table yet.';
            break;
          }
          final findings = ValidatorService.validate(
            checkedPlan,
            target: _target,
          );
          if (!mounted) {
            outcome = '';
            break;
          }
          final errorCount = findings
              .where((i) => i.severity == 'error')
              .length;
          final warningCount = findings
              .where((i) => i.severity == 'warning')
              .length;
          final noteCount = findings.length - errorCount - warningCount;
          await showDialog<void>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: Text(
                findings.isEmpty
                    ? 'The plan is clean'
                    : HumanLanguage.findingsSummary(
                        errorCount,
                        warningCount,
                        noteCount,
                      ),
              ),
              content: SingleChildScrollView(
                child: SelectableText(
                  findings.isEmpty
                      ? 'The validator found nothing to fix in '
                            '"${checkedPlan.projectName}".'
                      : findings
                            .map(
                              (i) =>
                                  HumanLanguage.finding(i.severity, i.message),
                            )
                            .join('\n'),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Done'),
                ),
              ],
            ),
          );
          outcome = findings.isEmpty
              ? 'Checked the plan: clean, nothing to fix.'
              : 'Checked the plan: ${HumanLanguage.count(findings.length, 'finding')} shown.';
          break;
        default:
          outcome = 'Unsupported action: ${action.kind}';
      }
    } catch (e) {
      outcome = 'Failed: ${e.toString().replaceFirst('Exception: ', '')}';
    }

    if (!mounted) return;
    // A failed action is NOT done. Marking it executed left a green "Done" on a
    // card whose work never happened, and removed the only way to try again.
    final failed =
        outcome.isEmpty ||
        outcome.toLowerCase().startsWith('failed') ||
        outcome.toLowerCase().startsWith('unsupported') ||
        outcome.toLowerCase().contains('not ready') ||
        outcome.toLowerCase().startsWith('nothing');
    _setState(() {
      _busy = false;
      _status = outcome;
      if (failed) return;
      final executed = [...message.executed, actionIndex.toString()];
      final updated = message.copyWith(executed: executed);
      _messages = [..._messages];
      _messages[messageIndex] = updated;
    });
    if (!failed && mem != null && mem.ready && message.id != null) {
      try {
        await mem.updateChat(message.id!, _messages[messageIndex]);
      } catch (_) {}
    }
  }

  /// CLI / desktop corrections go through the same verified path as any other
  /// fix run: `mode: fixes` re-verifies on screen and reports honestly.
  Future<String> _startSidecarFix(ChatAction action) async {
    final svc = _engine();
    if (!await svc.healthy) return AutopilotService.startHint;
    final steps = <Map<String, dynamic>>[];
    if (action.kind == 'paste_cli') {
      final raw = (action.payload['configs'] as Map?) ?? const {};
      final configs = <String, String>{};
      raw.forEach((key, value) {
        final device = key.toString().trim();
        final body = value.toString().trim();
        if (device.isNotEmpty && body.isNotEmpty) configs[device] = body;
      });
      if (configs.isEmpty) return 'Nothing to type - the action had no CLI.';
      steps.add({
        'action': 'paste_cli',
        'configs': configs,
        'typing_delay_ms': 25,
      });
    } else {
      final raw = (action.payload['pcs'] as Map?) ?? const {};
      final pcs = <String, Map<String, String>>{};
      raw.forEach((key, value) {
        if (value is! Map) return;
        final device = key.toString().trim();
        final ip = (value['ip'] ?? '').toString().trim();
        if (device.isEmpty || ip.isEmpty) return;
        pcs[device] = {
          'ip': ip,
          'mask': (value['mask'] ?? '255.255.255.0').toString().trim(),
          'gw': (value['gw'] ?? '').toString().trim(),
        };
      });
      if (pcs.isEmpty) return 'Nothing to set - the action had no valid IPs.';
      steps.add({'action': 'config_pcs', 'pcs': pcs});
    }
    await svc.start({
      'project': _project.text.trim(),
      'steps': steps,
      'mode': 'fixes',
    });
    return 'Started a fix run. It verifies on screen and reports what it '
        'could not prove - watch the Detail tab, and use PAUSE/STOP here.';
  }

  /// Write what this action changed into the change log: one row per field,
  /// with the old value read out of the plan the app itself compiled.
  ///
  /// The old value is the important half. It comes from the plan's addressing
  /// (real data), not from the model's prose, which is what makes a later
  /// "undo that" a lookup rather than a recollection.
  Future<void> _recordChanges(ChatAction action) async {
    final mem = _memory;
    if (mem == null || !mem.ready) return;
    final wanted = <_PendingChange>[];

    if (action.kind == 'paste_cli') {
      final configs = (action.payload['configs'] as Map?) ?? const {};
      configs.forEach((key, value) {
        final device = key.toString().trim();
        var iface = '';
        for (final rawLine in value.toString().split('\n')) {
          final line = rawLine.trim();
          final ifMatch = RegExp(
            r'^interface\s+(\S+)',
            caseSensitive: false,
          ).firstMatch(line);
          if (ifMatch != null) {
            iface = ifMatch.group(1)!;
            continue;
          }
          final ipMatch = RegExp(
            r'^ip address\s+(\S+)\s+(\S+)',
            caseSensitive: false,
          ).firstMatch(line);
          if (ipMatch != null) {
            wanted.add(
              _PendingChange(
                device: device,
                interface: iface,
                field: 'ipAddress',
                newValue: '${ipMatch.group(1)}/${_prefixOf(ipMatch.group(2)!)}',
              ),
            );
            continue;
          }
          final gwMatch = RegExp(
            r'^ip default-gateway\s+(\S+)',
            caseSensitive: false,
          ).firstMatch(line);
          if (gwMatch != null) {
            wanted.add(
              _PendingChange(
                device: device,
                interface: iface,
                field: 'defaultGateway',
                newValue: gwMatch.group(1)!,
              ),
            );
          }
        }
      });
    } else {
      final pcs = (action.payload['pcs'] as Map?) ?? const {};
      pcs.forEach((key, value) {
        if (value is! Map) return;
        final device = key.toString().trim();
        final ip = (value['ip'] ?? '').toString().trim();
        final mask = (value['mask'] ?? '').toString().trim();
        if (ip.isNotEmpty) {
          wanted.add(
            _PendingChange(
              device: device,
              interface: 'f0',
              field: 'ipAddress',
              newValue: mask.isEmpty ? ip : '$ip/${_prefixOf(mask)}',
            ),
          );
        }
        final gw = (value['gw'] ?? '').toString().trim();
        if (gw.isNotEmpty) {
          wanted.add(
            _PendingChange(
              device: device,
              interface: 'f0',
              field: 'defaultGateway',
              newValue: gw,
            ),
          );
        }
      });
    }

    var wrote = 0;
    for (final change in wanted) {
      try {
        await mem.logChange(
          conversation: _conversation,
          device: change.device,
          interface: change.interface,
          field: change.field,
          oldValue: _oldValueFor(change),
          newValue: change.newValue,
          source: 'chat:${action.kind}',
        );
        wrote++;
      } catch (_) {}
    }
    if (wrote > 0) _state.withChanges(await _changesFor());
  }

  /// The value in the plan the app compiled, or '' when it never knew one.
  String _oldValueFor(_PendingChange change) {
    final intent = _lastIntent;
    if (intent == null) return '';
    for (final addr in intent.addressing) {
      if (addr.node.toLowerCase() != change.device.toLowerCase()) continue;
      if (change.interface.isNotEmpty &&
          addr.iface.toLowerCase() != change.interface.toLowerCase()) {
        continue;
      }
      if (change.field == 'ipAddress') return addr.ipCidr;
      if (change.field == 'defaultGateway') {
        final octets = addr.ipCidr.split('/').first.split('.');
        if (octets.length == 4) {
          return '${octets[0]}.${octets[1]}.${octets[2]}.1';
        }
      }
    }
    return '';
  }

  Future<List<Map<String, dynamic>>> _changesFor() async {
    final mem = _memory;
    if (mem == null || !mem.ready) return const [];
    try {
      return await mem.recentChanges(conversation: _conversation, limit: 30);
    } catch (_) {
      return const [];
    }
  }

  /// "Undo that" / "undo the change to Router1" - answered from the change
  /// log, never from the model.
  ///
  /// This is the deterministic half of undo: the app looks up the exact
  /// transaction (device, interface, field, old value) and offers the reverse
  /// as a normal approvable action. The model is not asked which value it
  /// typed earlier, because it cannot know.
  Future<bool> _handlePktAnalysisFollowup(String text) async {
    if (_pending.isNotEmpty) return false;
    final analysis = PktAnalysisChat.decode(_state.captureAnalysisJson);
    if (analysis == null) return false;
    final labReview = '${analysis['labReview'] ?? ''}';
    if (labReview.isNotEmpty &&
        RegExp(
          r'^(?:what should i fix(?: in this file)?|how (?:do|can) i (?:fix|repair) (?:it|this|this file)|what do i do to fix it|ما الذي يجب إصلاحه في هذا الملف|كيف أصلح(?: هذا الملف)?)\s*[?؟.!]*$',
          caseSensitive: false,
        ).hasMatch(text.trim())) {
      final conversation = _conversation;
      final user = await _commitUserTurn(_makeUserTurn(text, const []));
      if (!mounted || conversation != _conversation) return true;
      _state.observe(user);
      final hash = '${analysis['artifactHash'] ?? ''}';
      await _appendOfflineAnswer(
        '**${analysis['name']}** · `${hash.length > 12 ? hash.substring(0, 12) : hash}`\n\n'
        '$labReview\n\n'
        'Verify traffic in Packet Tracer after making the change.',
      );
      return true;
    }
    // "USE THIS FILE AS MY LAB" - adopt the scanned capture as the standing
    // plan. Read before the Q&A engine: the phrase is about the file's
    // ROLE, not a question about its contents.
    if (PktImportRequest.matches(text)) {
      final user = ChatMessage(
        role: 'user',
        text: text,
        createdAt: DateTime.now().toIso8601String(),
      );
      if (!mounted) return true;
      _setState(() {
        _messages = [..._messages, user];
        _busy = true;
        _status = 'Importing ${analysis['name'] ?? 'the file'}...';
      });
      _jumpToEnd();
      String outcome;
      try {
        outcome = await _importScannedPlan(
          ChatAction(
            kind: 'pkt_import_plan',
            payload: {
              'path': '${analysis['path'] ?? _capturePath}',
              'name': '${analysis['name'] ?? ''}',
            },
          ),
        );
      } catch (e) {
        outcome =
            'Could not import that file: '
            '${e.toString().replaceFirst('Exception: ', '')}';
      }
      if (!mounted) return true;
      final turn = ChatMessage(
        role: 'model',
        text: outcome,
        createdAt: DateTime.now().toIso8601String(),
        source: AiStatus.plannerSource,
      );
      _setState(() {
        _messages = [..._messages, turn];
        _busy = false;
        _status = '';
      });
      _state.observe(turn);
      _jumpToEnd();
      final mem = _memory;
      if (mem != null && mem.ready) {
        try {
          await mem.logChat(turn, conversation: _conversation);
          await mem.setSessionState(_conversation, _state.encode());
        } catch (_) {}
      }
      return true;
    }
    final standingPlan = _lastIntent;
    final planIssueLines = standingPlan == null || standingPlan.nodes.isEmpty
        ? const <String>[]
        : [
            for (final issue in ValidatorService.validate(
              standingPlan,
              target: _target,
            ))
              if (issue.severity == 'error' || issue.severity == 'warning')
                '${issue.severity}: ${issue.message}',
          ];
    final phrasingHit = PhrasingMemoryService.rewriteForCaptureOrQa(text);
    final phrasedText = phrasingHit?.rewrite ?? text;
    final resolution = PktFollowupResolver.resolve(
      phrasedText,
      analysis,
      lastDevice: _state.lastCaptureDevice,
      lastEditPrompt: _state.lastCaptureEditPrompt,
    );
    var effectiveText = resolution.resolvedPrompt;
    final previousAnalysis = PktAnalysisChat.decode(
      _state.previousCaptureAnalysisJson,
    );
    final captureTurns = _messages.reversed.takeWhile(
      (message) =>
          !message.images.any(
            (file) => file.name.toLowerCase().endsWith('.pkt'),
          ) &&
          !message.actions.any(
            (action) =>
                action.kind == 'pkt_import_plan' || action.kind == 'pkt_undo',
          ) &&
          !message.text.startsWith('**Undone.** Active capture restored'),
    );
    var reply = PktAnalysisChat.answer(
      effectiveText,
      analysis,
      planIssueLines: planIssueLines,
      previousAnalysis: previousAnalysis,
      recentUserTurns: captureTurns.where((m) => m.isUser).map((m) => m.text),
      answeringPingQuestion:
          captureTurns
              .where((m) => !m.isUser && !m.isError)
              .firstOrNull
              ?.text
              .contains(EnglishNetworkingHelp.pingQuestion) ==
          true,
    );
    if (reply == null &&
        _settings != null &&
        _settings!.canUseProviderUrl(
          _settings!.openAiBaseUrl,
          isOpenAiCompat: _settings!.usesOpenAi,
        )) {
      final hasKey =
          _chat != null ||
          _geminiKey.trim().isNotEmpty ||
          _openAiKey.trim().isNotEmpty ||
          (_settings!.usesOpenAi &&
              LocalModelProber.isLocal(_settings!.openAiBaseUrl));
      if (hasKey) {
        final translated = await AiIntentTranslator.translateAndValidate(
          question: effectiveText,
          analysis: analysis,
          planIssueLines: planIssueLines,
          previousAnalysis: previousAnalysis,
          callModel:
              ({
                required String systemPrompt,
                required String userPrompt,
              }) async {
                final svc =
                    _chat ??
                    (_settings == null ? null : _buildChat(_settings!));
                if (svc == null) return null;
                return svc.completeJsonText(
                  systemPrompt: systemPrompt,
                  userPrompt: userPrompt,
                  schema: AiIntentTranslator.responseSchema,
                );
              },
        );
        if (translated != null) {
          reply = translated.reply;
          effectiveText = translated.canonicalPrompt;
        }
      }
    }
    if (reply == null) return false;

    final mentionedDevice =
        resolution.targetDevice ??
        PktFollowupResolver.detectPrimaryDevice(effectiveText, analysis);
    if (mentionedDevice != null && mentionedDevice.isNotEmpty) {
      _state.lastCaptureDevice = mentionedDevice;
    } else if (reply.fixes.length == 1) {
      final fixDev = '${reply.fixes.first['device'] ?? ''}'.trim();
      if (fixDev.isNotEmpty) _state.lastCaptureDevice = fixDev;
    }
    if (reply.fixes.isNotEmpty) {
      _state.lastCaptureEditPrompt = effectiveText;
    }

    final user = ChatMessage(
      role: 'user',
      text: text,
      createdAt: DateTime.now().toIso8601String(),
    );
    final actions = <ChatAction>[];
    if (reply.fixes.isNotEmpty && reply.path.trim().isNotEmpty) {
      actions.add(
        ChatAction(
          kind: 'pkt_fix',
          summary: reply.actionSummary,
          payload: {
            'path': reply.path,
            'name': reply.name,
            'fixes': reply.fixes,
            'findingIds': reply.fixes
                .map((fix) => '${fix['id'] ?? ''}')
                .where((id) => id.isNotEmpty)
                .toSet()
                .toList(),
          },
        ),
      );
    }
    final turn = ChatMessage(
      role: 'model',
      text: reply.text,
      actions: actions,
      createdAt: DateTime.now().toIso8601String(),
    );
    _state.observe(user).observe(turn);
    if (!mounted) return true;
    _setState(() {
      _messages = [..._messages, user, turn];
      _activity = const [];
      _busy = false;
      _status = '';
      _quickReplies = actions.isEmpty
          ? PktAnalysisChat.quickRepliesFor(analysis)
          : const [];
    });
    _jumpToEnd();
    final mem = _memory;
    if (mem != null && mem.ready) {
      try {
        await mem.ensureConversation(
          _conversation,
          project: _project.text.trim(),
        );
        await mem.logChat(user, conversation: _conversation);
        await mem.logChat(turn, conversation: _conversation);
        await mem.setSessionState(_conversation, _state.encode());
      } catch (_) {}
    }
    return true;
  }

  Future<bool> _handleUndo(String text) async {
    if (!RegExp(r'\bundo\b', caseSensitive: false).hasMatch(text)) {
      return false;
    }
    final mem = _memory;
    if (mem == null || !mem.ready) return false;
    final devices = SessionState.devicesIn(text);
    final device = devices.isEmpty ? '' : devices.first;
    final change = await mem.lastChange(
      conversation: _conversation,
      device: device,
    );
    if (change == null) {
      _appendSystem(
        device.isEmpty
            ? 'I have no recorded change to undo in this conversation. I keep '
                  'an exact log of what I changed, so I will not guess at one.'
            : 'I have no recorded change to $device in this conversation.',
      );
      return true;
    }
    final target = (change['device'] ?? '').toString();
    final iface = (change['interface'] ?? '').toString();
    final field = (change['field'] ?? '').toString();
    final oldValue = (change['oldValue'] ?? '').toString();
    final newValue = (change['newValue'] ?? '').toString();
    if (oldValue.trim().isEmpty) {
      _appendSystem(
        'I changed $target $iface $field to "$newValue", but I never had a '
        'previous value for it - so there is nothing to restore. Say what it '
        'should be and I will set it.',
      );
      return true;
    }

    final action = _revertAction(target, iface, field, oldValue);
    final summary =
        '$target${iface.isEmpty ? '' : ' $iface'} $field: '
        '"$newValue" -> "$oldValue"';
    final turn = ChatMessage(
      role: 'model',
      text:
          'Undoing the change I made (change '
          '#${change['actionId']}, recorded ${ChatScreen._stamp((change['createdAt'] ?? '').toString())}):\n'
          '\n'
          '- device: $target\n'
          '- interface: ${iface.isEmpty ? '(none)' : iface}\n'
          '- field: $field\n'
          '- current value: "$newValue"\n'
          '- value I will restore: "$oldValue"\n'
          '\n'
          'That is the exact transaction from the change log, not a '
          'reconstruction. Approve the card and it goes through the same '
          'verified path as any other fix.',
      actions: [
        ChatAction(
          kind: action.kind,
          payload: action.payload,
          summary: 'Undo: $summary',
        ),
      ],
      createdAt: DateTime.now().toIso8601String(),
    );
    _setState(() => _messages = [..._messages, turn]);
    _jumpToEnd();
    try {
      await mem.logChat(turn, conversation: _conversation);
    } catch (_) {}
    return true;
  }

  /// Park what a repair pass would teach, against the plan it repaired.
  ///
  /// This records nothing a plan can read: the rules sit next to the plan's
  /// fingerprint until a build of that plan verifies, and are dropped if it
  /// fails. Failures here are swallowed on purpose - a memory hiccup must not
  /// cost the user the answer they asked for.
  Future<void> _parkRepairLearning(
    NetworkIntent plan,
    List<RepairFix> fixes,
  ) async {
    final mem = _memory;
    if (mem == null || !mem.ready || fixes.isEmpty) return;
    try {
      await mem.noteRepairedPlan(plan: plan, fixes: fixes, target: _target);
    } catch (_) {}
  }

  Future<bool> _handlePacketTracerModelChoice(String text) async {
    final plan = _lastIntent;
    if (plan == null || plan.nodes.isEmpty) return false;
    final groups = PacketTracerModelCompatibility.unsupportedExactModels(plan);
    if (groups.isEmpty) return false;

    UnsupportedPacketTracerModel? selectedGroup;
    String? selectedModel;
    for (final group in groups) {
      final model = PacketTracerModelCompatibility.selectedCompatibleModel(
        text,
        group,
      );
      if (model != null) {
        selectedGroup = group;
        selectedModel = model;
        break;
      }
    }
    if (selectedGroup == null || selectedModel == null) return false;

    final updated = PacketTracerModelCompatibility.applyChoice(
      plan,
      selectedGroup,
      selectedModel,
    );
    final remaining = PacketTracerModelCompatibility.unsupportedExactModels(
      updated,
    );
    final stamp = DateTime.now().toIso8601String();
    final ask = ChatMessage(role: 'user', text: text, createdAt: stamp);
    final answerText = remaining.isNotEmpty
        ? PacketTracerModelCompatibility.question(remaining.first)
        : 'Updated '
              '${HumanLanguage.count(selectedGroup.count, '${selectedGroup.type} device')} '
              'to $selectedModel. All device names, links, and the '
              '${updated.nodes.length}-device inventory are unchanged. Choose a '
              'network design to continue.';
    final actions = remaining.isEmpty ? _planActions(updated) : <ChatAction>[];
    final turn = ChatMessage(
      role: 'model',
      text: '',
      createdAt: stamp,
      source: _aiStatus.source,
      actions: actions,
    );
    final answer = ChatMessage(
      role: 'model',
      text: answerText,
      createdAt: stamp,
      source: _aiStatus.source,
      actions: actions,
    );

    _lastIntent = updated;
    _state
        .withLastBrief(_lastBrief)
        .withIntentJson(jsonEncode(updated.toJson(includeSecrets: false)));
    _setPendingQuestionIds(const [], plan: updated);
    _state.observe(answer);
    if (!mounted) return true;
    _setState(() {
      _messages = [..._messages, ask, turn];
      _status = '';
      _quickReplies = remaining.isEmpty
          ? const []
          : PacketTracerModelCompatibility.compatibleModels(remaining.first)
                .map(
                  (model) =>
                      'Use $model for all ${remaining.first.count} ${remaining.first.type}s',
                )
                .toList();
      _planPrompt = _nextPlanPrompt(updated);
    });
    _jumpToEnd();

    final store = _memory;
    if (store != null && store.ready) {
      try {
        await store.logChat(ask, conversation: _conversation);
        await store.logChat(answer, conversation: _conversation);
        await store.setSessionState(_conversation, _state.encode());
      } catch (_) {}
    }
    _revealAnswer(turn, answerText);
    return true;
  }

  /// Repair the standing plan when asked, or explain its blockers when the
  /// user asks what needs to change. The advice path is read-only.
  ///
  /// This is the missing half of the build card's refusal: the card names the
  /// findings that would be baked into the .pkt, and until this existed there
  /// was no way to act on them from the chat at all - saying "fix the plan"
  /// got the same plan described back, and the disabled button stayed
  /// disabled. Returns false when there is no plan or the message is neither
  /// a repair request nor a question about the build blockers.
  Future<bool> _handlePlanRepair(String text) async {
    final asksHow = OfflineAssistantService.asksHowToFixPlan(text);
    // 'apply fix: <kind>' comes from the per-finding Apply buttons: ONE
    // deterministic repair pass, nothing else. Parsed here so the machine
    // wording never has to look like a human repair request.
    final onlyFix = RegExp(
      r'^apply fix:\s*([a-z_]+)$',
      caseSensitive: false,
    ).firstMatch(text.trim().toLowerCase());
    if (!asksHow &&
        onlyFix == null &&
        !OfflineAssistantService.looksLikeRepairRequest(text)) {
      return false;
    }
    final plan = _lastIntent;
    if (plan == null || plan.nodes.isEmpty) return false;
    final unsupportedModel =
        PacketTracerModelCompatibility.unsupportedExactModels(plan).firstOrNull;
    if (unsupportedModel != null) {
      await _askPacketTracerModelChoice(text, unsupportedModel);
      return true;
    }
    _revealFinish?.call();
    // Keep the pre-repair plan: the answer says what changed, and the next
    // turn still needs to know which lab the user was looking at.
    if (!asksHow) _previousIntent = plan;
    // "fix every finding you got then build" is ONE request: the repair runs,
    // and when it clears the plan the build follows without a second click.
    // The reply's wording is told about the build half, so it never asks for
    // the click the user already gave.
    final wantsBuild = OfflineAssistantService.asksToBuildAfterRepair(text);
    final only = onlyFix == null ? null : {onlyFix.group(1)!};
    final reply = asksHow
        ? OfflineAssistantService.explainPlanRepair(
            plan: plan,
            target: _target,
            pendingQuestionIds: _state.pendingQuestionIds,
          )
        : OfflineAssistantService.fixPlan(
            plan: plan,
            target: _target,
            suggestions: PlannerSuggestionsService.forIntent(
              plan,
              target: _target,
            ),
            andBuild: wantsBuild,
            only: only,
          );
    final repaired = reply.repairedPlan;
    if (repaired != null) {
      _lastIntent = repaired;
      _state
          .withLastBrief(_lastBrief)
          .withIntentJson(jsonEncode(repaired.toJson(includeSecrets: false)));
      await _parkRepairLearning(repaired, reply.repairedFixes);
    }
    final stamp = DateTime.now().toIso8601String();
    final ask = ChatMessage(role: 'user', text: text, createdAt: stamp);
    final turn = ChatMessage(
      role: 'model',
      text: reply.text,
      createdAt: stamp,
      // A fresh card, stamped with the plan that stands NOW. This is what
      // replaces a refused card: the user never has to retype the brief or
      // ask a second time to get a buildable plan.
      actions: repaired == null || repaired.nodes.isEmpty
          ? const <ChatAction>[]
          : _planActions(repaired),
    );
    if (!mounted) return true;
    _setState(() {
      _messages = [..._messages, ask, turn];
      _status = '';
      _quickReplies = reply.quickReplies;
    });
    _jumpToEnd();
    final mem = _memory;
    if (mem != null && mem.ready) {
      try {
        await mem.logChat(ask, conversation: _conversation);
        await mem.logChat(turn, conversation: _conversation);
        await mem.setSessionState(_conversation, _state.encode());
      } catch (_) {}
    }
    // The build half of "fix these then build". Only when the repair actually
    // left nothing blocking: a build that would ship the findings the answer
    // just listed is exactly the dead end this path exists to remove.
    if (wantsBuild &&
        repaired != null &&
        repaired.nodes.isNotEmpty &&
        OfflineAssistantService.blockingFindings(
          repaired,
          target: _target,
        ).isEmpty) {
      await _buildPktFromPlan(_buildCardFor(repaired));
    }
    return true;
  }

  Future<void> _askPacketTracerModelChoice(
    String userText,
    UnsupportedPacketTracerModel group,
  ) async {
    _revealFinish?.call();
    final stamp = DateTime.now().toIso8601String();
    final ask = ChatMessage(role: 'user', text: userText, createdAt: stamp);
    final answerText = PacketTracerModelCompatibility.question(group);
    final turn = ChatMessage(
      role: 'model',
      text: '',
      createdAt: stamp,
      source: _aiStatus.source,
    );
    final answer = ChatMessage(
      role: 'model',
      text: answerText,
      createdAt: stamp,
      source: _aiStatus.source,
    );
    _state.observe(answer);
    if (!mounted) return;
    _setState(() {
      _messages = [..._messages, ask, turn];
      _status = '';
      _quickReplies = PacketTracerModelCompatibility.compatibleModels(group)
          .map((model) => 'Use $model for all ${group.count} ${group.type}s')
          .toList();
      _setPendingQuestionIds(const [], plan: _lastIntent);
    });
    _jumpToEnd();
    final store = _memory;
    if (store != null && store.ready) {
      try {
        await store.logChat(ask, conversation: _conversation);
        await store.logChat(answer, conversation: _conversation);
        await store.setSessionState(_conversation, _state.encode());
      } catch (_) {}
    }
    _revealAnswer(turn, answerText);
  }

  /// The reverse of one recorded field change, as a normal approvable action.
  ChatAction _revertAction(
    String device,
    String iface,
    String field,
    String oldValue,
  ) {
    if (field == 'ipAddress') {
      final parts = oldValue.split('/');
      final ip = parts.first;
      final mask = parts.length > 1 ? _maskOf(parts[1]) : '255.255.255.0';
      return ChatAction(
        kind: 'paste_cli',
        payload: {
          'configs': {
            device:
                '${iface.isEmpty ? '' : 'interface $iface\n'} ip address $ip $mask',
          },
        },
      );
    }
    if (field == 'defaultGateway') {
      final current = _lastIntent?.addressing.firstWhere(
        (a) =>
            a.node.toLowerCase() == device.toLowerCase() &&
            (iface.isEmpty || a.iface.toLowerCase() == iface.toLowerCase()),
        orElse: () => const InterfaceAddr(node: '', iface: '', ipCidr: ''),
      );
      return ChatAction(
        kind: 'config_pcs',
        payload: {
          'pcs': {
            device: {
              'ip': current == null || current.ipCidr.isEmpty
                  ? ''
                  : current.ipCidr.split('/').first,
              'mask': current == null || current.ipCidr.isEmpty
                  ? '255.255.255.0'
                  : _maskOf(
                      current.ipCidr.contains('/')
                          ? current.ipCidr.split('/').last
                          : '24',
                    ),
              'gw': oldValue,
            },
          },
        },
      );
    }
    return ChatAction(
      kind: 'paste_cli',
      payload: {
        'configs': {device: '$field $oldValue'},
      },
    );
  }

  static String _prefixOf(String mask) {
    final parts = mask.split('.');
    if (parts.length != 4) return mask;
    var bits = 0;
    for (final part in parts) {
      final octet = int.tryParse(part) ?? 0;
      for (var i = 7; i >= 0; i--) {
        if ((octet >> i) & 1 == 1) {
          bits++;
        }
      }
    }
    return '$bits';
  }

  static String _maskOf(String prefix) {
    final bits = int.tryParse(prefix.trim());
    if (bits == null || bits < 0 || bits > 32) return '255.255.255.0';
    var value = bits == 0 ? 0 : (0xFFFFFFFF << (32 - bits)) & 0xFFFFFFFF;
    return '${(value >> 24) & 0xFF}.${(value >> 16) & 0xFF}.'
        '${(value >> 8) & 0xFF}.${value & 0xFF}';
  }

  /// Name the conversation from its first exchange, once. The user can rename
  /// it afterwards, and a manual name is never overwritten.
  Future<void> _autoTitleFirstTurn(MemoryService mem) async {
    final meta = await mem.conversationMeta(_conversation);
    if (meta == null) return;
    if ((meta['title'] ?? '').toString().trim().isNotEmpty) return;
    final firstUser = _messages.firstWhere(
      (m) => m.isUser && m.text.trim().isNotEmpty,
      orElse: () => const ChatMessage(role: 'user', text: ''),
    );
    if (firstUser.text.trim().isEmpty) return;
    final title = ConversationTitles.generate(firstUser.text);
    if (title.trim().isEmpty || title == 'New chat') return;
    await mem.renameConversation(_conversation, title);
    await _refreshConversations();
  }

  Future<String> _runControl(ChatAction action) async {
    final svc = _engine();
    if (!await svc.healthy) return AutopilotService.startHint;
    final command = (action.payload['command'] ?? 'pause')
        .toString()
        .toLowerCase();
    switch (command) {
      case 'resume':
        await svc.resume();
        return 'Resume requested.';
      case 'stop':
        await svc.stop();
        return 'Stop requested.';
      default:
        await svc.pause();
        return 'Pause requested - the run parks at its next safe boundary.';
    }
  }
}
