part of '../chat_screen.dart';

extension _ChatScreenCommands on _ChatScreenState {
  /// Slash commands keep EVERYTHING in the chat: there is no settings
  /// screen any more, so the key, model and budget are set here.
  Future<bool> _handleCommand(String text) async {
    final lower = text.trim().toLowerCase();
    if (lower == '/lookup' && _pending.isEmpty) {
      _input.clear();
      await _lookupLastQuestion();
      return true;
    }

    if (_pending.isEmpty && await _handleSavedCaseCommand(text)) return true;
    if (_pending.isEmpty && ExamReviewRequest.isComparison(text)) {
      if (await _answerFromSavedCase(text)) return true;
      if (_state.examFile.isNotEmpty || _state.captureAnalysisJson.isNotEmpty) {
        final conversation = _conversation;
        final user = await _commitUserTurn(_makeUserTurn(text, const []));
        if (!mounted || conversation != _conversation) return true;
        _state.observe(user);
        await _appendOfflineAnswer(
          _state.fileComparison.isNotEmpty
              ? _state.fileComparison
              : 'Open the reviewed file above, then select the repaired .pkt to compare revisions. The saved file alone cannot confirm that a repair worked.',
        );
        return true;
      }
    }
    final examReview = _pending.isEmpty
        ? ExamReviewRequest.read(text, _messages)
        : null;
    if (examReview != null) {
      final conversation = _conversation;
      PracticeExamAttempt? attempt;
      var target = examReview.target;
      final memory = _memory;
      if (memory != null && memory.ready) {
        try {
          final found = await PracticeExamStore(memory).forReview(examReview);
          attempt = found.attempt;
          target = found.target;
        } catch (_) {
          // An unreadable local attempt is unavailable to chat.
        }
      }
      if (!mounted || conversation != _conversation) return true;
      if (ExamReviewRequest.isExplicit(text) ||
          examReview.reviewedHashes != null ||
          attempt?.finished == true) {
        final user = await _commitUserTurn(_makeUserTurn(text, const []));
        if (!mounted || conversation != _conversation) return true;
        _state.observe(user);
        final grades = attempt?.finished == true
            ? attempt!.grades
            : const <String, LabGrade>{};
        final direct = grades[target.toLowerCase()];
        final candidates = grades.values.where(
          (grade) => grade.results.any(
            (row) =>
                !row.earned &&
                row.objective.title.toLowerCase().contains(
                  target.toLowerCase(),
                ),
          ),
        );
        final grade =
            direct ??
            (grades.length == 1 && target.isEmpty
                ? grades.values.single
                : candidates.length == 1
                ? candidates.single
                : null);
        if (grade != null && attempt != null) {
          if (_state.examFile['hash'] != grade.fileHash) {
            _state.fileComparison = '';
            _state.clearLabCase();
          }
          _state.examFile = {
            'lab': grade.labId,
            'hash': grade.fileHash,
            'name': grade.fileName,
            'attempt': attempt.id,
          };
        }
        await _appendOfflineAnswer(
          attempt?.review(
                target,
                arabic: examReview.arabic,
                reviewedHashes: examReview.reviewedHashes,
              ) ??
              (examReview.arabic
                  ? 'لا توجد محاولة اختبار CCNA محفوظة.'
                  : 'There is no saved CCNA practice exam attempt.'),
        );
        return true;
      }
    }
    if (lower == '/help' || lower == 'help me') {
      _appendSystem(
        'Things you can do right here:\n'
        '- Ask for networking explanations, configuration examples, design '
        'advice, or troubleshooting. No .pkt file is required.\n'
        '- `/guide` or `/steps` - copyable instructions for the current plan; '
        'does not write a file.\n'
        '- Attach a Packet Tracer save (.pkt) with the router button, or '
        'type `/scan C:\\path\\to\\lab.pkt` - I decrypt and audit it '
        'offline, with no Packet Tracer involved.\n'
        '- `/troubleshoot dhcp vlan 20` - diagnose a DHCP issue from the '
        'selected save or a pasted switch configuration.\n'
        '- `/cases` - saved Packet Tracer troubleshooting cases. '
        '`/case <number>` binds this chat to both file revisions, so '
        '"Did that work?" cites their saved comparison.\n'
        '- Approve, Reject or Modify each proposed fix; approved fixes are '
        'edited into a NEW .pkt and encrypted again.\n'
        '- `/build` - compile the plan into a real .pkt offline, with no\n'
        '  Packet Tracer. Works with or without an API key.\n'
        '- `/ledger` - every capture, decision, change and export on record.\n'
        '- `/key <value>` - store the Gemini key without echoing it.\n'
        '- `/model <name>` and `/budget <tokens>` - model and context size.\n'
        '- `/models` - detect what this key can use and pick, with the '
        'latest stable version recommended.\n'
        '- `/skills` - every skill this app has; or just type `/` in the '
        'box for the menu.\n'
        '- `/target <gns3|packet-tracer|cisco-ssh|aws-vpc>` - where new '
        'builds are aimed.\n'
        '- Or just ask a networking question.',
      );
      return true;
    }
    if (lower == '/skills' || lower == '/skill') {
      _appendSystem(SkillCatalog.asMarkdown());
      return true;
    }
    if (lower == '/ledger' ||
        lower == 'ledger' ||
        lower == 'show the ledger' ||
        lower == 'show the audit ledger') {
      await _showLedger();
      return true;
    }
    // The assistant's own suggestion chip says "Build the .pkt", so that exact
    // wording has to be understood: a suggestion the app cannot act on is
    // worse than no suggestion.
    if (lower == '/guide' ||
        lower == '/steps' ||
        ((_lastIntent?.nodes.isNotEmpty ?? false) &&
            GuideRequestReader.matches(text))) {
      await _guideCurrentPlan();
      return true;
    }
    if (lower == '/build' ||
        lower == '/generate' ||
        BuildRequestReader.matches(text)) {
      await _buildCurrentPlan();
      return true;
    }
    if (lower == '/scan' || lower.startsWith('/scan ')) {
      final path = lower == '/scan' ? '' : text.trim().substring(6).trim();
      if (path.isEmpty) {
        _appendSystem(
          'Usage: /scan C:\\path\\to\\lab.pkt - I decrypt and audit it '
          'offline. You can also attach the .pkt with the router button.',
        );
        return true;
      }
      await _scanPkt(path, path.split(RegExp(r'[\\/]')).last);
      return true;
    }
    if (lower.startsWith('/pc')) {
      final settings = _settings;
      if (settings == null) return true;
      if (SettingsService.isMobile) {
        _appendSystem(
          'Remote engine control is not supported on this phone. .pkt files '
          'are built on-device with the bundled templates; live Packet '
          'Tracer control needs the desktop app.',
        );
        return true;
      }
      final arg = text.trim().length > 3 ? text.trim().substring(3).trim() : '';
      if (arg.isEmpty || arg.toLowerCase() == 'status') {
        _appendSystem(
          'Engine: `${settings.engineBase}`.\n'
          'Remote engine addresses are experimental and unsupported. The app '
          'never sends provider keys to another host; run the engine on this '
          'PC for credential handoff and full control.',
        );
        return true;
      }
      await settings.setEngineBase(arg);
      final svc = _engine();
      final up = await svc.healthy;
      _appendSystem(
        up
            ? 'Engine set to `${settings.engineBase}` and it answered. Remote '
                  'control is unsupported and this engine owns its own LLM '
                  'credentials. Attach a .pkt or `/scan <path>`.'
            : 'Engine set to `${settings.engineBase}`, but nothing answered '
                  'there. Remote engines are unsupported; run the engine on '
                  'this PC instead.',
      );
      return true;
    }
    if (lower == '/key' || lower.startsWith('/key ')) {
      final value = lower == '/key' ? '' : text.trim().substring(5).trim();
      if (value.isEmpty) {
        _appendSystem(
          'Usage: /key <value> - stores the Gemini key without echoing it. '
          'Everything except the model works with no key.',
        );
        return true;
      }
      final settings = _settings;
      if (settings == null) return true;
      // Only report success when the key reads back, and never echo any
      // part of the key - not even its last characters.
      final ok = await settings.setApiKey(value);
      _appendSystem(
        value.isEmpty
            ? 'Key cleared. The offline planner, the .pkt tools and .pkt '
                  'generation all still work with no key.'
            : ok
            ? 'Key stored (${value.trim().length} characters) and read back, '
                  'so it will survive a restart. It is never shown again and '
                  'never written into this conversation.'
            : 'This device refused to store the key, so nothing was saved. '
                  'Try again, or carry on without one - everything except the '
                  'model works without a key.',
      );
      return true;
    }
    if (lower == '/model' || lower.startsWith('/model ')) {
      final settings = _settings;
      if (settings == null) return true;
      final name = lower == '/model' ? '' : text.trim().substring(7).trim();
      if (name.isEmpty) {
        _appendSystem(
          'Usage: /model <name> - current: `${settings.model}`. Try '
          '`/models` to detect what this key can use.',
        );
        return true;
      }
      await settings.setModel(name);
      _appendSystem('Model set to $name.');
      return true;
    }
    if (lower == '/models') {
      final settings = _settings;
      if (settings == null) return true;
      if (!settings.allowsCloud) {
        _appendSystem(
          'Cloud mode is paused (${settings.privacyMode == PrivacyMode.localOnly ? 'Local AI mode' : 'Private mode'} is active), so the remote model list is not fetched.',
        );
        return true;
      }
      final key = _geminiKey.trim().isNotEmpty
          ? _geminiKey
          : (await settings.getApiKey() ?? '');
      if (key.trim().isEmpty) {
        _appendSystem(
          'No Gemini key is stored, so there is nothing to detect from. '
          'Save one with `/key <value>` first.',
        );
        return true;
      }
      _appendSystem('Detecting the models this key can use...');
      try {
        final models = await GeminiModelCatalog().fetchFor(key);
        final best = GeminiModelCatalog.recommend(models);
        final lines = StringBuffer()
          ..writeln(
            '**${HumanLanguage.count(models.length, 'chat model')} available '
            'to this key**, best first:',
          )
          ..writeln();
        for (final m in models.take(12)) {
          final mark = m.name == (best?.name ?? '')
              ? ' - **recommended (latest stable)**'
              : m.name == settings.model
              ? ' - **current**'
              : '';
          lines.writeln('- `${m.name}`$mark');
        }
        if (models.length > 12) {
          lines.writeln('- ...and ${models.length - 12} more');
        }
        _appendSystem(lines.toString());
        if (!mounted) return true;
        final chosen = await showGeminiModelPicker(
          context,
          apiKey: key,
          currentModel: settings.model,
        );
        if (chosen != null && chosen.trim().isNotEmpty) {
          await settings.setModel(chosen.trim());
          _appendSystem('Model set to ${chosen.trim()}.');
        }
      } catch (e) {
        _appendSystem(
          'Model detection failed: '
          '${e.toString().replaceFirst('Exception: ', '')}',
        );
      }
      return true;
    }
    if (lower == '/target' || lower.startsWith('/target ')) {
      final settings = _settings;
      final arg = text.trim().substring(7).trim().toLowerCase();
      if (settings == null) return true;
      if (arg.isEmpty) {
        _appendSystem(
          'Usage: /target ${SettingsService.supportedTargets.join('|')}\n'
          'Current target: `$_target`.',
        );
        return true;
      }
      if (!SettingsService.supportedTargets.contains(arg)) {
        _appendSystem(
          'Unknown target `$arg`. I have: '
          '${SettingsService.supportedTargets.join(', ')}.',
        );
        return true;
      }
      await settings.setDefaultTarget(arg);
      if (mounted) _setState(() => _target = arg);
      _appendSystem(
        'Target set to `$arg`. New builds aim there, and the model is '
        'told that too.',
      );
      return true;
    }
    if (lower == '/budget' || lower.startsWith('/budget ')) {
      final settings = _settings;
      final value = lower == '/budget'
          ? null
          : int.tryParse(text.trim().substring(8).trim());
      if (settings == null) return true;
      if (value == null) {
        _appendSystem('Usage: /budget 262144  (tokens, 8k..1M)');
        return true;
      }
      await settings.setContextBudget(value);
      _setState(() {
        _contextTokens = settings.contextBudget;
        _chat = _withTools(
          ProviderChatService(
            config: settings.providerConfig,
            geminiKey: _geminiKey,
            openaiKey: _openAiKey,
            contextTokens: settings.contextBudget,
          ),
        );
      });
      _appendSystem('Context budget is now $value tokens.');
      return true;
    }
    return false;
  }

  /// Answer from the saved case the conversation is bound to.
  ///
  /// The case id AND both revision hashes must still match. A newer scan of a
  /// different file is named and refused rather than being allowed to reuse an
  /// older comparison.
  Future<bool> _answerFromSavedCase(String text) async {
    final caseId = _state.labCaseId.trim();
    if (caseId.isEmpty) return false;
    final conversation = _conversation;
    final originalHash = _state.labCaseOriginalHash;
    final repairedHash = _state.labCaseRepairedHash;
    final memory = _memory;
    final store = memory != null && memory.ready
        ? SavedLabCaseStore(memory)
        : null;
    bool stillBound() =>
        mounted &&
        conversation == _conversation &&
        caseId == _state.labCaseId &&
        originalHash == _state.labCaseOriginalHash &&
        repairedHash == _state.labCaseRepairedHash;

    SavedLabCase? loaded;
    var readFailed = false;
    try {
      loaded = await store?.byId(caseId);
    } on Object {
      readFailed = true;
    }
    final record = loaded;
    if (!stillBound()) return true;
    final user = await _commitUserTurn(_makeUserTurn(text, const []));
    if (!stillBound()) return true;
    _state.observe(user);
    if (store == null || readFailed) {
      await _appendOfflineAnswer(
        'Local case storage is unavailable. Reopen the saved case when '
        'storage is ready to check both revisions.',
      );
      return true;
    }
    if (record == null) {
      _state
        ..clearLabCase()
        ..examFile = const {};
      await _appendOfflineAnswer(
        'That saved case is no longer in local storage, so there is no '
        'comparison to reuse. Open Practice Labs → Packet Tracer file '
        'workspace and save the case again.',
      );
      return true;
    }
    if (record.originalHash != originalHash ||
        record.repairedHash != repairedHash) {
      await _appendOfflineAnswer(
        'The revisions stored for “${record.name}” have changed. Open the '
        'case again with `/case` before comparing the new revisions.',
      );
      return true;
    }

    final scanName = _state.examFile['name'] ?? _state.captureName;
    final captureHash =
        PktAnalysisChat.decode(
          _state.captureAnalysisJson,
        )?['artifactHash']?.toString() ??
        '';
    final scanHashes = <String>{
      (_state.examFile['hash'] ?? '').trim(),
      captureHash.trim(),
    }..removeWhere((hash) => hash.isEmpty);
    final conflicting = scanHashes.where(
      (hash) => hash != record.originalHash && hash != record.repairedHash,
    );
    if (conflicting.isNotEmpty) {
      final short = conflicting.first.length >= 12
          ? conflicting.first.substring(0, 12)
          : conflicting.first;
      final answer = [
        'This chat is bound to “${record.name}”, which compared exactly:',
        '- Original · `${record.original.name}` · `${record.original.shortHash}`',
        '- Repaired · `${record.repaired.name}` · `${record.repaired.shortHash}`',
        '',
        'The scan currently in this chat is different'
            '${scanName.trim().isEmpty ? '' : ' (`$scanName`)'}'
            ' · `$short`.',
        'I will not reuse the older comparison for a different file. '
            'Open the saved case again with `/case` so both revisions are '
            'checked before I answer.',
      ].join('\n');
      await _appendOfflineAnswer(answer);
      return true;
    }

    final restored = await store.restore(record);
    if (!stillBound()) return true;
    final answer = _savedCaseAnswer(restored);
    _state.fileComparison = '';
    await _appendOfflineAnswer(answer);
    return true;
  }

  String _savedCaseAnswer(LabCaseRestore restored) {
    if (restored.complete) return restored.record.chatAnswer();
    return [
      'Both revisions are needed to recheck this comparison. '
          'Open the saved case above to locate the matching .pkt files.',
      ...restored.notes,
      restored.record.chatAnswer(recordedOnly: true),
    ].join('\n\n');
  }

  /// `/cases` lists saved cases; `/case <number|name|id>` opens one and binds
  /// this conversation to its id and both hashes.
  Future<bool> _handleSavedCaseCommand(String text) async {
    final trimmed = text.trim();
    final lower = trimmed.toLowerCase();
    final isCases = lower == '/cases';
    final isCase = lower == '/case' || lower.startsWith('/case ');
    if (!isCases && !isCase) return false;
    final conversation = _conversation;
    final memory = _memory;
    if (memory == null || !memory.ready) {
      _appendSystem(
        'Local case storage is not ready yet. Try again in a moment.',
      );
      return true;
    }
    final store = SavedLabCaseStore(memory);
    List<SavedLabCase> cases;
    try {
      cases = await store.load();
    } catch (_) {
      if (mounted && conversation == _conversation) {
        _appendSystem('I could not read the saved cases on this device.');
      }
      return true;
    }
    if (!mounted || conversation != _conversation) return true;
    if (cases.isEmpty) {
      _appendSystem(
        'There are no saved troubleshooting cases yet. Open Practice Labs → '
        'Packet Tracer file workspace, generate or open the original, create '
        'the verified repair copy, then choose Save case.',
      );
      return true;
    }
    final arg = trimmed.length > 6 ? trimmed.substring(6).trim() : '';
    if (arg.isEmpty) {
      final list = StringBuffer('Saved troubleshooting cases:\n');
      for (final (index, record) in cases.indexed) {
        list.writeln(
          '${index + 1}. ${record.name} · '
          '${_savedCaseWhen(record.updatedAt)} · '
          '${record.original.shortHash} → ${record.repaired.shortHash}',
        );
      }
      list.writeln(
        '\nOpen one with `/case <number>`; the chat is then bound to that '
        'case id and both revision hashes. Ask “Did that work?” for the '
        'comparison.',
      );
      _appendSystem(list.toString());
      return true;
    }
    SavedLabCase? record;
    final index = int.tryParse(arg);
    if (index != null && index >= 1 && index <= cases.length) {
      record = cases[index - 1];
    } else {
      final matches = cases
          .where(
            (candidate) =>
                candidate.id == arg ||
                candidate.name.toLowerCase() == arg.toLowerCase(),
          )
          .toList();
      if (matches.length > 1) {
        _appendSystem(
          'More than one case is named “$arg”. Use `/cases` to choose '
          'a case by number and revision hashes.',
        );
        return true;
      }
      record = matches.firstOrNull;
    }
    if (record == null) {
      _appendSystem(
        'I could not find “$arg” in the saved cases. Use `/cases` to see the '
        'names and numbers.',
      );
      return true;
    }
    final restored = await store.restore(record);
    if (!mounted || conversation != _conversation) return true;
    final user = await _commitUserTurn(_makeUserTurn(text, const []));
    if (!mounted || conversation != _conversation) return true;
    _capturePath = '';
    _state
        .observe(user)
        .withLabCase(
          caseId: record.id,
          originalHash: record.originalHash,
          repairedHash: record.repairedHash,
        );
    _state.examFile = {
      'lab': record.labId,
      'hash': record.originalHash,
      'name': record.original.name,
    };
    await _appendOfflineAnswer(
      'Opened “${record.name}”.\n\n'
      '${_savedCaseAnswer(restored)}\n\n'
      'Ask “Did that work?” to check the comparison again.',
    );
    return true;
  }

  String _savedCaseWhen(String iso) {
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return iso;
    final local = parsed.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  Widget _reviewedFileBar() {
    final caseId = _state.labCaseId;
    final caseOriginalHash = _state.labCaseOriginalHash;
    final caseRepairedHash = _state.labCaseRepairedHash;
    final exam = _state.examFile;
    final snapshot = PktAnalysisChat.decode(_state.captureAnalysisJson);
    final name = exam['name'] ?? '${snapshot?['name'] ?? ''}';
    if (name.isEmpty) return const SizedBox.shrink();
    final hash = exam['hash'] ?? '${snapshot?['artifactHash'] ?? ''}';
    final version = hash.length >= 12 ? ' · ${hash.substring(0, 12)}' : '';
    final conversation = _conversation;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 1, 12, 6),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: ActionChip(
          avatar: const Icon(Icons.find_in_page_outlined, size: 16),
          tooltip: caseId.isNotEmpty
              ? 'Open saved troubleshooting case'
              : 'Open this saved file in the Packet Tracer workspace',
          label: Text(
            caseId.isNotEmpty ? 'Saved case · $name$version' : '$name$version',
            overflow: TextOverflow.ellipsis,
          ),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => caseId.isNotEmpty
                  ? LabFileWorkspace(
                      initialCaseId: caseId,
                      initialCaseOriginalHash: caseOriginalHash,
                      initialCaseRepairedHash: caseRepairedHash,
                    )
                  : LabFileWorkspace(
                      lab: GradedLabCatalog.byId(exam['lab'] ?? ''),
                      initialPath: exam.isNotEmpty
                          ? null
                          : '${snapshot?['path'] ?? ''}',
                      initialHash: hash,
                      initialName: name,
                      onComparison: (summary) {
                        if (!mounted || _conversation != conversation) return;
                        final currentScan = PktAnalysisChat.decode(
                          _state.captureAnalysisJson,
                        );
                        final currentHash =
                            _state.examFile['hash'] ??
                            '${currentScan?['artifactHash'] ?? ''}';
                        if (currentHash != hash) return;
                        final store = _memory;
                        _setState(() => _state.fileComparison = summary);
                        if (store != null && store.ready) {
                          unawaited(
                            store
                                .setSessionState(conversation, _state.encode())
                                .catchError((Object _) {}),
                          );
                        }
                      },
                    ),
            ),
          ),
        ),
      ),
    );
  }

  /// Keep the unsent text with the conversation it belongs to.
  ///
  /// Called on every edit, so switching chats cannot carry a draft into the
  /// wrong transcript, and reopening a chat restores what was typed there.
  /// Sending (which clears the box) or deleting the chat removes the entry.
  void _rememberDraft() {
    final conversation = _conversation;
    if (_input.text.isEmpty) {
      _drafts.remove(conversation);
    } else {
      _drafts[conversation] = _input.text;
    }
  }

  /// The "/" menu follows the composer: a leading "/token" with no space
  /// opens it, anything else closes it. A command with arguments ("/scan
  /// C:\\...\") has a space, so the menu steps aside the moment it is used.
  void _onComposerChanged() {
    if (!mounted || _busy) return;
    final matches = SkillCatalog.match(_input.text);
    if (matches.isEmpty && _skillMenu.isEmpty) return;
    _setState(() => _skillMenu = matches);
    // The menu inserts a row above the composer, which can cost the field
    // its IME connection; a dropped connection is a keyboard that flickers
    // shut mid-word. The text just changed, so the caret belongs in the
    // composer - keep it there.
    if (matches.isNotEmpty) _composerFocus.requestFocus();
  }

  /// A tapped skill either runs at once (a complete, argument-free slash
  /// command) or lands in the composer to be edited and sent.
  void _useSkill(Skill skill) {
    _input.text = skill.send;
    _input.selection = TextSelection.collapsed(offset: skill.send.length);
    if (mounted) _setState(() => _skillMenu = const []);
    if (skill.sendNow) {
      _send();
    } else {
      _composerFocus.requestFocus();
    }
  }

  /// The menu itself: command, what it does, and nothing it cannot do.
  Widget _skillMenuCard() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 6),
      constraints: const BoxConstraints(maxHeight: 268),
      decoration: BoxDecoration(
        color: AppPalette.panelAlt(scheme),
        borderRadius: BorderRadius.circular(AppTheme.rMd),
        border: Border.all(color: AppPalette.hairline(scheme)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
            child: Row(
              children: [
                Icon(
                  Icons.terminal_outlined,
                  size: 14,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: LocalizedLabel(
                    'Skills - tap one; Enter sends',
                    'اضغط على مهارة ثم اضغط Enter للإرسال',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final skill in _skillMenu.take(8))
                    InkWell(
                      onTap: () => _useSkill(skill),
                      child: Semantics(
                        label: 'Skill: ${skill.title}. ${skill.detail}',
                        button: true,
                        onTap: () => _useSkill(skill),
                        child: ExcludeSemantics(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (skill.command.trim().isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: Text(
                                      skill.command.trim(),
                                      style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 12,
                                        color: scheme.primary,
                                      ),
                                    ),
                                  ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        skill.title,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(
                                        skill.detail,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
