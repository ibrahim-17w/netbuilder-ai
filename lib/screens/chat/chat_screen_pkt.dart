part of '../chat_screen.dart';

extension _ChatScreenPkt on _ChatScreenState {
  Future<void> _pickPkt() async {
    try {
      final picked = await FileDialogs.instance.pickFile(
        dialogTitle: 'Choose a Packet Tracer save (.pkt/.pka)',
      );
      if (picked == null) return;
      final path = picked.path ?? '';
      if (path.isEmpty) {
        _appendSystem('That picker returned no file path.');
        return;
      }
      await _scanPkt(path, picked.name);
    } catch (e) {
      _appendSystem('Could not open that file: $e');
    }
  }

  /// Give the model the engine's tools, once a capture is in play.
  ///
  /// Before a `.pkt` has been scanned there is nothing for the tools to read,
  /// so chat keeps its plain behaviour. Afterwards the model can look things
  /// up for itself: read tools answer from the engine, and any change it
  /// proposes still goes through the Approve/Reject gate (spec §8).
  ProviderChatService _withTools(ProviderChatService chat) {
    if (_capturePath.trim().isEmpty) {
      chat.toolRuntime = null;
      return chat;
    }
    chat.toolRuntime = ToolRuntime(
      config: chat.config,
      sidecarBase: _settings?.engineBase ?? 'http://127.0.0.1:5005',
      // Resolved per call, not captured here: the sidecar comes back on a new
      // port after a restart, and a tool layer still talking to the old one
      // looks like a dead chat for the rest of the session.
      baseProvider: () => _settings?.engineBase ?? 'http://127.0.0.1:5005',
      geminiKey: _geminiKey,
      openaiKey: _openAiKey,
      capturePath: _capturePath,
    );
    return chat;
  }

  /// Compile the current plan into a real .pkt, offline: no Packet Tracer,
  /// no window, no clicks. Answers in the chat either way, including when the
  /// sidecar is not running or there is no plan yet.
  /// Remember the file a build landed in, so the next turn can say "it".
  ///
  /// Written into the structured state (and from there to SQLite), because a
  /// reopened conversation must still know which file the user means - that is
  /// the whole difference between editing and orphaning a build.
  void _rememberArtifact(String path, {String? name, String? note}) {
    final trimmed = path.trim();
    if (trimmed.isEmpty) return;
    final stamp = DateTime.now().toIso8601String().substring(0, 19);
    _artifactPath = trimmed;
    _artifactName = (name?.trim().isNotEmpty ?? false)
        ? name!.trim()
        : trimmed.split(RegExp(r'[/\\]')).last;
    _artifactUpdatedAt = stamp;
    _builtNames.add(_artifactName);
    _state.withArtifact(
      trimmed,
      name: _artifactName,
      updatedAt: stamp,
      note: note,
    );
    final intent = _lastIntent;
    if (intent != null) {
      _state
          .withLastBrief(_lastBrief)
          .withIntentJson(jsonEncode(intent.toJson(includeSecrets: false)));
    }
  }

  /// A known file named in the message ("edit netbuilder-...1236.pkt"): the
  /// request is about THAT file, however it is phrased. Empty when no known
  /// name appears.
  String _resolveNamedArtifact(String text) {
    final lower = text.toLowerCase();
    for (final f in _state.knownArtifacts) {
      if (f.name.isNotEmpty && lower.contains(f.name.toLowerCase())) {
        return f.path;
      }
    }
    return '';
  }

  /// The disambiguation card when this conversation has produced several
  /// files: which one should be changed? Each row carries what is known
  /// about that version - when it was written, and the build's own
  /// verification note - so the choice is informed, not a guess.
  ChatMessage _fileMultiChoiceTurn(
    List<({String path, String name, String at, String note})> files,
  ) {
    final b = StringBuffer(
      'This conversation has produced more than one file - tell me which '
      'one to change:\n',
    );
    for (final f in files.take(3)) {
      final bits = [
        if (f.at.isNotEmpty) 'written ${f.at.replaceFirst('T', ' ')}',
        if (f.note.isNotEmpty) f.note,
      ];
      b.writeln('- ${f.name}${bits.isEmpty ? '' : ' (${bits.join('; ')})'}');
    }
    b.write('\nReply "Edit <file name>", or say "create a new file instead".');
    return ChatMessage(
      role: 'model',
      text: b.toString(),
      createdAt: DateTime.now().toIso8601String(),
    );
  }

  /// The findings that would be baked into the .pkt: exactly the list
  /// [_compilePkt] refuses to build over, computed in one place so the build
  /// card, the chat summary and the build itself cannot disagree about whether
  /// a plan is buildable.
  List<Requirement> get _currentRequirements =>
      RequestCoordinator.requirementsFromSession(_state.requestOutcomeJson);

  BuildReadinessResult _readiness(NetworkIntent? plan) =>
      BuildReadiness.evaluate(
        plan: plan,
        target: 'packet-tracer',
        offlineBuild: true,
        requirements: _currentRequirements,
        interpretation: _recordedOutcome?.interpretation,
        base: _previousIntent,
      );

  List<ValidationIssue> _blockingFindings(NetworkIntent? plan) => plan == null
      ? const <ValidationIssue>[]
      : [
          for (final blocker in _readiness(plan).blockers)
            ValidationIssue(
              'error',
              blocker.reason +
                  (blocker.alternatives.isEmpty
                      ? ''
                      : ' Alternatives: ${blocker.alternatives.join('; ')}'),
            ),
        ];

  BuildActionIdentity _actionIdentity(
    NetworkIntent plan, {
    String output = 'pkt',
  }) => BuildActionIdentity.forPlan(
    plan: plan,
    requirements: _currentRequirements,
    target: output == 'pkt' ? 'packet-tracer' : _target,
    projectId: _conversation,
    output: output,
    outputOptions: {'selectedTarget': _target},
  );

  bool _actionIsCurrent(BuildActionIdentity identity) =>
      mounted &&
      _lastIntent != null &&
      _actionIdentity(_lastIntent!).key == identity.key;

  Future<void> _recordArtifactEvidence(ArtifactEvidenceResult evidence) async {
    if (!_actionIsCurrent(evidence.action)) return;
    final outcome = _recordedOutcome;
    if (outcome == null) return;
    final updated = RequestOutcome(
      interpretation: outcome.interpretation,
      candidatePlan: outcome.candidatePlan,
      changeSet: outcome.changeSet,
      coverage: evidence.coverage,
      clarifications: outcome.clarifications,
      requestedActions: outcome.requestedActions,
      disposition: outcome.disposition,
    );
    final next = SessionState.decode(_state.encode())
      ..requestOutcomeJson = jsonEncode(updated.toJson());
    final store = _memory;
    if (store != null && store.ready) {
      try {
        await store.setSessionState(evidence.action.projectId, next.encode());
      } catch (_) {
        if (_actionIsCurrent(evidence.action)) {
          _appendSystem(
            'The file was read, but its verification result could not be saved. Re-audit it after reopening.',
          );
        }
        return;
      }
    }
    if (_actionIsCurrent(evidence.action)) {
      _setState(() => _state = next);
      _watchArtifact();
    }
  }

  void _watchArtifact() {
    if (_watchedArtifact == _artifactPath) return;
    _artifactWatch?.cancel();
    _artifactWatch = null;
    _watchedArtifact = _artifactPath;
    if (_artifactPath.isEmpty) return;
    final watchedPath = _artifactPath;
    try {
      final file = File(watchedPath).absolute;
      _artifactWatch = file.parent.watch().listen(
        (event) {
          if (!mounted || _artifactPath != watchedPath) return;
          if (File(event.path).absolute.path.toLowerCase() ==
                  file.path.toLowerCase() ||
              event is FileSystemMoveEvent) {
            unawaited(_refreshArtifactClaims());
          }
        },
        onError: (Object _) {
          if (mounted && _artifactPath == watchedPath) {
            unawaited(_refreshArtifactClaims());
          }
        },
      );
    } on FileSystemException {
      // Sandboxed providers may not support watching. Every send still checks
      // the content hash before using previously recorded artifact claims.
    }
  }

  Future<void> _refreshArtifactClaims() {
    final active = _artifactRefresh;
    if (active != null) return active;
    final pending = _refreshArtifactClaimsOnce();
    _artifactRefresh = pending;
    return pending.whenComplete(() {
      if (identical(_artifactRefresh, pending)) _artifactRefresh = null;
    });
  }

  Future<void> _refreshArtifactClaimsOnce() async {
    _watchArtifact();
    final outcome = _recordedOutcome;
    final plan = _lastIntent;
    if (outcome?.coverage == null ||
        plan == null ||
        _artifactPath.isEmpty ||
        !outcome!.coverage!.requirements.any(
          (row) => row.evidence.any((item) => item.artifactHash.isNotEmpty),
        )) {
      return;
    }
    final identity = _actionIdentity(plan);
    final savedPath = _artifactPath;
    final refreshed = await ArtifactEvidenceService.refreshFile(
      coverage: outcome.coverage!,
      currentAction: identity,
      file: File(savedPath),
    );
    if (_artifactPath != savedPath ||
        !_actionIsCurrent(identity) ||
        _recordedOutcome?.interpretation.turnId !=
            outcome.interpretation.turnId) {
      return;
    }
    if (jsonEncode(refreshed.toJson()) ==
        jsonEncode(outcome.coverage!.toJson())) {
      return;
    }
    final updated = RequestOutcome(
      interpretation: outcome.interpretation,
      candidatePlan: outcome.candidatePlan,
      changeSet: outcome.changeSet,
      coverage: refreshed,
      clarifications: outcome.clarifications,
      requestedActions: outcome.requestedActions,
      disposition: outcome.disposition,
    );
    _setState(() => _state.requestOutcomeJson = jsonEncode(updated.toJson()));
  }

  /// The build card for ONE plan version.
  ///
  /// The counts, semantic/build revisions and blocking-finding count are
  /// stamped into the payload when the card is written. The card renders from
  /// that snapshot and refuses to run once the plan or its drawing has moved
  /// on, so a build cannot advertise one artifact and compile another.
  ChatAction _buildCardFor(NetworkIntent plan, {String mode = 'new'}) {
    final blocking = _blockingFindings(plan);
    return ChatAction(
      kind: 'pkt_generate',
      summary: 'Build a .pkt from this plan (offline, no Packet Tracer)',
      payload: <String, dynamic>{
        'revision': plan.revision,
        'buildRevision': plan.buildRevision,
        'project': plan.projectName,
        'actionIdentity': _actionIdentity(plan).toJson(),
        'devices': plan.nodes.length,
        'links': plan.links.length,
        'blocking': blocking.length,
        'mode': mode,
        // Each blocking finding with the deterministic fix kind it maps to
        // (null when the finding has no offline repair), so the card can
        // offer one approval-gated "Apply this fix" per finding instead of
        // only the wholesale repair.
        'findings': [
          for (final issue in blocking)
            {
              'message': issue.message,
              'fixKind': PlanRepairService.fixKindFor(issue.message),
            },
        ],
      },
    );
  }

  /// The same plan, as instructions rather than a file.
  ///
  /// Carries the revision for the same reason the build card does: a guide
  /// opened later must describe the plan the user actually tapped, never a
  /// newer plan the conversation has moved on to.
  ChatAction _guideCardFor(NetworkIntent plan) => ChatAction(
    kind: 'build_guide',
    summary: 'Show step-by-step build instructions (no .pkt)',
    payload: <String, dynamic>{
      'revision': plan.revision,
      'project': plan.projectName,
      'devices': plan.nodes.length,
      'links': plan.links.length,
    },
  );

  /// Both ways to act on a finished plan: read the steps, or compile the file.
  List<ChatAction> _planActions(NetworkIntent plan, {String mode = 'new'}) => [
    _guideCardFor(plan),
    if (!ReadOnlyNetworkAdvice.defersExport(
      _messages.where((m) => m.isUser).lastOrNull?.text ?? '',
    ))
      _buildCardFor(plan, mode: mode),
  ];

  /// Why this build card must not run right now, or null when it can.
  ///
  /// The reasons are about the plan the CARD describes, never about whatever
  /// plan the screen happens to hold: the card was written for a plan version
  /// that is no longer standing, or that plan still carries findings the
  /// validator says would be baked into the file.
  ///
  /// A card with NO revision stamp is refused outright.  A card that never
  /// recorded which plan it was written for cannot claim to be the current
  /// one, and letting it run is exactly how a card that advertises nothing
  /// silently compiles whatever the conversation has become - the reported
  /// "2 device(s), 0 link(s)" card that built a 17-device lab.
  String? _buildBlockReason(ChatAction action) {
    if (action.kind != 'pkt_generate') return null;
    final plan = _lastIntent;
    if (plan == null) {
      return 'There is no plan on the table any more, so this card has '
          'nothing to compile. Describe the lab again.';
    }
    final stamped = (action.payload['revision'] ?? '').toString();
    if (stamped.isEmpty) {
      return 'I didn\'t build it: this card never recorded which plan it was '
          'written for, so there\'s nothing to trust it against. Ask me to '
          'build the current plan and I\'ll write a fresh card for it '
          '(right now it\'s ${HumanLanguage.list([HumanLanguage.count(plan.nodes.length, 'device'), HumanLanguage.count(plan.links.length, 'link')])}).';
    }
    if (stamped != plan.revision) {
      return 'I didn\'t build it: this card was written for an earlier version '
          'of the plan, '
          'and the network has changed since. It now has '
          '${HumanLanguage.list([HumanLanguage.count(plan.nodes.length, 'device'), HumanLanguage.count(plan.links.length, 'link')])}. Ask me to build the current plan instead of clicking this card.';
    }
    final stampedBuildRevision = (action.payload['buildRevision'] ?? '')
        .toString();
    if (stampedBuildRevision.isEmpty) {
      return 'Not built: this older card does not record the drawing and '
          'positions it was written for. Ask me to build the current plan '
          'for a fresh card.';
    }
    if (stampedBuildRevision != plan.buildRevision) {
      return 'Not built: the drawing or device positions changed after this '
          'card was written. Ask me to build the current plan instead.';
    }
    final rawIdentity = action.payload['actionIdentity'];
    if (rawIdentity != null) {
      try {
        if (BuildActionIdentity.fromJson(rawIdentity) !=
            _actionIdentity(plan)) {
          return 'Not built: the project, requirements, target or output changed after this card was written. Ask for a fresh build.';
        }
      } on FormatException {
        return 'Not built: this card has an invalid action identity. Ask for a fresh build.';
      }
    } else if (_currentRequirements.isNotEmpty) {
      return 'Not built: this older card does not record the current requirements. Ask for a fresh build.';
    }
    if (!_hasChosenNetworkDesign(plan)) {
      return 'Choose a network design before continuing.';
    }
    final blocking = _blockingFindings(plan);
    if (blocking.isNotEmpty) {
      return 'I didn\'t build it: the plan still has '
          '${HumanLanguage.count(blocking.length, 'problem')} that would be '
          'baked into the .pkt. Fix these first, then ask me to build it.\n\n'
          '${blocking.map((issue) => HumanLanguage.findingLine(issue.severity, issue.message)).join('\n')}';
    }
    return null;
  }

  bool _hasChosenNetworkDesign(NetworkIntent? plan) =>
      plan != null &&
      plan.notes.any((note) => LayoutRequest.styleFromNote(note).isNotEmpty);

  String _chosenNetworkDesign(NetworkIntent? plan) {
    if (plan == null) return '';
    for (final note in plan.notes) {
      final style = LayoutRequest.styleFromNote(note);
      if (style.isNotEmpty) return style;
    }
    return '';
  }

  /// Would a repair run actually change the standing plan?
  ///
  /// The button over a blocked card promises "one tap fixes what can be
  /// fixed". When nothing can be fixed that promise is false, and the tap
  /// lands on the same findings - which is how "fix the plan" became a
  /// button that did nothing no matter how often it was pressed. Repairs are
  /// deterministic and cheap, so the question is answered honestly rather
  /// than assumed.
  bool _repairWouldHelp() {
    final plan = _lastIntent;
    if (plan == null || plan.nodes.isEmpty) return false;
    return PlanRepairService.repair(plan, target: _target).changes.isNotEmpty;
  }

  /// The "which file did you mean?" answer, shared by the online and keyless
  /// paths so the choice is offered the same way either way.
  ChatMessage _fileChoiceTurn(
    String text, {
    String path = '',
    String name = '',
  }) {
    final resolvedPath = path.trim().isEmpty ? _artifactPath : path.trim();
    final resolvedName = name.trim().isEmpty ? _artifactName : name.trim();
    final shownName = resolvedName.isEmpty
        ? resolvedPath.split(RegExp(r'[/\\]')).last
        : resolvedName;
    final intent = _lastIntent;
    final blocking = _blockingFindings(intent).length;
    return ChatMessage(
      role: 'model',
      text: FileEditIntentReader.choiceText(
        shownName,
        devices: intent?.nodes.length ?? 0,
        links: intent?.links.length ?? 0,
        writtenAt: _artifactUpdatedAt,
      ),
      createdAt: DateTime.now().toIso8601String(),
      actions: FileEditIntentReader.choiceActions(
        path: resolvedPath,
        name: shownName,
        devices: intent?.nodes.length ?? 0,
        links: intent?.links.length ?? 0,
        revision: intent?.revision ?? '',
        project: intent?.projectName ?? '',
        blocking: blocking,
      ),
    );
  }

  /// The drawing a file was written with, from the note this app saved beside
  /// it ("layout: wide"). Empty when the file predates the note.
  String _layoutStyleOf(String path) {
    for (final file in _state.knownArtifacts) {
      if (file.path == path) {
        final style = LayoutRequest.styleFromNote(file.note);
        if (style.isNotEmpty) return style;
      }
    }
    final current = _layout['style'];
    return current is String ? current : 'tree';
  }

  /// The drawing the file on the table has, as the note every reader in the
  /// app understands. Built from what the ENGINE reported it used, not from
  /// what was asked for, so the note can never claim a picture the file does
  /// not have.
  String _layoutNote() {
    final style = '${_layout['style'] ?? 'tree'}';
    final zones = <LayoutZoneRequest>[];
    final raw = _layout['zones'];
    if (raw is List) {
      for (final zone in raw) {
        if (zone is! Map) continue;
        final names = ((zone['side'] as List?) ?? const <dynamic>[])
            .map((e) => '$e')
            .where((e) => e.trim().isNotEmpty)
            .toList();
        if (names.isEmpty) continue;
        zones.add(
          LayoutZoneRequest(names: names, edge: '${zone['edge'] ?? ''}'),
        );
      }
    }
    if (zones.isNotEmpty) {
      return LayoutRequest.noteFor(style, zones: zones);
    }
    final side = ((_layout['side'] as List?) ?? const <dynamic>[])
        .map((e) => '$e')
        .where((e) => e.trim().isNotEmpty)
        .toList();
    return LayoutRequest.noteFor(
      style,
      sideNames: side,
      sideEdge: '${_layout['sideEdge'] ?? 'left'}',
    );
  }

  /// Redraw the file this conversation produced: same network, different
  /// picture.
  ///
  /// The layout is compiled in, not applied on top: the engine places every
  /// device when it writes the file, so "make it look better" without a
  /// different drawing would rewrite the identical coordinates - which is
  /// exactly what made the app look like it was ignoring the request.
  Future<void> _redrawPkt(LayoutRequest request) async {
    final target = _artifactPath.trim().isNotEmpty
        ? _artifactPath
        : (_state.knownArtifacts.isEmpty
              ? ''
              : _state.knownArtifacts.first.path);
    final name = target.trim().isEmpty
        ? _artifactName
        : target.split(RegExp(r'[/\\]')).last;
    // What the plan will actually park, resolved against the plan itself. The
    // reader only knows the words; this is where "the servers" becomes names,
    // and an empty list is a request about devices this plan does not have.
    final parked = _lastIntent == null
        ? const <LayoutZone>[]
        : _resolveZones(request);
    if (parked.isEmpty && request.isGrouped) {
      _setState(() {
        _busy = false;
        _status = '';
        _messages = [
          ..._messages,
          ChatMessage(
            role: 'model',
            text:
                'I did not move anything, because this plan has no '
                '**${_requestedDevices(request)}** to move'
                '${request.guessedSide ? ' - and you did not say which devices you meant' : ''}. '
                'Tell me what to move ("move the routers to the right") and '
                'I will redraw it.',
            createdAt: DateTime.now().toIso8601String(),
            source: AiStatus.plannerSource,
          ),
        ];
        _quickReplies = LayoutRequest.optionsFor('tree');
      });
      _jumpToEnd();
      return;
    }
    if (target.trim().isEmpty) {
      // Nothing to redraw yet: persist the drawing choice on the current plan
      // and finish this request here. Sending it through the generic planner
      // again would discard the layout note or offer a build for a layout-only
      // request.
      final previousIntent = _lastIntent;
      final previousIntentJson = _state.intentJson;
      final previousLastBrief = _state.lastBrief;
      final previousBriefJson = _state.briefJson;
      final previousOutcomeJson = _state.requestOutcomeJson;
      final previousLayout = Map<String, dynamic>.from(_layout);
      _rememberLayout(request, parked);
      final mem = _memory;
      if (mem != null && mem.ready) {
        try {
          await mem.setSessionState(_conversation, _state.encode());
        } catch (_) {
          _lastIntent = previousIntent;
          _layout = previousLayout;
          _state
            ..intentJson = previousIntentJson
            ..lastBrief = previousLastBrief
            ..briefJson = previousBriefJson
            ..requestOutcomeJson = previousOutcomeJson;
          await _appendOfflineAnswer(
            'I could not save that drawing choice, so the previous plan was kept.',
          );
          return;
        }
      }
      final temporaryNote = mem == null || !mem.ready
          ? '\n\nThis conversation is temporary because local storage is unavailable.'
          : '';
      await _appendOfflineAnswer(
        'There is no .pkt yet, so nothing was redrawn. I have noted the '
        'drawing as **${request.style}** — ${request.describe()}; the next '
        'file you build will use it.$temporaryNote',
      );
      if (mounted) {
        _setState(() => _quickReplies = _layoutQuickReplies(request.style));
      }
      return;
    }
    _setState(() {
      _busy = true;
      _status = 'Redrawing $name (${request.style})...';
    });
    _jumpToEnd();
    _rememberLayout(request, parked);
    final edited = _lastIntent;
    final result = await _compilePkt(
      inPlacePath: target,
      expectedRevision: edited?.revision ?? '',
      layout: request.toPayload(),
    );
    if (!mounted) return;
    // Only claim what was actually asked for. The old wording asserted a
    // rationale ("you already had the default, so I redrew it as X") for any
    // non-explicit turn, including a placement request it had quietly ignored
    // - which is how a redraw that did the wrong thing read as a redraw that
    // did something.
    final why = request.explicitStyle
        ? 'Redrew the diagram as **${request.style}** — ${request.describe()}'
        : 'You did not name a drawing, so I picked a different one: '
              '**${request.style}** — ${request.describe()}';
    final guessedNote = request.guessedSide
        ? '\n\nYou said "to the side" without saying which devices, so I moved '
              'the ${request.sideKinds.join(' and ')}. Name a different set and '
              'I will redraw it.'
        : '';
    _setState(() {
      _busy = false;
      _status = '';
      _messages = [
        ..._messages,
        ChatMessage(
          role: 'model',
          text: result.actions.any((a) => a.kind == 'pkt_open')
              ? '$why.\n\n'
                    'The network itself is untouched: the same devices, the same '
                    'links, the same configuration - only where they sit on the '
                    'canvas changed.$guessedNote\n\n${result.text}'
              : 'Drawing choice kept in the plan.\n\n${result.text}',
          createdAt: DateTime.now().toIso8601String(),
          actions: <ChatAction>[
            if (_lastIntent != null)
              ChatAction(
                kind: 'layout_preview',
                summary: 'Preview the drawing before opening Packet Tracer',
                payload: <String, dynamic>{'style': request.style},
              ),
            ...result.actions,
          ],
          // The engine's own work, not a model's words - said once, on the
          // turn, instead of in the prose.
          source: AiStatus.plannerSource,
        ),
      ];
      _quickReplies = _layoutQuickReplies(request.style);
    });
    _jumpToEnd();
  }

  /// The devices a request named, in the user's own words, for a message that
  /// has to explain which devices it could not find.
  String _requestedDevices(LayoutRequest request) {
    final kinds = <String>[
      if (request.sideKinds.isNotEmpty) ...request.sideKinds,
      for (final zone in request.zones) ...zone.kinds,
    ];
    final names = <String>[
      if (request.sideNames.isNotEmpty) ...request.sideNames,
      for (final zone in request.zones) ...zone.names,
    ];
    final parts = <String>[
      if (kinds.isNotEmpty) kinds.join(' and '),
      if (names.isNotEmpty) names.join(' and '),
    ];
    return parts.isEmpty ? 'such devices' : parts.join(' or ');
  }

  /// Every group the request sends to an edge, resolved to real device names.
  List<LayoutZone> _resolveZones(LayoutRequest request) {
    final intent = _lastIntent;
    if (intent == null) return const <LayoutZone>[];
    if (request.zones.isNotEmpty) {
      return <LayoutZone>[
        for (final zone in request.zones)
          LayoutZone(
            resolveSideNames(intent, kinds: zone.kinds, names: zone.names),
            edge: zone.edge,
          ),
      ].where((z) => z.side.isNotEmpty).toList();
    }
    final single = resolveSideNames(
      intent,
      kinds: request.sideKinds,
      names: request.sideNames,
    );
    return single.isEmpty
        ? const <LayoutZone>[]
        : <LayoutZone>[LayoutZone(single, edge: request.sideEdge)];
  }

  /// Keep the chosen drawing on the plan itself, not only in this screen's
  /// memory. Without this the choice survived the next edit but not the next
  /// rebuild from another screen, and the lab silently went back to site trees.
  void _rememberLayout(LayoutRequest request, List<LayoutZone> parked) {
    // A drawing the user NAMED becomes their usual one, so the next network
    // starts from it. A vague "make it prettier" cycle and a guessed grouped
    // layout stay with this plan only: neither was a choice.
    if (request.explicitStyle && !request.guessedSide) {
      unawaited(LayoutPreferenceService.rememberStyle(request.style));
    }
    final intent = _lastIntent;
    _layout = <String, dynamic>{
      ...request.toPayload(),
      if (parked.length == 1) ...<String, dynamic>{
        'side': parked.first.side,
        'sideEdge': parked.first.edge,
      },
      if (parked.length > 1)
        'zones': <Map<String, dynamic>>[
          for (final zone in parked)
            <String, dynamic>{'side': zone.side, 'edge': zone.edge},
        ],
    };
    if (intent == null) return;
    final cleaned = [
      for (final n in intent.notes)
        if (!n.toLowerCase().startsWith('layout:')) n,
    ];
    _lastIntent = intent.copyWith(
      // "Use this layout" means the drawing becomes this one. Every saved
      // coordinate goes: the app has no notion of a pinned device, so a
      // coordinate kept here would be one the chosen style never gets to
      // arrange, and on a plan with a full saved drawing the gallery would
      // change nothing but a note.
      layout: const <String, Offset?>{},
      notes: <String>[
        ...cleaned,
        if (parked.isEmpty)
          LayoutRequest.noteFor(request.style)
        else
          LayoutRequest.noteFor(
            request.style,
            zones: <LayoutZoneRequest>[
              for (final zone in parked)
                LayoutZoneRequest(names: zone.side, edge: zone.edge),
            ],
          ),
      ],
    );
    _state
        .withLastBrief(_lastBrief)
        .withIntentJson(jsonEncode(_lastIntent!.toJson(includeSecrets: false)));
  }

  /// The chips under a redraw answer: the other drawings, plus a way to SEE
  /// this one. A drawing nobody can look at before opening Packet Tracer is
  /// the other half of "it just returned the normal one".
  List<String> _layoutQuickReplies(String style) => <String>[
    'Preview this drawing',
    ...LayoutRequest.optionsFor(style),
  ];

  /// Opens only the design picker. Build requests use this path so selecting
  /// a drawing never creates or rewrites a file as a side effect.
  Future<bool> _chooseNetworkDesignOnly() async {
    final intent = _lastIntent;
    if (intent == null || intent.nodes.isEmpty) return false;
    if (PacketTracerModelCompatibility.unsupportedExactModels(
      intent,
    ).isNotEmpty) {
      final group = PacketTracerModelCompatibility.unsupportedExactModels(
        intent,
      ).first;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(PacketTracerModelCompatibility.question(group))),
      );
      return false;
    }
    final chosen = _chosenNetworkDesign(intent);
    final current = chosen.isEmpty ? '${_layout['style'] ?? 'tree'}' : chosen;
    final effective = PacketTracerAdapter.resolveLayoutForEngine(
      intent,
      _layout.isEmpty
          ? PacketTracerAdapter.intentLayoutFromNotes(intent)
          : _layout,
    );
    final zones = <LayoutZone>[
      for (final zone in (effective['zones'] as List? ?? const []))
        if (zone is Map)
          LayoutZone(
            (zone['side'] as List? ?? const []).map((e) => '$e').toList(),
            edge: '${zone['edge'] ?? zone['sideEdge'] ?? 'left'}',
          ),
    ];
    final side = (effective['side'] as List? ?? const <dynamic>[])
        .map((e) => '$e')
        .toList();
    if (zones.isEmpty && side.isNotEmpty) {
      zones.add(LayoutZone(side, edge: '${effective['sideEdge'] ?? 'left'}'));
    }
    final picked = await LayoutGalleryScreen.show(
      context,
      intent: intent,
      currentStyle: LayoutRequest.allStyles.contains(current)
          ? current
          : 'tree',
      side: side.isEmpty ? const <String>['server'] : side,
      zones: zones,
    );
    if (!mounted || picked == null) return false;
    final parked = picked == 'grouped'
        ? zones.isEmpty
              ? <LayoutZone>[
                  const LayoutZone(['server'], edge: 'left'),
                ]
              : zones
        : <LayoutZone>[];
    _setState(() {
      _rememberLayout(
        LayoutRequest(style: picked, explicitStyle: true),
        parked
            .map(
              (zone) => LayoutZone(
                resolveSideNames(intent, kinds: zone.side, names: zone.side),
                edge: zone.edge,
              ),
            )
            .toList(),
      );
    });
    final mem = _memory;
    if (mem != null && mem.ready) {
      try {
        await mem.setSessionState(_conversation, _state.encode());
      } catch (_) {}
    }
    if (!mounted) return false;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text('Design selected: $picked.'),
        duration: const Duration(seconds: 2),
      ),
    );
    return true;
  }

  /// Opens the gallery on the drawing the plan would be built with, seeded
  /// with the style this conversation is on. Returns false when there is no
  /// plan, because a preview of nothing is worse than saying so.
  Future<bool> _previewLayout(String style) async {
    final intent = _lastIntent;
    if (intent == null || intent.nodes.isEmpty) return false;
    final parked = ((_layout['side'] as List?) ?? const <dynamic>[])
        .map((e) => '$e')
        .where((e) => e.trim().isNotEmpty)
        .toList();
    final current = style.isEmpty
        ? '${_layout['style'] ?? PacketTracerAdapter.intentLayoutFromNotes(intent)['style'] ?? 'tree'}'
        : style;
    final effective = PacketTracerAdapter.resolveLayoutForEngine(
      intent,
      _layout.isEmpty
          ? PacketTracerAdapter.intentLayoutFromNotes(intent)
          : _layout,
    );
    final zones = <LayoutZone>[
      for (final zone in (effective['zones'] as List? ?? const []))
        if (zone is Map)
          LayoutZone(
            (zone['side'] as List? ?? const []).map((e) => '$e').toList(),
            edge: '${zone['edge'] ?? zone['sideEdge'] ?? 'left'}',
          ),
    ];
    final side = (effective['side'] as List? ?? parked)
        .map((e) => '$e')
        .toList();
    if (zones.isEmpty && side.isNotEmpty) {
      zones.add(LayoutZone(side, edge: '${effective['sideEdge'] ?? 'left'}'));
    }
    final picked = await LayoutGalleryScreen.show(
      context,
      intent: intent,
      currentStyle: LayoutRequest.allStyles.contains(current)
          ? current
          : 'tree',
      side: side.isEmpty ? const <String>['server'] : side,
      zones: zones,
    );
    if (!mounted) return true;
    // The pick is the choice: whatever style came back from the gallery is
    // what the next build draws. Dropping the return value here used to
    // mean a preview pick silently changed nothing - the user picked a
    // design and the build ignored them.
    if (picked == null) return true;
    final parkedForPick = picked == 'grouped'
        ? (zones.isEmpty
              ? <LayoutZone>[
                  const LayoutZone(['server'], edge: 'left'),
                ]
              : zones)
        : <LayoutZone>[];
    _setState(() {
      _rememberLayout(
        LayoutRequest(style: picked, explicitStyle: true),
        parkedForPick
            .map(
              (zone) => LayoutZone(
                resolveSideNames(intent, kinds: zone.side, names: zone.side),
                edge: zone.edge,
              ),
            )
            .toList(),
      );
    });
    final mem = _memory;
    if (mem != null && mem.ready) {
      try {
        await mem.setSessionState(_conversation, _state.encode());
      } catch (_) {}
    }
    if (!mounted) return true;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text('Layout set to "$picked" - the next build uses it.'),
        duration: const Duration(seconds: 2),
      ),
    );
    return true;
  }

  /// Rewrite the file this conversation produced, keeping a backup.
  ///
  /// This is what "edit it" runs: the same plan, written over the same file,
  /// with the sidecar keeping the previous generation beside it.
  Future<void> _editPktInPlace(String path) async {
    if (!mounted) return;
    final knownName = _state.knownArtifacts
        .where((f) => f.path == path)
        .map((f) => f.name)
        .firstWhere((n) => n.trim().isNotEmpty, orElse: () => '');
    // The file being rewritten, named. An answer that says only "editing the
    // file" leaves the user guessing which one, and the point of an edit is
    // that it lands in a file they already have.
    final target = knownName.isNotEmpty
        ? knownName
        : (_artifactName.isEmpty
              ? path.split(RegExp(r'[/\\]')).last
              : _artifactName);
    _setState(() {
      _busy = true;
      _status = 'Editing $target (a backup is kept)...';
    });
    _jumpToEnd();
    // What this edit changes, in the user's own terms, taken from the plan
    // before and after: an edit that landed nothing must not look like one
    // that did, and the user asked for a focused change to a network they
    // already have.
    final edited = _lastIntent;
    final delta = edited == null
        ? ''
        : NetworkIntent.planChangeSummary(_previousIntent, edited);
    // An in-place rewrite destroys the file the user already has, so it is
    // held to the same rule as a build card: the plan it writes must be the
    // plan the request was about.  Compiling a plan that had since moved on
    // would overwrite their file with something they never asked for.
    final result = await _compilePkt(
      inPlacePath: path,
      expectedRevision: edited?.revision ?? '',
    );
    if (!mounted) return;
    _setState(() {
      _busy = false;
      _status = '';
      _messages = [
        ..._messages,
        ChatMessage(
          role: 'model',
          text: !result.actions.any((a) => a.kind == 'pkt_open')
              ? result.text
              : delta.isEmpty
              ? 'Editing the file in place: `$target`. The lab itself is '
                    'unchanged.\n\n${result.text}'
              : 'Editing the file in place: `$target`. Change applied: '
                    '$delta.\n\n${result.text}',
          createdAt: DateTime.now().toIso8601String(),
          actions: result.actions,
          source: AiStatus.plannerSource,
        ),
      ];
    });
    _jumpToEnd();
    final mem = _memory;
    if (mem != null && mem.ready) {
      try {
        await mem.setSessionState(_conversation, _state.encode());
      } catch (_) {}
    }
  }

  /// Build the standing plan from a place that has no card of its own (a slash
  /// command, the Capture sheet). The card is minted for the plan that stands
  /// right now, so the same version check and the same blocking-finding check
  /// run - the quick paths do not bypass the gate.
  /// Give the standing plan as instructions, not a file.
  /// Review a pasted running-config: plain-English sections and the classic
  /// mistakes, each with its reason. Deterministic and offline, so the same
  /// paste gets the same review with or without a key - and the standing
  /// plan is never touched by interface lines the parser would have counted
  /// as devices.
  Future<void> _reviewConfigPaste(String text) async {
    final ask = _makeUserTurn(text, const []);
    _state.observe(ask).withIntent(_lastIntent);
    await _commitUserTurn(ask);
    final review = ConfigExplainer.explain(text);
    // When a plan is standing, also compare the paste with it: the same
    // deterministic check Diagnose & Fix runs, answered in chat with the
    // paste-ready commands. The plan itself is never modified here.
    final plan = _lastIntent;
    final drift = plan != null && plan.nodes.isNotEmpty
        ? ConfigDriftService.compare(
            plan,
            deviceName: review.device,
            pastedConfig: text,
          )
        : null;
    final unknownDevice =
        drift != null &&
        drift.findings.length == 1 &&
        drift.findings.single.area == 'device';
    final closing = drift != null && !drift.inSync && !unknownDevice
        ? 'Review each suggested command before applying it on the device, '
              'then paste a fresh `show running-config` to check again.'
        : review.findings.isEmpty
        ? 'Ask about any line you do not understand, or say "build a lab like '
              'this" and I will plan it.'
        : 'Ask about any finding, or say "build a lab like this" and I will '
              'plan the corrected version.';
    if (!mounted) return;
    _setState(() {
      _messages = [
        ..._messages,
        ChatMessage(
          role: 'model',
          text: '',
          createdAt: DateTime.now().toIso8601String(),
          source: AiStatus.plannerSource,
        ),
      ];
    });
    _jumpToEnd();
    final answer = ChatMessage(
      role: 'model',
      text: [
        review.toMarkdown(),
        if (drift != null) drift.toMarkdown(),
        closing,
      ].join('\n\n'),
      createdAt: DateTime.now().toIso8601String(),
      source: AiStatus.plannerSource,
    );
    _state.observe(answer);
    _revealAnswer(
      _messages.last,
      answer.text,
      onDone: () async {
        final mem = _memory;
        if (mem == null || !mem.ready) return;
        try {
          await mem.logChat(answer, conversation: _conversation);
          await mem.setSessionState(_conversation, _state.encode());
        } catch (_) {}
      },
    );
  }

  Future<void> _guideCurrentPlan() async {
    final plan = _lastIntent;
    if (plan == null || plan.nodes.isEmpty) {
      _appendSystem(
        'There is no plan to explain yet. Describe the network first - for '
        'example "2 routers, 3 switches and 12 PCs" - and then ask for the '
        'build steps.',
      );
      return;
    }
    await _openBuildGuide(plan);
  }

  /// Open the guide card's plan, refusing a card written for another revision.
  Future<String> _showBuildGuide(ChatAction action) async {
    final plan = _lastIntent;
    if (plan == null || plan.nodes.isEmpty) {
      return 'There is no plan to explain yet.';
    }
    final stamped = (action.payload['revision'] ?? '').toString();
    if (stamped.isNotEmpty && stamped != plan.revision) {
      return 'The plan has changed since this card was written, so the guide '
          'would describe a different network. Ask for the build steps again.';
    }
    await _openBuildGuide(plan);
    return 'Build guide shown.';
  }

  /// Write the guide to the documents folder as Markdown, and return the
  /// path - or null when writing failed. The dialog closes either way: the
  /// copy path never depended on a file existing.
  ///
  /// The name follows the same network naming the .pkt builds use, so a
  /// guide and its compiled file sort together in the folder.
  Future<String?> _saveGuideFile(NetworkIntent plan, String guide) async {
    try {
      // networkFileName answers the .pkt NAME (extension included); the
      // guide borrows the stem only, so the pair still sorts together.
      final base = BuildArtifactService.networkFileName(
        plan: plan,
        brief: _lastBrief,
        taken: {for (final a in _state.knownArtifacts) a.name, ..._builtNames},
      ).replaceAll(RegExp(r'\.pkt$'), '');
      final dir = await getApplicationDocumentsDirectory();
      final outDir = Directory('${dir.path}${Platform.pathSeparator}output');
      await outDir.create(recursive: true);
      var path = '${outDir.path}${Platform.pathSeparator}guide-$base.md';
      var n = 2;
      while (File(path).existsSync()) {
        path = '${outDir.path}${Platform.pathSeparator}guide-$base-$n.md';
        n++;
      }
      await File(path).writeAsString(guide, flush: true);
      return path;
    } catch (_) {
      return null;
    }
  }

  /// Export the lab report: plan, design review, builds with their
  /// verification notes, the offline scan, and the build guide, as one
  /// Markdown file beside the .pkt files. The report invents nothing -
  /// every section comes from a generator that already ran for the user.
  Future<void> _exportLabReport() async {
    const askText = 'export a lab report';
    final ask = _makeUserTurn(askText, const []);
    _state.observe(ask).withIntent(_lastIntent);
    await _commitUserTurn(ask);
    if (!mounted) return;
    final plan = _lastIntent;
    if (plan == null || plan.nodes.isEmpty) {
      _appendSystem(
        'There is no plan to report on yet. Describe the network first - '
        'the report assembles the plan, its review, the builds and the '
        'scan, so there has to be one.',
      );
      return;
    }
    String body;
    try {
      body = LabReport.markdown(
        intent: plan,
        target: _target,
        artifacts: [
          for (final f in _state.knownArtifacts) (name: f.name, note: f.note),
        ],
        scanAnalysis: PktAnalysisChat.decode(_state.captureAnalysisJson),
      );
    } catch (e) {
      _appendSystem('Could not compose the report: $e');
      return;
    }
    final path = await _saveReportFile(plan, body);
    _appendSystem(
      path == null
          ? 'The report was composed but could not be saved as a file. '
                'Nothing was lost - ask again after freeing disk space.'
          : '**Lab report saved: `$path`**\n\nIt carries the plan, the '
                'design review, every build with its verification note, the '
                'offline scan findings, and the full build guide - the one '
                'file to hand in or share.',
    );
  }

  /// Write the report under the documents output folder, named for the
  /// network the same way the .pkt and the guide are.
  Future<String?> _saveReportFile(NetworkIntent plan, String body) async {
    try {
      final base = BuildArtifactService.networkFileName(
        plan: plan,
        brief: _lastBrief,
        taken: {for (final a in _state.knownArtifacts) a.name, ..._builtNames},
      ).replaceAll(RegExp(r'\.pkt$'), '');
      final dir = await getApplicationDocumentsDirectory();
      final outDir = Directory('${dir.path}${Platform.pathSeparator}output');
      await outDir.create(recursive: true);
      var path = '${outDir.path}${Platform.pathSeparator}report-$base.md';
      var n = 2;
      while (File(path).existsSync()) {
        path = '${outDir.path}${Platform.pathSeparator}report-$base-$n.md';
        n++;
      }
      await File(path).writeAsString(body, flush: true);
      return path;
    } catch (_) {
      return null;
    }
  }

  /// Render the guide in a copyable dialog: read it, tick steps off the
  /// verification checklist, copy it, or save it as a Markdown file. No
  /// .pkt is ever written by this path.
  ///
  /// The checklist ticks persist per plan revision in the session state, so
  /// a long build can be put down and picked up; the text copied or saved
  /// always reflects the ticks, because the markdown stays the one truth.
  Future<void> _openBuildGuide(NetworkIntent plan) async {
    final guide = BuildGuide.markdown(plan, target: _target);
    final checks = _guideChecksFor(plan.revision);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          // The text reflects the ticks: what is copied or saved carries
          // exactly the progress the user recorded.
          final rendered = BuildGuide.applyChecks(guide, checks);
          final items = BuildGuide.checklistItems(guide);
          return AlertDialog(
            title: Text(
              'Build guide - ${plan.projectName.trim().isEmpty ? 'network' : plan.projectName}',
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SelectableText(
                      rendered,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12.5,
                        height: 1.45,
                      ),
                    ),
                    if (items.isNotEmpty) ...[
                      const SizedBox(height: AppTheme.s8),
                      Text(
                        'Progress (saved with this conversation):',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      for (final item in items)
                        CheckboxListTile(
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          contentPadding: EdgeInsets.zero,
                          value: checks.contains(item),
                          title: Text(
                            item,
                            style: TextStyle(
                              decoration: checks.contains(item)
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                          onChanged: (ticked) {
                            setDialogState(() {
                              ticked == true
                                  ? checks.add(item)
                                  : checks.remove(item);
                            });
                            _persistGuideChecks(plan.revision, checks);
                          },
                        ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton.icon(
                onPressed: () => _copyMessage(rendered),
                icon: const Icon(Icons.copy_all_outlined, size: 18),
                label: const Text('Copy guide'),
              ),
              TextButton.icon(
                onPressed: () async {
                  final path = await _saveGuideFile(plan, rendered);
                  if (!dialogContext.mounted) return;
                  Navigator.of(dialogContext).pop();
                  _appendSystem(
                    path == null
                        ? 'The guide could not be saved as a file. The Copy '
                              'button still puts the whole thing on the '
                              'clipboard.'
                        : 'Guide saved as `$path` - it sits beside your .pkt '
                              'files and opens in any text editor.',
                  );
                },
                icon: const Icon(Icons.save_outlined, size: 18),
                label: const Text('Save to file'),
              ),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Done'),
              ),
            ],
          );
        },
      ),
    );
  }

  /// The checked checklist steps for one plan revision, or a fresh set.
  /// The set is LIVE: the dialog mutates it and [_persistGuideChecks]
  /// writes it back, so a tick survives a reopen.
  Set<String> _guideChecksFor(String revision) {
    if (_state.guideChecksJson.trim().isEmpty) return <String>{};
    try {
      final v = jsonDecode(_state.guideChecksJson);
      if (v is Map) {
        final list = (v[revision] as List?) ?? const [];
        return {for (final item in list) '$item'};
      }
    } catch (_) {}
    return <String>{};
  }

  /// Write the ticks back into the session state (and the store), keyed by
  /// the plan revision the guide was written for.
  Future<void> _persistGuideChecks(String revision, Set<String> checks) async {
    Map<String, dynamic> all = {};
    if (_state.guideChecksJson.trim().isNotEmpty) {
      try {
        final v = jsonDecode(_state.guideChecksJson);
        if (v is Map) all = Map<String, dynamic>.from(v);
      } catch (_) {}
    }
    if (checks.isEmpty) {
      all.remove(revision);
    } else {
      all[revision] = checks.toList();
    }
    _state.guideChecksJson = all.isEmpty ? '' : jsonEncode(all);
    final mem = _memory;
    if (mem != null && mem.ready) {
      try {
        await mem.setSessionState(_conversation, _state.encode());
      } catch (_) {}
    }
  }

  NetworkIntent _resolvePendingClarificationsWithDefaults(
    NetworkIntent plan, {
    bool defaultLayout = false,
  }) {
    var updated = plan;
    var nextBrief = _brief;
    var nextLastBrief = _lastBrief.trim();
    for (final id in List<String>.from(_state.pendingQuestionIds)) {
      BriefFact? fact;
      String? phrase;
      if (id == DesignBrief.routing) {
        final routerCount = updated.nodes
            .where((n) => n.type == 'router')
            .length;
        final protocol = routerCount >= 2 ? 'ospf' : 'static';
        fact = BriefFact(
          value: protocol,
          display: protocol == 'ospf' ? 'OSPF' : 'static routing',
          source: 'default',
          origin: BriefSource.plan,
        );
        phrase = protocol == 'ospf' ? 'use ospf' : 'static routing';
      } else if (id == DesignBrief.segmentation) {
        fact = const BriefFact(
          value: 'none',
          display: 'one flat network',
          source: 'default',
          origin: BriefSource.plan,
        );
        phrase = 'one flat network';
      } else if (id == DesignBrief.scale) {
        final pcCount = updated.nodes.where((n) => n.type == 'pc').length;
        final count = pcCount > 0 ? pcCount : 10;
        fact = BriefFact(
          value: '$count',
          display: '$count devices',
          source: 'default',
          origin: BriefSource.plan,
          quantityKind: QuantityKind.deviceInventory,
        );
      }
      if (fact == null) continue;
      final reconciled = ClarificationService.reconcilePlanWithFact(
        plan: updated,
        questionId: id,
        fact: fact,
        previousBrief: nextLastBrief,
      );
      if (reconciled != null) {
        updated = reconciled;
      }
      nextBrief = nextBrief.withFact(id, fact);
      if (phrase != null &&
          !nextLastBrief.toLowerCase().contains(phrase.toLowerCase())) {
        nextLastBrief = nextLastBrief.isEmpty
            ? phrase
            : '$nextLastBrief $phrase';
      }
    }
    if (defaultLayout && !_hasChosenNetworkDesign(updated)) {
      updated = updated.copyWith(notes: [...updated.notes, 'layout: tree']);
    }
    _brief = nextBrief;
    _lastBrief = nextLastBrief;
    _lastIntent = updated;
    _state = _state
      ..briefJson = jsonEncode(nextBrief.toJson())
      ..lastBrief = nextLastBrief
      ..intentJson = jsonEncode(updated.toJson(includeSecrets: false));
    _setPendingQuestionIds(const [], plan: updated);
    return updated;
  }

  Future<void> _buildCurrentPlan({
    bool keepBusy = false,
    String expectedRevision = '',
    bool continueAfterDesignSelection = false,
  }) async {
    final plan = _lastIntent;
    if (plan == null || plan.nodes.isEmpty) {
      _appendSystem(
        'There is no plan to compile yet. Describe the network you want first '
        '- for example "2 routers, 3 switches, 12 PCs and OSPF" - and then '
        'build it. No API key is needed for this.',
      );
      return;
    }
    if (expectedRevision.isNotEmpty && plan.revision != expectedRevision) {
      _appendSystem(
        'The requested build was skipped because the plan changed before it started.',
      );
      return;
    }
    if (!_hasChosenNetworkDesign(plan)) {
      await _chooseNetworkDesignOnly();
      if (!mounted) return;
      final chosen = _lastIntent;
      final style = _chosenNetworkDesign(chosen);
      if (chosen != null && style.isNotEmpty) {
        if (continueAfterDesignSelection) {
          await _buildPktFromPlan(_buildCardFor(chosen), keepBusy: keepBusy);
          return;
        }
        _setState(() {
          _messages = [
            ..._messages,
            ChatMessage(
              role: 'model',
              text:
                  'Design selected. The build action is ready for **$style**.',
              createdAt: DateTime.now().toIso8601String(),
              actions: _planActions(chosen),
              source: AiStatus.plannerSource,
            ),
          ];
        });
      } else {
        _appendSystem(
          'Choose a network design to continue. Nothing was built.',
        );
      }
      _jumpToEnd();
      return;
    }
    await _buildPktFromPlan(_buildCardFor(plan), keepBusy: keepBusy);
  }

  /// Compile the plan a build card was written for.
  ///
  /// The card carries both the semantic revision and drawing revision it was
  /// created against. The build refuses when either is stale: clicking an old
  /// card must never quietly compile a different network or layout than the
  /// card described.
  Future<void> _buildPktFromPlan(
    ChatAction action, {
    bool keepBusy = false,
  }) async {
    if (!mounted) return;
    if (_buildInFlight) {
      _appendSystem(
        'A build is already running for this plan. Wait for it to finish, '
        'then start another build if you still need one.',
      );
      return;
    }
    final blocked = _buildBlockReason(action);
    if (blocked != null) {
      _setState(() {
        if (!keepBusy) _busy = false;
        _status = keepBusy ? 'Preparing requested outputs...' : '';
        _messages = [
          ..._messages,
          ChatMessage(
            role: 'model',
            text: blocked,
            createdAt: DateTime.now().toIso8601String(),
          ),
        ];
      });
      _jumpToEnd();
      return;
    }
    final buildIdentity = _actionIdentity(_lastIntent!);
    _buildInFlight = true;
    try {
      _setState(() {
        _busy = true;
        _status = 'Compiling the plan into a .pkt (no Packet Tracer)...';
      });
      _jumpToEnd();
      final result = await _compilePkt(
        expectedRevision: (action.payload['revision'] ?? '').toString(),
        expectedBuildRevision: (action.payload['buildRevision'] ?? '')
            .toString(),
      );
      if (!_actionIsCurrent(buildIdentity)) return;
      await _appendOfflineAnswer(
        result.text,
        actions: result.actions,
        keepBusy: keepBusy,
      );
      if (!_actionIsCurrent(buildIdentity)) return;
      _setState(() {
        // A failed build must leave the user holding fix suggestions they can
        // tap - the error alone was a dead end ("Fix the plan" existed as a
        // button only on the blocked-build card, never on an engine failure).
        if (result.text.startsWith('I could not build')) {
          _quickReplies = [
            'fix the plan',
            'add a router',
            'add another switch',
          ];
        }
      });
      _jumpToEnd();
    } finally {
      _buildInFlight = false;
    }
  }

  /// The work behind [_buildPktFromPlan]: returns what to say and which
  /// follow-up actions the answer earned. Never throws - a failure is a
  /// message, because a stack trace in the chat helps nobody.
  ///
  /// [inPlace] rewrites the file this conversation already produced (keeping a
  /// timestamped backup first) instead of writing a new one, which is the
  /// difference between "edit it" and "make me another".
  Future<({String text, List<ChatAction> actions})> _compilePkt({
    String inPlacePath = '',
    String expectedRevision = '',
    String expectedBuildRevision = '',
    Map<String, dynamic>? layout,
  }) async {
    // The drawing this conversation is using. Sticky on purpose: a user who
    // asked for a compact diagram does not want the next edit to silently go
    // back to the default one. EMPTY is not a choice - an empty map handed
    // downstream reads as "the user picked tree", and a note-stamped gallery
    // pick upstream would never be consulted.
    final drawing = layout ?? (_layout.isEmpty ? null : _layout);
    final intent = _lastIntent;
    if (intent == null) {
      // An edit with no plan behind it is the one case where saying nothing
      // about the file is worse than saying the awkward thing: the file is
      // there, this conversation just does not remember what is inside it, and
      // overwriting it from a guess would throw away devices, links and
      // addressing nobody can see from here.
      final name = inPlacePath.trim().isEmpty
          ? ''
          : inPlacePath.split(RegExp(r'[/\\]')).last;
      if (name.isNotEmpty) {
        return (
          text: FileEditIntentReader.noPlanText(name),
          actions: const <ChatAction>[],
        );
      }
      return (
        text:
            'There is no plan to compile yet.\n\n'
            'Describe the network you want - for example "2 routers, 3 '
            'switches, 12 PCs and OSPF" - and then build it. No API key is '
            'needed for this.',
        actions: const <ChatAction>[],
      );
    }
    final buildIdentity = _actionIdentity(intent);
    final buildRequirements = _currentRequirements;
    final buildOutcome = _recordedOutcome;
    // The card the user pressed names the plan version it was written for.
    // Compiling a different one would mean the file, the counts on the card
    // and the plan on the table all describe different networks.
    if (expectedRevision.isNotEmpty && expectedRevision != intent.revision) {
      return (
        text:
            'I didn\'t build this. The card you pressed was written for plan '
            'rev $expectedRevision; the plan is now rev ${intent.revision} '
            '(${HumanLanguage.list([HumanLanguage.count(intent.nodes.length, 'device'), HumanLanguage.count(intent.links.length, 'link')])}). Ask me to build the current plan and I\'ll compile exactly '
            'that - I won\'t compile a different network than the card '
            'promised.',
        actions: const <ChatAction>[],
      );
    }
    if (expectedBuildRevision.isNotEmpty &&
        expectedBuildRevision != intent.buildRevision) {
      return (
        text:
            'I did not build this. The drawing or device positions changed '
            'after this card was written. Ask me to build the current plan '
            'and I will compile that snapshot.',
        actions: const <ChatAction>[],
      );
    }
    // A plan the validator rejects must not be compiled on its way to a real
    // device: the file would carry the same mistakes the report describes, and
    // the report is exactly what a test is judged on.
    final blocking = _blockingFindings(intent);
    if (blocking.isNotEmpty) {
      final errors = blocking
          .where((i) => i.severity == 'error')
          .map((i) => '- ${i.message}')
          .toList();
      final warnings = blocking
          .where((i) => i.severity == 'warning')
          .map((i) => '- ${i.message}')
          .toList();
      return (
        text:
            'I didn\'t build it yet: the plan still has '
            '${HumanLanguage.count(blocking.length, 'finding')} that would end '
            'up in the .pkt.\n\n'
            '${errors.isEmpty ? '' : '**Errors**\n${errors.join('\n')}\n\n'}'
            '${warnings.isEmpty ? '' : '**Warnings**\n${warnings.join('\n')}\n\n'}'
            'Fix these in the brief (or in the network inspector) and ask me '
            'to build it again.',
        actions: const <ChatAction>[],
      );
    }
    final approved = await PktBuildReview.show(
      context,
      plan: intent,
      readiness: _readiness(intent),
      replacingFile: inPlacePath.trim().isNotEmpty,
      arabic: BidiText.isRtl(_lastBrief) ? true : null,
    );
    if (!approved) {
      return (
        text: 'Build cancelled before writing. No .pkt was created or changed.',
        actions: const <ChatAction>[],
      );
    }
    if (!_actionIsCurrent(buildIdentity)) {
      return (
        text:
            'Build stopped because the reviewed project or request changed. No file was written.',
        actions: const <ChatAction>[],
      );
    }
    final svc = _engine();
    // A phone builds with the bundled template library by default (see
    // SettingsService.preferOnDevicePkt); a desktop keeps the engine first,
    // because its builds also drive the Packet Tracer window. When the
    // on-device route cannot run here - no library and no seed - an engine
    // that IS answering still gets the job, and one that is not gets a word
    // in below.
    final preferOnDevice =
        _settings?.preferOnDevicePkt ?? SettingsService.isMobile;
    // A normal phone build needs no PC request at all. Avoid waiting for a
    // sidecar timeout before doing work the phone can finish locally.
    final engineHealthy = SettingsService.isMobile && preferOnDevice
        ? false
        : await svc.healthy;
    if (!_actionIsCurrent(buildIdentity)) {
      return (
        text: 'Build stopped because the project or request changed.',
        actions: const <ChatAction>[],
      );
    }
    if (preferOnDevice || !engineHealthy) {
      final onDevice = await _compilePktOnDevice(
        intent: intent,
        drawing: drawing,
        engineHealthy: engineHealthy,
      );
      if (onDevice != null) return onDevice;
      if (!engineHealthy) {
        return (
          text: AutopilotService.startHint,
          actions: const <ChatAction>[],
        );
      }
    }
    try {
      final plan = PacketTracerAdapter.autopilotPlan(intent, layout: drawing);
      final preflight = BuildPreflight.lines(
        intent: intent,
        target: 'packet-tracer',
      );
      // An in-place edit writes over the file the user already has; the
      // sidecar keeps a timestamped backup of what was there before.
      final editing = inPlacePath.trim().isNotEmpty;
      var filename = editing
          ? inPlacePath.split(RegExp(r'[\\/]')).last
          // THE FILE IS NAMED FOR THE NETWORK, not for the clock: a name
          // the user picked (or the brief's own words) is findable in a
          // folder full of labs; a timestamp is not.
          : BuildArtifactService.networkFileName(
              plan: intent,
              brief: _lastBrief,
              taken: {
                for (final a in _state.knownArtifacts) a.name,
                ..._builtNames,
              },
            );
      // The session's own name memory is per conversation - a build from
      // BEFORE an app restart (another conversation, same output folder)
      // is not in it, and the engine refuses to overwrite. Retry on that
      // refusal with the next free -N suffix instead of dead-ending.
      Object? lastError;
      String? engineJobId;
      final jobs = PktBuildJobService.instance;
      Map<String, dynamic> res = {};
      for (var attempt = 0; attempt < 6 && res.isEmpty; attempt++) {
        try {
          final generated = jobs.runExclusive(
            identity: buildIdentity,
            build: () => svc.pktGenerate(
              plan,
              filename: filename,
              project: buildIdentity.projectId,
              replace: editing,
            ),
          );
          engineJobId = jobs.currentJobId;
          res = await generated;
        } catch (e) {
          lastError = e;
          final message = e.toString().toLowerCase();
          final existing = RegExp(
            r'refusing to overwrite an existing file: .*[\\/](.+\.pkt)',
          ).firstMatch(message);
          if (existing == null) rethrow;
          final taken = existing.group(1)!;
          final base = taken.endsWith('.pkt')
              ? taken.substring(0, taken.length - 4)
              : taken;
          final suffix = RegExp(r'-(\d+)$').firstMatch(base);
          final next = suffix == null
              ? '$base-2'
              : '${base.substring(0, suffix.start)}-${int.parse(suffix.group(1)!) + 1}';
          filename = '$next.pkt';
        }
      }
      if (res.isEmpty && lastError != null) throw lastError;
      final path = '${res['path'] ?? ''}';
      if (path.isEmpty) {
        return (
          text:
              'The generator ran but reported no file, so nothing was '
              'written.',
          actions: const <ChatAction>[],
        );
      }
      // Saved-file verification is collected for the captured action identity.
      // A late result may remain in history, but cannot update the current chat.
      Map<String, dynamic>? audit;
      try {
        final a = await svc.pktAudit(path, project: buildIdentity.projectId);
        if (a['devices'] is List) audit = a;
      } catch (_) {
        // Not collected; the build message must say so.
      }
      final check = audit == null
          ? null
          : BuildPreflight.compare(
              intent: intent,
              audit: audit,
              builtDevices: (res['devices'] as List?) ?? const [],
            );
      final evidence = ArtifactEvidenceService.completeAudit(
        action: buildIdentity,
        requirements: buildRequirements,
        audit: audit ?? const {},
        planning: CoverageChecker.check(
          plan: intent,
          requirements: buildRequirements,
          target: buildIdentity.target,
        ),
        previousCoverage: buildOutcome?.coverage,
      );
      PktBuildJobService.instance.recordGeneratedFile(
        sourceRecordId: await PlanVersionService.captureBuildPlan(
          memory: _memory,
          intent: intent,
          target: buildIdentity.target,
          instruction: _lastBrief,
          requestOutcome: buildOutcome,
          actionIdentity: buildIdentity,
        ),
        project: intent.projectName,
        filePath: path,
        deviceCount: (res['deviceCount'] as num?)?.toInt() ?? 0,
        linkCount: (res['linkCount'] as num?)?.toInt() ?? 0,
        planRevision: intent.revision,
        planJson: jsonEncode(intent.toPlannerJson()),
        actionIdentity: buildIdentity,
        artifactHash: evidence.artifactHash,
        coverage: evidence.coverage,
        audit: audit,
        report: res,
        expectedJobId: engineJobId,
      );
      if (!_actionIsCurrent(buildIdentity) ||
          jobs.currentJobId != engineJobId) {
        return (
          text:
              'The earlier build produced $path; it is not a result for the current project or request.',
          actions: const <ChatAction>[],
        );
      }
      _capturePath = path;
      final backup = '${res['backupName'] ?? res['backupPath'] ?? ''}';
      final warnings = (res['warnings'] as List?) ?? const [];
      final body = StringBuffer();
      if (editing) {
        body
          ..writeln('**Preflight (checked before compiling)**')
          ..writeln()
          ..writeln(preflight.join('\n'))
          ..writeln()
          ..writeln('**Edited `$_artifactName` in place.**')
          ..writeln()
          ..writeln('- File: `$path`')
          ..writeln(
            '- Devices: ${res['deviceCount'] ?? '?'}, '
            'Cables: ${res['linkCount'] ?? '?'}',
          );
        body.writeln(
          backup.isEmpty
              ? '- The previous build was replaced. Nothing else was created.'
              : '- Your previous build is kept as `$backup`, so this edit is '
                    'reversible.',
        );
        _writeExportStatus(body, res);
        _writeVerification(body, check);
      } else {
        body
          ..writeln('**Preflight (checked before compiling)**')
          ..writeln()
          ..writeln(preflight.join('\n'))
          ..writeln()
          ..writeln('**Built a .pkt from your plan.**')
          ..writeln()
          ..writeln('- File: `$path`')
          ..writeln(
            '- Devices: ${res['deviceCount'] ?? '?'}, '
            'Cables: ${res['linkCount'] ?? '?'}',
          );
        _writeExportStatus(body, res);
        _writeVerification(body, check);
      }
      body.writeln(
        '- Saved-file comparison: '
        '${jobs.currentVerification?.planMatchSentence ?? 'Not checked.'}',
      );
      body.writeln(evidence.lines.join('\n'));
      // Every build is read back and judged against the design rubric, and only
      // the ones that hold together are remembered. This runs after the file
      // exists, so what is reviewed is exactly what was built - not an
      // intention that may not have survived the build.
      final review = DesignReviewer.review(intent);
      DesignMemory.recordBuild(plan: intent, review: review);
      _writeDesignReview(body, intent, review);

      // The engine reports the drawing it actually used, so what the app
      // tells the user matches the file rather than the request.
      final applied = res['layout'];
      if (applied is Map) {
        _layout = Map<String, dynamic>.from(applied);
      }
      if (warnings.isEmpty) {
        body.writeln('- Warnings: none');
      } else {
        body.writeln('- Warnings:');
        for (final w in warnings) {
          body.writeln('    - $w');
        }
      }
      body
        ..writeln()
        ..writeln(
          editing
              ? 'That ran offline - no Packet Tracer, no screen - writing over '
                    'the file you already had. Ask me to change something else '
                    'and it edits the same file again.'
              : 'This ran offline - no Packet Tracer and no screen. The '
                    'plan came from your own words, so the file is the same '
                    'whether or not an API key is set: a key changes how I '
                    'explain things, not what gets built. Open it in Packet '
                    'Tracer to check it, or analyze it here.',
        )
        ..writeln();
      // The file is what "it" means from now on, so the app remembers it -
      // with the verification note, so a later "which file?" question can
      // say what is known about each version.
      _rememberArtifact(
        path,
        note:
            '${evidence.verified ? 'requested artifact properties verified' : 'artifact requirements not fully verified'}'
            '; ${_layoutNote()}${_exportNote(res)}',
      );
      await _recordArtifactEvidence(evidence);
      return (
        text: body.toString(),
        actions: [
          // OPEN IN PACKET TRACER, on the machines that can: the file goes
          // to the OS and the .pkt association hands it to Packet Tracer.
          // On a phone there is no Packet Tracer - the topology preview is
          // the way to see the network there, so no open action. The label
          // follows detection: where Packet Tracer was not found the card
          // says what it actually does (the built-in viewer) instead of
          // promising an application that is not there.
          if (_canOpenFiles)
            ChatAction(
              kind: 'pkt_open',
              summary: _ptInstalled == false
                  ? 'View the network (no Packet Tracer found)'
                  : 'Open in Packet Tracer',
              payload: {
                'path': path,
                'name': path.split(RegExp(r'[\\/]')).last,
                if ('${res['status'] ?? ''}'.isNotEmpty)
                  'exportStatus': res['status'],
                if (res['deviceCount'] != null)
                  'deviceCount': res['deviceCount'],
                if (res['plannedDevices'] != null)
                  'plannedDevices': res['plannedDevices'],
                if (res['linkCount'] != null) 'linkCount': res['linkCount'],
                if (res['plannedLinks'] != null)
                  'plannedLinks': res['plannedLinks'],
                if (res['missingDevices'] is List &&
                    (res['missingDevices'] as List).isNotEmpty)
                  'missingDevices': res['missingDevices'],
                if (res['missingLinks'] is List &&
                    (res['missingLinks'] as List).isNotEmpty)
                  'missingLinks': res['missingLinks'],
                if (res['verification'] is Map)
                  'verification': res['verification'],
                if (warnings.isNotEmpty) 'warnings': warnings,
              },
            ),
          ChatAction(
            kind: 'pkt_scan',
            summary: 'Analyze the generated file',
            payload: {
              'path': path,
              if (evidence.artifactHash.isNotEmpty)
                'generatedSha256': evidence.artifactHash,
              'name': path.split(RegExp(r'[\\/]')).last,
            },
          ),
        ],
      );
    } catch (e) {
      final error = e.toString().replaceFirst('Exception: ', '');
      final fixes = _buildFailureFixes(error);
      return (
        text:
            'I could not build the .pkt: $error\n\n'
            '${fixes.isEmpty ? '' : 'Fixes you can ask me for - each one '
                      'waits for your approval before anything changes:\n'
                      '${fixes.map((f) => '- $f').join('\n')}'}',
        actions: const <ChatAction>[],
      );
    }
  }

  /// What a failed build means in words a fix can act on. Every suggestion
  /// is a sentence the user can type or tap; nothing here changes the plan
  /// by itself.
  static List<String> _buildFailureFixes(String error) {
    final e = error.toLowerCase();
    if (e.contains('incompatible with these connector types') ||
        e.contains('not usable on') ||
        e.contains('no port for')) {
      return [
        'say "add a router" and rebuild - the failing link lands on a '
            'router with a free port',
        'say "use 2911 routers" (or another model) if the brief pinned a '
            'router with too few ports',
        'say "fix the plan" and I re-run the layout and repairs, then offer '
            'the build again',
      ];
    }
    if (e.contains('has only') && e.contains('ports')) {
      return [
        'say "add another switch" and rebuild - the endpoints spread over '
            'the extra ports',
        'say "fix the plan" and I re-run the layout, then offer the build '
            'again',
      ];
    }
    if (e.contains('duplicate') || e.contains('overlap')) {
      return [
        'say "fix the plan" - the repair re-assigns the clashing addresses '
            'and reports what it changed',
      ];
    }
    return [
      'say "fix the plan" and I re-run the layout and repairs, then offer '
          'the build again',
    ];
  }

  /// The phone's route: compile the plan with the bundled template library,
  /// entirely on this device. Same plan JSON as the engine build, same
  /// report sections in the answer, no PC anywhere in the loop.
  ///
  /// Returns null when this device cannot build at all (no bundled library
  /// and no imported seed) but the engine can take the build instead, so the
  /// caller falls through. When the engine is down too, the returned text
  /// names both ways out.
  Future<({String text, List<ChatAction> actions})?> _compilePktOnDevice({
    required NetworkIntent intent,
    required Map<String, dynamic>? drawing,
    required bool engineHealthy,
  }) async {
    final buildIdentity = _actionIdentity(intent);
    final buildRequirements = _currentRequirements;
    final buildOutcome = _recordedOutcome;
    final plan = PacketTracerAdapter.autopilotPlan(intent, layout: drawing);
    final preflight = BuildPreflight.lines(
      intent: intent,
      target: 'packet-tracer',
    );
    // THE FILE IS NAMED FOR THE NETWORK (small-office-ospf.pkt), and the
    // name is checked against the destination folder on disk, so a second
    // build of a different lab never clobbers the first. On-device this is
    // a local check; the engine route dedupes against the session's own
    // artifacts instead.
    var filename = BuildArtifactService.networkFileName(
      plan: intent,
      brief: _lastBrief,
      taken: {..._builtNames, for (final a in _state.knownArtifacts) a.name},
    );
    // WHERE THE FILE GOES. The folder chosen in Settings is the destination
    // when it is one the app can really write to; otherwise the lab is built
    // into app-private storage and offered for export, because a file saved
    // where nobody can browse it is not saved at all.  Resolved INSIDE the
    // try: a folder that cannot even be probed is a destination problem, and
    // must never be able to fail the build.
    // The type is spelled out because the initialiser's `dir: null` infers
    // the record field as `Null`, which is not assignable from the
    // `Directory? dir` that resolveFolder returns - the whole function then
    // fails to compile and the `folder.dir` reads below look dead.
    ({Directory? dir, String why}) folder = (
      dir: null,
      why: 'no folder has been set yet',
    );
    try {
      // Android's SAF directory result is not a writable dart:io path. Keep
      // the generated file private until the user exports it through the
      // system save dialog, which writes via the content resolver.
      final outputDir = SettingsService.isMobile
          ? ''
          : (_settings?.outputDir ?? '');
      folder = await PktExportService.resolveFolder(outputDir);
      // The folder is real: names already ON DISK count as taken too.
      if (folder.dir != null) {
        final onDisk = folder.dir!
            .listSync()
            .whereType<File>()
            .map((f) => f.uri.pathSegments.last.toLowerCase())
            .toSet();
        var n = 2;
        while (onDisk.contains(filename.toLowerCase())) {
          final base = filename.substring(0, filename.length - 4);
          filename = '$base-$n.pkt';
          n += 1;
        }
      }
      final jobs = PktBuildJobService.instance;
      final projectName = _project.text.trim();
      final buildFuture = jobs.start(
        sourceRecordId: await PlanVersionService.captureBuildPlan(
          memory: _memory,
          intent: intent,
          target: buildIdentity.target,
          instruction: _lastBrief,
          requestOutcome: buildOutcome,
          actionIdentity: buildIdentity,
        ),
        project: intent.projectName,
        planRevision: intent.revision,
        planJson: jsonEncode(intent.toPlannerJson()),
        actionIdentity: buildIdentity,
        build: (reportProgress) => OnDevicePktBuilder.buildFromPlan(
          plan: plan,
          appDir: getApplicationDocumentsDirectory,
          filename: filename,
          project: projectName,
          outDir: folder.dir == null ? null : () async => folder.dir!,
          onProgress: reportProgress,
          isCancelled: () => jobs.cancelRequested,
        ),
      );
      final jobId = jobs.currentJobId;
      final built = await buildFuture;
      if (built == null) {
        return (
          text: jobs.status == PktBuildJobStatus.cancelled
              ? 'The phone build was cancelled. You can retry it from the build notice.'
              : jobs.error.isNotEmpty
              ? 'The phone build could not finish: ${jobs.error}'
              : 'That plan has no devices in it, so there is nothing to build.',
          actions: const <ChatAction>[],
        );
      }
      final path = built.file.path;
      final report = built.report ?? const <String, dynamic>{};
      // Verification evidence: read the file we just wrote back through the
      // on-device audit BEFORE claiming the build matches the plan. No
      // audit collected means the message below says "unverified", not
      // "done".
      Map<String, dynamic>? audit;
      try {
        final a = await OnDevicePktBuilder.auditReportInBackground(
          await built.file.readAsBytes(),
          path: path,
          project: buildIdentity.projectId,
        );
        if (a['devices'] is List) audit = a;
      } catch (_) {
        // Not collected; the build message must say so.
      }
      final check = audit == null
          ? null
          : BuildPreflight.compare(
              intent: intent,
              audit: audit,
              builtDevices: (report['devices'] as List?) ?? const [],
            );
      final evidence = ArtifactEvidenceService.completeAudit(
        action: buildIdentity,
        requirements: buildRequirements,
        audit: audit ?? const {},
        planning: CoverageChecker.check(
          plan: intent,
          requirements: buildRequirements,
          target: buildIdentity.target,
        ),
        previousCoverage: buildOutcome?.coverage,
      );
      if (!_actionIsCurrent(buildIdentity)) {
        return (
          text:
              'The earlier build produced $path; it was not applied to the current project or request.',
          actions: const <ChatAction>[],
        );
      }
      jobs.updateEvidence(
        actionIdentity: buildIdentity,
        artifactHash: evidence.artifactHash,
        coverage: evidence.coverage,
        audit: audit,
        jobId: jobId,
      );
      _capturePath = path;
      final warnings = (report['warnings'] as List?) ?? built.warnings;
      final body = StringBuffer()
        ..writeln('**Preflight (checked before compiling)**')
        ..writeln()
        ..writeln(preflight.join('\n'))
        ..writeln()
        ..writeln('**Built a .pkt on this device.**')
        ..writeln()
        ..writeln('- File: `$path`')
        ..writeln(
          '- Devices: ${report['deviceCount'] ?? '?'}, '
          'Cables: ${report['linkCount'] ?? '?'}',
        )
        ..writeln(
          '- Compiled on this device: no Packet Tracer, no PC, nothing '
          'left it.',
        );
      _writeExportStatus(body, report);
      _writeVerification(body, check);
      body.writeln(
        '- Saved-file comparison: '
        '${jobs.currentVerification?.planMatchSentence ?? 'Not checked.'}',
      );
      body.writeln(evidence.lines.join('\n'));
      // Same design review the engine build records, so a phone-built lab
      // is held to the same rubric and remembered the same way.
      final review = DesignReviewer.review(intent);
      DesignMemory.recordBuild(plan: intent, review: review);
      _writeDesignReview(body, intent, review);
      // The build reports the drawing it actually used, so the next edit
      // keeps it.
      final applied = report['layout'];
      if (applied is Map && applied.isNotEmpty) {
        _layout = Map<String, dynamic>.from(applied);
      }
      if (warnings.isEmpty) {
        body.writeln('- Warnings: none');
      } else {
        body.writeln('- Warnings:');
        for (final w in warnings) {
          body.writeln('    - $w');
        }
      }
      body
        ..writeln()
        ..writeln(
          'The plan came from your own words, so the file is the same '
          'whether or not an API key is set. Open it in Packet Tracer on a '
          'PC to check it, or analyze it here.',
        )
        ..writeln()
        ..writeln(
          folder.dir == null
              ? 'This device has no folder set for .pkt files '
                    '(${folder.why}), so the lab was written into the app\'s own '
                    'storage. Tap "Save it to a folder" below to put a copy '
                    'somewhere you can browse, or set a folder in Settings - '
                    'Tools - Settings.'
              : 'It is in the folder you chose, next to your other labs.',
        )
        ..writeln();
      _rememberArtifact(
        path,
        note:
            'built on-device; ${evidence.verified ? 'requested artifact properties verified' : 'artifact requirements not fully verified'}'
            '; ${_layoutNote()}${_exportNote(report)}',
      );
      await _recordArtifactEvidence(evidence);
      return (
        text: body.toString(),
        actions: [
          if (_canOpenFiles && folder.dir != null)
            ChatAction(
              kind: 'pkt_open',
              summary: _ptInstalled == false
                  ? 'View the network (no Packet Tracer found)'
                  : 'Open in Packet Tracer',
              payload: {
                'path': path,
                'name': filename,
                if ('${report['status'] ?? ''}'.isNotEmpty)
                  'exportStatus': report['status'],
                if (report['deviceCount'] != null)
                  'deviceCount': report['deviceCount'],
                if (report['plannedDevices'] != null)
                  'plannedDevices': report['plannedDevices'],
                if (report['linkCount'] != null)
                  'linkCount': report['linkCount'],
                if (report['plannedLinks'] != null)
                  'plannedLinks': report['plannedLinks'],
                if (report['missingDevices'] is List &&
                    (report['missingDevices'] as List).isNotEmpty)
                  'missingDevices': report['missingDevices'],
                if (report['missingLinks'] is List &&
                    (report['missingLinks'] as List).isNotEmpty)
                  'missingLinks': report['missingLinks'],
                if (report['verification'] is Map)
                  'verification': report['verification'],
                if (warnings.isNotEmpty) 'warnings': warnings,
              },
            ),
          ChatAction(
            kind: 'pkt_scan',
            summary: 'Analyze the generated file',
            payload: {
              'path': path,
              if (evidence.artifactHash.isNotEmpty)
                'generatedSha256': evidence.artifactHash,
              'name': filename,
            },
          ),
          if (folder.dir == null)
            ChatAction(
              kind: 'pkt_export',
              summary: 'Save it to a folder you can browse',
              payload: {'path': path, 'name': filename},
            ),
        ],
      );
    } on OnDeviceBuildError catch (e) {
      if (engineHealthy) return null;
      return (
        text:
            '${e.message}\n\nThe engine is not answering either, so this '
            'build needs one of the two: import a seed .pkt in Tools, or '
            'start the local engine on a desktop.',
        actions: const <ChatAction>[],
      );
    } on PktBuildFailure catch (e) {
      if (engineHealthy) return null;
      return (
        text: 'I could not build the .pkt on this device: ${e.message}',
        actions: const <ChatAction>[],
      );
    } catch (e) {
      return (
        text: 'The on-device build failed: $e',
        actions: const <ChatAction>[],
      );
    }
  }

  /// Decrypt and audit a .pkt completely offline: no Packet Tracer, no
  /// window, no clicks. Findings come back as Approve/Reject cards.
  ///
  /// Two readers, chosen by what this platform actually has. A desktop with
  /// the engine answering uses it first, because its report is the one the
  /// repair cards were written against. A phone - and a desktop with no
  /// engine - reads the file here with the same codec that wrote it. The
  /// old flow asked the engine unconditionally, so a phone refused a file it
  /// could decrypt itself, with an error about live Packet Tracer control.
  Future<void> _scanPkt(String path, String name) async {
    final ask = ChatMessage(
      role: 'user',
      text: 'Analyze this capture offline: $name',
      createdAt: DateTime.now().toIso8601String(),
    );
    _setState(() {
      _messages = [..._messages, ask];
      _busy = true;
      _status = 'Decrypting and auditing $name (no Packet Tracer)...';
    });
    _jumpToEnd();
    try {
      final svc = _engine();
      final preferOnDevice =
          _settings?.preferOnDevicePkt ?? SettingsService.isMobile;
      // Never wait on a sidecar this platform cannot run: a phone build does
      // its work locally, and an analysis should not cost a timeout first.
      final engineHealthy = SettingsService.isMobile && preferOnDevice
          ? false
          : await svc.healthy;
      Map<String, dynamic>? ident;
      Map<String, dynamic>? report;
      if (!preferOnDevice && engineHealthy) {
        try {
          // Say plainly what the file is before trying to read it: a .pcap
          // gets an explanation, not a decode error.
          ident = await svc.pktIdentify(path);
          if (ident['isPkt'] == true) {
            report = await svc.pktAudit(path, project: _project.text.trim());
          }
        } catch (_) {
          // The engine stopped mid-request. Its error is not the file's
          // fault, so fall through to this device's own reader.
          report = null;
        }
      }
      final what = ident ?? await PktCaptureAnalysis.identify(path, name: name);
      if (what['isPkt'] != true) {
        if (!mounted) return;
        _setState(() {
          _busy = false;
          _status = '';
        });
        _appendSystem('${what['message'] ?? 'That file is not a .pkt save.'}');
        return;
      }
      final audited =
          report ??
          await PktCaptureAnalysis.audit(path, project: _project.text.trim());
      // Keep a bounded snapshot of what the offline scan actually read so
      // follow-up questions can use the same evidence after a restart.
      _capturePath = path;
      // Tools talk to the engine. Handing them to the model on a phone, or
      // against a dead sidecar, would only produce failed calls.
      if (_chat != null && engineHealthy) _chat = _withTools(_chat!);
      final analysis = PktAnalysisChat.snapshot(
        audited,
        path: path,
        name: name,
      );
      final repairFixes = PktAnalysisChat.safeRepairs(analysis);
      final repairIds = repairFixes
          .map((fix) => '${fix['id'] ?? ''}')
          .where((id) => id.isNotEmpty)
          .toSet()
          .toList();
      final analysisJson = jsonEncode(analysis);
      final turn = ChatMessage(
        role: 'model',
        text: _auditText(audited, name, path),
        createdAt: DateTime.now().toIso8601String(),
        // Surface concrete, reviewable repairs directly alongside "import as
        // lab" so offline/mobile users see actionable fixes in one tap.
        actions: [
          if (repairFixes.isNotEmpty)
            ChatAction(
              kind: 'pkt_fix',
              summary:
                  'Create fixed copy (${HumanLanguage.count(repairFixes.length, 'supported fix')})',
              payload: {
                'path': path,
                'name': name,
                'fixes': repairFixes,
                if (repairIds.isNotEmpty) 'findingIds': repairIds,
              },
            ),
          ChatAction(
            kind: 'pkt_import_plan',
            summary: 'Make this file the lab this conversation edits',
            payload: {'path': path, 'name': name},
          ),
        ],
      );
      if (!mounted) return;
      _state
          .withCaptureAnalysis(
            path: path,
            name: name,
            analysisJson: analysisJson,
          )
          .observe(ask)
          .observe(turn);
      _setState(() {
        _busy = false;
        _status = '';
        _messages = [..._messages, turn];
        _quickReplies = PktAnalysisChat.quickRepliesFor(analysis);
      });
      _jumpToEnd();
      final mem = _memory;
      if (mem != null && mem.ready) {
        try {
          await mem.ensureConversation(
            _conversation,
            project: _project.text.trim(),
          );
          await mem.logChat(ask, conversation: _conversation);
          await mem.logChat(turn, conversation: _conversation);
          await mem.setSessionState(_conversation, _state.encode());
        } catch (_) {}
      }
    } catch (e) {
      if (!mounted) return;
      _setState(() {
        _busy = false;
        _status = '';
      });
      _appendSystem(
        'Could not read $name: '
        '${e.toString().replaceFirst('Exception: ', '')}.\n\n'
        'The file may be truncated or saved in a format this reader does not '
        'know. Open it in Packet Tracer once and use File > Save As to write '
        'a fresh .pkt, then pick that.',
      );
    }
  }

  String _auditText(Map<String, dynamic> report, String name, String path) {
    return PktAnalysisChat.reportText(
      PktAnalysisChat.snapshot(report, path: path, name: name),
    );
  }

  Future<void> _runDhcpTroubleshooting(
    String text,
    DhcpTroubleshooter request,
  ) async {
    final conversation = _conversation;
    final generation = _generation.begin();
    final capture = PktAnalysisChat.decode(_state.captureAnalysisJson);
    final path = (capture?['path'] as String? ?? '').trim();
    final name = (capture?['name'] as String? ?? '').trim();
    // The diagnosis uses the paste locally, without keeping its raw device
    // configuration in the transcript or in future model context.
    final userText = request.configPaste.isEmpty
        ? text
        : '${text.split('\n').first}\n\n'
              '${request.arabic ? 'فُحص النص الملصق على هذا الجهاز.' : 'Reviewed pasted evidence on this device.'}';
    final user = _makeUserTurn(NetworkIntent.redactSecrets(userText), const []);
    _setState(() {
      _busy = true;
      _status = request.arabic
          ? 'جارٍ فحص إعداد DHCP…'
          : 'Checking DHCP evidence…';
    });
    await _commitUserTurn(user);
    if (!mounted ||
        conversation != _conversation ||
        !_generation.isCurrent(generation)) {
      return;
    }
    _state.observe(user);

    var answer = request.missingEvidence;
    if (request.configPaste.isNotEmpty) {
      answer = request.reviewPaste();
    } else if (path.isNotEmpty) {
      try {
        // Audit the exact saved bytes locally. The sidecar's general scan
        // doesn't include all the interface configuration DHCP needs.
        final audit = await PktCaptureAnalysis.audit(
          path,
          includeConfigs: true,
        );
        answer = request.review(
          LabEvidence.fromAudit(audit),
          fileName: name.isEmpty ? 'Packet Tracer save' : name,
          readAt: audit['generated'] as String? ?? '',
        );
      } catch (_) {
        answer = request.arabic
            ? 'تعذّرت قراءة ملف Packet Tracer المحفوظ. أرفقه مجدداً ثم أعد فحص DHCP.'
            : 'I couldn’t read the selected Packet Tracer save. Attach it again '
                  'and rerun the DHCP check.';
      }
    }
    if (!mounted ||
        conversation != _conversation ||
        !_generation.isCurrent(generation)) {
      return;
    }
    await _appendOfflineAnswer(answer);
  }

  /// Commit a computed answer as a normal assistant turn: appended to the
  /// transcript, observed, persisted. The caller has already committed the
  /// user's turn and set/cleared [_busy] around its own work.
  Future<void> _appendOfflineAnswer(
    String body, {
    List<ChatAction> actions = const [],
    bool keepBusy = false,
  }) async {
    if (!mounted) return;
    final conversationId = _conversation;
    final turn = ChatMessage(
      role: 'model',
      text: body,
      actions: actions,
      createdAt: DateTime.now().toIso8601String(),
      source: AiStatus.plannerSource,
    );
    _setState(() {
      _messages = [..._messages, turn];
      if (!keepBusy) _busy = false;
      _status = keepBusy ? 'Preparing requested outputs...' : '';
    });
    _state.observe(turn);
    final savedStateJson = _state.encode();
    _jumpToEnd();
    final mem = _memory;
    if (mem != null && mem.ready) {
      Object? transcriptSaveError;
      Object? stateSaveError;
      try {
        await mem.logChat(turn, conversation: conversationId);
      } catch (error) {
        transcriptSaveError = error;
      }
      try {
        await mem.setSessionState(conversationId, savedStateJson);
      } catch (error) {
        stateSaveError = error;
      }
      if (transcriptSaveError != null || stateSaveError != null) {
        final notice = transcriptSaveError != null && stateSaveError != null
            ? 'The answer is visible, but it and the conversation state could not be saved.'
            : transcriptSaveError != null
            ? 'The answer is visible, but it could not be saved in the transcript. It may be missing when you reopen this chat.'
            : 'The answer is visible, but its final conversation state could not be saved.';
        _reportConversationPersistenceIssue(
          conversationId: conversationId,
          turnCreatedAt: turn.createdAt,
          message: notice,
        );
      }
    }
  }

  /// Perform the ordered deterministic outputs recorded by the coordinator.
  /// The caller reaches this only after the candidate plan envelope has been
  /// saved, so builders and exporters always use the committed snapshot.
  Future<String> _runRequestedActions(
    RequestCoordinatorOutcome outcome,
    int generationToken, {
    NetworkIntent? overridePlan,
  }) async {
    final actions = outcome.interpretation.requestedActions;
    final results = <String>[];
    final conversationId = outcome.interpretation.conversationId;
    final candidatePlan = overridePlan ?? outcome.candidate;
    if (candidatePlan == null) {
      return 'The requested outputs were not run because there is no valid plan.';
    }
    var actionPlan = candidatePlan;
    var expectedRevision = actionPlan.revision;

    for (final action in actions) {
      if (!mounted || !_generation.isCurrent(generationToken)) {
        results.add('Stopped before completing every requested output.');
        break;
      }
      if (_conversation != conversationId ||
          _lastIntent?.buildRevision != actionPlan.buildRevision ||
          _lastIntent?.revision != expectedRevision) {
        results.add(
          'Skipped the remaining outputs because the conversation or plan revision changed.',
        );
        break;
      }

      switch (action.kind) {
        case RequestedActionKind.build:
        case RequestedActionKind.exportPacketTracer:
          final pathsBefore = {
            for (final artifact in _state.knownArtifacts) artifact.path,
          };
          final captureBefore = _capturePath;
          try {
            await _buildCurrentPlan(
              keepBusy: true,
              expectedRevision: expectedRevision,
              continueAfterDesignSelection: true,
            );
            final built =
                _state.knownArtifacts.any(
                  (artifact) => !pathsBefore.contains(artifact.path),
                ) ||
                (_capturePath.isNotEmpty && _capturePath != captureBefore);
            final jobs = PktBuildJobService.instance;
            // The reason, not just the outcome: the user already saw the card
            // above, and "not completed" alone never says what to change.
            final failure = jobs.error.trim();
            final blockReason =
                _lastIntent == null || !_hasChosenNetworkDesign(_lastIntent)
                ? ''
                : (_buildBlockReason(_buildCardFor(_lastIntent!)) ?? '').trim();
            results.add(
              built
                  ? 'Packet Tracer file: built; see the build result above.'
                  : failure.isNotEmpty
                  ? 'Packet Tracer file: not built - $failure'
                  : blockReason.isNotEmpty
                  ? 'Packet Tracer file: not built - $blockReason'
                  : jobs.status == PktBuildJobStatus.cancelled
                  ? 'Packet Tracer file: the build was cancelled.'
                  : 'Packet Tracer file: not completed; see the build status above.',
            );
            final currentPlan = _lastIntent;
            if (currentPlan != null) {
              // The build flow may collect the requested drawing style. It is
              // the only local plan update allowed while this action sequence
              // owns the turn; bind later outputs to that resulting revision.
              actionPlan = currentPlan;
              expectedRevision = currentPlan.revision;
            }
          } catch (error) {
            results.add('Packet Tracer file: build failed ($error).');
          }
          break;
        case RequestedActionKind.exportConfiguration:
          results.add(
            await _exportCurrentConfigurations(
              plan: actionPlan,
              expectedRevision: expectedRevision,
              conversationId: conversationId,
              generationToken: generationToken,
              format: action.outputOptions['format'] as String? ?? 'text',
            ),
          );
          break;
        case RequestedActionKind.verify:
        case RequestedActionKind.compare:
        case RequestedActionKind.undo:
        case RequestedActionKind.other:
          results.add(
            'Skipped an output the app cannot perform automatically yet (${action.kind.name}).',
          );
          break;
      }
    }

    return results.join('\n');
  }

  Future<String> _exportCurrentConfigurations({
    required NetworkIntent plan,
    required String expectedRevision,
    required String conversationId,
    required int generationToken,
    String format = 'text',
  }) async {
    if (!mounted ||
        !_generation.isCurrent(generationToken) ||
        _conversation != conversationId ||
        _lastIntent?.revision != expectedRevision ||
        plan.revision != expectedRevision) {
      return 'Configurations: export skipped because the project or plan changed.';
    }
    final exportIdentity = _actionIdentity(plan, output: 'configuration');
    final exportTarget = switch (format) {
      'text' => _target, // An unqualified export keeps the selected target.
      'cisco-ios' => 'cisco-ssh',
      'gns3' => 'gns3',
      'packet-tracer' => 'packet-tracer',
      _ => '',
    };
    if (exportTarget.isEmpty) {
      return 'Configurations: export skipped because the requested format is unsupported.';
    }
    bool current() =>
        mounted &&
        _generation.isCurrent(generationToken) &&
        _conversation == conversationId &&
        _lastIntent != null &&
        _actionIdentity(_lastIntent!, output: 'configuration') ==
            exportIdentity;
    try {
      final rendered = BuildArtifactService.renderLocal(plan, exportTarget);
      final redacted = BuildArtifactService.renderLocalRedacted(
        plan,
        exportTarget,
      );
      final bytes = Uint8List.fromList(utf8.encode(redacted));
      final baseName = BuildArtifactService.networkFileName(
        plan: plan,
        brief: _lastBrief,
        taken: const {},
      ).replaceFirst(RegExp(r'\.pkt$'), '');
      final fileName = '$baseName-configurations.txt';
      final choosePath = widget.configurationExportPathChooserOverride;
      final savedUri = choosePath == null
          ? await FileDialogs.instance.saveFile(
              dialogTitle: 'Save network configurations',
              fileName: fileName,
              bytes: bytes,
            )
          : null;
      final savedPath = choosePath != null
          ? await choosePath(fileName: fileName)
          : fileDialogPath(savedUri);
      if (savedPath == null || savedPath.trim().isEmpty) {
        return 'Configurations: export cancelled; no configuration file was saved.';
      }
      if (!current()) {
        return 'Configurations: the project or plan changed while choosing a destination. No current-plan success was recorded.';
      }
      if (choosePath != null && !Platform.isAndroid && !Platform.isIOS) {
        await File(savedPath).writeAsBytes(bytes, flush: true);
      }
      if (!current()) {
        return 'Configurations were written for the earlier snapshot; the current project has changed.';
      }
      return 'Configurations: saved to $savedPath.'
          '${redacted == rendered ? '' : ' Sensitive credentials were redacted.'}';
    } catch (error) {
      return 'Configurations: export failed ($error).';
    }
  }

  /// The guided-lab flow: /lab lists, "start the ospf lab" adopts one, and
  /// "check my lab" grades the STANDING PLAN against the lab's steps - the
  /// same validator-grade evidence a build would be judged by, never an
  /// opinion. Progress lives in the session state, so it survives a reopen.
  Future<bool> _handleLab(String text) async {
    final request = LabRequest.read(text);
    if (request == null) return false;
    final ask = _makeUserTurn(text, const []);
    _state.observe(ask).withIntent(_lastIntent);
    await _commitUserTurn(ask, openActivity: true);
    if (!mounted) return true;
    _setState(() => _busy = true);
    switch (request.action) {
      case LabAction.list:
        final b = StringBuffer()
          ..writeln(
            '**Guided labs** - say "start the <name> lab", then "check my '
            'lab" any time to grade the standing plan against it:',
          )
          ..writeln();
        for (final lab in LabCatalog.all) {
          b.writeln('- **${lab.title}** - ${lab.blurb}');
        }
        await _appendOfflineAnswer(b.toString());
      case LabAction.start:
        final lab = request.lab;
        if (lab == null) {
          await _appendOfflineAnswer(
            'Which lab? The ones I can grade: '
            '${LabCatalog.all.map((l) => l.title).join(', ')}.',
          );
          break;
        }
        _state.labJson = jsonEncode({'lab': lab.id});
        if (_lastIntent == null) {
          final saved = await LabProgressService(
            context.read<MemoryService>(),
          ).load(lab.id);
          if (saved?['plan'] is Map) {
            _lastIntent = NetworkIntent.fromJson(
              Map<String, dynamic>.from(saved!['plan']),
            );
            _state.intentJson = jsonEncode(_lastIntent!.toPlannerJson());
          }
        }
        final plan = _lastIntent;
        final graded = plan != null && plan.nodes.isNotEmpty
            ? LabGrader.grade(lab, plan).toMarkdown()
            : 'Describe the network first (for example "2 routers, 2 '
                  'switches and 4 PCs"), then say "check my lab" - the grade '
                  'is the standing plan, not a guess.';
        await _appendOfflineAnswer(
          '**Started: ${lab.title}.** ${lab.blurb}\n\n$graded',
        );
      case LabAction.check:
        final labId = _decodeLabId();
        final lab = labId == null ? null : LabCatalog.byId(labId);
        if (lab == null) {
          await _appendOfflineAnswer(
            'No lab is running. Say "/lab" to see the catalog, or "start '
            'the <name> lab" to begin one.',
          );
          break;
        }
        final plan = _lastIntent;
        if (plan == null || plan.nodes.isEmpty) {
          await _appendOfflineAnswer(
            'There is no plan to grade yet - ${lab.title} grades the '
            'standing plan. Describe the network first.',
          );
          break;
        }
        final progress = LabGrader.grade(lab, plan);
        final memory = context.read<MemoryService>();
        if (memory.ready) {
          await LabProgressService(
            memory,
          ).record(lab: lab, plan: plan, hintUsed: !progress.complete);
        }
        await _appendOfflineAnswer(progress.toMarkdown());
      case LabAction.stop:
        if (_decodeLabId() == null) {
          await _appendOfflineAnswer('No lab is running.');
          break;
        }
        _state.labJson = '';
        await _appendOfflineAnswer(
          'Lab closed. The plan stays exactly as it is - say "check my lab" '
          'any time to start grading again.',
        );
    }
    return true;
  }

  /// The id of the lab this conversation is working through, or null.
  String? _decodeLabId() {
    if (_state.labJson.trim().isEmpty) return null;
    try {
      final v = jsonDecode(_state.labJson);
      if (v is Map && '${v['lab'] ?? ''}'.trim().isNotEmpty) {
        return '${v['lab']}';
      }
    } catch (_) {}
    return null;
  }

  /// Compare two scanned files and report what changed.
  ///
  /// Both files are audited fresh by the engine (read-only), so the diff is
  /// evidence about the FILES, not about memory of an earlier scan. Neither
  /// file is modified and neither becomes the standing plan - a comparison
  /// is a question, not an adoption.
  Future<bool> _handleScanDiff(String text) async {
    final capture = PktAnalysisChat.decode(_state.captureAnalysisJson);
    final request = PktScanDiffRequest.read(
      text,
      currentCapturePath: _capturePath,
      currentCaptureName: capture == null ? null : '${capture['name'] ?? ''}',
    );
    if (request == null) return false;
    final ask = _makeUserTurn(text, const []);
    _state.observe(ask).withIntent(_lastIntent);
    await _commitUserTurn(ask, openActivity: true);
    if (!mounted) return true;
    _setState(() {
      _busy = true;
      _status = 'Scanning both files (read-only)...';
    });
    String outcome;
    try {
      final svc = _engine();
      for (final side in [request.pathA, request.pathB]) {
        final ident = await svc.pktIdentify(side);
        if (ident['isPkt'] != true) {
          outcome =
              '${side.split(RegExp(r'[\\/]')).last} is not a .pkt save, so '
              'the two cannot be compared. '
              '${ident['message'] ?? ''}';
          await _appendOfflineAnswer(outcome);
          return true;
        }
      }
      final before = PktAnalysisChat.snapshot(
        await svc.pktAudit(request.pathA, project: _project.text.trim()),
        path: request.pathA,
        name: request.nameA,
      );
      final after = PktAnalysisChat.snapshot(
        await svc.pktAudit(request.pathB, project: _project.text.trim()),
        path: request.pathB,
        name: request.nameB,
      );
      final diff = PktScanDiff.diff(before, after);
      outcome = PktScanDiff.toMarkdown(
        diff,
        beforeName: request.nameA,
        afterName: request.nameB,
      );
    } catch (e) {
      outcome =
          'Could not compare the two files: '
          '${e.toString().replaceFirst('Exception: ', '')}';
    }
    await _appendOfflineAnswer(outcome);
    return true;
  }

  /// Turn the scanned file into the standing plan.
  ///
  /// The import is structural: devices, models, cable endpoints and IOS
  /// addresses survive; GUI settings and scenario state may not, and the
  /// reply says so instead of implying a lossless conversion. The source
  /// file is never modified.
  Future<String> _importScannedPlan(ChatAction action) async {
    final path = '${action.payload['path'] ?? _capturePath}'.trim();
    final name =
        '${action.payload['name'] ?? path.split(RegExp(r'[\\/]')).last}';
    if (path.isEmpty) return 'That card has no file path.';
    final previous = _lastIntent;
    final conversation = _conversation;
    final priorState = _state;
    final file = File(path);
    final bytes = await file.readAsBytes();
    final loader = widget.pktReviewLoaderOverride;
    final imported = loader != null
        ? await loader(bytes, name)
        : await PktPlanImportService.fromBytesInBackground(
            bytes,
            projectName: name.replaceAll(
              RegExp(r'\.pkt$', caseSensitive: false),
              '',
            ),
            sourceName: name,
          );
    bool sameSelection() =>
        mounted &&
        _conversation == conversation &&
        identical(_lastIntent, previous) &&
        identical(_state, priorState);
    if (!mounted || !sameSelection()) {
      return 'Import stopped because the selected project changed.';
    }
    // `sameSelection()` already requires it; spelled out because of the
    // awaits before the review dialog.
    if (!mounted) return 'Import stopped because the chat closed.';
    final approved = await showPktConversionReview(
      context,
      imported: imported,
      sourceName: name.split(RegExp(r'[\\/]')).last,
      replacesStandingPlan: previous != null,
      saveExactCopy: () => saveExactPktReviewCopy(file, bytes),
    );
    if (approved != true) {
      return 'Kept the original. The editable plan is unchanged.';
    }
    if (!sameSelection()) {
      return 'Import stopped because the selected project changed.';
    }
    if (!await pktReviewBytesStillMatch(file, bytes)) {
      return 'The source file changed or went missing during review. Open it again before converting; the plan is unchanged.';
    }
    if (!sameSelection()) {
      return 'Import stopped because the selected project changed.';
    }
    // An imported file carries a topology, not a drawing this app made: the
    // rebuild needs a style, so a plan with no drawing of its own takes the
    // user's saved one - the same rule a brief follows. The stamped plan is
    // the one the outcome, the stored state and the build all describe, so
    // they can never disagree.
    final plan =
        LayoutPreferenceService.withPreferredStyle(imported.intent) ??
        imported.intent;
    final turnId =
        '$conversation-import-${DateTime.now().microsecondsSinceEpoch}';
    final requirements = imported.importedRequirements(
      projectId: conversation,
      turnId: turnId,
    );
    final outcome = RequestOutcome(
      interpretation: RequestInterpretation(
        turnId: turnId,
        conversationId: conversation,
        projectId: conversation,
        basePlanRevision: previous?.revision ?? '',
        mode: RequestMode.edit,
        mutationPolicy: MutationPolicy.commitIfValid,
        requirements: requirements,
      ),
      candidatePlan: plan,
      disposition: RequestDisposition.commit,
      coverage: CoverageChecker.check(
        plan: plan,
        requirements: requirements,
        target: _target,
      ),
      changeSet: previous == null
          ? null
          : PlanChangeSet(
              projectId: conversation,
              baseRevision: previous.revision,
              candidateRevision: plan.revision,
              oldValues: {'plan': previous.toJson(includeSecrets: false)},
              newValues: {'plan': plan.toJson(includeSecrets: false)},
            ),
    );
    final nextState = SessionState.decode(priorState.encode())
      ..lastBrief = 'the file $name'
      ..intentJson = jsonEncode(plan.toJson(includeSecrets: false))
      ..requestOutcomeJson = jsonEncode(outcome.toJson())
      ..requestOutcomeTurnCreatedAt = '';
    nextState.setPendingQuestions(const []);
    final mem = _memory;
    if (mem == null || !mem.ready) {
      return 'Local storage is not ready. The previous plan is unchanged.';
    }
    try {
      await mem.setSessionState(conversation, nextState.encode());
    } catch (_) {
      return 'The file was read, but the imported project could not be saved. The previous plan is unchanged.';
    }
    if (!mounted ||
        _conversation != conversation ||
        !identical(_lastIntent, previous) ||
        !identical(_state, priorState)) {
      return 'The import belongs to the earlier project; it was not applied to the current selection.';
    }
    final planIssues = ValidatorService.validate(
      plan,
      target: _target,
      offlineBuild: true,
    );
    final hasPlanBlocking = planIssues.any((issue) => issue.blocks);
    _setState(() {
      _previousIntent = previous;
      _lastIntent = plan;
      _lastBrief = nextState.lastBrief;
      _state = nextState;
      _quickReplies = hasPlanBlocking
          ? const ['Check the plan', 'How do I build this?', 'Show IPs']
          : const ['How do I build this?', 'Build the .pkt', 'Show IPs'];
    });
    return PktImportReply.text(imported, fileName: name, replaced: previous);
  }

  /// Write the plan-vs-file verification block from the collected audit.
  ///
  /// "Agrees with the plan" is only ever printed from a real audit of the
  /// written file; without one the line says so in plain words.
  /// Says what applying a design did to the plan, and what the plan is
  /// worth afterwards.
  ///
  /// The re-score is the point. Offering a design without showing that it
  /// made the design better is just a suggestion; showing 62/100 becoming
  /// 88/100 is evidence, and it is the same review the build path uses, so
  /// the two numbers are always comparable.
  String _appliedDesignBody(
    ({NetworkDesign design, List<String> added, List<String> skipped}) applied,
  ) {
    final before = DesignReviewer.review(_previousIntent ?? _lastIntent!);
    final after = DesignReviewer.review(_lastIntent!);
    final body = StringBuffer()
      ..writeln(
        '**Applied the ${applied.design.name} design.** '
        '${applied.design.blurb}',
      );
    if (applied.added.isNotEmpty) {
      body.writeln('- Added: ${applied.added.join(', ')}.');
    }
    if (applied.skipped.isNotEmpty) {
      body.writeln('- Already there: ${applied.skipped.join(', ')}.');
    }
    final delta = after.score - before.score;
    body.writeln(
      '- Design quality: ${before.score}/100 -> ${after.score}/100'
      '${delta == 0 ? '' : ' (${delta > 0 ? '+' : ''}$delta)'}'
      ' - ${after.verdict}.',
    );
    if (after.headline.isNotEmpty) body.writeln('- ${after.headline}');
    // Everything the design added is now in the standing plan, so the next
    // build compiles it and the preview draws it.
    body.writeln('- Say "build it" to compile this into a .pkt.');
    return body.toString().trimRight();
  }

  void _writeVerification(
    StringBuffer body,
    ({bool verified, List<String> lines})? check,
  ) {
    body.writeln(
      NetworkAdviceEvidence.savedResult(
        check?.verified == true,
        arabic: Localizations.localeOf(context).languageCode == 'ar',
      ),
    );
    if (check == null) {
      body.writeln(
        '- Verification: not collected - the file was written but could not '
        'be audited, so the plan-vs-file match is unverified.',
      );
      return;
    }
    for (final line in check.lines) {
      body.writeln(line);
    }
  }

  /// What the generator actually exported, including what it could not.
  ///
  /// The counts alone say a file exists; the status says whether it is the
  /// lab the plan asked for. An incomplete export used to be invisible here,
  /// so a file missing devices read exactly like a complete one.
  void _writeExportStatus(StringBuffer body, Map<String, dynamic> report) {
    for (final line in BuildPreflight.exportStatus(report)) {
      body.writeln(line);
    }
  }

  /// A short export-status suffix for the artifact note, so the file list
  /// remembers a partial export instead of only the verification verdict.
  String _exportNote(Map<String, dynamic> report) {
    final status = '${report['status'] ?? ''}'.trim();
    if (status.isEmpty || status == 'VALID') return '';
    return '; export $status';
  }

  /// The design review of what was just built, written for a person rather
  /// than for a report.
  ///
  /// It says three things in order: how the design held up, what is worth
  /// fixing (worst first), and - when the review found something - which
  /// named designs would address it. The third part is the point of the
  /// whole loop: the review does not just criticise, it points at the designs
  /// in the library that fix what it complained about, and the ones that score
  /// well get remembered for next time.
  void _writeDesignReview(
    StringBuffer body,
    NetworkIntent intent,
    DesignReview review,
  ) {
    body
      ..writeln()
      ..writeln('**Design review: ${review.score}/100 (${review.verdict})**')
      ..writeln()
      ..writeln(review.headline);
    if (review.findings.isEmpty) {
      body
        ..writeln()
        ..writeln('Nothing to fix. ${review.strengths.join('. ')}.');
      return;
    }
    body
      ..writeln()
      ..writeln('- What holds up: ${review.strengths.join('; ')}.');
    for (final f in review.findings.take(4)) {
      final label = switch (f.severity) {
        DesignSeverity.fault => 'Wrong',
        DesignSeverity.gap => 'Missing',
        DesignSeverity.note => 'Worth knowing',
      };
      body.writeln(
        '- $label (${f.area}): ${f.message}'
        '${f.fix.isEmpty ? '' : ' ${f.fix}'}',
      );
    }
    if (review.findings.length > 4) {
      body.writeln('- And ${review.findings.length - 4} more.');
    }

    // The designs that would actually address what the review complained
    // about, best fit first - and what this shape scored last time it was
    // built, which is how a design gets better rather than merely repeated.
    final alternatives = DesignLibrary.suggestionsForReview(intent, review);
    if (alternatives.isEmpty) return;
    final remembered = DesignMemory.recallFor(intent);
    body
      ..writeln()
      ..writeln('Designs that would address this:');
    for (final s in alternatives.take(3)) {
      body.writeln(
        '- **${s.design.name}** - ${s.design.blurb}'
        '${s.reasons.isEmpty ? '' : ' (${s.reasons.join('; ')})'}',
      );
    }
    body.writeln(
      'Ask me to rebuild with one of those and I will apply it to the plan.',
    );
    if (remembered != null) {
      body.writeln(
        'This shape scored ${remembered.bestScore}/100 the last '
        '${remembered.builds == 1 ? 'time' : '${remembered.builds} times'} you '
        'built it.',
      );
    }
  }

  Future<String> _applyPktFix(ChatAction action) async {
    final payload = action.payload;
    final fixes =
        (payload['fixes'] as List?)
            ?.whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .toList() ??
        [
          <String, dynamic>{
            'id': payload['id'],
            'device': payload['device'],
            'severity': payload['severity'],
            'text': payload['text'],
            'fix_cli': payload['fix_cli'],
          },
        ];
    if (fixes.isEmpty) return 'There are no approved changes in this card.';
    final sourcePath = '${payload['path'] ?? ''}';
    final outName = '${payload['name'] ?? ''}';
    final project = _project.text.trim();
    final guardedGateway = fixes
        .where((fix) => fix.containsKey('expect_saved_gateway'))
        .toList();
    if (guardedGateway.isNotEmpty) {
      final audit = await PktCaptureAnalysis.audit(
        sourcePath,
        project: project,
      );
      final saved = PktAnalysisChat.snapshot(
        audit,
        path: sourcePath,
        name: outName,
      );
      if (guardedGateway.any(
        (fix) => !SavedGatewayEdit.matches(saved, fix, repaired: false),
      )) {
        throw StateError(
          'The saved gateway or host addressing changed since this proposal. '
          'No edit was made. Reopen the file and review it again.',
        );
      }
    }
    final preferOnDevice =
        _settings?.preferOnDevicePkt ?? SettingsService.isMobile;
    final engine = _engine();
    final engineHealthy = SettingsService.isMobile && preferOnDevice
        ? false
        : await engine.healthy;
    final hasStructuredXmlOps = fixes.any(
      (fix) =>
          fix['host_port'] is Map ||
          fix['server_service'] is Map ||
          fix['structural'] is Map,
    );
    Map<String, dynamic>? res;
    if (!preferOnDevice && engineHealthy && !hasStructuredXmlOps) {
      try {
        res = await engine.pktApplyFixes({
          'path': sourcePath,
          'fixes': fixes,
          'outName': outName,
          'project': project,
        });
      } catch (_) {
        res = null;
      }
    }
    if (res == null) {
      final docs = await getApplicationDocumentsDirectory();
      final outDir = Directory('${docs.path}${Platform.pathSeparator}output');
      res = await OnDevicePktFixer.applyFixesInBackground(
        sourcePath: sourcePath,
        fixes: fixes,
        outDir: outDir,
        outName: outName,
        project: project,
      );
    }
    final onDevice = res['onDevice'] == true;
    final findingIds =
        (payload['findingIds'] as List?)
            ?.map((id) => id.toString())
            .where((id) => id.isNotEmpty)
            .toList() ??
        fixes
            .map((fix) => '${fix['id'] ?? ''}')
            .where((id) => id.isNotEmpty)
            .toSet()
            .toList();
    String verdict = '';
    if (onDevice) {
      final localVerify = res['verification'];
      if (localVerify is Map) {
        final summary = '${localVerify['summary'] ?? ''}'.trim();
        if (summary.isNotEmpty) {
          verdict = '\n---\n**Verification:** $summary\n';
        }
      }
    } else {
      // Spec §9: do not take the fix at its word. Re-audit the file that came
      // out and check the finding is actually gone before saying it is fixed.
      verdict = await _verifyRepair(
        beforePath: sourcePath,
        afterPath: '${res['path'] ?? ''}',
        findingIds: findingIds,
      );
    }
    final fixedPath = '${res['path'] ?? ''}';
    final fixedName = '${res['name'] ?? outName}';
    if (guardedGateway.isNotEmpty) {
      final audit = await PktCaptureAnalysis.audit(fixedPath, project: project);
      final written = PktAnalysisChat.snapshot(
        audit,
        path: fixedPath,
        name: fixedName,
      );
      if (guardedGateway.any(
        (fix) => !SavedGatewayEdit.matches(written, fix, repaired: true),
      )) {
        throw StateError(
          'The new copy failed the saved gateway check. '
          'It was not opened or offered for export. The original is unchanged.',
        );
      }
      verdict =
          '\n---\n**Saved configuration verified:** The new default gateway '
          'was read back from the fixed copy. The host IP address and subnet '
          'mask are unchanged. No live connectivity test was run.\n';
    }
    final previousName = _state.captureName.isNotEmpty
        ? _state.captureName
        : (outName.isNotEmpty
              ? outName
              : File(sourcePath).uri.pathSegments.last);
    final rawAfterAudit = res['afterAudit'];
    if (onDevice && fixedPath.isNotEmpty) {
      _capturePath = fixedPath;
      _state.capturePath = fixedPath;
      _state.captureName = fixedName;
      if (rawAfterAudit is Map) {
        final afterAudit = Map<String, dynamic>.from(rawAfterAudit);
        final nextSnap = PktAnalysisChat.snapshot(
          afterAudit,
          path: fixedPath,
          name: fixedName,
        );
        if (_state.captureAnalysisJson.trim().isNotEmpty) {
          _state.previousCaptureAnalysisJson = _state.captureAnalysisJson;
        }
        _state.captureAnalysisJson = jsonEncode(nextSnap);
      }
      final mem = _memory;
      if (mem != null && mem.ready) {
        try {
          await mem.setSessionState(_conversation, _state.encode());
        } catch (_) {}
      }
    }
    final chainedNote = onDevice && fixedPath.isNotEmpty
        ? '\nActive file is now `$fixedName` — follow-up requests will edit this updated copy.\n'
        : '';
    final turn = ChatMessage(
      role: 'model',
      text: '${_appliedText(res, fixes)}$verdict$chainedNote',
      actions: [
        if (onDevice && fixedPath.isNotEmpty) ...[
          ChatAction(
            kind: 'pkt_open',
            summary: 'Open fixed copy ($fixedName)',
            payload: {'path': fixedPath, 'name': fixedName},
          ),
          ChatAction(
            kind: 'pkt_export',
            summary: 'Save fixed copy to folder',
            payload: {'path': fixedPath, 'name': fixedName},
          ),
          ChatAction(
            kind: 'pkt_scan',
            summary: 'Re-analyze fixed copy',
            payload: {'path': fixedPath, 'name': fixedName},
          ),
          ChatAction(
            kind: 'pkt_undo',
            summary: 'Switch back to previous save ($previousName)',
            payload: {
              'onDevice': true,
              'sourcePath': sourcePath,
              'sourceName': previousName,
            },
          ),
        ] else ...[
          ChatAction(
            kind: 'pkt_undo',
            summary: 'Undo this change (restores the save from before it)',
            payload: {'entryId': '${res['entryId'] ?? ''}'},
          ),
          const ChatAction(
            kind: 'ledger',
            summary: 'Show the audit ledger',
            payload: {},
          ),
        ],
      ],
      createdAt: DateTime.now().toIso8601String(),
    );
    if (mounted) {
      _setState(() => _messages = [..._messages, turn]);
      _jumpToEnd();
    }
    return 'Applied and re-encrypted. The original save was not modified.';
  }

  String _appliedText(
    Map<String, dynamic> res,
    List<Map<String, dynamic>> fixes,
  ) {
    final sha = '${res['sha256'] ?? ''}';
    final devices = fixes
        .map((fix) => '${fix['device'] ?? ''}')
        .where((name) => name.isNotEmpty)
        .toSet()
        .toList();
    final b = StringBuffer()
      ..writeln('**Approved fix applied, and the save was encrypted back.**')
      ..writeln()
      ..writeln('- Devices: ${devices.join(', ')}')
      ..writeln('- Changes approved: ${fixes.length}')
      ..writeln('- Result: `${res['name'] ?? ''}`')
      ..writeln('- Path: `${res['path'] ?? ''}`')
      ..writeln(
        '- SHA-256: `${sha.length >= 16 ? sha.substring(0, 16) : sha}...`',
      )
      ..writeln('- Bytes: ${res['bytes'] ?? '?'}')
      ..writeln();
    for (final d in ((res['diffs'] as List?) ?? const [])) {
      final m = Map<String, dynamic>.from(d as Map);
      b.writeln('**${m['device']}**');
      for (final c in ((m['changes'] as List?) ?? const [])) {
        final row = Map<String, dynamic>.from(c as Map);
        b.writeln('- ${row['section']}: `${row['command']}`');
      }
      for (final line in ((m['diff'] as List?) ?? const [])) {
        b.writeln('    $line');
      }
      b.writeln();
    }
    b.writeln(
      'The original save was NOT modified - this is a new file. '
      'Open it in Packet Tracer, or Undo to go back.',
    );
    return b.toString();
  }

  /// Put a file this conversation built into a folder the user can browse.
  ///
  /// On Android a lab built on-device lives in app-private storage that no
  /// file manager can open, so this hands the real bytes to the system's own
  /// save dialog: the user picks the folder and the file lands there. The
  /// app's copy is left alone - the manifest next to it still identifies the
  /// file as one this app generated.
  Future<String> _exportBuiltPkt(ChatAction action) async {
    final path = '${action.payload['path'] ?? ''}'.trim();
    if (path.isEmpty) return 'That card has no file to save.';
    final file = File(path);
    if (!file.existsSync()) {
      return 'That file is gone from this device ($path).';
    }
    final companion = File('$path.netbuilder.json');
    final result = await PktExportService.saveToChosenFolder(
      file,
      companion: companion.existsSync() ? companion : null,
    );
    if (result.cancelled && result.prompted && result.path.isEmpty) {
      return result.message;
    }
    if (!mounted) return result.message;
    _appendSystem('**Saved.** ${result.message}');
    return result.message;
  }

  /// Re-audit the result and report what the engine actually finds now.
  ///
  /// A failure here never invalidates the applied change: it is reported as
  /// applied-but-unverified rather than silently assumed to have worked.
  Future<String> _verifyRepair({
    required String beforePath,
    required String afterPath,
    required List<String> findingIds,
  }) async {
    if (beforePath.trim().isEmpty || afterPath.trim().isEmpty) return '';
    try {
      final engine = _engine();
      final project = _project.text.trim();
      final before = await engine.pktAudit(beforePath, project: project);
      final after = await engine.pktAudit(afterPath, project: project);
      final result = await engine.verifyRepair(
        before: before,
        after: after,
        fixes: findingIds.map((id) => {'id': id}).toList(),
      );
      final summary = '${result['summary'] ?? ''}'.trim();
      if (summary.isEmpty) return '';
      return '\n---\n**Verification:** $summary\n';
    } catch (e) {
      try {
        final local = await OnDevicePktFixer.verifyRepairFiles(
          beforePath: beforePath,
          afterPath: afterPath,
          findingIds: findingIds,
          project: _project.text.trim(),
        );
        final summary = '${local['summary'] ?? ''}'.trim();
        if (summary.isNotEmpty) {
          return '\n---\n**Verification:** $summary\n';
        }
      } catch (_) {}
      return '\n---\n**Verification:** could not be run ('
          '${e.toString().replaceFirst('Exception: ', '')}). '
          'The change is applied but unverified.\n';
    }
  }

  Future<String> _undoPktFix(ChatAction action) async {
    if (action.payload['onDevice'] == true) {
      final sourcePath = '${action.payload['sourcePath'] ?? ''}'.trim();
      final sourceName = '${action.payload['sourceName'] ?? 'original.pkt'}'
          .trim();
      if (sourcePath.isNotEmpty) {
        _capturePath = sourcePath;
        _state.capturePath = sourcePath;
        _state.captureName = sourceName;
        try {
          final file = File(sourcePath);
          if (file.existsSync()) {
            final bytes = await file.readAsBytes();
            final audit = OnDevicePktBuilder.auditReport(
              bytes,
              path: sourcePath,
              project: _project.text.trim(),
            );
            if (_state.captureAnalysisJson.trim().isNotEmpty) {
              _state.previousCaptureAnalysisJson = _state.captureAnalysisJson;
            }
            _state.captureAnalysisJson = jsonEncode(
              PktAnalysisChat.snapshot(
                audit,
                path: sourcePath,
                name: sourceName,
              ),
            );
          }
        } catch (_) {}
        final mem = _memory;
        if (mem != null && mem.ready) {
          try {
            await mem.setSessionState(_conversation, _state.encode());
          } catch (_) {}
        }
      }
      _appendSystem(
        '**Undone.** Active capture restored to `$sourceName` '
        '(`$sourcePath`). The fixed copy was left untouched so you can '
        'compare them.',
      );
      return 'Restored the previous save.';
    }
    final res = await _engine().pktUndo(
      entryId: '${action.payload['entryId'] ?? ''}',
    );
    _appendSystem(
      '**Undone.** The save from before that change was restored as '
      '`${res['name'] ?? ''}` (`${res['path'] ?? ''}`). The fixed file is '
      'untouched, so you can compare them.',
    );
    return 'Restored the previous state.';
  }

  Future<String> _showLedger() async {
    final report = await _engine().pktLedger();
    final b = StringBuffer()
      ..writeln('**Audit ledger**')
      ..writeln()
      ..writeln('- Entries: ${report['count'] ?? 0}')
      ..writeln('- Applied changes: ${report['applied'] ?? 0}')
      ..writeln('- Rejections: ${report['rejected'] ?? 0}')
      ..writeln('- Undos: ${report['undone'] ?? 0}')
      ..writeln('- Ledger file: `${report['path'] ?? ''}`')
      ..writeln();
    for (final e in ((report['entries'] as List?) ?? const [])) {
      final row = Map<String, dynamic>.from(e as Map);
      b.writeln(
        '- ${row['at']}  **${row['event']}**  '
        '${row['device'] ?? row['id'] ?? ''}  ${row['decision'] ?? ''}',
      );
    }
    b.writeln();
    b.writeln(
      'Keys are never recorded - a secret command is stored as '
      '•••••••• in the ledger.',
    );
    _appendSystem(b.toString());
    return 'Ledger shown.';
  }
}
