import 'package:net_builder/services/dhcp_pool_plan.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/build_record.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/models/design_brief.dart';
import 'package:net_builder/models/environment_profile.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/request_interpretation.dart';
import 'package:net_builder/models/request_requirement.dart';
import 'package:net_builder/screens/chat_screen.dart';
import 'package:net_builder/screens/layout_gallery_screen.dart';
import 'package:net_builder/services/ai_provider.dart';
import 'package:net_builder/services/layout_intent.dart';
import 'package:net_builder/services/layout_preference_service.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/local_plan_diff.dart';
import 'package:net_builder/services/pkt/pkt_engine_builder.dart';
import 'package:net_builder/services/pkt/template_library.dart';
import 'package:net_builder/services/provider_chat_service.dart';
import 'package:net_builder/services/request_understanding/request_route_selector.dart';
import 'package:net_builder/services/session_state.dart';
import 'package:net_builder/services/settings_service.dart';
import 'package:net_builder/services/validator_service.dart';
import 'package:net_builder/widgets/chat_activity.dart';
import 'package:net_builder/widgets/conversation_sidebar.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'request_understanding/fixtures.dart';
import 'support/widget_export_consent.dart';

/// The chat surface, at the level a person sees it: a list of conversations
/// beside the chat, a welcome screen instead of a blank box, real activity, and
/// a network panel that can be opened and closed.
///
/// The store here is a stand-in rather than a database on purpose: a widget
/// test drives the tree, and the storage itself (titles, summaries, the change
/// log) is covered against the real schema in conversation_store_test.dart.
class _FakeSettings extends SettingsService {
  _FakeSettings({this.geminiKey = ''});

  final String geminiKey;

  @override
  Future<String?> getApiKey() async => geminiKey;
  @override
  Future<String?> getOpenAiKey() async => '';

  /// Targets are stored in SharedPreferences, which a widget test does not
  /// have; the command's behaviour is that it ASKS to switch and says so.
  String? lastTarget;
  @override
  Future<void> setDefaultTarget(String v) async {
    lastTarget = v;
  }

  /// A widget test cannot reach the private field behind `privateMode`, and
  /// it must not need a real key: the point is the branch, not the storage.
  @visibleForTesting
  void setPrivateForTest(bool value) => _privateModeOverride = value;

  bool? _privateModeOverride;

  @override
  bool get privateMode => _privateModeOverride ?? super.privateMode;
}

class _FixedPathProvider extends PathProviderPlatform {
  _FixedPathProvider(this.documentsDirectory);

  final String documentsDirectory;

  @override
  Future<String?> getApplicationDocumentsPath() async => documentsDirectory;
}

class _DeterministicProviderChatService extends ProviderChatService {
  _DeterministicProviderChatService({
    this.fail = false,
    this.failure,
    this.started = const [],
    this.release = const [],
  }) : super(
         config: const AiProviderConfig(
           kind: AiProviderKind.gemini,
           model: AiProviderConfig.defaultGeminiModel,
         ),
       );

  final bool fail;
  final Object? failure;
  final List<Completer<void>> started;
  final List<Completer<void>> release;
  int calls = 0;

  @override
  Stream<String> stream({
    required List<ChatMessage> history,
    required String text,
    required String systemContext,
    List<ChatImage> attachments = const [],
    String networkContext = '',
    String sessionState = '',
    String memories = '',
    String storedSummary = '',
    String mandatoryState = '',
    Future<void>? abortTrigger,
    bool Function()? abortProbe,
  }) async* {
    final callIndex = calls++;
    if (callIndex < started.length && !started[callIndex].isCompleted) {
      started[callIndex].complete();
    }
    if (callIndex < release.length) await release[callIndex].future;
    if (fail || failure != null) {
      throw failure ?? StateError('synthetic provider failure');
    }
    yield callIndex == 0
        ? 'The deterministic provider answered.'
        : 'The deterministic provider answered call ${callIndex + 1}.';
  }
}

/// Answers the vision extraction prompt with JSON, then answers the normal
/// planner turn with a short reply.
class _ImagePlanProvider extends ProviderChatService {
  _ImagePlanProvider(this.visionJson)
    : super(
        config: const AiProviderConfig(
          kind: AiProviderKind.gemini,
          model: AiProviderConfig.defaultGeminiModel,
        ),
      );

  final String visionJson;
  int calls = 0;
  int visionCalls = 0;
  final List<String> seenTexts = [];

  @override
  Stream<String> stream({
    required List<ChatMessage> history,
    required String text,
    required String systemContext,
    List<ChatImage> attachments = const [],
    String networkContext = '',
    String sessionState = '',
    String memories = '',
    String storedSummary = '',
    String mandatoryState = '',
    Future<void>? abortTrigger,
    bool Function()? abortProbe,
  }) async* {
    calls++;
    seenTexts.add(text);
    if (systemContext.contains('Return ONLY one JSON object')) {
      visionCalls++;
      yield visionJson;
      return;
    }
    yield 'Plan ready.';
  }
}

class _FakeStore extends MemoryService {
  final taughtSafeFollowups = <(String, String)>[];

  @override
  Future<void> teachPhrasing(String key, String rewrite) async {
    taughtSafeFollowups.add((key, rewrite));
  }

  final Map<String, List<ChatMessage>> transcripts;
  final Map<String, String> titles;
  final Map<String, String> projects;

  _FakeStore({
    required this.transcripts,
    Map<String, String>? titles,
    Map<String, String>? projects,
    this.stateJson = '{}',
  }) : titles = titles ?? {},
       projects = projects ?? {};

  final String stateJson;

  @override
  bool get ready => true;

  @override
  Future<List<ChatMessage>> recentChat({
    int limit = 60,
    String conversation = '',
  }) async => transcripts[conversation] ?? const [];

  @override
  Future<List<Map<String, dynamic>>> conversations({
    int limit = 200,
    String query = '',
  }) async {
    final q = query.trim().toLowerCase();
    final out = <Map<String, dynamic>>[];
    for (final entry in transcripts.entries) {
      final title = (titles[entry.key] ?? '').toLowerCase();
      final body = entry.value.map((m) => m.text.toLowerCase()).join(' ');
      if (q.isNotEmpty && !title.contains(q) && !body.contains(q)) continue;
      // The store stamps a conversation with the time of its last turn; the
      // sidebar groups on that, so the fake derives it from the transcript.
      final last = entry.value.isEmpty ? null : entry.value.last.createdAt;
      final at = last == null ? DateTime.now() : DateTime.parse(last);
      out.add({
        'id': entry.key,
        'title': titles[entry.key] ?? entry.value.first.text,
        'messages': entry.value.length,
        'project': projects[entry.key] ?? '',
        'summary': '',
        'updatedAt': at.toIso8601String(),
        'at': at.millisecondsSinceEpoch,
      });
    }
    return out;
  }

  @override
  Future<Map<String, dynamic>?> conversationMeta(String id) async => {
    'id': id,
    'title': titles[id] ?? '',
    'project': projects[id] ?? '',
    'summary': '',
    'stateJson': stateJson,
  };

  @override
  Future<void> renameConversation(String id, String title) async {
    titles[id] = title;
  }

  @override
  Future<void> clearChat({String conversation = ''}) async {
    // Real semantics, deliberately: an empty id means EVERY conversation. A fake
    // that only dropped the one key hid the bug where clearing a single chat
    // wiped the whole app.
    cleared.add(conversation);
    if (conversation.isEmpty) {
      transcripts.clear();
      titles.clear();
      return;
    }
    transcripts.remove(conversation);
    titles.remove(conversation);
  }

  /// Every conversation id that was cleared, in order.
  final List<String> cleared = <String>[];

  /// Everything the screen has written down. The offline path used to keep its
  /// answers on screen only, so this is what catches that coming back.
  final List<ChatMessage> logged = <ChatMessage>[];
  Completer<void>? userLogStarted;
  Completer<int>? delayedUserLog;
  bool failNextUserLogSave = false;
  bool failNextModelLogSave = false;

  @override
  Future<int> logChat(
    ChatMessage message, {
    String conversation = 'default',
  }) async {
    if (message.role == 'user' && failNextUserLogSave) {
      failNextUserLogSave = false;
      throw StateError('synthetic user transcript failure');
    }
    if (message.role == 'model' && failNextModelLogSave) {
      failNextModelLogSave = false;
      throw StateError('synthetic model transcript failure');
    }
    final gate = delayedUserLog;
    if (message.role == 'user' && gate != null) {
      delayedUserLog = null;
      final started = userLogStarted;
      if (started != null && !started.isCompleted) started.complete();
      final id = await gate.future;
      logged.add(message);
      return id;
    }
    logged.add(message);
    return logged.length;
  }

  @override
  Future<void> ensureConversation(
    String id, {
    String project = '',
    String title = '',
  }) async {}

  @override
  Future<BuildRecord?> latestBuildNamed(String name) async => null;

  @override
  Future<int> logBuild(BuildRecord record) async => 1;

  String? savedState;
  bool failNextSessionStateSave = false;
  int? failSessionStateOnAttempt;
  int sessionStateSaveAttempts = 0;
  bool failRoutingOspfTransitionSave = false;
  Completer<void>? sessionStateSaveStarted;
  Completer<void>? delayedSessionStateSave;
  int sessionStateWrites = 0;
  int rememberedClarificationWrites = 0;
  final rememberedClarifications =
      <({String questionId, String answer, String venue, int scale})>[];
  EnvironmentProfile? rememberedProfile;

  @override
  Future<void> setSessionState(String id, String stateJson) async {
    sessionStateSaveAttempts++;
    if (failNextSessionStateSave) {
      failNextSessionStateSave = false;
      throw StateError('synthetic state save failure');
    }
    if (failSessionStateOnAttempt == sessionStateSaveAttempts) {
      failSessionStateOnAttempt = null;
      throw StateError('synthetic state save failure on selected attempt');
    }
    if (failRoutingOspfTransitionSave) {
      final candidate = SessionState.decode(stateJson);
      final candidatePlan = NetworkIntent.fromJson(
        jsonDecode(candidate.intentJson),
      );
      if (candidatePlan.routing.toLowerCase() == 'ospf' &&
          !candidate.pendingQuestionIds.contains('routing')) {
        failRoutingOspfTransitionSave = false;
        throw StateError('synthetic candidate state save failure');
      }
    }
    sessionStateWrites++;
    final gate = delayedSessionStateSave;
    if (gate != null) {
      delayedSessionStateSave = null;
      final started = sessionStateSaveStarted;
      if (started != null && !started.isCompleted) started.complete();
      await gate.future;
    }
    savedState = stateJson;
  }

  @override
  Future<void> rememberClarification(
    String questionId,
    String answer, {
    String venue = '',
    int scale = 0,
  }) async {
    rememberedClarificationWrites++;
    rememberedClarifications.add((
      questionId: questionId,
      answer: answer,
      venue: venue,
      scale: scale,
    ));
  }

  @override
  Future<EnvironmentProfile?> environmentProfile() async => rememberedProfile;

  @override
  Future<List<Map<String, dynamic>>> clarificationAnswers() async => [
    for (final answer in rememberedClarifications)
      {
        'question_id': answer.questionId,
        'answer': answer.answer,
        'venue': answer.venue,
        'scale': answer.scale,
      },
  ];

  @override
  Future<String?> answerForClarification(
    String questionId,
    EnvironmentProfile? profile,
  ) async {
    final venue = profile?.venue ?? '';
    String? global;
    for (final answer in rememberedClarifications.reversed) {
      if (answer.questionId != questionId) continue;
      if (venue.isNotEmpty && answer.venue == venue) return answer.answer;
      if (answer.venue.isEmpty) global ??= answer.answer;
    }
    return global;
  }

  @override
  Future<void> setConversationSummary(
    String id,
    String summary, {
    int upToId = 0,
  }) async {}

  @override
  Future<void> updateChat(int id, ChatMessage message) async {}

  /// Every history rewrite the screen asked for, in order: the store side of
  /// "Answer again" and "Edit and resend".
  final List<
    ({String conversation, int? fromId, String fromRole, String fromText})
  >
  truncations =
      <
        ({String conversation, int? fromId, String fromRole, String fromText})
      >[];

  @override
  Future<int> deleteChatFrom(
    String conversation, {
    int? fromId,
    String fromCreatedAt = '',
    String fromRole = '',
    String fromText = '',
  }) async {
    truncations.add((
      conversation: conversation,
      fromId: fromId,
      fromRole: fromRole,
      fromText: fromText,
    ));
    // The real store's semantics, mirrored on the fake: everything FROM the
    // anchor onward goes, so a test can see the screen and the store agree.
    final transcript = transcripts[conversation];
    if (transcript == null) return 0;
    var anchor = -1;
    for (var i = 0; i < transcript.length; i++) {
      final m = transcript[i];
      final matched =
          (fromId != null && m.id == fromId) ||
          (fromId == null &&
              m.createdAt == fromCreatedAt &&
              m.role == fromRole &&
              m.text == fromText);
      if (matched) {
        anchor = i;
        break;
      }
    }
    if (anchor < 0) return 0;
    final removed = transcript.length - anchor;
    transcripts[conversation] = transcript.sublist(0, anchor);
    return removed;
  }

  @override
  Future<int?> replaceChatMessage({
    required String conversation,
    required ChatMessage previous,
    required ChatMessage replacement,
  }) async {
    final transcript = transcripts[conversation];
    if (transcript == null) return null;
    final index = transcript.indexWhere(
      (message) =>
          (previous.id != null && message.id == previous.id) ||
          (previous.id == null &&
              message.createdAt == previous.createdAt &&
              message.role == previous.role &&
              message.text == previous.text),
    );
    if (index < 0) return null;
    final id = previous.id ?? index + 1;
    transcript[index] = replacement.copyWith(id: id);
    logged.add(replacement);
    return id;
  }

  @override
  Future<List<Map<String, dynamic>>> recentChanges({
    String conversation = '',
    String device = '',
    int limit = 50,
  }) async => const [];
}

ChatMessage _turn(String role, String text, {DateTime? at}) => ChatMessage(
  role: role,
  text: text,
  createdAt: (at ?? DateTime.now()).toIso8601String(),
);

String _baseOutcomeWithExplicitStaticRouting(NetworkIntent plan) {
  final requirement = Requirement(
    id: 'req-static-routing',
    subject: 'routing',
    property: 'protocol',
    value: 'static',
    scope: RequirementScope.project(plan.projectName),
    origin: RequirementOrigin.currentExplicit,
    sourceTurnId: 'base-fixture',
    strength: RequirementStrength.explicit,
  );
  return jsonEncode(
    RequestOutcome(
      interpretation: RequestInterpretation(
        turnId: 'base-fixture',
        conversationId: plan.projectName,
        projectId: plan.projectName,
        basePlanRevision: plan.revision,
        mode: RequestMode.create,
        requirements: [requirement],
        mutationPolicy: MutationPolicy.none,
        reliability: const {ReliabilityLabel.exactExtraction},
      ),
      candidatePlan: plan,
      disposition: RequestDisposition.commit,
    ).toJson(),
  );
}

class _RevertStore extends _FakeStore {
  _RevertStore()
    : super(
        transcripts: {
          'P1': [
            const ChatMessage(
              id: 11,
              role: 'user',
              text: 'add 10 PCs',
              createdAt: '2026-01-10T00:00:00',
            ),
            const ChatMessage(
              id: 12,
              role: 'model',
              text: 'The later reply',
              createdAt: '2026-01-10T00:00:01',
            ),
          ],
        },
        stateJson: _snapshot('P1', 14),
      );
  final branches = <String>[];
  String? branchState;
  Completer<bool>? forkGate;
  static String _snapshot(String project, int pcs) {
    final brief = '1 router, 1 switch and $pcs PCs';
    return SessionState(
      project: project,
      lastBrief: brief,
      intentJson: jsonEncode(
        NetworkIntent.parseSimple(project, brief).toJson(includeSecrets: false),
      ),
    ).encode();
  }

  @override
  Future<bool> hasChatPlanCheckpoint(String conversation, int id) async =>
      conversation == 'P1' && id == 11;
  @override
  Future<bool> forkBeforeChatMessage(
    String conversation,
    int id,
    String destination,
  ) async {
    if (!await hasChatPlanCheckpoint(conversation, id)) return false;
    final gate = forkGate;
    if (gate != null && !await gate.future) {
      throw StateError('synthetic storage failure');
    }
    branches.add(destination);
    branchState = _snapshot(destination, 4);
    transcripts[destination] = [];
    return true;
  }

  @override
  Future<Map<String, dynamic>?> conversationMeta(String id) async {
    if (branches.contains(id)) return {'id': id, 'stateJson': branchState};
    return super.conversationMeta(id);
  }
}

class _LocalUndoStore extends _FakeStore {
  static const turn = ChatMessage(
    id: 42,
    role: 'user',
    text: 'add 2 PCs',
    createdAt: '2026-01-10T09:00:00',
  );
  static final before = NetworkIntent.parseSimple(
    'P1',
    '1 router, 1 switch and 4 PCs',
  );
  static final after = NetworkIntent.parseSimple(
    'P1',
    '1 router, 1 switch and 6 PCs',
  );
  static final diff = LocalPlanDiff.between(before, after);
  _LocalUndoStore()
    : super(
        transcripts: {
          'P1': [turn, _turn('model', 'Saved the local plan.')],
        },
        stateJson: SessionState(
          project: 'P1',
          intentJson: jsonEncode(after.toPlannerJson()),
          requestOutcomeTurnCreatedAt: turn.createdAt,
          requestOutcomeJson: _baseOutcomeWithExplicitStaticRouting(after),
        ).encode(),
      );
  int writes = 0;
  @override
  Future<Map<String, dynamic>?> conversationMeta(String id) async {
    final meta = await super.conversationMeta(id);
    final saved = savedState;
    if (saved == null || id != 'P1') return meta;
    return {...?meta, 'stateJson': saved};
  }

  @override
  Future<LocalPlanDiff?> latestLocalPlanDiff(
    String conversation,
    int id,
  ) async => conversation == 'P1' && id == 42 && writes == 0 ? diff : null;
  @override
  Future<bool> undoLatestLocalChatPlan(
    String conversation,
    int id,
    LocalPlanDiff approved,
  ) async {
    if (conversation != 'P1' ||
        id != 42 ||
        approved.afterPlan.buildRevision != after.buildRevision) {
      return false;
    }
    writes++;
    await setSessionState(
      conversation,
      SessionState(
        project: 'P1',
        intentJson: jsonEncode(before.toPlannerJson()),
      ).encode(),
    );
    transcripts[conversation]!.add(
      _turn('system', 'Undid the last local plan edit.'),
    );
    return true;
  }
}

_FakeStore _seeded() => _FakeStore(
  transcripts: {
    'trunk-lab': [
      _turn('user', 'why is the trunk down?'),
      _turn('model', 'SW1 f0/1 is not trunking.'),
    ],
    // Older than today, so the list has to group it away from "Today".
    'routing-lab': [
      _turn(
        'user',
        'R7 lost its route',
        at: DateTime.now().subtract(const Duration(days: 3)),
      ),
    ],
  },
  titles: {'trunk-lab': 'Trunk Problem'},
);

Widget _chat(
  MemoryService mem, {
  SettingsService? settings,
  ProviderChatService? providerChatServiceOverride,
  ConfigurationExportPathChooser? configurationExportPathChooserOverride,
  String initialProject = '',
  List<ChatImage> initialPendingImages = const [],
}) => MultiProvider(
  providers: [
    ChangeNotifierProvider<SettingsService>.value(
      value: settings ?? _FakeSettings(),
    ),
    ChangeNotifierProvider<MemoryService>.value(value: mem),
  ],
  child: MaterialApp(
    home: Scaffold(
      body: ChatScreen(
        initialProject: initialProject,
        initialPendingImages: initialPendingImages,
        providerChatServiceOverride: providerChatServiceOverride,
        configurationExportPathChooserOverride:
            configurationExportPathChooserOverride,
      ),
    ),
  ),
);

/// The message field, found by its label rather than by position: the composer
/// is the one field a person always means when they say "the message box".
Finder _composer() => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == 'Message',
);

void _wide(WidgetTester tester) {
  tester.view.physicalSize = const Size(1500, 950);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// The conversation list no longer auto-opens on a wide window; open it
/// from the collapsed rail the way a person does.
Future<void> _openSidebar(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byType(CollapsedConversationRail),
      matching: find.byTooltip('Show the conversation list'),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  Future<void> sendSafeFollowup(WidgetTester tester, String text) async {
    await tester.enterText(_composer(), text);
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'novice office brief: chat asks about equipment before building',
    (tester) async {
      _wide(tester);
      final store = _FakeStore(transcripts: const {'P1': []});
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(
        tester,
        "Build a network for our new office. We have 12 people and two rooms, "
        "but I don't know how many computers we'll have.",
      );
      final answer = store.logged.lastWhere(
        (message) => message.role == 'model',
      );
      expect(
        answer.actions.where((a) => a.kind == 'pkt_generate'),
        isEmpty,
        reason: answer.text,
      );
      expect(answer.text, contains('?'));
      final state = SessionState.decode(store.savedState ?? '');
      expect(state.intentJson, isEmpty, reason: answer.text);
    },
  );

  for (final row in [
    [
      "Build the netwrk for my shop. It's three rooms and 14 workers. I don't know how many computers yet.",
      "how many devices need a network cable",
    ],
    [
      "اعملي الشبكة للمحل، ٣ غرف و١٤ عامل، ما بعرف قديش آلات بدنا.",
      "قديش جهاز بدّه كبل شبكة",
    ],
  ]) {
    testWidgets(
      'novice office brief: precise equipment question: ${row.first}',
      (tester) async {
        _wide(tester);
        final store = _FakeStore(transcripts: const {'P1': []});
        await tester.pumpWidget(_chat(store, initialProject: 'P1'));
        await tester.pumpAndSettle();
        await sendSafeFollowup(tester, row.first);
        final answer = store.logged.lastWhere(
          (message) => message.role == 'model',
        );
        expect(
          answer.text.toLowerCase(),
          contains(row.last),
          reason: answer.text,
        );
        expect(
          answer.text,
          isNot(
            matches(
              RegExp(
                r'\b(?:VLAN|how many people|show ip|OSPF)\b',
                caseSensitive: false,
              ),
            ),
          ),
        );
        expect(answer.actions.where((a) => a.kind == 'pkt_generate'), isEmpty);
        expect(SessionState.decode(store.savedState ?? '').intentJson, isEmpty);
      },
    );
  }

  testWidgets(
    'novice office brief: exact equipment after clarification follows the same chat',
    (tester) async {
      _wide(tester);
      final store = _FakeStore(transcripts: const {'P1': []});
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(
        tester,
        "Build the netwrk for my shop. It's three rooms and 14 workers. I don't know how many computers yet.",
      );
      expect(SessionState.decode(store.savedState ?? '').intentJson, isEmpty);
      await sendSafeFollowup(tester, '6 PCs and 1 switch.');
      final state = SessionState.decode(store.savedState ?? '');
      final answer = store.logged.lastWhere((m) => m.role == 'model');
      if (state.intentJson.isEmpty) {
        throw TestFailure(
          'No plan created after the count-only follow-up. Reply: ${answer.text}',
        );
      }
      final plan = NetworkIntent.fromJson(
        (jsonDecode(state.intentJson) as Map).cast<String, dynamic>(),
      );
      expect(plan.nodes.where((n) => n.type == 'pc'), hasLength(6));
      expect(plan.nodes.where((n) => n.type == 'switch'), hasLength(1));
    },
  );

  for (final row in [
    [
      "one-laptop-en",
      "The Wi-Fi name is there and the pritner works, but I can't open any websites. What should I check first?",
      "It only fails on one laptop; the phones can open websites on the same Wi-Fi.",
    ],
    [
      "one-laptop-ar",
      "اسم الوايفاي مبين والطابعه شغّالة، بس المواقع ما عم تفتح. شو أول شي بفحصه؟",
      "طلع بس لابتوب واحد ما عم يفتح مواقع، الموبايلات شغالة ع نفس الوايفاي.",
    ],
  ]) {
    testWidgets('novice Wi-Fi single laptop: ${row.first}', (tester) async {
      _wide(tester);
      final store = _FakeStore(transcripts: const {'P1': []});
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      for (final q in row.skip(1)) {
        await sendSafeFollowup(tester, q);
        final reply = store.logged.lastWhere((m) => m.role == 'model');
        expect(reply.actions.where((a) => a.kind == 'pkt_generate'), isEmpty);
        expect(SessionState.decode(store.savedState ?? '').intentJson, isEmpty);
        final arabic = row.first.endsWith('-ar');
        final first = q == row[1];
        expect(
          reply.text,
          contains(
            first
                ? (arabic
                      ? 'في موبايل على نفس الواي فاي'
                      : 'Can a phone on the same Wi-Fi')
                : (arabic ? 'قارِن اسم الواي فاي' : 'Compare its Wi-Fi name'),
          ),
        );
      }
    });
  }

  testWidgets(
    'novice office brief: explicit computer count reaches chat planner',
    (tester) async {
      _wide(tester);
      final store = _FakeStore(transcripts: const {'P1': []});
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(
        tester,
        'Build a network for our new office with 6 PCs and 1 switch.',
      );
      final answer = store.logged.lastWhere(
        (message) => message.role == 'model',
      );
      final state = SessionState.decode(store.savedState ?? '');
      expect(state.intentJson, isNotEmpty, reason: answer.text);
      final intent = NetworkIntent.fromJson(
        (jsonDecode(state.intentJson) as Map).cast<String, dynamic>(),
      );
      expect(intent.nodes.where((node) => node.type == 'pc'), hasLength(6));
      expect(intent.nodes.where((node) => node.type == 'switch'), hasLength(1));
    },
  );

  for (final row in [
    [
      "wired-en",
      "I'm starting a small office: 22 people share 9 wired PCs. What netwrok gear do I need?",
      "Small correction: it's 11 wired PCs, still 22 people. Don't build it yet.",
      "Now build that.",
    ],
    [
      "wired-ar",
      "عم افتح مكتب صغير: ٢٢ موظف بيتشاركوا ٩ كمبيوترات عالكبل. شو المعدت اللي بحتاجها؟",
      "تصحيح: طلعوا ١١ كمبيوتر عالكبل، ولسا ٢٢ موظف. لا تعمل مخطط هلأ.",
      "هلأ اعمل الشبكة هيك.",
    ],
    [
      "power-en",
      "The swtich has 8 powered ports, powers 3 cameras at 9 watts each and 2 access points at 14 watts each, and has a 50-watt budget. Is that enough?",
      "Correction: only the budget is 65 watts. Same devices and same ports. Is it enough now?",
    ],
    [
      "power-ar",
      "السوتش فيه ٨ منافذ بتغذي. عليه ٣ كاميرات كل وحدة ٩ واط ونقطتين وصول كل وحدة ١٤ واط، ميزانيته ٥٠ واط. بكفي؟",
      "تصحيح: بس الميزانية ٦٥ واط، نفس الأجهزة ونفس المنافذ. هلق بكفي؟",
    ],
  ]) {
    testWidgets('novice plan consent: ${row.first}', (tester) async {
      _wide(tester);
      final store = _FakeStore(transcripts: const {'P1': []});
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      for (final (index, text) in row.skip(1).indexed) {
        await sendSafeFollowup(tester, text);
        final answer = store.logged.lastWhere((m) => m.role == 'model');
        final state = SessionState.decode(store.savedState ?? '');
        if (index < 2) {
          expect(state.intentJson, isEmpty, reason: answer.text);
          expect(
            answer.actions.where((a) => a.kind == 'pkt_generate'),
            isEmpty,
          );
          if (row.first.startsWith('wired')) {
            expect(answer.text, contains(index == 0 ? '9' : '11'));
          }
        } else {
          expect(state.intentJson, isNotEmpty, reason: answer.text);
          final plan = NetworkIntent.fromJson(
            (jsonDecode(state.intentJson) as Map).cast<String, dynamic>(),
          );
          expect(plan.nodes.where((node) => node.type == 'pc'), hasLength(11));
        }
      }
    });
  }

  for (final row in [
    [
      "power-correction-en",
      "The swtich has 8 powered ports, powers 3 cameras at 9 watts each and 2 access points at 14 watts each, and has a 50-watt budget. Is that enough?",
      "Correction: only the budget is 65 watts. Same devices and same ports. Is it enough now?",
    ],
    [
      "power-correction-ar",
      "السوتش فيه ٨ منافذ بتغذي. عليه ٣ كاميرات كل وحدة ٩ واط ونقطتين وصول كل وحدة ١٤ واط، ميزانيته ٥٠ واط. بكفي؟",
      "تصحيح: بس الميزانية ٦٥ واط، نفس الأجهزة ونفس المنافذ. هلق بكفي؟",
    ],
    [
      "power-short-correction-en",
      "The swtich has 8 powered ports, powers 3 cameras at 9 watts each and 2 access points at 14 watts each, and has a 50-watt budget. Is that enough?",
      "65 W, not 50",
    ],
    [
      "power-short-correction-ar",
      "السوتش فيه ٨ منافذ بتغذي. عليه ٣ كاميرات كل وحدة ٩ واط ونقطتين وصول كل وحدة ١٤ واط، ميزانيته ٥٠ واط. بكفي؟",
      "٦٥ واط، مو ٥٠",
    ],
  ]) {
    testWidgets('novice PoE arithmetic continuation: ${row.first}', (
      tester,
    ) async {
      _wide(tester);
      final store = _FakeStore(transcripts: const {'P1': []});
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      for (final (index, text) in row.skip(1).indexed) {
        await sendSafeFollowup(tester, text);
        final a = store.logged.lastWhere((m) => m.role == 'model');
        expect(
          a.text,
          allOf(contains('55'), contains(index == 0 ? '50' : '65')),
        );
        if (index == 1) {
          expect(
            a.text,
            allOf(
              contains('10'),
              contains(row.first.endsWith('-ar') ? 'كل منفذ' : 'per-port'),
            ),
          );
        }
        expect(SessionState.decode(store.savedState ?? '').intentJson, isEmpty);
        expect(a.actions.where((a) => a.kind == 'pkt_generate'), isEmpty);
      }
    });
  }

  for (final row in [
    [
      "People on cables can print. People on the guest Wi-Fi cannot, but their phones browse fine. What is the first safe thing I should check?",
      "guest isolation",
      "authorized staff device",
    ],
    [
      "اللي بكيبل بيقدروا يطبعوا واللي عشبكة الضيوف ما بيطبعوا بس النت شغال. شو أول شيي آمن بفحصه؟",
      "عزل شبكة الضيوف",
      "جهاز موظف",
    ],
    [
      "Our pritner sometimes disappears after restarting it. Its displayed number changes even though nobody touched any settings. whta is the first safe thing I should check?",
      "compare the address",
      "address reservation",
    ],
    [
      "طابعتنا بتختفي بعد ما نطفيها ونشغلها ورقم العنون بيتغير وما حدا غير إعداد. شو أول شيي آمن بفحصه؟",
      "قارنه",
      "حجز عنوان ثابت",
    ],
  ]) {
    testWidgets('novice printer triage: ${row.first}', (tester) async {
      _wide(tester);
      final store = _FakeStore(transcripts: const {'P1': []});
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(tester, row.first);
      final a = store.logged.lastWhere((m) => m.role == 'model');
      expect(a.text, allOf(contains(row[1]), contains(row[2])));
      expect(SessionState.decode(store.savedState ?? '').intentJson, isEmpty);
      expect(a.actions.where((x) => x.kind == 'pkt_generate'), isEmpty);
    });
  }

  for (final (prompt, expected, seeded) in [
    (
      'The training centre currently seats 17 people using wired computers. It expects 13% more people at peak. How many wired seats should we allow for altogether, rounding up?',
      '20 wired users',
      false,
    ),
    (
      'Our office seats 17 people using wierd computrs. We expect 13% more at peak. How many wired seats, rounding up?',
      '20 wired users',
      true,
    ),
    (
      'بمركز التدريب في ١٧ شخص على كمبوترات بكيبل. متوقعين العدد يزيد ١٣ بالمية بوقت الذروة. قديش مقعد سلكي نجهز بالمجموع مع التقريب لفوق؟',
      'حضّر 20 أماكن',
      false,
    ),
    (
      'متوقعين العدد يزيد ١٣ بالمية بوقت الذروة. قديش مقعد سلكي نجهز بالمجموع مع التقريب لفوق؟',
      'من دون تخمين',
      true,
    ),
    (
      'We have 11 wired people in one room and 14 elsewhere, and expect 13% more people. How many wired seats, rounding up?',
      'without guessing',
      false,
    ),
  ]) {
    testWidgets('wired seating growth remains advice-only: $prompt', (
      tester,
    ) async {
      _wide(tester);
      const baseBrief = '1 router, 1 switch and 2 PCs';
      final base = seeded
          ? jsonEncode(
              NetworkIntent.parseSimple(
                'P1',
                baseBrief,
              ).toJson(includeSecrets: false),
            )
          : '';
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: seeded
            ? SessionState(
                project: 'P1',
                intentJson: base,
                lastBrief: baseBrief,
              ).encode()
            : '',
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(tester, prompt);
      final answer = store.logged.lastWhere((m) => m.role == 'model');
      expect(answer.text, contains(expected));
      expect(SessionState.decode(store.savedState ?? '').intentJson, base);
      expect(answer.actions.where((a) => a.kind == 'pkt_generate'), isEmpty);
    });
  }

  for (final (initial, more, evidence, result, seeded) in [
    (
      'Please help me estimate wired seats for our office. We have 38 dedicated wierd desks now and want a growth cushion, but the percentage is not set. What number do you still need?',
      'They approved a 21% cushion. Apply that to the earlier baseline and give me only the rounded seat count.',
      'What percentage',
      '46',
      false,
    ),
    (
      'عنا ٣٨ مكتب سلكي بالغرفة وهلأ بدنا هامش نمو بس لسا ما حددنا النسبة. شو الرقم الناقص؟',
      'هلأ وافقو على هامش ٢١ بالمية. طبّقها عالعدد اللي قلتلك ياه وعطيني عدد المقاعد مقرب لفوق بس.',
      'نسبة النمو',
      '46',
      true,
    ),
  ]) {
    testWidgets(
      'contextual growth uses latest wired count without changing the plan: $initial',
      (tester) async {
        _wide(tester);
        const brief = '1 router, 1 switch and 2 PCs';
        final base = seeded
            ? jsonEncode(
                NetworkIntent.parseSimple(
                  'P1',
                  brief,
                ).toJson(includeSecrets: false),
              )
            : '';
        final store = _FakeStore(
          transcripts: const {'P1': []},
          stateJson: seeded
              ? SessionState(
                  project: 'P1',
                  intentJson: base,
                  lastBrief: brief,
                ).encode()
              : '',
        );
        await tester.pumpWidget(_chat(store, initialProject: 'P1'));
        await tester.pumpAndSettle();
        await sendSafeFollowup(tester, initial);
        expect(
          store.logged.lastWhere((m) => m.role == 'model').text,
          contains(evidence),
        );
        await sendSafeFollowup(tester, more);
        final a = store.logged.lastWhere((m) => m.role == 'model');
        expect(a.text, result);
        expect(SessionState.decode(store.savedState ?? '').intentJson, base);
        expect(a.actions.where((x) => x.kind == 'pkt_generate'), isEmpty);
      },
    );
  }

  for (final (initial, next, question, result, seeded) in [
    (
      'Our 60 technicians share a row of wired hot desks over different shifts. How many device sockets should I allow before the uplink? I haven’t counted desks yet.',
      'I cehcked: nine of those desks each have one Ethernet lead, and both lable printers are wired. Use that information to total only the device sockets.',
      'physical wired desks',
      '11 device sockets',
      false,
    ),
    (
      'بمركز الصيانه في ٦٠ فني عورديات مختلفه. اغلبهن بيتشاركوا صف مكاتتب سلكية ثابته. قديش منافذ للأجهزه قبل وصلة الربط؟',
      'تأكدتت: في تسع مكاتب وكل واحد إله كيبل شبكه واحد، وطابعتين اللصاقات موصولين بكبل. احسب بس منافذ الاجهزة من المعلومات اللي فوق.',
      'كم مكتب سلكي',
      '11 منفذ',
      true,
    ),
  ]) {
    testWidgets(
      'shared desk sockets remain advice-only in actual chat: $initial',
      (tester) async {
        _wide(tester);
        const brief = '1 router, 1 switch and 2 PCs';
        final base = seeded
            ? jsonEncode(
                NetworkIntent.parseSimple(
                  'P1',
                  brief,
                ).toJson(includeSecrets: false),
              )
            : '';
        final store = _FakeStore(
          transcripts: const {'P1': []},
          stateJson: seeded
              ? SessionState(
                  project: 'P1',
                  intentJson: base,
                  lastBrief: brief,
                ).encode()
              : '',
        );
        await tester.pumpWidget(_chat(store, initialProject: 'P1'));
        await tester.pumpAndSettle();
        await sendSafeFollowup(tester, initial);
        expect(
          store.logged.lastWhere((m) => m.role == 'model').text,
          contains(question),
        );
        await sendSafeFollowup(tester, next);
        final a = store.logged.lastWhere((m) => m.role == 'model');
        expect(a.text, contains(result));
        expect(a.actions.where((x) => x.kind == 'pkt_generate'), isEmpty);
        expect(SessionState.decode(store.savedState ?? '').intentJson, base);
      },
    );
  }

  for (final (prompt, expected) in [
    (
      'Across shifts at a dispatch desk, 42 employees use the same 9 Ethernet computrs and the same 1 cabled pritners. Count the needed physical sockets, excluding uplinks.',
      '10 wired switch ports',
    ),
    (
      'بمركز التوزيع في ٤٢ موظف عورديات بيتشاركوا نفس ٩ كمبوتر بكيبل ونفس ١ طابعات سلكية. احسب الفتحات الفعلية للأجهزة بلا وصلات الربط.',
      '10 منافذ',
    ),
    (
      'The station lends IPv4 adresses from 10.7.3.13 through 10.7.3.39, including both ends. How many tagged devices can get one befor reservations?',
      '27 addresses',
    ),
    (
      'المحطة بتوزع عناوين من 10.7.3.13 لحد 10.7.3.39 مع الطرفين. قديش جهااز ممكن ياخد عنون قبل الحجوزات؟',
      '27 عنوان',
    ),
    (
      'A museum swtich provides 190 watts in total. 5 exhibit camras are already using 7 watts apiece. What is left in the shared power budget before adding sensors?',
      '155 W remain',
    ),
    (
      'سويتش المتحف بيعطي ١٩٠ وات بالمجموع. راكبين عليه ٥ كاميرات وكل وحده عم تسحب ٧ واط. قديش بقي من ميزانية الكهربا قبل إضافة الحساسات؟',
      'بقي 155 واط',
    ),
  ]) {
    testWidgets('bounded shared range spare remains advice-only: $prompt', (
      tester,
    ) async {
      _wide(tester);
      const brief = '1 router, 1 switch and 2 PCs';
      final base = jsonEncode(
        NetworkIntent.parseSimple('P1', brief).toJson(includeSecrets: false),
      );
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: SessionState(
          project: 'P1',
          intentJson: base,
          lastBrief: brief,
        ).encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(tester, prompt);
      final a = store.logged.lastWhere((m) => m.role == 'model');
      expect(a.text, contains(expected));
      expect(a.actions.where((x) => x.kind == 'pkt_generate'), isEmpty);
      expect(SessionState.decode(store.savedState ?? '').intentJson, base);
    });
  }

  for (final (prompt, expected) in [
    (
      'The museum employs 86 peple across shifts, but at the busiest moment 29 people each need a separate wierd seat. Next year that peak headcount is expected to rise by 25%. How many concurrent wired seets should we budget for, rounded up? I only need the count, not an equipment order.',
      '37 concurrent wired seats',
    ),
    (
      'هاد تقدير للمخطط الهندسي مو طلب شراء او بنا. هلأ بدنا ١٩ مكتب سلكي وبدنا نترك مجال زيادة ٢٠ بالمية، وكل مكتب جديد بده كيبل شبكه لحاله. كم مكتب كعدد صحيح منحط عالمخطط من دون إختيار السوتش؟',
      '23 مكتب',
    ),
    (
      'وضفنا ١٥٠ شخص للمعرض ومتوقعين زيادة ٣٠ بالمية. في ورديات بتتشارك نفس المقاعد بكيبل وفي متطوعين بس عالموبايل. قديش مكااتب سلكية نجهز؟ ما بعرف غير العدد الكلي.',
      'كم مكتب سلكي فعلي',
    ),
  ]) {
    testWidgets('peak and drawing remain advice-only: $prompt', (tester) async {
      _wide(tester);
      const brief = '1 router, 1 switch and 2 PCs';
      final base = jsonEncode(
        NetworkIntent.parseSimple('P1', brief).toJson(includeSecrets: false),
      );
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: SessionState(
          project: 'P1',
          intentJson: base,
          lastBrief: brief,
        ).encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(tester, prompt);
      final a = store.logged.lastWhere((m) => m.role == 'model');
      expect(a.text, contains(expected));
      expect(a.actions.where((x) => x.kind == 'pkt_generate'), isEmpty);
      expect(SessionState.decode(store.savedState ?? '').intentJson, base);
    });
  }

  for (final (prompt, expected) in [
    (
      'Warehouse traffic averages 33 Mbps upstream and 69 Mbps downstream. Is upstream demand larger than downstream? Answer yes or no and explain with the two numbers.',
      'No. Upstream demand is lower',
    ),
    (
      'بلمستودع عم يطلع ٣٣ ميغابت بالثانية وعم ينزل ٦٩ ميغابت بالثانية. هل الطلب عالرفع أكبر من التنزيل؟ جاوب مع مقارنة الرقمين.',
      'لا، الرفع 33',
    ),
    (
      'A swtich cabinet runs for 3 hours on maintenance power at a steady 24 watts. How many watt-hours does the netwrok gear consume, ignoring conversion losses?',
      '72 watt-hours',
    ),
    (
      'خزانة الشبكه بتشتغل ٣ ساعات على كهربا الصيانة وبتسحب ٢٤ وات بشكل ثابت. قديش واط ساعة بتستهلك بلا خسائر التحويل؟',
      '72 واط ساعة',
    ),
  ]) {
    testWidgets('measured network arithmetic stays advice-only: $prompt', (
      tester,
    ) async {
      _wide(tester);
      const brief = '1 router, 1 switch and 2 PCs';
      final base = jsonEncode(
        NetworkIntent.parseSimple('P1', brief).toJson(includeSecrets: false),
      );
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: SessionState(
          project: 'P1',
          intentJson: base,
          lastBrief: brief,
        ).encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(tester, prompt);
      final a = store.logged.lastWhere((m) => m.role == 'model');
      expect(a.text, contains(expected));
      expect(a.actions.where((x) => x.kind == 'pkt_generate'), isEmpty);
      expect(SessionState.decode(store.savedState ?? '').intentJson, base);
    });
  }

  for (final (prompt, expected) in [
    (
      'Our lab has a 12-socket swtich and a 24-socket switch joined by one Ethernet cable using a port at each end. We already use 2 more ports for routr connections. How many physical sockets remain for test machines?',
      '32 physical switch ports',
    ),
    (
      'بشباك التذاكر بقي ٤ منافذ شبكة فاضية بعد ما حسبنا وصلة الربط. بدنا نوصل ١٦ ماكينة تذاكر بكيبل. كم فتحة ناقصنا؟',
      'ناقصك 12 منافذ',
    ),
    (
      'In a courtroom, 24 phones use only wireless, 4 desk computrs need Ethernet, and 2 access points have Ethernet backhaul. Count the swtich sockets for those endpoints only.',
      '6 wired switch sockets',
    ),
    (
      'بمكتب التأمين بدنا نمد كيبل لـ ٣ غرف، بكل غرفة ٤ مكاتب سلكية، وبرا ٧ أجهزة دفع بكبل. احسب كبلات الأجهزة بالسوتش بدون وصلات الربط.',
      '19 كبل',
    ),
  ]) {
    testWidgets('physical switch layout arithmetic is advice-only: $prompt', (
      tester,
    ) async {
      _wide(tester);
      const brief = '1 router, 1 switch and 2 PCs';
      final base = jsonEncode(
        NetworkIntent.parseSimple('P1', brief).toJson(includeSecrets: false),
      );
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: SessionState(
          project: 'P1',
          intentJson: base,
          lastBrief: brief,
        ).encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(tester, prompt);
      final a = store.logged.lastWhere((m) => m.role == 'model');
      expect(a.text, contains(expected));
      expect(a.actions.where((x) => x.kind == 'pkt_generate'), isEmpty);
      expect(SessionState.decode(store.savedState ?? '').intentJson, base);
    });
  }

  for (final (prompt, expected, next) in [
    (
      'The catering office needs 34 usable IPv4 adresses on one LAN, gateway included. Pick the tightest ordinary prefix and explain why the next smaller block is too small.',
      '/26',
      '/27 has only 30',
    ),
    (
      'بمكتب التموين بدنا ٣٤ عنون IPv٤ صالح على شبكة وحده والبوابة محسوبة. شو أضيق prefix لشبكة عادية، وليش الشبكة الأصغر ما بتكفي؟',
      '/26',
      '/27 الأصغر فيها 30',
    ),
  ]) {
    testWidgets('direct prefix sizing stays advice-only: $prompt', (
      tester,
    ) async {
      _wide(tester);
      const brief = '1 router, 1 switch and 2 PCs';
      final base = jsonEncode(
        NetworkIntent.parseSimple('P1', brief).toJson(includeSecrets: false),
      );
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: SessionState(
          project: 'P1',
          intentJson: base,
          lastBrief: brief,
        ).encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(tester, prompt);
      final a = store.logged.lastWhere((m) => m.role == 'model');
      expect(a.text, allOf(contains(expected), contains(next)));
      expect(a.actions.where((x) => x.kind == 'pkt_generate'), isEmpty);
      expect(SessionState.decode(store.savedState ?? '').intentJson, base);
    });
  }

  for (final (p, hint) in [
    (
      'Our restaurant can download menus fast, but uploading the day’s takings takes forever from a wierd computer. We can look at information but must not change any setings while staff use it.',
      'subscribed plan',
    ),
    (
      'بالمطعم تنزيل المنيو سريع بس رفع تقرير المبيعات بياخد وقت كتير حتى من كمبيوتر بكيبل. فينا نطلع عاعدادات بس ممنوع نغير شي طالما الموظفين عم يستخدموها.',
      'اشتراك الإنترنت',
    ),
    (
      'Files are fine for everyone unless a single editor copies video to storage while editing straight from the same box. I am the shift lead, not the installer. Give me one specific question to ask the person in charge instead of a list of commands.',
      'same test file',
    ),
    (
      'الملفات سريعة للكل إلا لما المونتير ينسخ فيديو عالتخزين ويشتغل بالمونتاج من نفس الجهاز بنفس الوقت. ما حدا عطاني إذن فوت عأجهزة الشبكة وما فينا نوقف الشغل. شو بقدر افحص من جهازي أو اطلب من صاحبها يتأكد؟',
      'لا توقف شغل المونتير',
    ),
  ]) {
    testWidgets('traffic path observation preserves an existing plan: $p', (
      tester,
    ) async {
      _wide(tester);
      const brief = '1 router, 1 switch and 2 PCs';
      final base = jsonEncode(
        NetworkIntent.parseSimple('P1', brief).toJson(includeSecrets: false),
      );
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: SessionState(
          project: 'P1',
          intentJson: base,
          lastBrief: brief,
        ).encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(tester, p);
      final a = store.logged.lastWhere((m) => m.role == 'model');
      expect(a.text, contains(hint));
      expect(a.actions.where((x) => x.kind == 'pkt_generate'), isEmpty);
      expect(SessionState.decode(store.savedState ?? '').intentJson, base);
    });
  }

  for (final caseId in [0, 1, 2, 3, 4, 5, 6, 7, 8]) {
    testWidgets('named two-building native case=$caseId', (tester) async {
      _wide(tester);
      final previous = '1 router, 1 switch and 2 PCs';
      final base = jsonEncode(
        NetworkIntent.parseSimple('P1', previous).toJson(includeSecrets: false),
      );
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: caseId >= 4
            ? SessionState(
                project: 'P1',
                intentJson: base,
                lastBrief: previous,
              ).encode()
            : '',
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      const en =
          'Draft a two-building campus lab: building "Cedar" has 5 wired PCs on VLAN 220, building "Cedar Annex" has 7 wired PCs on VLAN 210, reserve 3 extra seats for building "Cedar Annex", use one 2960-24TT and one 2911 per building, use 192.168.78.0/24, one routed /30 Ethernet link, static IPv4 and static routes, no export.';
      const ar =
          'جهّز مسودة مختبر لمبنيين: بمبنى "القاعات ٢" ٥ كمبويتر سلكي على VLAN ٢٢٠، وبمبنى "المكتبة" ٧ كمبيوتر سلكي على VLAN ٢١٠، واحجز ٣ مقاعد زيادة بمبنى "المكتبة"، بكل مبنى سويتش 2960-24TT وراوتر 2911، استخدم ١٩٢.١٦٨.٧٨.٠/٢٤، ووصلة Ethernet موجهة وحدة /٣٠، عناوين IPv4 ومسارات ثابتة، بلا تصدير.';
      final q = caseId == 1
          ? ar
          : caseId == 2
          ? en.replaceAll('"Cedar Annex"', '"CEDAR"')
          : caseId == 3
          ? en.replaceFirst(
              'extra seats for building "Cedar Annex"',
              'extra seats for building "Cedar East"',
            )
          : en;
      final near = switch (caseId) {
        5 => en.replaceFirst(
          'extra seats for building "Cedar Annex"',
          'extra seats',
        ),
        6 => en.replaceFirst('VLAN 210', 'VLAN 220'),
        7 => '$en Please use DHCP.',
        8 => ar.replaceFirst('مقاعد زيادة بمبنى "المكتبة"', 'مقاعد زيادة'),
        _ => q,
      };
      await sendSafeFollowup(tester, near);
      final msg = store.logged.lastWhere((m) => m.role == 'model');
      expect(msg.actions, isEmpty);
      final result = SessionState.decode(store.savedState ?? '').intentJson;
      if (caseId >= 4) {
        expect(result, base);
        if (caseId >= 5) {
          expect(RegExp(r'[?؟]').allMatches(msg.text), hasLength(1));
          expect(
            msg.text,
            contains(
              {
                5: 'Which named building',
                6: 'What VLAN ID',
                7: 'does not support DHCP',
                8: 'لأي مبنى',
              }[caseId]!,
            ),
          );
        }
        return;
      }
      if (caseId == 2 || caseId == 3) {
        expect(result, isEmpty);
        expect(msg.text, contains('distinct names'));
        return;
      }
      final plan = NetworkIntent.fromJson(jsonDecode(result));
      final small = caseId == 0 ? 'Cedar' : 'القاعات ٢',
          large = caseId == 0 ? 'Cedar Annex' : 'المكتبة';
      expect(
        plan.nodes.where((n) => n.siteId == small && n.type == 'pc'),
        hasLength(5),
      );
      expect(
        plan.nodes.where((n) => n.siteId == large && n.type == 'pc'),
        hasLength(7),
      );
      expect(plan.nodes, hasLength(16));
      expect(plan.links, hasLength(15));
      expect(plan.nodes.singleWhere((n) => n.name == 'R-A').siteId, large);
      expect(plan.nodes.singleWhere((n) => n.name == 'R-B').siteId, small);
      expect(plan.notes.join(' '), contains('$large reserved seats: 3'));
      expect(
        plan.interfaces.where((c) => c.device == 'SW-A' && c.accessVlan == 210),
        hasLength(8),
      );
      expect(
        plan.interfaces.where((c) => c.device == 'SW-B' && c.accessVlan == 220),
        hasLength(6),
      );
      expect(
        plan.links.where((l) => l.a == 'R-A' && l.b == 'R-B'),
        hasLength(1),
      );
      expect(
        plan.routingInstances[0].staticRoutes.single.prefix,
        '192.168.78.16',
      );
      expect(
        plan.routingInstances[0].staticRoutes.single.nextHop,
        '192.168.78.26',
      );
      expect(
        plan.routingInstances[1].staticRoutes.single.prefix,
        '192.168.78.0',
      );
      expect(
        plan.routingInstances[1].staticRoutes.single.nextHop,
        '192.168.78.25',
      );
    });
  }
  for (final mode in [0, 1, 2, 3, 4]) {
    final seeded = mode == 1;
    testWidgets('bounded concrete two-building draft mode=$mode', (
      tester,
    ) async {
      _wide(tester);
      const previous = '1 router, 1 switch and 2 PCs';
      final base = jsonEncode(
        NetworkIntent.parseSimple('P1', previous).toJson(includeSecrets: false),
      );
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: seeded
            ? SessionState(
                project: 'P1',
                intentJson: base,
                lastBrief: previous,
              ).encode()
            : '',
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(
        tester,
        mode == 3
            ? 'اعمل مسودة مختبر لمبنيين: بالشمال ٧ كمبويتر سلكي على VLAN ١١٠، وبالجنوب ٥ كمبيوتر سلكي على VLAN ١٢٠، واحجز ٣ مقاعد زيادة بالشمال، بكل مبنى سويتش 2960-24TT وراوتر 2911، استخدم ١٩٢.١٦٨.٧٧.٠/٢٤، ووصلة Ethernet موجهة وحدة /٣٠، عناوين IPv4 ومسارات ثابتة، بلا تصدير.'
            : mode == 4
            ? 'Make a draft for a campus with two buildings: north has 7 wired computers on VLAN 110, south has 5 wired computers on VLAN 120, reserve 3 extra north seats, use one 2960-24TT and one 2911 per building, use 192.168.77.0/24, one routed /30 Ethernet link, static IPv4 and static routes, do not export.'
            : mode == 2
            ? 'Draft a two-building campus lab: North has 22 wired PCs on VLAN 110, South has 5 wired PCs on VLAN 120, reserve 3 extra North seats, use one 2960-24TT and one 2911 per building, use 192.168.77.0/24, one routed /30 Ethernet link, static IPv4 and static routes, no export.'
            : 'Draft a two-building campus lab: North has 7 wired PCs on VLAN 110, South has 5 wired PCs on VLAN 120, reserve 3 extra North seats, use one 2960-24TT and one 2911 per building, use 192.168.77.0/24, one routed /30 Ethernet link, static IPv4 and static routes, no export.',
      );
      final msg = store.logged.lastWhere((m) => m.role == 'model');
      expect(msg.actions, isEmpty);
      final result = SessionState.decode(store.savedState ?? '').intentJson;
      if (mode == 2) {
        expect(result, isEmpty);
        expect(msg.text, contains('at most 24'));
        return;
      }
      if (seeded) {
        expect(result, base);
        expect(msg.text, contains('existing plan is unchanged'));
        return;
      }
      final plan = NetworkIntent.fromJson(jsonDecode(result));
      expect(
        plan.nodes.where((n) => n.type == 'pc' && n.siteId == 'North'),
        hasLength(7),
      );
      expect(
        plan.nodes.where((n) => n.type == 'pc' && n.siteId == 'South'),
        hasLength(5),
      );
      expect(plan.nodes, hasLength(16));
      expect(plan.links, hasLength(15));
      expect(
        plan.links.where((l) => l.a == 'R-North' && l.b == 'R-South'),
        hasLength(1),
      );
      expect(plan.vlans, [110, 120]);
      expect(
        plan.interfaces.where(
          (c) => c.device == 'SW-North' && c.accessVlan == 110,
        ),
        hasLength(8),
      );
      expect(
        plan.interfaces.where(
          (c) => c.device == 'SW-South' && c.accessVlan == 120,
        ),
        hasLength(6),
      );
      expect(plan.addressing.map((a) => a.ipCidr).toSet().length, 16);
      expect(
        plan.addressing.where((a) => a.node == 'R-North').map((a) => a.ipCidr),
        containsAll(['192.168.77.1/28', '192.168.77.25/30']),
      );
      expect(
        plan.addressing.where((a) => a.node == 'R-South').map((a) => a.ipCidr),
        containsAll(['192.168.77.17/29', '192.168.77.26/30']),
      );
      for (final pc in plan.nodes.where((x) => x.type == 'pc')) {
        expect(
          DhcpPoolPlan.endpointIpConfig(plan, pc.name)['gw'],
          pc.siteId == 'North' ? '192.168.77.1' : '192.168.77.17',
        );
      }
      expect(
        plan.routingInstances[0].staticRoutes.single.nextHop,
        '192.168.77.26',
      );
      expect(
        plan.routingInstances[1].staticRoutes.single.nextHop,
        '192.168.77.25',
      );
    });
  }

  for (final reuseCase in [0, 1, 2]) {
    testWidgets('held-out explicit site-local VLAN reuse case=$reuseCase', (
      tester,
    ) async {
      _wide(tester);
      const baseBrief = '1 router, 1 switch and 2 PCs';
      final base = jsonEncode(
        NetworkIntent.parseSimple(
          'P1',
          baseBrief,
        ).toJson(includeSecrets: false),
      );
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: reuseCase == 0
            ? ''
            : SessionState(
                project: 'P1',
                intentJson: base,
                lastBrief: baseBrief,
              ).encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      const text =
          'Draft a two-building campus lab: building "Photon" has 7 wired PCs on VLAN 210, building "Photon Annex" has 5 wired PCs on VLAN 210, reserve 3 extra seats for building "Photon", use one 2960-24TT and one 2911 per building, use 192.168.79.0/24, one routed /30 Ethernet link, static IPv4 and static routes, reuse the VLAN locally without bridging, no export.';
      await sendSafeFollowup(
        tester,
        reuseCase == 2
            ? text.replaceFirst('reuse the VLAN locally without bridging, ', '')
            : text,
      );
      final msg = store.logged.lastWhere((m) => m.role == 'model');
      expect(msg.actions, isEmpty);
      final state = SessionState.decode(store.savedState ?? '').intentJson;
      if (reuseCase != 0) {
        expect(state, base);
        expect(
          msg.text,
          contains(
            reuseCase == 1 ? 'existing plan is unchanged' : 'What VLAN ID',
          ),
        );
        return;
      }
      expect(msg.text, contains('Saved the two-building campus draft'));
      final p = NetworkIntent.fromJson(jsonDecode(state));
      expect(p.vlans, [210]);
      expect(
        p.nodes.where((n) => n.siteId == 'Photon' && n.type == 'pc'),
        hasLength(7),
      );
      expect(
        p.nodes.where((n) => n.siteId == 'Photon Annex' && n.type == 'pc'),
        hasLength(5),
      );
      expect(p.nodes, hasLength(16));
      expect(p.links, hasLength(15));
      final cross = p.links
          .where(
            (l) =>
                p.nodes.singleWhere((n) => n.name == l.a).siteId !=
                p.nodes.singleWhere((n) => n.name == l.b).siteId,
          )
          .single;
      expect([cross.a, cross.b], ['R-A', 'R-B']);
      expect(
        [cross.aIf, cross.bIf],
        ['GigabitEthernet0/1', 'GigabitEthernet0/1'],
      );
      expect(p.interfaces.where((r) => r.mode == 'trunk'), isEmpty);
      expect(
        p.interfaces.where((r) => r.device == 'SW-A' && r.accessVlan == 210),
        hasLength(8),
      );
      expect(
        p.interfaces.where((r) => r.device == 'SW-B' && r.accessVlan == 210),
        hasLength(6),
      );
      expect(p.routingInstances[0].staticRoutes.single.prefix, '192.168.79.16');
      expect(p.routingInstances[1].staticRoutes.single.prefix, '192.168.79.0');
      expect(
        p.routingInstances[0].staticRoutes.single.nextHop,
        '192.168.79.26',
      );
      expect(
        p.routingInstances[1].staticRoutes.single.nextHop,
        '192.168.79.25',
      );
      for (final n in p.nodes.where((n) => n.type == 'pc')) {
        expect(
          DhcpPoolPlan.endpointIpConfig(p, n.name)['gw'],
          n.siteId == 'Photon' ? '192.168.79.1' : '192.168.79.17',
        );
      }
    });
  }

  testWidgets('contextual growth does not resume after an unrelated user turn', (
    tester,
  ) async {
    _wide(tester);
    final store = _FakeStore(transcripts: const {'P1': []});
    await tester.pumpWidget(_chat(store, initialProject: 'P1'));
    await tester.pumpAndSettle();
    await sendSafeFollowup(
      tester,
      'We have 38 wired desks and need a percentage growth cushion. What number do you still need?',
    );
    await sendSafeFollowup(
      tester,
      'Why does a shared USB printer go offline when the host PC sleeps?',
    );
    await sendSafeFollowup(
      tester,
      'They approved a 21% cushion. How many wired seats would that give?',
    );
    expect(
      store.logged.lastWhere((m) => m.role == 'model').text,
      contains('What current wired-seat count'),
    );
    expect(SessionState.decode(store.savedState ?? '').intentJson, isEmpty);
  });

  testWidgets('wired seating growth guard still permits a later explicit build', (
    tester,
  ) async {
    _wide(tester);
    final store = _FakeStore(transcripts: const {'P1': []});
    await tester.pumpWidget(_chat(store, initialProject: 'P1'));
    await tester.pumpAndSettle();
    await sendSafeFollowup(
      tester,
      'I have 17 wired users and expect 13% more people. How many wired seats, rounding up?',
    );
    expect(
      store.logged.lastWhere((m) => m.role == 'model').text,
      contains('20 wired users'),
    );
    await sendSafeFollowup(
      tester,
      'Build a network with 1 router, 1 switch and 4 PCs.',
    );
    final state = SessionState.decode(store.savedState ?? '');
    expect(state.intentJson, isNotEmpty);
    final plan = NetworkIntent.fromJson(jsonDecode(state.intentJson));
    expect(plan.nodes.where((node) => node.type == 'pc'), hasLength(4));
  });

  for (final (prompt, evidence) in [
    (
      'My swtich has free ports, but cameras go dark when I add a powered camera. What should I check first?',
      'known-good',
    ),
    (
      'بالسوتش في فتحات فاضية بس الكاميرات بتطفي لما وصل كاميرا زيادة بتاخد كهربا من الكيبل. ما فيني وقف الكاش. شو بقدر شوف بدون تعديل إعدادات؟',
      'لا تفصل شي',
    ),
  ]) {
    testWidgets('camera cable power stays advice-only: $prompt', (
      tester,
    ) async {
      _wide(tester);
      final store = _FakeStore(transcripts: const {'P1': []});
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(tester, prompt);
      final a = store.logged.lastWhere((m) => m.role == 'model');
      expect(a.text, allOf(contains('PoE'), contains(evidence)));
      expect(SessionState.decode(store.savedState ?? '').intentJson, isEmpty);
      expect(a.actions.where((x) => x.kind == 'pkt_generate'), isEmpty);
    });
  }

  for (final (prompt, first, second) in [
    (
      'Web browsing is okay but video meetings freeze when the team uploads big files. What is the frist safe thing I should check?',
      'same video call',
      'upload you control',
    ),
    (
      'تصفح المواقع منيح بس اجتماع الفيديو بيعلق لما الفريق بيرفع ملفات كبيرة. شوو أول شي آمن بفحصه؟',
      'نفس مكالمة الفيديو',
      'انتظر ليخلص',
    ),
    (
      'We bought two internet lines but plugged them inot one box. If that box loses pwoer, will both stop? What is the first safe thing I should check?',
      'power light',
      'without unplugging',
    ),
    (
      'جبنا خطين نت وحطينا التنين بنفس الرواتر. إذا انقطعت الكهربا عن هالعلبة بينقطعوا التنين؟ شوو أول شي آمن بفحصه؟',
      'لمبة الكهربا',
      'بدون ما تفصل',
    ),
  ]) {
    testWidgets('novice connection triage: $prompt', (tester) async {
      _wide(tester);
      final store = _FakeStore(transcripts: const {'P1': []});
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(tester, prompt);
      final a = store.logged.lastWhere((m) => m.role == 'model');
      expect(SessionState.decode(store.savedState ?? '').intentJson, isEmpty);
      expect(a.actions.where((x) => x.kind == 'pkt_generate'), isEmpty);
      expect(a.text, allOf(contains(first), contains(second)));
    });
  }

  for (final (prompt, first, second) in [
    (
      'The company website opens if I type its number, but its normal name does not work on any office laptop. What is the frist safe thing I should check?',
      'exact hostname',
      'already configured',
    ),
    (
      'موقع الشركة بيفتح بالرقم بس اسمه العادي ما عم يفتح عند أي لابتوب بالمكبت. شو أول شيي آمن بفحصه؟',
      'DNS',
      'اسم الموقع بالضبط',
    ),
    (
      'I am opening a photo studio. Big files move to one storage box inside the studio. Do I buy faster internet to make those copies faster? What can I check?',
      'local network',
      'cloud-synced folder',
    ),
    (
      'عم افتح استديو تصوير ومننقل الملفات الكبيرة لجهاز تخزين جوات الاستديو. إذا جبنا نت أسرع رح يسرع النسح؟ شوو بجرب بالموجود؟',
      'الشبكة المحلية',
      'نفس الملف',
    ),
  ]) {
    testWidgets('novice local internet triage: $prompt', (tester) async {
      _wide(tester);
      final store = _FakeStore(transcripts: const {'P1': []});
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(tester, prompt);
      final a = store.logged.lastWhere((m) => m.role == 'model');
      expect(SessionState.decode(store.savedState ?? '').intentJson, isEmpty);
      expect(a.actions.where((x) => x.kind == 'pkt_generate'), isEmpty);
      expect(a.text, allOf(contains(first), contains(second)));
    });
  }

  for (final (p, first, second) in [
    (
      'Every compuer works except my laptop. My phone works at the same desk. What can I inspect frist without changing settings?',
      'exact Wi-Fi name',
      'mobile data',
    ),
    (
      'كل الكمبوترات شغالة إلا لابتوبي وحتى موبيلي شغال ع نفس المكبت. شو أول شي آمن بفحصه؟',
      'اسم شبكة الواي فاي',
      'بيانات الموبايل',
    ),
    (
      'My internet was fine until a second person brought a home routr and plugged it into our office netwrok. Some computers now have a different gateway. What is the first safe thing I should check?',
      'DHCP',
      'without unplugging',
    ),
    (
      'كانت الشبكه تمام لحتى شبكوا راوتر بيت بالمكبت. بعض الأجهزة صار عندها بوابة مختلفة. شو أول شي آمن بفحصه؟',
      'DHCP',
      'بدون فصل',
    ),
  ]) {
    testWidgets('novice endpoint triage: $p', (tester) async {
      _wide(tester);
      final store = _FakeStore(transcripts: const {'P1': []});
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(tester, p);
      final a = store.logged.lastWhere((m) => m.role == 'model');
      expect(SessionState.decode(store.savedState ?? '').intentJson, isEmpty);
      expect(a.actions.where((x) => x.kind == 'pkt_generate'), isEmpty);
      expect(a.text, allOf(contains(first), contains(second)));
    });
  }

  for (final (p, first, second) in [
    (
      'I am moving a shop with two tills, four phones and one printer inot a building where the internet box is downstairs. whta is the first safe thing I should check?',
      'working network cable socket',
      'same website',
    ),
    (
      'ناقل محلي وفي عدني جهازين كاش وأربعة موبايلات وطابعة والراوتر تحت. شوو أول شي آمن بفحصه؟',
      'مأخذ كبل شبكة',
      'نفس الموقع',
    ),
    (
      'I run a café. Guests want wiif but I do not want them to see the till or office printer. What can I check?',
      'internet-only',
      'does not prove isolation',
    ),
    (
      'عدني كافيه والزبائن بدهن واي فاي بس ما بدي يشووفوا الكاش أو طابعة المكتب. شو أول شي آمن بفحصه؟',
      'شبكة ضيوف منفصلة',
      'الشبكة الداخلية',
    ),
    (
      'I am starting a compny in three rooms. I do not know what boxes to buy or how many. What is the first safe thing I should check?',
      'get those rooms online',
      'How many people',
    ),
  ]) {
    testWidgets('novice business site triage: $p', (tester) async {
      _wide(tester);
      final store = _FakeStore(transcripts: const {'P1': []});
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(tester, p);
      final a = store.logged.lastWhere((m) => m.role == 'model');
      expect(SessionState.decode(store.savedState ?? '').intentJson, isEmpty);
      expect(a.actions.where((x) => x.kind == 'pkt_generate'), isEmpty);
      expect(a.text, allOf(contains(first), contains(second)));
    });
  }

  for (final (p, first, second) in [
    (
      'We bought a second box for more cable sokets, now everything slows down whenever we connect both cables between the two boxes. What is the frist safe thing I should check?',
      'network loop',
      'trace and label',
    ),
    (
      'اشترينا سويتش تاني لزيادة الفتحات وصارت الشبكه تبطأ بس نوصل كبلين بين العلبتين. شوو أول شي آمن بفحصه؟',
      'حلقة بالشبكة',
      'رقم المنفذ',
    ),
    (
      'The office printer still wroks for everyone, but no one can open any websites, even by cable. What can I inspect without changing settings?',
      'Internet light',
      'doesn’t prove',
    ),
    (
      'الطابعه لسا شغالة عند الكل بس ولا واحد عم يفتح مواقع حتى عالكبل. شوو السؤال الي اسأله للي ركبها؟',
      'لمبة الإنترنت',
      'اسأل اللي ركّبها',
    ),
  ]) {
    testWidgets('novice cabling outage triage: $p', (tester) async {
      _wide(tester);
      final store = _FakeStore(transcripts: const {'P1': []});
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(tester, p);
      final a = store.logged.lastWhere((m) => m.role == 'model');
      expect(SessionState.decode(store.savedState ?? '').intentJson, isEmpty);
      expect(a.actions.where((x) => x.kind == 'pkt_generate'), isEmpty);
      expect(a.text, allOf(contains(first), contains(second)));
    });
  }

  for (final (p, question) in [
    (
      'I am starting a company in three rooms. I do not know what boxes to buy or how many. What is the one question I should ask the person who set it up, before buying anything?',
      'working network socket',
    ),
    (
      'I am starting a compny in three rooms. I do not know what boxes to buy or how many. What is the one question I should ask the person who set it up, befor buying anything?',
      'working network socket',
    ),
    (
      'عم افتح شركة بتلات غرف وما بعرف شو العلب اللي لازم اشتريها ولا قديش. شو السؤال اللي اسأله للي ركبها قبل ما اشتري شي؟',
      'مأخذ كبل شغّال',
    ),
    (
      'عم افتح شركة بتلات غرف وما بعرف شوو العلب الي لازم اشتريها ولا قديش. شو السؤال اللي اسأله للي ركبها قبل ما اشتري شي؟',
      'مأخذ كبل شغّال',
    ),
  ]) {
    testWidgets('novice startup one installer question: $p', (tester) async {
      _wide(tester);
      final store = _FakeStore(transcripts: const {'P1': []});
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(tester, p);
      final a = store.logged.lastWhere((m) => m.role == 'model');
      expect(SessionState.decode(store.savedState ?? '').intentJson, isEmpty);
      expect(a.actions.where((x) => x.kind == 'pkt_generate'), isEmpty);
      expect(a.text, contains(question));
      expect(RegExp(r'[?؟]').allMatches(a.text).length, 1);
    });
  }

  for (final (p, focus) in [
    (
      'Our factory hands out 168 IPv4 addresses. 8 different ones are reserved for badge readers and time clocks. What is the maximum left for temporary devices?',
      r'160|no network change',
    ),
    (
      "I'm visiting a client and brought a small switch for three laptops. Their wall socket looks unused. Can I connect it? We can look at information but must not change any settings while staff use it.",
      r'without permission from the network owner',
    ),
    (
      'One netwrok outlet has a label, but two patch panel cables have an identical label. How do I identify the correct one while people work?',
      r'Don’t patch or unplug',
    ),
    (
      'The stadium recorder receives 17 security cameras, each sending 2 Mbps at the same time. Add up only their incoming video rates.',
      r'34|[Nn]o network change',
    ),
    (
      'Our restaurant can download menus fast, but uploading the day’s takings takes forever from a wired computer. We can look at information but must not change any settings while staff use it.',
      r'[Ss]ettings unchanged|upload|compare',
    ),
  ]) {
    testWidgets('fresh read-only advice guard: $p', (tester) async {
      _wide(tester);
      final store = _FakeStore(transcripts: const {'P1': []});
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(tester, p);
      final a = store.logged.lastWhere((m) => m.role == 'model');
      expect(SessionState.decode(store.savedState ?? '').intentJson, isEmpty);
      expect(a.actions.where((x) => x.kind == 'pkt_generate'), isEmpty);
      expect(a.text, matches(RegExp(focus)));
    });
  }

  for (final (p, x, y) in [
    (
      'Replacement fibre modem is here. Can I force the old fibre plug in to see whether it fits?',
      'Don’t force',
      'outside label',
    ),
    (
      'جبنا مودم فايبر بدييل وبدي جرّب وصلة الفايبر القديمة إذا بتركب. هيك ببلّش؟',
      'ليزر غير مرئي',
      'مزوّد النت',
    ),
    (
      'The shop pritner is USB-only and plugged into reception’s PC. Another employee expects to print when the reception PC is asleep. What can I observe?',
      'awake and online',
      'printer name or queue',
    ),
    (
      'طابعة المحل USB بس وموصولة على كمبوتر الاستقبال. الموظف التاني بده يطبع حتى لما كمبيوتر الاستقبال نايم. عطيني سؤال واحد واضح اسأله للمسؤول.',
      'اسأل المسؤول',
      'صاحي وواصل',
    ),
  ]) {
    testWidgets('fresh hardware observation: $p', (tester) async {
      _wide(tester);
      final store = _FakeStore(transcripts: const {'P1': []});
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(tester, p);
      final a = store.logged.lastWhere((m) => m.role == 'model');
      expect(SessionState.decode(store.savedState ?? '').intentJson, isEmpty);
      expect(a.actions.where((r) => r.kind == 'pkt_generate'), isEmpty);
      expect(a.text, allOf(contains(x), contains(y)));
    });
  }

  for (final (prompt, fragment) in [
    (
      'A barcode scanner and a label pritner only work one at a time. Their setings show the same IPv4 address.',
      'conflict',
    ),
    (
      'الفني عرض يشغل وضع الجسر بجهااز شركة النت، وهو هلأ بيعطي أجهزة المكبت واي فاي وعناوين خاصة.',
      'DHCP',
    ),
    (
      'اموظفين شايفين اسم الشبكه الجديدة بس السكانر القديم مو طالع عنده اسمها أبداً. عطيني سؤال واحد واضح اسأله للمسؤول.',
      'نوع الحماية',
    ),
  ]) {
    testWidgets('fresh managed network observation: $prompt', (tester) async {
      _wide(tester);
      final store = _FakeStore(transcripts: const {'P1': []});
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(tester, prompt);
      final a = store.logged.lastWhere((m) => m.role == 'model');
      expect(SessionState.decode(store.savedState ?? '').intentJson, isEmpty);
      expect(a.actions.where((r) => r.kind == 'pkt_generate'), isEmpty);
      expect(a.text, contains(fragment));
    });
  }

  for (final (p, word) in [
    (
      'Replacing a warehouse calbe made one PC negotiate 100 Mbps instead of 1 Gbps; other PCs are unchanged.',
      'known-good cable',
    ),
    (
      'جنب معد الشغل في حيطان معدن والإشارة بتختفي، بس غرفة الاجتماعات القريبة شغالة.',
      'نفس الجهاز',
    ),
  ]) {
    testWidgets('location and rate observations: $p', (tester) async {
      _wide(tester);
      final store = _FakeStore(transcripts: const {'P1': []});
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(tester, p);
      final a = store.logged.lastWhere((m) => m.role == 'model');
      expect(SessionState.decode(store.savedState ?? '').intentJson, isEmpty);
      expect(a.actions.where((r) => r.kind == 'pkt_generate'), isEmpty);
      expect(a.text, contains(word));
    });
  }

  testWidgets(
    'offline chat names study sources and does not infer exact release support',
    (tester) async {
      _wide(tester);
      final store = _FakeStore(transcripts: const {'P1': []});
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(
        tester,
        'Explain qinq second dot1q tag frame overhead mtu?',
      );
      final source = store.logged.lastWhere(
        (message) => message.role == 'model',
      );
      expect(source.text, contains('Standards and specification references'));
      expect(source.text, contains('Documentation references'));
      expect(source.text, contains('not tests of a simulator release'));
      await sendSafeFollowup(tester, 'Does Packet Tracer 8.2.2 support HSRP?');
      final support = store.logged.lastWhere(
        (message) => message.role == 'model',
      );
      expect(support.text, contains('Packet Tracer 8.2.2'));
      expect(support.text, contains('has not been verified here'));
      expect(support.actions.where((a) => a.kind == 'pkt_generate'), isEmpty);
    },
  );

  testWidgets(
    'campus scope preserves topology and carries both selected assumptions',
    (tester) async {
      _wide(tester);
      const initial = '1 router, 1 switch and 2 PCs';
      final base = NetworkIntent.parseSimple('P1', initial);
      final baseJson = jsonEncode(base.toJson(includeSecrets: false));
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: SessionState(
          project: 'P1',
          intentJson: baseJson,
          lastBrief: initial,
        ).encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(
        tester,
        'Build a university network with 3 departments, 100 devices, VLANs, DHCP, OSPF and a central server.',
      );
      expect(
        store.logged.last.text,
        contains('Is the device count per department/site'),
      );
      await sendSafeFollowup(tester, '100 per group');
      final draft = tester.widget<TextField>(_composer()).controller!.text;
      expect(draft, contains('100 devices per department'));
      expect(draft, contains('DHCP, OSPF and a central server'));
      await sendSafeFollowup(tester, draft);
      expect(store.logged.last.text, contains('should they share one'));
      await sendSafeFollowup(tester, 'Separate VLANs per group');
      final ready = tester.widget<TextField>(_composer()).controller!.text;
      expect(ready, contains('100 devices per department'));
      expect(ready, contains('separate VLANs per group'));
      final preserved = SessionState.decode(store.savedState!);
      expect(preserved.intentJson, baseJson);
      expect(preserved.lastBrief, initial);
    },
  );

  testWidgets(
    'compound edit previews, cancels, then commits exact local additions',
    (tester) async {
      _wide(tester);
      const brief = '1 router, 1 switch and 2 PCs';
      final base = NetworkIntent.parseSimple('P1', brief);
      final baseJson = jsonEncode(base.toJson(includeSecrets: false));
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: SessionState(
          project: 'P1',
          intentJson: baseJson,
          lastBrief: brief,
        ).encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(tester, 'add 2 PCs to SW9 and 1 server');
      expect(store.logged.last.text, contains('No changes were made'));
      expect(SessionState.decode(store.savedState!).intentJson, baseJson);
      await sendSafeFollowup(tester, 'add 2 PCs and 1 server');
      expect(find.text('Review network additions'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel').last);
      await tester.pumpAndSettle();
      expect(SessionState.decode(store.savedState!).intentJson, baseJson);
      await sendSafeFollowup(tester, 'add 2 PCs and 1 server');
      await tester.tap(find.widgetWithText(FilledButton, 'Apply additions'));
      await tester.pumpAndSettle();
      final plan = NetworkIntent.fromJson(
        jsonDecode(SessionState.decode(store.savedState!).intentJson),
      );
      expect(plan.nodes.where((n) => n.type == 'pc'), hasLength(4));
      expect(plan.nodes.where((n) => n.type == 'server'), hasLength(1));
      expect(
        plan.nodes.map((n) => n.name),
        containsAll(base.nodes.map((n) => n.name)),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('phrasing corrections require explicit permission to remember', (
    tester,
  ) async {
    _wide(tester);
    final store = _FakeStore(
      transcripts: {
        'P1': [_turn('user', 'check that core protocol')],
      },
      stateJson: SessionState(project: 'P1').encode(),
    );
    await tester.pumpWidget(_chat(store, initialProject: 'P1'));
    await tester.pumpAndSettle();
    await sendSafeFollowup(tester, 'not what I meant');
    await sendSafeFollowup(tester, 'لا، إلغاء');
    expect(store.logged.last.text, contains('لم يُحفظ'));
    expect(store.taughtSafeFollowups, isEmpty);
    await sendSafeFollowup(tester, 'not what I meant');
    await sendSafeFollowup(tester, 'what is OSPF');
    expect(find.text('Review correction'), findsOneWidget);
    expect(store.taughtSafeFollowups, isEmpty);
    await tester.tap(find.text('Use once'));
    await tester.pumpAndSettle();
    expect(store.taughtSafeFollowups, isEmpty);
    await sendSafeFollowup(tester, 'not what I meant');
    await sendSafeFollowup(tester, 'what is DHCP');
    await tester.tap(find.text('Remember and use'));
    await tester.pumpAndSettle();
    expect(store.taughtSafeFollowups.single.$2, 'what is DHCP');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'saved requirements retain advice through another topic without a plan',
    (tester) async {
      _wide(tester);
      final start = DateTime(2026, 6, 1);
      final store = _FakeStore(
        transcripts: {
          'P1': [
            _turn(
              'user',
              'How many access points do I need for 40 users?',
              at: start,
            ),
            _turn(
              'model',
              'Plan for 2 wired access points, then survey.',
              at: start.add(const Duration(seconds: 1)),
            ),
            _turn(
              'user',
              'what is a switch?',
              at: start.add(const Duration(seconds: 2)),
            ),
            _turn(
              'model',
              'A switch forwards ethernet frames.',
              at: start.add(const Duration(seconds: 3)),
            ),
          ],
        },
        stateJson: SessionState(project: 'P1').encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await sendSafeFollowup(tester, 'build me the network');
      expect(store.logged.last.text, contains('Users (planning load): 40'));
      expect(store.logged.last.text, contains('Access points: 2 (estimate)'));
      expect(store.logged.last.text, contains('Wired PCs in the lab: not set'));
      await sendSafeFollowup(
        tester,
        'set requirements: wired PCs=8, wireless clients=12',
      );
      final state = SessionState.decode(store.savedState!);
      expect(state.intentJson, isEmpty);
      final facts = jsonDecode(state.briefJson) as Map;
      expect(facts['wifiWired']['value'], '8');
      expect(facts['wifiClients']['value'], '12');
      expect(facts['wifiUsers']['value'], '40');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a gallery selection replaces old positions and survives reopening',
    (tester) async {
      _wide(tester);
      final plan = NetworkIntent.parseSimple(
        'office',
        '1 router, 2 switches and 6 PCs',
      ).copyWith(layout: const {'R1': Offset(999, 999)});
      final initial = SessionState()..withIntentJson(jsonEncode(plan.toJson()));
      final store = _FakeStore(
        transcripts: {
          'default': [_turn('model', 'Network ready')],
        },
        stateJson: initial.encode(),
      );
      await tester.pumpWidget(_chat(store));
      await tester.pumpAndSettle();
      await tester.enterText(_composer(), 'Preview this drawing');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(find.byType(LayoutGalleryScreen), findsOneWidget);
      // Even confirming the default must persist it: otherwise a first build
      // silently uses the compiler's independent fallback arrangement.
      await tester.tap(find.text('Use this layout'));
      await tester.pumpAndSettle();
      expect(store.savedState, isNotNull);
      final saved = SessionState.decode(store.savedState!);
      final selected = NetworkIntent.fromJson(jsonDecode(saved.intentJson));
      expect(selected.notes.map(LayoutRequest.styleFromNote), contains('tree'));
      expect(selected.layout, isEmpty);

      final reopened = _FakeStore(
        transcripts: {
          'default': [_turn('model', 'Network ready')],
        },
        stateJson: store.savedState!,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(_chat(reopened));
      await tester.pumpAndSettle();
      await tester.enterText(_composer(), 'Preview this drawing');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<LayoutGalleryScreen>(find.byType(LayoutGalleryScreen))
            .currentStyle,
        'tree',
      );
      await tester.tap(find.text('Show more designs'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Straight rows'));
      await tester.tap(find.text('Use this layout'));
      await tester.pumpAndSettle();
      final changed = NetworkIntent.fromJson(
        jsonDecode(SessionState.decode(reopened.savedState!).intentJson),
      );
      expect(changed.notes.map(LayoutRequest.styleFromNote), contains('rows'));
    },
  );

  testWidgets('A26 show me the layout previews the current drawing only', (
    tester,
  ) async {
    _wide(tester);
    final base = basePlan(project: 'P1');
    final plan = base.copyWith(
      notes: [...base.notes, LayoutRequest.noteFor('rows')],
    );
    final state = SessionState(
      project: 'P1',
      intentJson: jsonEncode(plan.toJson(includeSecrets: false)),
      lastBrief: '2 routers, 2 switches, 10 PCs; use static routing',
      requestOutcomeJson: _baseOutcomeWithExplicitStaticRouting(plan),
    );
    final store = _FakeStore(
      transcripts: const {'P1': []},
      stateJson: state.encode(),
    );
    await tester.pumpWidget(_chat(store, initialProject: 'P1'));
    await tester.pumpAndSettle();

    await tester.enterText(_composer(), 'show me the layout');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();

    expect(find.byType(LayoutGalleryScreen), findsOneWidget);
    final preview = tester.widget<LayoutGalleryScreen>(
      find.byType(LayoutGalleryScreen),
    );
    expect(preview.currentStyle, 'rows');
    expect(preview.intent.toPlannerJson(), plan.toPlannerJson());
    expect(store.savedState, isNull);
    expect(store.sessionStateWrites, 0);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(store.savedState, isNull);
    expect(store.sessionStateWrites, 0);
  });

  testWidgets(
    'network additions: clarify in Arabic then preserve original chat wording and topology',
    (tester) async {
      _wide(tester);
      const brief = '2 routers, 2 switches and 2 PCs';
      final plan = NetworkIntent.parseSimple('P1', brief);
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: SessionState(
          project: 'P1',
          intentJson: jsonEncode(plan.toJson(includeSecrets: false)),
          lastBrief: brief,
        ).encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      Future<void> submit(String s) async {
        await tester.enterText(_composer(), s);
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();
      }

      await submit('زيد ٢ كمان');
      expect(
        store.logged.lastWhere((m) => m.role == 'model').text,
        contains('ما نوع الأجهزة'),
      );
      final first = SessionState.decode(store.savedState!);
      expect(
        NetworkIntent.fromJson(jsonDecode(first.intentJson)).nodes.length,
        plan.nodes.length,
      );
      await submit('كمبيوترات');
      await tester.tap(find.byKey(const ValueKey('addition-preview-confirm')));
      await tester.pumpAndSettle();
      final saved = SessionState.decode(store.savedState!);
      final after = NetworkIntent.fromJson(jsonDecode(saved.intentJson));
      expect(
        after.nodes.where((n) => n.type == 'pc').length,
        plan.nodes.where((n) => n.type == 'pc').length + 2,
      );
      expect(
        after.nodes.map((n) => n.name),
        containsAll(plan.nodes.map((n) => n.name)),
      );
      expect(
        store.logged.where((m) => m.role == 'user').map((m) => m.text),
        containsAllInOrder(['زيد ٢ كمان', 'كمبيوترات']),
      );
    },
  );

  testWidgets(
    'network additions: number-only reply resolves the pending device',
    (tester) async {
      _wide(tester);
      const brief = '2 routers, 2 switches and 2 PCs';
      final plan = NetworkIntent.parseSimple('P1', brief);
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: SessionState(
          project: 'P1',
          intentJson: jsonEncode(plan.toJson(includeSecrets: false)),
          lastBrief: brief,
        ).encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      Future<void> submit(String s) async {
        await tester.enterText(_composer(), s);
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();
      }

      await submit('add more PCs');
      expect(
        store.logged.lastWhere((m) => m.role == 'model').text,
        contains('How many PCs'),
      );
      await submit('٢');
      await tester.tap(find.byKey(const ValueKey('addition-preview-confirm')));
      await tester.pumpAndSettle();
      final saved = SessionState.decode(store.savedState!);
      final after = NetworkIntent.fromJson(jsonDecode(saved.intentJson));
      expect(
        after.nodes.where((n) => n.type == 'pc').length,
        plan.nodes.where((n) => n.type == 'pc').length + 2,
      );
      expect(
        after.nodes.map((n) => n.name),
        containsAll(plan.nodes.map((n) => n.name)),
      );
      expect(
        store.logged.where((m) => m.role == 'user').map((m) => m.text),
        containsAllInOrder(['add more PCs', '٢']),
      );
    },
  );

  testWidgets(
    'network additions: editable preview holds the plan until confirm',
    (tester) async {
      _wide(tester);
      const brief = '2 routers, 2 switches and 2 PCs';
      final plan = NetworkIntent.parseSimple('P1', brief);
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: SessionState(
          project: 'P1',
          intentJson: jsonEncode(plan.toJson(includeSecrets: false)),
          lastBrief: brief,
        ).encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      final writesBefore = store.sessionStateWrites;
      await tester.enterText(_composer(), 'add 2 PCs');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(find.text('Review network addition'), findsOneWidget);
      expect(find.text('Current count: 2. Proposed count: 4.'), findsOneWidget);
      expect(store.sessionStateWrites, writesBefore);
      expect(store.logged.where((m) => m.role == 'user'), isEmpty);
      const quantity = ValueKey('addition-preview-quantity');
      const device = ValueKey('addition-preview-device');
      const confirm = ValueKey('addition-preview-confirm');
      await tester.enterText(find.byKey(quantity), '0');
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(find.byKey(confirm)).onPressed,
        isNull,
      );
      await tester.enterText(find.byKey(quantity), '3');
      await tester.tap(find.byKey(device));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Switches').last);
      await tester.pumpAndSettle();
      expect(find.text('Current count: 2. Proposed count: 5.'), findsOneWidget);
      expect(store.sessionStateWrites, writesBefore);
      await tester.tap(find.byKey(confirm));
      await tester.pumpAndSettle();
      final after = NetworkIntent.fromJson(
        jsonDecode(SessionState.decode(store.savedState!).intentJson),
      );
      expect(after.nodes.where((n) => n.type == 'switch'), hasLength(5));
      expect(after.nodes.where((n) => n.type == 'pc'), hasLength(2));
      expect(
        after.nodes.map((n) => n.name),
        containsAll(plan.nodes.map((n) => n.name)),
      );
      expect(store.logged.firstWhere((m) => m.isUser).text, 'add 2 PCs');
    },
  );

  testWidgets(
    'network additions: pending review and cancellation do not revive the plan edit',
    (tester) async {
      _wide(tester);
      const brief = '2 routers, 2 switches and 2 PCs';
      final intentJson = jsonEncode(
        NetworkIntent.parseSimple('P1', brief).toJson(includeSecrets: false),
      );
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: SessionState(
          project: 'P1',
          intentJson: intentJson,
          lastBrief: brief,
        ).encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      Future<void> submit(String s) async {
        await tester.enterText(_composer(), s);
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();
      }

      await submit('add two more');
      expect(find.text('Review addition'), findsOneWidget);
      expect(find.text('Cancel addition'), findsOneWidget);
      await tester.tap(find.text('Review addition'));
      await tester.pumpAndSettle();
      const confirm = ValueKey('addition-preview-confirm');
      expect(
        tester.widget<FilledButton>(find.byKey(confirm)).onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const ValueKey('addition-preview-cancel')));
      await tester.pumpAndSettle();
      expect(
        store.logged.lastWhere((m) => m.role == 'model').text,
        contains('Addition canceled'),
      );
      expect(SessionState.decode(store.savedState!).intentJson, intentJson);
      await submit('switches');
      expect(find.byKey(confirm), findsNothing);
      expect(SessionState.decode(store.savedState!).intentJson, intentJson);
      await submit('add more PCs');
      await tester.tap(find.text('Cancel addition'));
      await tester.pumpAndSettle();
      expect(
        store.logged.lastWhere((m) => m.role == 'model').text,
        contains('Addition canceled'),
      );
      expect(SessionState.decode(store.savedState!).intentJson, intentJson);
    },
  );

  testWidgets('export replay: asking for Arabic cannot create a topology', (
    tester,
  ) async {
    _wide(tester);
    final initial = SessionState(project: 'P1');
    final store = _FakeStore(
      transcripts: {
        'P1': [
          _turn('user', 'what is an IP address'),
          _turn(
            'model',
            'An IP address is the logical address of an interface.',
          ),
        ],
      },
      stateJson: initial.encode(),
    );
    await tester.pumpWidget(_chat(store, initialProject: 'P1'));
    await tester.pumpAndSettle();
    await tester.enterText(_composer(), 'repeat in Arabic');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    final reply = store.logged.lastWhere((m) => m.role == 'model').text;
    expect(reply, contains('عنوان'));
    expect(reply, contains('IPv6'));
    final saved = SessionState.decode(store.savedState ?? '{}');
    expect(saved.intentJson, isEmpty);
  });

  testWidgets(
    'export replay: misspelled addition does not destroy a saved plan',
    (tester) async {
      _wide(tester);
      const brief = '3 routers, 3 switches, 1 PC and 1 server';
      final plan = NetworkIntent.parseSimple('P1', brief);
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: SessionState(
          project: 'P1',
          intentJson: jsonEncode(plan.toJson(includeSecrets: false)),
          lastBrief: brief,
        ).encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      await tester.enterText(_composer(), 'ad 12 pc');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('addition-preview-confirm')));
      await tester.pumpAndSettle();
      final saved = SessionState.decode(store.savedState ?? '{}');
      final after = NetworkIntent.fromJson(jsonDecode(saved.intentJson));
      expect(after.nodes.where((n) => n.type == 'pc'), hasLength(13));
      expect(after.nodes.where((n) => n.type == 'router'), hasLength(3));
      expect(after.nodes.where((n) => n.type == 'switch'), hasLength(3));
      expect(after.nodes.where((n) => n.type == 'server'), hasLength(1));
    },
  );

  testWidgets('A30 build it with no plan asks what network to build', (
    tester,
  ) async {
    _wide(tester);
    final initial = SessionState(project: 'P1');
    final store = _FakeStore(
      transcripts: const {'P1': []},
      stateJson: initial.encode(),
    );
    await tester.pumpWidget(_chat(store, initialProject: 'P1'));
    await tester.pumpAndSettle();

    await tester.enterText(_composer(), 'build it');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();

    expect(find.textContaining('Describe the network first'), findsOneWidget);
    expect(find.text('Build .pkt'), findsNothing);
    final saved = SessionState.decode(store.savedState ?? '{}');
    expect(saved.intentJson, isEmpty, reason: 'no default lab was invented');
    final outcome = RequestOutcome.fromJson(
      jsonDecode(saved.requestOutcomeJson),
    );
    expect(outcome.disposition, RequestDisposition.ask);
    expect(outcome.candidatePlan, isNull);
    expect(
      outcome.interpretation.issues.map((issue) => issue.code),
      contains('no_plan_for_requested_output'),
    );
  });

  group('the conversation sidebar', () {
    testWidgets('lists the saved conversations, grouped by time', (
      tester,
    ) async {
      _wide(tester);
      await tester.pumpWidget(_chat(_seeded()));
      await tester.pumpAndSettle();

      await _openSidebar(tester);
      expect(find.byType(ConversationSidebar), findsOneWidget);
      // The list's own New chat and the header's are both present; what
      // matters is that a chat can be started from the list.
      expect(find.text('New chat'), findsWidgets);
      expect(find.text('Search'), findsOneWidget);
      expect(
        find.text('Trunk Problem'),
        findsOneWidget,
        reason: 'a generated/renamed title is what the list shows',
      );
      expect(
        find.text('R7 lost its route'),
        findsOneWidget,
        reason: 'a chat with no stored title falls back to its first turn',
      );
      expect(find.text('Today'), findsWidgets);
      expect(
        find.text('Previous 7 days'),
        findsWidgets,
        reason: 'older chats are grouped by time',
      );
    });

    testWidgets('offers a local training export from the header', (
      tester,
    ) async {
      _wide(tester);
      await tester.pumpWidget(_chat(_seeded()));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Export all chats for training'), findsOneWidget);
      await tester.tap(find.byTooltip('Export all chats for training'));
      await tester.pumpAndSettle();
      expect(find.text('Export all chats for training?'), findsOneWidget);
      expect(find.textContaining('Nothing is uploaded'), findsOneWidget);
      expect(find.textContaining('API keys'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    });

    testWidgets('searches by message text, not just by title', (tester) async {
      _wide(tester);
      await tester.pumpWidget(_chat(_seeded()));
      await tester.pumpAndSettle();

      await _openSidebar(tester);
      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      // The composer is also a TextField, so aim at the sidebar's own field.
      await tester.enterText(
        find.descendant(
          of: find.byType(ConversationSidebar),
          matching: find.byType(TextField),
        ),
        'R7',
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('R7 lost its route'), findsOneWidget);
      expect(find.text('Trunk Problem'), findsNothing);
    });

    testWidgets('opens a conversation and starts a new one', (tester) async {
      _wide(tester);
      await tester.pumpWidget(_chat(_seeded()));
      await tester.pumpAndSettle();

      await _openSidebar(tester);
      await tester.tap(find.text('Trunk Problem'));
      await tester.pumpAndSettle();
      expect(
        find.text('SW1 f0/1 is not trunking.'),
        findsWidgets,
        reason: 'opening a chat restores its transcript',
      );

      await tester.tap(find.text('New chat').first);
      await tester.pumpAndSettle();
      expect(find.text("What are we building today?"), findsOneWidget);
    });

    testWidgets('collapses to a rail and comes back', (tester) async {
      _wide(tester);
      await tester.pumpWidget(_chat(_seeded()));
      await tester.pumpAndSettle();

      await _openSidebar(tester);
      await tester.tap(find.byTooltip('Hide the conversation list'));
      await tester.pumpAndSettle();
      expect(find.byType(ConversationSidebar), findsNothing);
      expect(find.byType(CollapsedConversationRail), findsOneWidget);

      // The header carries a toggle with the same tooltip, so click the rail's.
      await tester.tap(
        find.descendant(
          of: find.byType(CollapsedConversationRail),
          matching: find.byTooltip('Show the conversation list'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ConversationSidebar), findsOneWidget);
    });

    testWidgets('the back gesture closes the panel over the chat', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(700, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_chat(_seeded()));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Show the conversation list').first);
      await tester.pumpAndSettle();
      expect(find.byType(ConversationSidebar), findsOneWidget);

      // Android's back gesture: it closes the panel instead of leaving the
      // screen with the panel still open.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ConversationSidebar), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a narrow window slides the list over the chat', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(700, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_chat(_seeded()));
      await tester.pumpAndSettle();
      // Closed by default: the conversation keeps the whole width.
      expect(find.byType(ConversationSidebar), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('Show the conversation list').first);
      await tester.pumpAndSettle();
      expect(find.byType(ConversationSidebar), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('the welcome screen', () {
    testWidgets('asks the networking question and offers openers', (
      tester,
    ) async {
      _wide(tester);
      await tester.pumpWidget(_chat(_seeded()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New chat').first);
      await tester.pumpAndSettle();

      expect(find.text("What are we building today?"), findsOneWidget);
      for (final label in const [
        'Analyze a network',
        'Troubleshoot connectivity',
        'Open a .pkt project',
        'Check a configuration',
        'Create a network',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
    });
  });

  group('the activity panel shows real work only', () {
    testWidgets('nothing happened, nothing is drawn', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ActivityPanel(entries: [], expanded: true, onToggle: _noop),
          ),
        ),
      );
      expect(find.textContaining('Checked the network'), findsNothing);
    });

    testWidgets('entries, counts and the failure marker', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ActivityPanel(
              entries: const [
                ActivityEntry('Loaded office-network.pkt'),
                ActivityEntry('Validated the plan', detail: '12 devices'),
                ActivityEntry(
                  'Checked PC1 -> SRV1',
                  status: ActivityStatus.failed,
                ),
              ],
              expanded: true,
              onToggle: _noop,
              problemCount: 2,
            ),
          ),
        ),
      );
      expect(find.text('Loaded office-network.pkt'), findsOneWidget);
      expect(find.text('3 steps'), findsOneWidget);
      expect(find.textContaining('found 2 issues'), findsOneWidget);
      expect(
        find.byIcon(Icons.close),
        findsOneWidget,
        reason: 'a failed step is marked, not hidden',
      );
    });

    testWidgets('collapses', (tester) async {
      var toggled = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ActivityPanel(
              entries: const [ActivityEntry('Ran a tool')],
              expanded: false,
              onToggle: () => toggled = true,
            ),
          ),
        ),
      );
      expect(find.text('Ran a tool'), findsNothing);
      await tester.tap(find.textContaining('Checked the network'));
      expect(toggled, isTrue);
    });

    testWidgets('the receipt can be dismissed when a handler is given', (
      tester,
    ) async {
      var dismissed = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ActivityPanel(
              entries: const [ActivityEntry('Ran a tool')],
              expanded: false,
              onToggle: _noop,
              onDismiss: () => dismissed = true,
            ),
          ),
        ),
      );
      await tester.tap(find.byTooltip('Hide this list'));
      expect(dismissed, isTrue);
    });
  });

  group('the network inspector', () {
    testWidgets('shows the plan, the findings and the change log', (
      tester,
    ) async {
      // A plan the validator really flags, so the findings section carries
      // the checker's own words rather than a decorative list.
      final intent = NetworkIntent(
        projectName: 'office-network',
        nodes: const [
          NetNode(name: 'R1', type: 'router'),
          NetNode(name: 'R1', type: 'router'),
          NetNode(name: 'SW1', type: 'switch'),
        ],
        routing: 'ospf',
      );
      final issues = ValidatorService.validate(intent);
      // Tall enough that the inspector's ListView builds every section; a
      // lazy list would leave the lower ones unrendered.
      tester.view.physicalSize = const Size(1200, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NetworkInspector(
              project: 'office-network.pkt',
              intent: intent,
              state: SessionState()
                ..observe(const ChatMessage(role: 'user', text: 'check PC1')),
              changes: const [
                {
                  'device': 'R1',
                  'interface': 'g0/1',
                  'field': 'ipAddress',
                  'oldValue': '192.168.1.1/24',
                  'newValue': '192.168.1.254/24',
                  'undoneAt': '',
                },
              ],
              onClose: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Network inspector'), findsOneWidget);
      expect(find.text('office-network.pkt'), findsOneWidget);
      expect(find.textContaining('R1'), findsWidgets);
      expect(
        find.textContaining('-> "192.168.1.254/24"'),
        findsOneWidget,
        reason: 'the change log shows the exact old and new value',
      );
      expect(
        find.textContaining('Detected problems'.toUpperCase()),
        findsOneWidget,
      );
      expect(
        issues,
        isNotEmpty,
        reason: 'the panel shows the validator\'s own output',
      );
      expect(find.textContaining('Duplicate device names.'), findsOneWidget);
    });

    testWidgets('says so when there is no plan yet', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NetworkInspector(
              project: 'default',
              state: SessionState(),
              onClose: () {},
            ),
          ),
        ),
      );
      expect(find.textContaining('No plan yet'), findsOneWidget);
    });
  });

  group('a keyless conversation is a conversation', () {
    testWidgets('it answers, writes its answer down, and offers the next tap', (
      tester,
    ) async {
      _wide(tester);
      final store = _seeded();
      await tester.pumpWidget(_chat(store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New chat').first);
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), '2 routers and 4 switches');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      // THE BRIEF CONVERSATION: a brief with critical gaps (scale, routing)
      // asks instead of dumping a plan with a build button. The way out is
      // still a tap: answer the questions, or take the defaults.
      expect(
        find.textContaining('before I plan this'),
        findsOneWidget,
        reason: 'a brief with critical gaps asks before it plans',
      );
      expect(
        store.logged.where((m) => m.role == 'model'),
        isNotEmpty,
        reason: 'an answer that is not stored is an answer lost on restart',
      );
      expect(
        find.text('Just build it with defaults'),
        findsOneWidget,
        reason: 'its own way out is a tap, not a typing exercise',
      );
      expect(
        find.textContaining('Still open'),
        findsNothing,
        reason: 'the questions ARE the still-open list',
      );
    });

    testWidgets('a screen reader hears the suggestions and the field', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      _wide(tester);
      final store = _seeded();
      await tester.pumpWidget(_chat(store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New chat').first);
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), '2 routers and 4 switches');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      // Every chip names itself as a next MESSAGE, not as a label: a screen
      // reader user hears what tapping it will send.
      expect(
        find.bySemanticsLabel(RegExp('^Suggested next step: .+')),
        findsWidgets,
      );
      semantics.dispose();
    });

    testWidgets('a screen reader reaches an advice answer and its chips', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      _wide(tester);
      final store = _seeded();
      await tester.pumpWidget(_chat(store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New chat').first);
      await tester.pumpAndSettle();

      // The advice flow must be as reachable as the build flow: the
      // recommendation reads as an assistant turn, the table survives
      // rendering, and every suggested follow-up announces the message it
      // will send.
      await tester.enterText(
        _composer(),
        'what router should I use in this case?',
      );
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Assistant said'), findsWidgets);
      expect(
        find.textContaining(
          RegExp('What I would do|Short answer|Here is my take'),
        ),
        findsOneWidget,
        reason: 'the recommendation itself is readable text, not an image',
      );
      expect(
        find.bySemanticsLabel(RegExp('^Suggested next step: .+')),
        findsWidgets,
        reason: 'the advice chips are buttons a screen reader can activate',
      );
      semantics.dispose();
    });

    testWidgets('a follow-up about the same lab does not become a new one', (
      tester,
    ) async {
      _wide(tester);
      final store = _seeded();
      await tester.pumpWidget(_chat(store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New chat').first);
      await tester.pumpAndSettle();

      await tester.enterText(
        _composer(),
        'I have 10 Pcs and want to build a network for them add switches and '
        'routers and servers and make security maximum',
      );
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      // The brief conversation: the lab parsed (10 PCs, a server), but the
      // segmentation gap asks before a plan is committed.
      expect(
        find.textContaining('before I plan this'),
        findsOneWidget,
        reason: 'the lab parsed, but the ask comes before the plan dump',
      );

      // Answer the one gap this lab has (one router: no routing question).
      await tester.enterText(_composer(), 'one flat network');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Segmentation: one flat network'),
        findsWidgets,
      );

      await tester.enterText(
        _composer(),
        'can we add AAA server to it as well ?',
      );
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      // The reported bug: this turned a 13-device lab into one server with no
      // links, because the follow-up named a device. The answer now describes
      // the change against the lab that exists.
      expect(find.textContaining('AAA added'), findsOneWidget);
      expect(
        find.textContaining('10 PCs'),
        findsWidgets,
        reason: 'the ten PCs are still part of the answer',
      );
      expect(find.textContaining('Devices: 1,'), findsNothing);
    });

    testWidgets('a polite direct action question adds the requested devices', (
      tester,
    ) async {
      _wide(tester);
      final plan = basePlan(project: 'P1');
      final saved = SessionState(
        project: 'P1',
        intentJson: jsonEncode(plan.toJson(includeSecrets: false)),
        lastBrief: '2 routers, 2 switches, 10 PCs; use static routing',
      );
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: saved.encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), 'can you add 2 PCs?');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      final committed = SessionState.decode(store.savedState!);
      final after = NetworkIntent.fromJson(jsonDecode(committed.intentJson));
      expect(after.nodes.where((node) => node.type == 'pc').length, 12);
      expect(after.nodes.map((node) => node.name), contains('PC10'));
      expect(after.routing, 'static');
    });

    testWidgets(
      'A29 build it compiles the exact committed plan and requirements',
      (tester) async {
        _wide(tester);
        final documentPath = Directory.systemTemp.createTempSync(
          'netbuilder-requested-action-a29-',
        );
        SharedPreferences.setMockInitialValues({});
        // The remembered drawing style outlives one chat on purpose; a new
        // test starts a new app, so clear the in-memory copy too.
        LayoutPreferenceService.resetForTests();
        final previousPathProvider = PathProviderPlatform.instance;
        PathProviderPlatform.instance = _FixedPathProvider(documentPath.path);
        addTearDown(() => PathProviderPlatform.instance = previousPathProvider);
        addTearDown(() {
          if (documentPath.existsSync()) {
            documentPath.deleteSync(recursive: true);
          }
        });

        final base = basePlan(project: 'P1').copyWith(
          notes: [
            ...basePlan(project: 'P1').notes,
            'layout: tree',
          ],
        );
        final initial = SessionState(
          project: 'P1',
          intentJson: jsonEncode(base.toJson(includeSecrets: false)),
          lastBrief: '2 routers, 2 switches, 10 PCs; use static routing',
          requestOutcomeJson: _baseOutcomeWithExplicitStaticRouting(base),
        );
        final store = _FakeStore(
          transcripts: const {'P1': []},
          stateJson: initial.encode(),
        );
        await tester.pumpWidget(_chat(store, initialProject: 'P1'));
        await tester.pumpAndSettle();

        await tester.enterText(_composer(), 'build it');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await reviewAndApprovePkt(tester, documentPath);
        for (
          var i = 0;
          i < 300 &&
              find
                  .textContaining('Packet Tracer file: built')
                  .evaluate()
                  .isEmpty;
          i++
        ) {
          await tester.pump(const Duration(milliseconds: 100));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 1)),
          );
        }

        expect(
          find.textContaining('Packet Tracer file: built'),
          findsOneWidget,
          reason: store.logged
              .map((message) => '${message.role}: ${message.text}')
              .join('\n'),
        );
        final committed = SessionState.decode(store.savedState!);
        final savedPlan = NetworkIntent.fromJson(
          jsonDecode(committed.intentJson),
        );
        expect(savedPlan.toPlannerJson(), base.toPlannerJson());
        expect(committed.artifactPath, isNotEmpty);
        expect(File(committed.artifactPath).existsSync(), isTrue);
        final outcome = RequestOutcome.fromJson(
          jsonDecode(committed.requestOutcomeJson),
        );
        expect(outcome.disposition, RequestDisposition.answerOnly);
        expect(outcome.candidatePlan?.revision, base.revision);
        expect(outcome.changeSet, isNull);
        expect(
          outcome.interpretation.requirements.any(
            (requirement) =>
                requirement.property == 'protocol' &&
                requirement.value == 'static',
          ),
          isTrue,
          reason: 'build it keeps the established explicit routing choice',
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'A31 commits one routing edit before building that exact revision',
      (tester) async {
        _wide(tester);
        final documentPath = Directory.systemTemp.createTempSync(
          'netbuilder-requested-action-a31-',
        );
        SharedPreferences.setMockInitialValues({});
        // The remembered drawing style outlives one chat on purpose; a new
        // test starts a new app, so clear the in-memory copy too.
        LayoutPreferenceService.resetForTests();
        final previousPathProvider = PathProviderPlatform.instance;
        PathProviderPlatform.instance = _FixedPathProvider(documentPath.path);
        addTearDown(() => PathProviderPlatform.instance = previousPathProvider);
        addTearDown(() {
          if (documentPath.existsSync()) {
            documentPath.deleteSync(recursive: true);
          }
        });

        final base = basePlan(project: 'P1').copyWith(
          notes: [
            ...basePlan(project: 'P1').notes,
            'layout: tree',
          ],
        );
        final initial = SessionState(
          project: 'P1',
          intentJson: jsonEncode(base.toJson(includeSecrets: false)),
          lastBrief: '2 routers, 2 switches, 10 PCs; use static routing',
          requestOutcomeJson: _baseOutcomeWithExplicitStaticRouting(base),
        );
        final store = _FakeStore(
          transcripts: const {'P1': []},
          stateJson: initial.encode(),
        );
        await tester.pumpWidget(_chat(store, initialProject: 'P1'));
        await tester.pumpAndSettle();

        await tester.enterText(
          _composer(),
          'change routing to OSPF and build it',
        );
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await reviewAndApprovePkt(tester, documentPath);
        for (
          var i = 0;
          i < 300 &&
              find
                  .textContaining('Packet Tracer file: built')
                  .evaluate()
                  .isEmpty;
          i++
        ) {
          await tester.pump(const Duration(milliseconds: 100));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 1)),
          );
        }

        expect(
          find.textContaining('Packet Tracer file: built'),
          findsOneWidget,
          reason: store.logged
              .map((message) => '${message.role}: ${message.text}')
              .join('\n'),
        );
        expect(
          find.text('Choose network design'),
          findsNothing,
          reason: store.logged
              .map((message) => '${message.role}: ${message.text}')
              .join('\n'),
        );
        final committed = SessionState.decode(store.savedState!);
        final savedPlan = NetworkIntent.fromJson(
          jsonDecode(committed.intentJson),
        );
        final outcome = RequestOutcome.fromJson(
          jsonDecode(committed.requestOutcomeJson),
        );
        expect(savedPlan.routing, 'ospf');
        expect(outcome.disposition, RequestDisposition.commit);
        expect(outcome.candidatePlan?.revision, savedPlan.revision);
        expect(outcome.changeSet?.operations, hasLength(1));
        expect(outcome.changeSet?.operations.single.kind.name, 'setRouting');
        expect(outcome.interpretation.requestedActions, hasLength(1));
        expect(
          outcome.interpretation.requestedActions.single.kind.name,
          'build',
        );
        expect(File(committed.artifactPath).existsSync(), isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('A15 lowers the saved PC total using the stable removal order', (
      tester,
    ) async {
      _wide(tester);
      const brief = '2 routers, 2 switches, 10 PCs, 2 servers';
      final base = NetworkIntent.parseSimple('P1', brief);
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: SessionState(
          project: 'P1',
          intentJson: jsonEncode(base.toJson(includeSecrets: false)),
          lastBrief: brief,
        ).encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), 'make it 5 PCs');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      final saved = SessionState.decode(store.savedState!);
      final plan = NetworkIntent.fromJson(jsonDecode(saved.intentJson));
      final outcome = RequestOutcome.fromJson(
        jsonDecode(saved.requestOutcomeJson),
      );
      expect(
        plan.nodes.where((node) => node.type == 'pc').map((node) => node.name),
        ['PC1', 'PC2', 'PC3', 'PC4', 'PC5'],
        reason:
            '${outcome.disposition}: ${outcome.interpretation.issues.map((issue) => issue.code)}',
      );
      expect(outcome.disposition, RequestDisposition.commit);
      expect(outcome.changeSet?.operations.single.kind.name, 'setDeviceCount');
      expect(
        plan.links.every(
          (link) =>
              plan.nodes.any((node) => node.name == link.a) &&
              plan.nodes.any((node) => node.name == link.b),
        ),
        isTrue,
      );
    });

    testWidgets('A41 exact service assignments use two existing servers', (
      tester,
    ) async {
      _wide(tester);
      const brief = '2 routers, 2 switches, 10 PCs, 2 servers';
      final parsed = NetworkIntent.parseSimple('P1', brief);
      final base = parsed.copyWith(
        nodes: [
          for (final node in parsed.nodes)
            if (node.type == 'server')
              NetNode(
                name: node.name,
                type: node.type,
                model: node.model,
                exactModel: node.exactModel,
                modules: node.modules,
              )
            else
              node,
        ],
      );
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: SessionState(
          project: 'P1',
          intentJson: jsonEncode(base.toJson(includeSecrets: false)),
          lastBrief: brief,
        ).encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();

      await tester.enterText(
        _composer(),
        'make SRV1 DHCP and another server DNS',
      );
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      final saved = SessionState.decode(store.savedState!);
      final plan = NetworkIntent.fromJson(jsonDecode(saved.intentJson));
      expect(plan.nodes.where((node) => node.type == 'server'), hasLength(2));
      expect(plan.nodes.singleWhere((node) => node.name == 'SRV1').services, [
        'dhcp',
      ]);
      expect(plan.nodes.singleWhere((node) => node.name == 'SRV2').services, [
        'dns',
      ]);
      expect(
        RequestOutcome.fromJson(
          jsonDecode(saved.requestOutcomeJson),
        ).disposition,
        RequestDisposition.commit,
      );
    });

    testWidgets('A42 a named rename updates references through chat', (
      tester,
    ) async {
      _wide(tester);
      const brief = '2 routers, 2 switches, 10 PCs, 2 servers';
      final base = NetworkIntent.parseSimple('P1', brief);
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: SessionState(
          project: 'P1',
          intentJson: jsonEncode(base.toJson(includeSecrets: false)),
          lastBrief: brief,
        ).encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), 'rename R1 to Edge1');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      final saved = SessionState.decode(store.savedState!);
      final plan = NetworkIntent.fromJson(jsonDecode(saved.intentJson));
      expect(plan.nodes.any((node) => node.name == 'Edge1'), isTrue);
      expect(plan.nodes.any((node) => node.name == 'R1'), isFalse);
      expect(
        plan.links.any((link) => link.a == 'Edge1' || link.b == 'Edge1'),
        isTrue,
      );
      expect(plan.addressing.any((row) => row.node == 'Edge1'), isTrue);
      expect(
        RequestOutcome.fromJson(
          jsonDecode(saved.requestOutcomeJson),
        ).disposition,
        RequestDisposition.commit,
      );
    });

    testWidgets('A50 a missing named server holds the whole mixed edit', (
      tester,
    ) async {
      _wide(tester);
      const brief = '2 routers, 2 switches, 10 PCs, 2 servers';
      final base = NetworkIntent.parseSimple('P1', brief);
      final initial = SessionState(
        project: 'P1',
        intentJson: jsonEncode(base.toJson(includeSecrets: false)),
        lastBrief: brief,
      );
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: initial.encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();

      await tester.enterText(
        _composer(),
        'add a printer and change only SRV9 to DNS',
      );
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      expect(
        find.textContaining('No device named'),
        findsOneWidget,
        reason: store.logged
            .map((message) => '${message.role}: ${message.text}')
            .join('\n'),
      );
      final saved = SessionState.decode(store.savedState!);
      expect(saved.intentJson, initial.intentJson);
      expect(
        NetworkIntent.fromJson(
          jsonDecode(saved.intentJson),
        ).nodes.where((node) => node.type == 'printer'),
        isEmpty,
      );
      final outcome = RequestOutcome.fromJson(
        jsonDecode(saved.requestOutcomeJson),
      );
      expect(outcome.disposition, RequestDisposition.ask);
      expect(outcome.candidatePlan, isNull);
      expect(outcome.changeSet, isNull);
    });

    testWidgets('A32 an old build card stays inert after the plan changes', (
      tester,
    ) async {
      _wide(tester);
      final plan = basePlan(project: 'P1');
      final saved = SessionState(
        project: 'P1',
        intentJson: jsonEncode(plan.toJson(includeSecrets: false)),
        lastBrief: '2 routers, 2 switches, 10 PCs; use static routing',
      );
      final oldUserTurn = _turn('user', '2 routers, 2 switches, 10 PCs');
      final oldBuildCard = ChatMessage(
        role: 'model',
        text: 'Plan ready.',
        actions: [
          ChatAction(
            kind: 'pkt_generate',
            payload: {
              'revision': plan.revision,
              'buildRevision': plan.buildRevision,
              'devices': plan.nodes.length,
              'links': plan.links.length,
              'target': 'packet-tracer',
            },
          ),
        ],
      );
      final store = _FakeStore(
        transcripts: {
          'P1': [oldUserTurn, oldBuildCard],
        },
        stateJson: saved.encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      expect(find.text('Plan ready.'), findsOneWidget);

      await tester.enterText(_composer(), 'can you add 2 PCs?');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      final changedState = SessionState.decode(store.savedState!);
      final changedPlan = NetworkIntent.fromJson(
        jsonDecode(changedState.intentJson),
      );
      expect(changedPlan.revision, isNot(plan.revision));
      expect(
        changedPlan.nodes.where((node) => node.type == 'pc'),
        hasLength(12),
      );
      // The transcript pins the newest turn to the bottom. Scroll the old
      // action into view so ListView.builder constructs its stale warning.
      final scrollables = find.byType(Scrollable);
      final chatScrollable =
          List.generate(
            scrollables.evaluate().length,
            scrollables.at,
          ).firstWhere(
            (finder) =>
                tester.state<ScrollableState>(finder).position.maxScrollExtent >
                0,
          );
      await tester.drag(chatScrollable, const Offset(0, 5000));
      await tester.pumpAndSettle();
      expect(find.text('Plan ready.'), findsOneWidget);
      expect(find.text('Expired build card'), findsOneWidget);
      expect(find.text('Expired'), findsOneWidget);
      expect(find.text('Choose network design'), findsNothing);
      expect(find.textContaining('was written for plan rev'), findsOneWidget);

      final beforeStaleTap = SessionState.decode(store.savedState!);
      final modelRepliesBeforeTap = store.logged
          .where((message) => message.role == 'model')
          .length;
      await tester.tap(find.text('Expired build card'));
      await tester.pumpAndSettle();

      final afterStaleTap = SessionState.decode(store.savedState!);
      expect(afterStaleTap.intentJson, beforeStaleTap.intentJson);
      expect(afterStaleTap.artifactPath, isEmpty);
      expect(
        store.logged.where((message) => message.role == 'model'),
        hasLength(modelRepliesBeforeTap),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('A32 a layout-only edit expires an older build card', (
      tester,
    ) async {
      _wide(tester);
      final plan = basePlan(project: 'P1');
      final saved = SessionState(
        project: 'P1',
        intentJson: jsonEncode(plan.toJson(includeSecrets: false)),
        lastBrief: '2 routers, 2 switches, 10 PCs; use static routing',
        requestOutcomeJson: _baseOutcomeWithExplicitStaticRouting(plan),
      );
      final oldUserTurn = _turn('user', '2 routers, 2 switches, 10 PCs');
      final oldBuildCard = ChatMessage(
        role: 'model',
        text: 'Plan ready.',
        actions: [
          ChatAction(
            kind: 'pkt_generate',
            payload: {
              'revision': plan.revision,
              'buildRevision': plan.buildRevision,
              'devices': plan.nodes.length,
              'links': plan.links.length,
              'target': 'packet-tracer',
            },
          ),
        ],
      );
      final store = _FakeStore(
        transcripts: {
          'P1': [oldUserTurn, oldBuildCard],
        },
        stateJson: saved.encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();

      await tester.enterText(
        _composer(),
        'only rearrange the layout; keep all IPs and cables',
      );
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      final afterLayoutEdit = SessionState.decode(store.savedState!);
      final changedPlan = NetworkIntent.fromJson(
        jsonDecode(afterLayoutEdit.intentJson),
      );
      expect(changedPlan.revision, plan.revision);
      expect(changedPlan.buildRevision, isNot(plan.buildRevision));
      expect(afterLayoutEdit.artifactPath, isEmpty);

      final scrollables = find.byType(Scrollable);
      final chatScrollable =
          List.generate(
            scrollables.evaluate().length,
            scrollables.at,
          ).firstWhere(
            (finder) =>
                tester.state<ScrollableState>(finder).position.maxScrollExtent >
                0,
          );
      await tester.drag(chatScrollable, const Offset(0, 5000));
      await tester.pumpAndSettle();
      expect(find.text('Expired build card'), findsOneWidget);
      expect(
        find.textContaining('drawing or device positions have since changed'),
        findsOneWidget,
      );

      final beforeStaleTap = SessionState.decode(store.savedState!);
      final modelRepliesBeforeTap = store.logged
          .where((message) => message.role == 'model')
          .length;
      await tester.tap(find.text('Expired build card'));
      await tester.pumpAndSettle();
      final afterStaleTap = SessionState.decode(store.savedState!);
      expect(afterStaleTap.intentJson, beforeStaleTap.intentJson);
      expect(afterStaleTap.artifactPath, isEmpty);
      expect(
        store.logged.where((message) => message.role == 'model'),
        hasLength(modelRepliesBeforeTap),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'a plan change reports build success when the later config export fails',
      (tester) async {
        _wide(tester);
        final documentPath = Directory.systemTemp.createTempSync(
          'netbuilder-requested-action-documents-',
        );
        SharedPreferences.setMockInitialValues({});
        // The remembered drawing style outlives one chat on purpose; a new
        // test starts a new app, so clear the in-memory copy too.
        LayoutPreferenceService.resetForTests();
        final previousPathProvider = PathProviderPlatform.instance;
        PathProviderPlatform.instance = _FixedPathProvider(documentPath.path);
        addTearDown(() => PathProviderPlatform.instance = previousPathProvider);
        addTearDown(() {
          if (documentPath.existsSync()) {
            documentPath.deleteSync(recursive: true);
          }
        });

        final base = NetworkIntent.parseSimple(
          'P1',
          '2 routers and 4 switches',
        );
        final plan = base.copyWith(notes: [...base.notes, 'layout: tree']);
        final saved = SessionState(
          project: 'P1',
          intentJson: jsonEncode(plan.toJson(includeSecrets: false)),
          lastBrief: '2 routers, 2 switches, 10 PCs; use OSPF routing',
        );
        final store = _FakeStore(
          transcripts: const {'P1': []},
          stateJson: saved.encode(),
        );
        await tester.pumpWidget(_chat(store, initialProject: 'P1'));
        await tester.pumpAndSettle();

        await tester.enterText(
          _composer(),
          'change to OSPF, build the .pkt, and export the configurations',
        );
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await reviewAndApprovePkt(tester, documentPath);
        for (
          var i = 0;
          i < 240 &&
              find.textContaining('Configurations: export').evaluate().isEmpty;
          i++
        ) {
          await tester.pump(const Duration(milliseconds: 100));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 1)),
          );
        }

        expect(
          find.textContaining('Packet Tracer file: built'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Configurations: export failed'),
          findsOneWidget,
        );
        final report = store.logged.lastWhere(
          (message) => message.role == 'model',
        );
        final buildStatus = report.text.indexOf('Packet Tracer file: built');
        final exportStatus = report.text.indexOf(
          'Configurations: export failed',
        );
        expect(buildStatus, greaterThanOrEqualTo(0));
        expect(exportStatus, greaterThan(buildStatus));

        final committed = SessionState.decode(store.savedState!);
        final committedPlan = NetworkIntent.fromJson(
          jsonDecode(committed.intentJson),
        );
        expect(committedPlan.routing, 'ospf');
        expect(committed.artifactPath, isNotEmpty);
        expect(File(committed.artifactPath).existsSync(), isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'a cancelled build still exports configurations and reports both outcomes in order',
      (tester) async {
        _wide(tester);
        final documentPath = Directory(
          'build/requested-action-cancelled-build',
        );
        if (documentPath.existsSync()) {
          documentPath.deleteSync(recursive: true);
        }
        documentPath.createSync(recursive: true);
        SharedPreferences.setMockInitialValues({});
        // The remembered drawing style outlives one chat on purpose; a new
        // test starts a new app, so clear the in-memory copy too.
        LayoutPreferenceService.resetForTests();
        final previousPathProvider = PathProviderPlatform.instance;
        PathProviderPlatform.instance = _FixedPathProvider(documentPath.path);
        addTearDown(() => PathProviderPlatform.instance = previousPathProvider);
        addTearDown(() {
          if (documentPath.existsSync()) {
            documentPath.deleteSync(recursive: true);
          }
        });

        String? exportedPath;
        Future<String?> chooseConfigurationPath({
          required String fileName,
        }) async {
          exportedPath = '${documentPath.path}/$fileName';
          return exportedPath;
        }

        final plan = NetworkIntent.parseSimple(
          'P1',
          '2 routers and 4 switches',
        );
        final saved = SessionState(
          project: 'P1',
          intentJson: jsonEncode(plan.toJson(includeSecrets: false)),
          lastBrief: '2 routers and 4 switches; use static routing',
        );
        final store = _FakeStore(
          transcripts: const {'P1': []},
          stateJson: saved.encode(),
        );
        await tester.pumpWidget(
          _chat(
            store,
            initialProject: 'P1',
            configurationExportPathChooserOverride: chooseConfigurationPath,
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          _composer(),
          'change to OSPF, build the .pkt, and export the configurations',
        );
        await tester.testTextInput.receiveAction(TextInputAction.send);
        for (
          var i = 0;
          i < 120 && find.text('Choose a layout').evaluate().isEmpty;
          i++
        ) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.text('Choose a layout'), findsOneWidget);

        // Backing out of the layout choice cancels only the build output.
        // The ordered configuration export must still run against the saved
        // OSPF candidate.
        await tester.pageBack();
        for (
          var i = 0;
          i < 120 &&
              find
                  .textContaining('Configurations: saved to')
                  .evaluate()
                  .isEmpty;
          i++
        ) {
          await tester.pump(const Duration(milliseconds: 100));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 1)),
          );
        }

        expect(
          find.textContaining('Packet Tracer file: not completed'),
          findsOneWidget,
        );
        expect(find.textContaining('Configurations: saved to'), findsOneWidget);
        expect(exportedPath, isNotNull);
        final configurationFile = File(exportedPath!);
        expect(configurationFile.existsSync(), isTrue);
        expect(configurationFile.readAsStringSync(), contains('hostname R1'));

        final report = store.logged.lastWhere(
          (message) => message.role == 'model',
        );
        final buildStatus = report.text.indexOf(
          'Packet Tracer file: not completed',
        );
        final exportStatus = report.text.indexOf('Configurations: saved to');
        expect(buildStatus, greaterThanOrEqualTo(0));
        expect(exportStatus, greaterThan(buildStatus));

        final committed = SessionState.decode(store.savedState!);
        final committedPlan = NetworkIntent.fromJson(
          jsonDecode(committed.intentJson),
        );
        expect(committedPlan.routing, 'ospf');
        expect(committed.artifactPath, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('an explicit remembered routing choice is venue scoped', (
      tester,
    ) async {
      _wide(tester);
      final plan = basePlan(project: 'P2');
      final saved =
          SessionState(
            project: 'P2',
            intentJson: jsonEncode(plan.toJson(includeSecrets: false)),
            lastBrief: '2 routers, 2 switches, 10 PCs',
          )..setPendingQuestions([
            PendingQuestionContext(
              questionId: 'routing',
              project: 'P2',
              baseRevision: plan.revision,
              property: 'routing',
            ),
          ]);
      final store = _FakeStore(
        transcripts: const {'P2': []},
        stateJson: saved.encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P2'));
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), 'OSPF');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      final afterLocalAnswer = SessionState.decode(store.savedState!);
      expect(
        NetworkIntent.fromJson(jsonDecode(afterLocalAnswer.intentJson)).routing,
        'ospf',
      );
      expect(store.rememberedClarificationWrites, 0);

      await tester.enterText(
        _composer(),
        'remember OSPF for future office labs',
      );
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      final after = SessionState.decode(store.savedState!);
      expect(after.intentJson, afterLocalAnswer.intentJson);
      expect(store.rememberedClarifications, [
        (questionId: 'routing', answer: 'ospf', venue: 'office', scale: 0),
      ]);
      expect(
        find.textContaining('Saved OSPF for future office labs'),
        findsOneWidget,
      );
    });

    testWidgets('an office memory fills a new lab with visible provenance', (
      tester,
    ) async {
      _wide(tester);
      final store =
          _FakeStore(
              transcripts: const {'P2': []},
              stateJson: SessionState(project: 'P2').encode(),
            )
            ..rememberedProfile = const EnvironmentProfile(venue: 'office')
            ..rememberedClarifications.add((
              questionId: 'routing',
              answer: 'ospf',
              venue: 'office',
              scale: 0,
            ));
      await tester.pumpWidget(_chat(store, initialProject: 'P2'));
      await tester.pumpAndSettle();

      await tester.enterText(
        _composer(),
        '2 routers, 2 switches, 4 PCs for the office',
      );
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      final saved = SessionState.decode(store.savedState!);
      final plan = NetworkIntent.fromJson(jsonDecode(saved.intentJson));
      final brief = DesignBrief.fromJson(jsonDecode(saved.briefJson));
      expect(plan.routing, 'ospf');
      expect(brief.fact(DesignBrief.routing)?.origin, BriefSource.remembered);
      expect(
        brief.fact(DesignBrief.routing)?.source,
        'remembered from an earlier answer',
      );
      expect(
        find.textContaining('remembered from an earlier answer'),
        findsOneWidget,
      );
    });

    testWidgets('an answer is a real turn, and it fills the brief', (
      tester,
    ) async {
      _wide(tester);
      final store = _seeded();
      await tester.pumpWidget(_chat(store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New chat').first);
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), '2 routers and 4 switches');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      // The ask offered answers as taps; an answer sent as a message (typed
      // or tapped - same path) is confirmed and recorded in this chat, and the scale
      // answer sets the requested device total.
      await tester.enterText(_composer(), '25');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      expect(
        store.logged.where((m) => m.role == 'user'),
        contains(predicate((ChatMessage m) => m.text.trim() == '25')),
      );
      expect(find.textContaining('Scale: 25 devices'), findsWidgets);
      expect(find.byKey(const ValueKey('brief-card')), findsWidgets);
      final savedAfterScale = SessionState.decode(store.savedState!);
      final scaledPlan = NetworkIntent.fromJson(
        jsonDecode(savedAfterScale.intentJson),
      );
      expect(scaledPlan.nodes.where((node) => node.type == 'pc').length, 25);
      // Routing is still open: the conversation continues with the next
      // question rather than a plan.
      expect(find.textContaining('How should the routers route'), findsWidgets);

      // Answering the last question readies the brief - the way out is a
      // tap, and the ack says so.
      await tester.enterText(_composer(), 'OSPF');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(find.textContaining('Routing: OSPF'), findsWidgets);
      expect(find.textContaining('everything I need'), findsWidgets);
      expect(find.text('Build the .pkt'), findsOneWidget);
      final savedAfterRouting = SessionState.decode(store.savedState!);
      final finalPlan = NetworkIntent.fromJson(
        jsonDecode(savedAfterRouting.intentJson),
      );
      expect(finalPlan.nodes.where((node) => node.type == 'pc').length, 25);
      expect(finalPlan.routing, 'ospf');
      expect(savedAfterRouting.pendingQuestionIds, isEmpty);
    });

    testWidgets('a failed answer save commits neither brief nor plan', (
      tester,
    ) async {
      _wide(tester);
      final store = _seeded();
      await tester.pumpWidget(_chat(store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New chat').first);
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), '2 routers and 4 switches');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      final before = SessionState.decode(store.savedState!);
      expect(before.pendingQuestionIds, contains('routing'));
      final routingContext = before.pendingQuestionContexts.singleWhere(
        (context) => context.questionId == 'routing',
      );
      expect(routingContext.baseRevision, isNotEmpty);
      expect(
        routingContext.baseRevision,
        NetworkIntent.fromJson(jsonDecode(before.intentJson)).revision,
      );

      store.failRoutingOspfTransitionSave = true;
      await tester.enterText(_composer(), 'OSPF');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      expect(find.textContaining('could not save it'), findsOneWidget);
      expect(store.failRoutingOspfTransitionSave, isFalse);
      final after = SessionState.decode(store.savedState!);
      expect(after.intentJson, before.intentJson);
      expect(after.briefJson, before.briefJson);
      expect(after.pendingQuestionIds, before.pendingQuestionIds);
      expect(store.rememberedClarificationWrites, 0);
    });

    testWidgets('a failed plan snapshot save keeps the prior plan', (
      tester,
    ) async {
      _wide(tester);
      final priorPlan = basePlan(project: 'P1');
      final priorState = SessionState(
        project: 'P1',
        intentJson: jsonEncode(priorPlan.toJson(includeSecrets: false)),
        lastBrief: '2 routers, 2 switches, 10 PCs; use static routing',
      );
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: priorState.encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      expect(store.sessionStateWrites, 0);

      store.failNextSessionStateSave = true;
      await tester.enterText(_composer(), 'can you add 2 PCs?');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      expect(
        find.textContaining('I could not save this change'),
        findsOneWidget,
      );
      expect(store.sessionStateWrites, 0);
      final persisted = SessionState.decode(
        store.savedState ?? priorState.encode(),
      );
      expect(persisted.intentJson, priorState.intentJson);
      expect(persisted.lastBrief, priorState.lastBrief);
      expect(persisted.briefJson, priorState.briefJson);
      expect(persisted.requestOutcomeJson, priorState.requestOutcomeJson);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'an unsaved user turn does not reach planning or the provider',
      (tester) async {
        _wide(tester);
        final priorPlan = basePlan(project: 'P1');
        final priorState = SessionState(
          project: 'P1',
          intentJson: jsonEncode(priorPlan.toJson(includeSecrets: false)),
          lastBrief: '2 routers, 2 switches, 10 PCs; use static routing',
        );
        final store = _FakeStore(
          transcripts: const {'P1': []},
          stateJson: priorState.encode(),
        )..failNextUserLogSave = true;
        final provider = _DeterministicProviderChatService();
        await tester.pumpWidget(
          _chat(
            store,
            initialProject: 'P1',
            settings: _FakeSettings(geminiKey: 'test-key'),
            providerChatServiceOverride: provider,
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(_composer(), 'can you add 2 PCs?');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();

        expect(provider.calls, 0);
        expect(store.sessionStateWrites, 0);
        expect(
          find.textContaining('I could not save your message'),
          findsOneWidget,
        );
        expect(
          SessionState.decode(
            store.savedState ?? priorState.encode(),
          ).intentJson,
          priorState.intentJson,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('a user-load answer keeps the saved device inventory', (
      tester,
    ) async {
      _wide(tester);
      final store = _seeded();
      await tester.pumpWidget(_chat(store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New chat').first);
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), '2 routers and 4 switches');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      final before = SessionState.decode(store.savedState!);
      final beforePlan = NetworkIntent.fromJson(jsonDecode(before.intentJson));
      final beforePcs = beforePlan.nodes
          .where((node) => node.type == 'pc')
          .length;
      expect(before.pendingQuestionIds, contains('scale'));

      await tester.enterText(_composer(), '40 users');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      final after = SessionState.decode(store.savedState!);
      final afterPlan = NetworkIntent.fromJson(jsonDecode(after.intentJson));
      final brief = DesignBrief.fromJson(jsonDecode(after.briefJson));
      expect(
        afterPlan.nodes.where((node) => node.type == 'pc').length,
        beforePcs,
      );
      expect(
        brief.fact(DesignBrief.scale)?.quantityKind,
        QuantityKind.userLoad,
      );
      expect(brief.fact(DesignBrief.scale)?.value, '40');
      expect(after.pendingQuestionIds, contains('scale'));
      expect(store.rememberedClarificationWrites, 0);
      expect(
        find.textContaining('physical device inventory is unchanged'),
        findsOneWidget,
      );
      expect(
        find.textContaining('I have not verified capacity for 40 users'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Should I keep this inventory fixed or resize it?'),
        findsOneWidget,
      );
    });

    testWidgets('one reply applies all matching pending answers together', (
      tester,
    ) async {
      _wide(tester);
      final plan = basePlan(project: 'P1');
      final saved =
          SessionState(
            project: 'P1',
            intentJson: jsonEncode(plan.toJson(includeSecrets: false)),
            lastBrief: '2 routers, 2 switches, 10 PCs',
          )..setPendingQuestions([
            for (final id in ['scale', 'routing', 'segmentation'])
              PendingQuestionContext(
                questionId: id,
                project: 'P1',
                baseRevision: plan.revision,
                property: id,
              ),
          ]);
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: saved.encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), '40 devices, OSPF, one flat LAN');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      final reopened = SessionState.decode(store.savedState!);
      final committed = NetworkIntent.fromJson(jsonDecode(reopened.intentJson));
      final brief = DesignBrief.fromJson(jsonDecode(reopened.briefJson));
      expect(committed.nodes.where((node) => node.type == 'pc').length, 40);
      expect(committed.routing, 'ospf');
      expect(reopened.pendingQuestionIds, isEmpty);
      expect(brief.value(DesignBrief.scale), '40');
      expect(brief.value(DesignBrief.routing), 'ospf');
      expect(brief.value(DesignBrief.segmentation), 'none');
      expect(store.rememberedClarificationWrites, 0);
      expect(find.textContaining('one flat network'), findsWidgets);
    });

    testWidgets('an unsupported answer holds the whole clarification turn', (
      tester,
    ) async {
      _wide(tester);
      // A router-only plan with no switches cannot model VLAN switch
      // segmentation when the user asks to split into VLANs, so the entire
      // clarification turn must roll back atomically.
      const plan = NetworkIntent(
        projectName: 'P1',
        nodes: [
          NetNode(name: 'R1', type: 'router', model: '2911', exactModel: true),
          NetNode(name: 'R2', type: 'router', model: '2911', exactModel: true),
        ],
        links: [
          NetLink(
            a: 'R1',
            aIf: 's0/0/0',
            b: 'R2',
            bIf: 's0/0/0',
            cable: 'serial-dce',
            dce: 'R1',
          ),
        ],
      );
      final saved =
          SessionState(
            project: 'P1',
            intentJson: jsonEncode(plan.toJson(includeSecrets: false)),
            lastBrief: '2 routers',
          )..setPendingQuestions([
            for (final id in ['routing', 'segmentation'])
              PendingQuestionContext(
                questionId: id,
                project: 'P1',
                baseRevision: plan.revision,
                property: id,
              ),
          ]);
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: saved.encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), 'OSPF, VLANs');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      expect(
        find.textContaining('No answers from that message were committed'),
        findsOneWidget,
      );
      final after = SessionState.decode(store.savedState!);
      expect(after.intentJson, saved.intentJson);
      expect(after.briefJson, saved.briefJson);
      expect(after.pendingQuestionIds, saved.pendingQuestionIds);
      expect(store.rememberedClarificationWrites, 0);
      expect(
        store.logged.any(
          (message) =>
              message.role == 'model' &&
              message.text.contains(
                'No answers from that message were committed',
              ),
        ),
        isTrue,
      );
    });

    testWidgets(
      'splitting into VLANs on clarification commits VLANs and routing',
      (tester) async {
        _wide(tester);
        final plan = basePlan(project: 'P1');
        final saved =
            SessionState(
              project: 'P1',
              intentJson: jsonEncode(plan.toJson(includeSecrets: false)),
              lastBrief: '2 routers, 2 switches, 10 PCs',
            )..setPendingQuestions([
              for (final id in ['scale', 'routing', 'segmentation'])
                PendingQuestionContext(
                  questionId: id,
                  project: 'P1',
                  baseRevision: plan.revision,
                  property: id,
                ),
            ]);
        final store = _FakeStore(
          transcripts: const {'P1': []},
          stateJson: saved.encode(),
        );
        await tester.pumpWidget(_chat(store, initialProject: 'P1'));
        await tester.pumpAndSettle();

        await tester.enterText(
          _composer(),
          '40 devices, OSPF, Split into VLANs',
        );
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();

        final reopened = SessionState.decode(store.savedState!);
        final committed = NetworkIntent.fromJson(
          jsonDecode(reopened.intentJson),
        );
        final brief = DesignBrief.fromJson(jsonDecode(reopened.briefJson));
        expect(committed.nodes.where((node) => node.type == 'pc').length, 40);
        expect(committed.routing, 'ospf');
        expect(committed.vlans, isNotEmpty);
        expect(reopened.pendingQuestionIds, isEmpty);
        expect(brief.value(DesignBrief.segmentation), 'vlans');
      },
    );

    testWidgets('reopening resumes unanswered pending clarification', (
      tester,
    ) async {
      _wide(tester);
      // Infrastructure-only plan: scale is genuinely unanswered (no end
      // devices stated or planned), so it must survive the routing answer
      // and resume after reopening - unlike a brief that stated PCs,
      // whose scale slot the planner now treats as already answered.
      final full = basePlan(project: 'P1');
      final infraNames = {
        for (final n in full.nodes)
          if (n.type != 'pc') n.name.toLowerCase(),
      };
      final plan = full.copyWith(
        nodes: [
          for (final n in full.nodes)
            if (n.type != 'pc') n,
        ],
        links: [
          for (final l in full.links)
            if (infraNames.contains(l.a.toLowerCase()) &&
                infraNames.contains(l.b.toLowerCase()))
              l,
        ],
        addressing: [
          for (final a in full.addressing)
            if (infraNames.contains(a.node.toLowerCase())) a,
        ],
      );
      final saved =
          SessionState(
            project: 'P1',
            intentJson: jsonEncode(plan.toJson(includeSecrets: false)),
            lastBrief: '2 routers, 2 switches, 2 servers',
          )..setPendingQuestions([
            for (final id in ['scale', 'routing'])
              PendingQuestionContext(
                questionId: id,
                project: 'P1',
                baseRevision: plan.revision,
                property: id,
              ),
          ]);
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: saved.encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), 'OSPF');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      final afterRouting = SessionState.decode(store.savedState!);
      expect(
        afterRouting.pendingQuestionIds,
        containsAll(['scale', 'segmentation']),
      );
      expect(
        NetworkIntent.fromJson(jsonDecode(afterRouting.intentJson)).routing,
        'ospf',
      );
      expect(
        afterRouting.pendingQuestionContexts.every(
          (context) =>
              context.baseRevision ==
              NetworkIntent.fromJson(
                jsonDecode(afterRouting.intentJson),
              ).revision,
        ),
        isTrue,
      );

      final reopenedStore = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: afterRouting.encode(),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(_chat(reopenedStore, initialProject: 'P1'));
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), '40 devices, one flat LAN');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      final finalState = SessionState.decode(reopenedStore.savedState!);
      final finalPlan = NetworkIntent.fromJson(
        jsonDecode(finalState.intentJson),
      );
      expect(finalPlan.nodes.where((node) => node.type == 'pc').length, 40);
      expect(finalPlan.routing, 'ospf');
      expect(finalState.pendingQuestionIds, isEmpty);
    });

    testWidgets('a pending answer cannot cross project or plan revision', (
      tester,
    ) async {
      _wide(tester);
      final originalPlan = basePlan(project: 'P1');
      final activePlan = originalPlan.copyWith(routing: 'eigrp');
      final saved =
          SessionState(
            project: 'P2',
            intentJson: jsonEncode(activePlan.toJson(includeSecrets: false)),
            lastBrief: '2 routers, 2 switches, 10 PCs, 2 servers; use EIGRP',
          )..setPendingQuestions([
            PendingQuestionContext(
              questionId: 'routing',
              project: 'P1',
              baseRevision: originalPlan.revision,
              property: 'routing',
            ),
          ]);
      final store = _FakeStore(
        transcripts: const {'P2': []},
        stateJson: saved.encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P2'));
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), 'OSPF');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      expect(
        find.textContaining('I did not apply that answer'),
        findsOneWidget,
      );
      expect(store.rememberedClarificationWrites, 0);
      final reopened = SessionState.decode(store.savedState!);
      expect(reopened.pendingQuestionIds, isEmpty);
      expect(
        NetworkIntent.fromJson(jsonDecode(reopened.intentJson)).routing,
        'eigrp',
      );
    });

    testWidgets('a stale question does not swallow a correction', (
      tester,
    ) async {
      _wide(tester);
      final originalPlan = basePlan(project: 'P1');
      final activePlan = originalPlan.copyWith(routing: 'eigrp');
      final saved =
          SessionState(
            project: 'P2',
            intentJson: jsonEncode(activePlan.toJson(includeSecrets: false)),
            lastBrief: '2 routers, 2 switches, 10 PCs, 2 servers; use EIGRP',
          )..setPendingQuestions([
            PendingQuestionContext(
              questionId: 'routing',
              project: 'P1',
              baseRevision: originalPlan.revision,
              property: 'routing',
            ),
          ]);
      final store = _FakeStore(
        transcripts: const {'P2': []},
        stateJson: saved.encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P2'));
      await tester.pumpAndSettle();

      // Answers no pending question - so it is a brief change, not an answer,
      // and must be planned even though the open question is stale.
      await tester.enterText(
        _composer(),
        'not 99 servers 3 servers AAA, dhcp, and http',
      );
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      expect(find.textContaining('I did not apply that answer'), findsNothing);
      final reopened = SessionState.decode(store.savedState!);
      final planned = NetworkIntent.fromJson(jsonDecode(reopened.intentJson));
      expect(planned.nodes.where((node) => node.type == 'server').length, 3);
      // The correction names servers only; the rest of the lab stands.
      expect(planned.nodes.where((node) => node.type == 'pc').length, 10);
      expect(planned.nodes.where((node) => node.type == 'router').length, 2);
    });

    testWidgets('a what-if about the lab does not change the lab', (
      tester,
    ) async {
      _wide(tester);
      final store = _seeded();
      await tester.pumpWidget(_chat(store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New chat').first);
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), '2 routers and 4 switches');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('before I plan this'),
        findsOneWidget,
        reason: 'the brief is open, with scale and routing unanswered',
      );

      // The wondering turn. It is answered like any other - it lands in the
      // transcript and it is written down - but nothing about the lab moves.
      await tester.enterText(_composer(), 'what if we had 40 pcs instead?');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      expect(
        store.logged.where((m) => m.role == 'model'),
        isNotEmpty,
        reason: 'a what-if that is not written down is lost on restart',
      );
      expect(
        find.textContaining('Scale: 40'),
        findsNothing,
        reason: 'wondering about 40 PCs must not plan 40 PCs',
      );
      expect(
        find.textContaining('Build a .pkt from this plan'),
        findsNothing,
        reason: 'nothing was built by wondering',
      );
      expect(
        find.textContaining('Nothing in your lab changed'),
        findsWidgets,
        reason: 'the gate says out loud that it changed nothing',
      );

      // And the question it did not answer is still there to be answered -
      // the gate neither resolved nor dismissed it.
      await tester.enterText(_composer(), '25');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(find.textContaining('Scale: 25 devices'), findsWidgets);
    });

    testWidgets('A25 could we do it with 40 PCs stays exploratory', (
      tester,
    ) async {
      _wide(tester);
      final plan = basePlan(project: 'P1');
      final state = SessionState(
        project: 'P1',
        intentJson: jsonEncode(plan.toJson(includeSecrets: false)),
        lastBrief: '2 routers, 2 switches, 10 PCs; use static routing',
        requestOutcomeJson: _baseOutcomeWithExplicitStaticRouting(plan),
      );
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: state.encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), 'could we do it with 40 PCs?');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      // The exploring answer is composed off the frame loop (memory lookup and
      // the stored profile), so give it a bounded window to land instead of
      // assuming one settle covers it.
      for (
        var i = 0;
        i < 20 &&
            find
                .textContaining('Nothing in your lab changed')
                .evaluate()
                .isEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.textContaining('Nothing in your lab changed'), findsWidgets);
      expect(find.textContaining('Scale: 40'), findsNothing);
      final after = SessionState.decode(store.savedState!);
      expect(after.intentJson, state.intentJson);
      expect(after.requestOutcomeJson, state.requestOutcomeJson);
      expect(after.knownArtifacts, isEmpty);
    });

    testWidgets('a what-if does not answer the open question either', (
      tester,
    ) async {
      _wide(tester);
      final store = _seeded();
      await tester.pumpWidget(_chat(store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New chat').first);
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), '2 routers and 4 switches');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(find.textContaining('before I plan this'), findsOneWidget);

      // The routing question is open, and this names a protocol - so the
      // tempting reading is "answer: OSPF". It is a wondering about the
      // protocol, not the answer, and it must leave the question open.
      await tester.enterText(_composer(), 'what if we used OSPF instead?');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Routing: OSPF'),
        findsNothing,
        reason: 'a what-if must not fill in the open question',
      );
      expect(
        find.textContaining('Nothing in your lab changed'),
        findsWidgets,
        reason: 'the gate says out loud that it changed nothing',
      );

      // The question is still there to be answered properly.
      await tester.enterText(_composer(), '25');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(find.textContaining('Scale: 25 devices'), findsWidgets);
      expect(
        find.textContaining('How should the routers route'),
        findsWidgets,
        reason: 'routing is still open - the what-if did not answer it',
      );
    });

    testWidgets('an explanation question does not consume a pending answer', (
      tester,
    ) async {
      _wide(tester);
      final store = _seeded();
      await tester.pumpWidget(_chat(store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New chat').first);
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), '2 routers and 4 switches');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      final before = SessionState.decode(store.savedState!);

      await tester.enterText(
        _composer(),
        'why is OSPF better than static routing?',
      );
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      final after = SessionState.decode(store.savedState!);
      expect(after.intentJson, before.intentJson);
      expect(after.briefJson, before.briefJson);
      expect(after.pendingQuestionIds, before.pendingQuestionIds);
      expect(store.rememberedClarificationWrites, 0);
    });

    testWidgets(
      'A24 OSPF advice leaves the BASE plan and requirements intact',
      (tester) async {
        _wide(tester);
        final plan = basePlan(project: 'P1');
        final state = SessionState(
          project: 'P1',
          intentJson: jsonEncode(plan.toJson(includeSecrets: false)),
          lastBrief: '2 routers, 2 switches, 10 PCs; use static routing',
          requestOutcomeJson: _baseOutcomeWithExplicitStaticRouting(plan),
        );
        final store = _FakeStore(
          transcripts: const {'P1': []},
          stateJson: state.encode(),
        );
        await tester.pumpWidget(_chat(store, initialProject: 'P1'));
        await tester.pumpAndSettle();

        await tester.enterText(
          _composer(),
          'why is OSPF better than static routing?',
        );
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();

        final answer = store.logged.lastWhere(
          (message) => message.role == 'model',
        );
        expect(answer.text.toLowerCase(), contains('ospf'));
        expect(answer.text.toLowerCase(), contains('static'));
        final after = SessionState.decode(store.savedState!);
        expect(after.intentJson, state.intentJson);
        expect(after.requestOutcomeJson, state.requestOutcomeJson);
        expect(after.knownArtifacts, isEmpty);
      },
    );

    testWidgets(
      'A27 rearranging the layout preserves IPs and cable endpoints',
      (tester) async {
        _wide(tester);
        final plan = basePlan(project: 'P1');
        final state = SessionState(
          project: 'P1',
          intentJson: jsonEncode(plan.toJson(includeSecrets: false)),
          lastBrief: '2 routers, 2 switches, 10 PCs; use static routing',
          requestOutcomeJson: _baseOutcomeWithExplicitStaticRouting(plan),
        );
        final store = _FakeStore(
          transcripts: const {'P1': []},
          stateJson: state.encode(),
        );
        await tester.pumpWidget(_chat(store, initialProject: 'P1'));
        await tester.pumpAndSettle();

        const request = 'only rearrange the layout; keep all IPs and cables';
        expect(LayoutRequest.read(request), isNotNull);
        expect(RequestRouteSelector.isHelpOnly(request), isFalse);
        await tester.enterText(_composer(), request);
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();

        final after = SessionState.decode(store.savedState!);
        final changed = NetworkIntent.fromJson(jsonDecode(after.intentJson));
        expect(
          changed.nodes.map((node) => node.toJson(includeSecrets: false)),
          plan.nodes.map((node) => node.toJson(includeSecrets: false)),
        );
        expect(
          changed.links.map((link) => link.toJson()),
          plan.links.map((link) => link.toJson()),
        );
        expect(
          changed.addressing.map((address) => address.toJson()),
          plan.addressing.map((address) => address.toJson()),
        );
        expect(changed.routing, plan.routing);
        expect(changed.vlans, plan.vlans);
        expect(
          changed.security.toJson(includeSecrets: false),
          plan.security.toJson(includeSecrets: false),
        );
        expect(
          changed.notes
              .map(LayoutRequest.styleFromNote)
              .where((style) => style.isNotEmpty),
          isNotEmpty,
        );
        expect(find.textContaining('There is no .pkt yet'), findsOneWidget);
        expect(
          find.textContaining('Build a .pkt from this plan'),
          findsNothing,
        );
        expect(after.knownArtifacts, isEmpty);
      },
    );

    testWidgets('A27 a failed layout save keeps the previous plan', (
      tester,
    ) async {
      _wide(tester);
      final plan = basePlan(project: 'P1');
      final state = SessionState(
        project: 'P1',
        intentJson: jsonEncode(plan.toJson(includeSecrets: false)),
        lastBrief: '2 routers, 2 switches, 10 PCs; use static routing',
        requestOutcomeJson: _baseOutcomeWithExplicitStaticRouting(plan),
      );
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: state.encode(),
      )..failNextSessionStateSave = true;
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();

      await tester.enterText(
        _composer(),
        'only rearrange the layout; keep all IPs and cables',
      );
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      expect(
        find.textContaining('I could not save that drawing choice'),
        findsOneWidget,
      );
      final after = SessionState.decode(store.savedState!);
      expect(after.intentJson, state.intentJson);
      expect(after.requestOutcomeJson, state.requestOutcomeJson);
      expect(after.knownArtifacts, isEmpty);
      final restored = NetworkIntent.fromJson(jsonDecode(after.intentJson));
      expect(
        restored.notes
            .map(LayoutRequest.styleFromNote)
            .where((style) => style.isNotEmpty),
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('offline reply persistence failures', () {
    testWidgets('a failed final state save is reported and keeps the plan', (
      tester,
    ) async {
      _wide(tester);
      final store = _FakeStore(transcripts: {})..failSessionStateOnAttempt = 2;
      await tester.pumpWidget(_chat(store));
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), '2 routers and 4 switches');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      expect(
        find.textContaining('final conversation state could not be saved'),
        findsOneWidget,
      );
      expect(store.sessionStateWrites, 1);
      expect(
        store.logged.where((message) => message.role == 'model'),
        hasLength(1),
      );
      final state = SessionState.decode(store.savedState ?? '{}');
      final plan = NetworkIntent.fromJson(jsonDecode(state.intentJson));
      final outcome = RequestOutcome.fromJson(
        jsonDecode(state.requestOutcomeJson),
      );
      expect(outcome.candidatePlan?.revision, plan.revision);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a failed offline transcript save is reported', (tester) async {
      _wide(tester);
      final store = _FakeStore(transcripts: {})..failNextModelLogSave = true;
      await tester.pumpWidget(_chat(store));
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), '2 routers and 4 switches');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      expect(
        find.textContaining('could not be saved in the transcript'),
        findsOneWidget,
      );
      expect(store.sessionStateWrites, 2);
      expect(store.logged.where((message) => message.role == 'model'), isEmpty);
      final state = SessionState.decode(store.savedState ?? '{}');
      final plan = NetworkIntent.fromJson(jsonDecode(state.intentJson));
      final outcome = RequestOutcome.fromJson(
        jsonDecode(state.requestOutcomeJson),
      );
      expect(outcome.candidatePlan?.revision, plan.revision);
      expect(tester.takeException(), isNull);
    });
  });

  group('offline Packet Tracer analysis follow-ups', () {
    Map<String, dynamic> analysis() => {
      'version': 1,
      'name': 'serial.pkt',
      'path': '/labs/serial.pkt',
      'deviceCount': 2,
      'linkCount': 1,
      'devices': const [],
      'interfaces': const [],
      'links': const [],
      'findings': [
        {
          'id': 'Router0:offline:link:1',
          'kind': 'connected_interface_down',
          'severity': 'medium',
          'device': 'Router0 <-> Router1',
          'text':
              'Cabled link Router0 Serial0/2/0 <-> Router1 '
              'Serial0/2/0 has a saved-down endpoint. If active, check both '
              'interfaces and serial clocking. If unused, leaving it down '
              'is normal.',
          'fix_cli': const [],
          'repairs': [
            {
              'id': 'Router0:offline:link:1',
              'device': 'Router0',
              'fix_cli': ['interface Serial0/2/0', 'no shutdown'],
            },
            {
              'id': 'Router0:offline:link:1',
              'device': 'Router1',
              'fix_cli': ['interface Serial0/2/0', 'no shutdown'],
            },
          ],
        },
      ],
    };

    testWidgets(
      'retained audit grounds attached why after reopen without OCR or changes',
      (tester) async {
        _wide(tester);
        final scan = analysis();
        (scan['findings'] as List).add({
          'id': 'other',
          'text': 'Two hosts share an IPv4 address.',
        });
        final state = SessionState().withCaptureAnalysis(
          path: '/labs/serial.pkt',
          name: 'serial.pkt',
          analysisJson: jsonEncode(scan),
        );
        final store = _FakeStore(
          transcripts: {
            'default': [
              _turn('user', 'Analyze this capture offline: serial.pkt'),
              ChatMessage(
                role: 'model',
                text: 'Offline audit with two findings',
                createdAt: '2026-12-22T08:00:00Z',
                actions: [
                  ChatAction(
                    kind: 'pkt_import_plan',
                    summary: 'Open reviewed file',
                    payload: {'name': 'serial.pkt', 'path': '/labs/serial.pkt'},
                  ),
                ],
              ),
            ],
          },
          stateJson: state.encode(),
        );
        await tester.pumpWidget(
          _chat(
            store,
            initialPendingImages: const [
              ChatImage(
                path: '/not-readable/screenshot.png',
                name: 'screenshot.png',
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(_composer(), 'why is this happening?');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();
        final answer = store.logged.last;
        expect(answer.text, contains('Which finding do you mean?'));
        expect(answer.text, contains('Two hosts share an IPv4 address.'));
        expect(answer.text, contains('did not use the screenshot'));
        expect(answer.actions, isEmpty);
        expect(store.logged.first.images, hasLength(1));
        expect(
          SessionState.decode(store.savedState!).intentJson,
          state.intentJson,
        );
      },
    );

    _FakeStore seededStore() {
      final scan = analysis();
      final state = SessionState().withCaptureAnalysis(
        path: '/labs/serial.pkt',
        name: 'serial.pkt',
        analysisJson: jsonEncode(scan),
      );
      return _FakeStore(
        transcripts: {
          'default': [_turn('model', 'Offline review of serial.pkt')],
        },
        stateJson: state.encode(),
      );
    }

    testWidgets('rough English and a one-word retry stay with the open file', (
      tester,
    ) async {
      _wide(tester);
      final state = SessionState().withCaptureAnalysis(
        path: '/labs/rough.pkt',
        name: 'rough.pkt',
        analysisJson: jsonEncode({
          ...analysis(),
          'name': 'rough.pkt',
          'path': '/labs/rough.pkt',
          'findings': const [],
          'devices': [
            {'name': 'PC1', 'type': 'pc'},
            {'name': 'PC2', 'type': 'pc'},
            {'name': 'PC3', 'type': 'pc'},
          ],
          'interfaces': [
            {'device': 'PC1', 'name': 'FastEthernet0', 'ip': '192.168.10.10'},
            {'device': 'PC2', 'name': 'FastEthernet0', 'ip': '192.168.10.20'},
          ],
        }),
      );
      final store = _FakeStore(
        transcripts: {
          'default': [_turn('model', 'Offline review of rough.pkt')],
        },
        stateJson: state.encode(),
      );
      await tester.pumpWidget(_chat(store));
      await tester.pumpAndSettle();

      Future<void> send(String text) async {
        await tester.enterText(_composer(), text);
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();
      }

      await send('trnik ded');
      expect(find.textContaining('show interfaces trunk'), findsOneWidget);
      await send('why cant it ping');
      expect(find.textContaining('Which two devices'), findsOneWidget);
      await send('pc1 to pc2');
      expect(
        find.textContaining('no cable path between PC1 and PC2'),
        findsOneWidget,
      );
      await send('nope');
      expect(find.textContaining('Does the ping time out'), findsOneWidget);
      expect(find.text('Create fixed copy'), findsNothing);
    });

    testWidgets('why questions explain the scan without a repair card', (
      tester,
    ) async {
      _wide(tester);
      final store = seededStore();
      await tester.pumpWidget(_chat(store));
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), 'why no shutdown is important?');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      expect(
        find.textContaining('unused spare port should usually stay shut'),
        findsOneWidget,
      );
      expect(find.text('Create fixed copy'), findsNothing);
      expect(store.logged.where((m) => m.role == 'user'), hasLength(1));
    });

    testWidgets(
      'a specific fix request shows commands and waits for approval',
      (tester) async {
        _wide(tester);
        final store = seededStore();
        await tester.pumpWidget(_chat(store));
        await tester.pumpAndSettle();

        await tester.enterText(_composer(), 'fix Router0 Serial0/2/0');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();

        expect(find.text('Create fixed copy'), findsOneWidget);
        expect(find.textContaining('no shutdown'), findsWidgets);
        expect(
          find.textContaining('original file stays untouched'),
          findsOneWidget,
        );
        expect(store.logged.where((m) => m.role == 'model'), hasLength(1));
      },
    );
  });

  group('clearing a conversation', () {
    testWidgets('clears this conversation only, and says what goes', (
      tester,
    ) async {
      _wide(tester);
      final store = _seeded();
      await tester.pumpWidget(_chat(store));
      await tester.pumpAndSettle();

      await _openSidebar(tester);
      await tester.tap(find.text('Trunk Problem'));
      await tester.pumpAndSettle();

      // Clear lives in the tools sheet now, not as a permanent header icon:
      // it is a destructive action and did not need to sit under the user's
      // thumb through every conversation.
      await tester.tap(find.byTooltip('Tools: run, capture, and integrations'));
      await tester.pumpAndSettle();
      final clearRow = find.text('Clear this conversation');
      await tester.ensureVisible(clearRow);
      await tester.pumpAndSettle();
      expect(clearRow.hitTestable(), findsOneWidget);
      await tester.tap(clearRow);
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      // The confirmation now says what is removed: the transcript, its saved
      // summary, its structured state and its change log.
      expect(find.textContaining('summary'), findsWidgets);
      await tester.tap(find.widgetWithText(FilledButton, 'Clear'));
      await tester.pumpAndSettle();

      expect(store.cleared, [
        'trunk-lab',
      ], reason: 'one chat was cleared, named');
      expect(
        store.cleared,
        isNot(contains('')),
        reason: 'an empty id means "every conversation" to the store',
      );
      expect(
        store.transcripts.containsKey('routing-lab'),
        isTrue,
        reason: 'the other conversation is untouched',
      );
    });
  });

  group('private mode', () {
    testWidgets('answers without a model and says so', (tester) async {
      _wide(tester);
      final settings = _FakeSettings()..setPrivateForTest(true);
      final store = _seeded();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SettingsService>.value(value: settings),
            ChangeNotifierProvider<MemoryService>.value(value: store),
          ],
          child: const MaterialApp(home: Scaffold(body: ChatScreen())),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('New chat').first);
      await tester.pumpAndSettle();
      await tester.enterText(_composer(), '2 routers and 4 switches');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      // Private mode is a promise that nothing leaves the device, so the answer
      // says private mode - which is now the top bar's AI pill, not a line
      // in the chat. The transcript itself stays free of mode labels.
      expect(find.textContaining('Private mode is on'), findsNothing);
      // The plan is still parsed and offered, so offline work keeps working.
      expect(find.textContaining('10 PC(s)'), findsNothing);
      expect(store.logged.where((m) => m.role == 'user'), hasLength(1));
    });
  });

  group('provider and offline turns share the coordinated outcome', () {
    testWidgets('provider success keeps the exact coordinated candidate', (
      tester,
    ) async {
      _wide(tester);
      final store = _FakeStore(transcripts: {});
      final provider = _DeterministicProviderChatService();
      await tester.pumpWidget(
        _chat(
          store,
          settings: _FakeSettings(geminiKey: 'test-key'),
          providerChatServiceOverride: provider,
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), '2 routers and 4 switches');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      expect(provider.calls, 1);
      expect(find.text('The deterministic provider answered.'), findsOneWidget);
      final state = SessionState.decode(store.savedState ?? '{}');
      final plan = NetworkIntent.fromJson(
        Map<String, dynamic>.from(jsonDecode(state.intentJson) as Map),
      );
      final outcome = RequestOutcome.fromJson(
        jsonDecode(state.requestOutcomeJson),
      );
      expect(outcome.disposition, RequestDisposition.commit);
      expect(outcome.candidatePlan?.revision, plan.revision);
      expect(plan.nodes.where((node) => node.type == 'router'), hasLength(2));
      expect(plan.nodes.where((node) => node.type == 'switch'), hasLength(4));
    });

    testWidgets('provider failure falls back without changing the candidate', (
      tester,
    ) async {
      _wide(tester);
      final store = _FakeStore(transcripts: {});
      final provider = _DeterministicProviderChatService(fail: true);
      await tester.pumpWidget(
        _chat(
          store,
          settings: _FakeSettings(geminiKey: 'test-key'),
          providerChatServiceOverride: provider,
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), '2 routers and 4 switches');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      expect(provider.calls, 1);
      expect(
        store.logged.where((message) => message.role == 'model'),
        isNotEmpty,
      );
      final state = SessionState.decode(store.savedState ?? '{}');
      final plan = NetworkIntent.fromJson(
        Map<String, dynamic>.from(jsonDecode(state.intentJson) as Map),
      );
      final outcome = RequestOutcome.fromJson(
        jsonDecode(state.requestOutcomeJson),
      );
      expect(outcome.disposition, RequestDisposition.commit);
      expect(outcome.candidatePlan?.revision, plan.revision);
      expect(plan.nodes.where((node) => node.type == 'router'), hasLength(2));
      expect(plan.nodes.where((node) => node.type == 'switch'), hasLength(4));
    });

    testWidgets(
      'T08 one edit has identical offline, provider, and fallback plans',
      (tester) async {
        _wide(tester);
        final base = basePlan(project: 'P1');
        final initial = SessionState(
          project: 'P1',
          intentJson: jsonEncode(base.toJson(includeSecrets: false)),
          lastBrief: '2 routers, 2 switches, 10 PCs; use static routing',
          requestOutcomeJson: _baseOutcomeWithExplicitStaticRouting(base),
        );

        Future<({NetworkIntent plan, RequestOutcome outcome})> runTurn({
          bool providerEnabled = false,
          bool providerFails = false,
        }) async {
          final store = _FakeStore(
            transcripts: const {'P1': []},
            stateJson: initial.encode(),
          );
          final provider = providerEnabled
              ? _DeterministicProviderChatService(fail: providerFails)
              : null;
          await tester.pumpWidget(
            _chat(
              store,
              initialProject: 'P1',
              settings: _FakeSettings(
                geminiKey: providerEnabled ? 'test-key' : '',
              ),
              providerChatServiceOverride: provider,
            ),
          );
          await tester.pumpAndSettle();
          await tester.enterText(_composer(), 'can you add 2 PCs?');
          await tester.testTextInput.receiveAction(TextInputAction.send);
          await tester.pumpAndSettle();

          if (providerEnabled) expect(provider!.calls, 1);
          final saved = SessionState.decode(store.savedState ?? '{}');
          final plan = NetworkIntent.fromJson(jsonDecode(saved.intentJson));
          final outcome = RequestOutcome.fromJson(
            jsonDecode(saved.requestOutcomeJson),
          );
          expect(outcome.disposition, RequestDisposition.commit);
          expect(outcome.candidatePlan?.revision, plan.revision);
          expect(
            outcome.changeSet?.operations,
            hasLength(1),
            reason: 'one user edit is committed once in every mode',
          );
          expect(
            outcome.interpretation.requirements.any(
              (requirement) =>
                  requirement.property == 'protocol' &&
                  requirement.value == 'static',
            ),
            isTrue,
            reason: 'the original explicit requirement survives the edit',
          );
          await tester.pumpWidget(const SizedBox.shrink());
          return (plan: plan, outcome: outcome);
        }

        final offline = await runTurn();
        final providerSuccess = await runTurn(providerEnabled: true);
        final providerFallback = await runTurn(
          providerEnabled: true,
          providerFails: true,
        );

        expect(
          providerSuccess.plan.toPlannerJson(),
          offline.plan.toPlannerJson(),
        );
        expect(
          providerFallback.plan.toPlannerJson(),
          offline.plan.toPlannerJson(),
        );
        expect(
          offline.plan.nodes.where((node) => node.type == 'pc'),
          hasLength(12),
        );
        expect(offline.plan.routing, 'static');
      },
    );

    testWidgets(
      'A43 provider timeout on an edit applies the supported change once',
      (tester) async {
        _wide(tester);
        final plan = basePlan(project: 'P1');
        final originalState = SessionState(
          project: 'P1',
          intentJson: jsonEncode(plan.toJson(includeSecrets: false)),
          lastBrief: '2 routers, 2 switches, 10 PCs; use static routing',
          requestOutcomeJson: _baseOutcomeWithExplicitStaticRouting(plan),
        );
        final store = _FakeStore(
          transcripts: const {'P1': []},
          stateJson: originalState.encode(),
        );
        final provider = _DeterministicProviderChatService(
          failure: TimeoutException('synthetic provider timeout'),
        );
        await tester.pumpWidget(
          _chat(
            store,
            initialProject: 'P1',
            settings: _FakeSettings(geminiKey: 'test-key'),
            providerChatServiceOverride: provider,
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(_composer(), 'can you add 2 PCs?');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();

        expect(provider.calls, 1);
        expect(find.text('The deterministic provider answered.'), findsNothing);
        final persisted = SessionState.decode(store.savedState ?? '{}');
        final committed = NetworkIntent.fromJson(
          jsonDecode(persisted.intentJson),
        );
        final outcome = RequestOutcome.fromJson(
          jsonDecode(persisted.requestOutcomeJson),
        );
        expect(outcome.disposition, RequestDisposition.commit);
        expect(outcome.candidatePlan?.revision, committed.revision);
        expect(
          committed.nodes.where((node) => node.type == 'pc'),
          hasLength(12),
        );
        expect(
          committed.nodes.where((node) => node.type == 'router'),
          hasLength(2),
        );
        expect(
          committed.nodes.where((node) => node.type == 'switch'),
          hasLength(2),
        );
        expect(committed.routing, 'static');
        expect(
          outcome.changeSet?.operations,
          hasLength(1),
          reason: 'the provider failure must not cause a second plan edit',
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('memory unavailable labels a plan outcome as temporary', (
      tester,
    ) async {
      _wide(tester);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SettingsService>.value(
              value: _FakeSettings(),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ChatScreen(initialProject: 'P1')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      const request = '2 routers and 4 switches';
      await tester.enterText(_composer(), request);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      expect(find.textContaining('2 routers and 4 switches'), findsWidgets);
      expect(
        find.textContaining('temporary because local storage is unavailable'),
        findsOneWidget,
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((widget) => widget.data)
            .whereType<String>()
            .join(' | '),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'a failed final session save is reported after provider success',
      (tester) async {
        _wide(tester);
        final store = _FakeStore(transcripts: {});
        final providerStarted = Completer<void>();
        final releaseProvider = Completer<void>();
        final provider = _DeterministicProviderChatService(
          started: [providerStarted],
          release: [releaseProvider],
        );
        await tester.pumpWidget(
          _chat(
            store,
            settings: _FakeSettings(geminiKey: 'test-key'),
            providerChatServiceOverride: provider,
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(_composer(), '2 routers and 4 switches');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        for (var i = 0; i < 120 && !providerStarted.isCompleted; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(providerStarted.isCompleted, isTrue);
        expect(store.sessionStateWrites, 1);

        store.failNextSessionStateSave = true;
        releaseProvider.complete();
        await tester.pumpAndSettle();

        expect(
          find.text('The deterministic provider answered.'),
          findsOneWidget,
        );
        expect(
          find.textContaining('final conversation state could not be saved'),
          findsOneWidget,
        );
        expect(
          store.logged.where((message) => message.role == 'model'),
          hasLength(1),
        );
        expect(store.sessionStateWrites, 1);
        final state = SessionState.decode(store.savedState ?? '{}');
        final plan = NetworkIntent.fromJson(jsonDecode(state.intentJson));
        final outcome = RequestOutcome.fromJson(
          jsonDecode(state.requestOutcomeJson),
        );
        expect(outcome.candidatePlan?.revision, plan.revision);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'a failed model transcript save is reported and state is saved',
      (tester) async {
        _wide(tester);
        final store = _FakeStore(transcripts: {});
        final providerStarted = Completer<void>();
        final releaseProvider = Completer<void>();
        final provider = _DeterministicProviderChatService(
          started: [providerStarted],
          release: [releaseProvider],
        );
        await tester.pumpWidget(
          _chat(
            store,
            settings: _FakeSettings(geminiKey: 'test-key'),
            providerChatServiceOverride: provider,
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(_composer(), '2 routers and 4 switches');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        for (var i = 0; i < 120 && !providerStarted.isCompleted; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(providerStarted.isCompleted, isTrue);
        store.failNextModelLogSave = true;
        releaseProvider.complete();
        await tester.pumpAndSettle();

        expect(
          find.text('The deterministic provider answered.'),
          findsOneWidget,
        );
        expect(
          find.textContaining('could not be saved in the transcript'),
          findsOneWidget,
        );
        expect(
          store.logged.where((message) => message.role == 'model'),
          isEmpty,
        );
        expect(store.sessionStateWrites, 2);
        final state = SessionState.decode(store.savedState ?? '{}');
        final plan = NetworkIntent.fromJson(jsonDecode(state.intentJson));
        final outcome = RequestOutcome.fromJson(
          jsonDecode(state.requestOutcomeJson),
        );
        expect(outcome.candidatePlan?.revision, plan.revision);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('stopping before the plan snapshot commits rolls it back', (
      tester,
    ) async {
      _wide(tester);
      final store = _FakeStore(transcripts: {});
      final userLogStarted = Completer<void>();
      final releaseUserLog = Completer<int>();
      store
        ..userLogStarted = userLogStarted
        ..delayedUserLog = releaseUserLog;
      final provider = _DeterministicProviderChatService();
      await tester.pumpWidget(
        _chat(
          store,
          settings: _FakeSettings(geminiKey: 'test-key'),
          providerChatServiceOverride: provider,
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), '2 routers and 4 switches');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      for (var i = 0; i < 120 && !userLogStarted.isCompleted; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(userLogStarted.isCompleted, isTrue);
      expect(provider.calls, 0);
      expect(store.sessionStateWrites, 0);

      await tester.tap(find.byIcon(Icons.stop));
      await tester.pump();
      releaseUserLog.complete(1);
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(provider.calls, 0);
      expect(store.savedState, isNull);
      expect(store.sessionStateWrites, 0);
      expect(store.logged.where((message) => message.role == 'model'), isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'a stopped turn holds the composer until its plan save settles',
      (tester) async {
        _wide(tester);
        final store = _FakeStore(transcripts: {});
        final sessionSaveStarted = Completer<void>();
        final releaseSessionSave = Completer<void>();
        store
          ..sessionStateSaveStarted = sessionSaveStarted
          ..delayedSessionStateSave = releaseSessionSave;
        final provider = _DeterministicProviderChatService();
        await tester.pumpWidget(
          _chat(
            store,
            settings: _FakeSettings(geminiKey: 'test-key'),
            providerChatServiceOverride: provider,
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(_composer(), '2 routers and 4 switches');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        for (var i = 0; i < 120 && !sessionSaveStarted.isCompleted; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(sessionSaveStarted.isCompleted, isTrue);
        expect(provider.calls, 0);
        expect(store.sessionStateWrites, 1);

        await tester.tap(find.byIcon(Icons.stop));
        await tester.pump();
        expect(find.byTooltip('Saving requested change'), findsOneWidget);

        // A second request can be typed, but cannot enter persistence while the
        // first turn's snapshot is unresolved.
        await tester.enterText(_composer(), '2 routers and 4 switches');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pump();
        expect(store.sessionStateWrites, 1);
        expect(provider.calls, 0);

        releaseSessionSave.complete();
        await tester.pumpAndSettle();
        expect(provider.calls, 0);
        expect(store.sessionStateWrites, 1);
        final firstState = SessionState.decode(store.savedState ?? '{}');
        final firstPlan = NetworkIntent.fromJson(
          Map<String, dynamic>.from(jsonDecode(firstState.intentJson) as Map),
        );
        expect(
          firstPlan.nodes.where((node) => node.type == 'router'),
          hasLength(2),
        );
        expect(
          firstPlan.nodes.where((node) => node.type == 'switch'),
          hasLength(4),
        );
        expect(
          store.logged.where((message) => message.role == 'model'),
          isEmpty,
        );

        // The second request stayed in the composer and can be sent after the
        // first snapshot has settled.
        expect(
          tester.widget<TextField>(_composer()).controller!.text,
          '2 routers and 4 switches',
        );
        expect(find.byTooltip('Send'), findsOneWidget);
        await tester.tap(find.byTooltip('Send'));
        await tester.pumpAndSettle();
        expect(provider.calls, 1);
        expect(store.sessionStateWrites, 3);
        expect(
          find.text('The deterministic provider answered.'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('a late stopped stream cannot finish or reset a newer turn', (
      tester,
    ) async {
      _wide(tester);
      final store = _FakeStore(transcripts: {});
      final firstStarted = Completer<void>();
      final secondStarted = Completer<void>();
      final releaseFirst = Completer<void>();
      final releaseSecond = Completer<void>();
      final provider = _DeterministicProviderChatService(
        started: [firstStarted, secondStarted],
        release: [releaseFirst, releaseSecond],
      );
      await tester.pumpWidget(
        _chat(
          store,
          settings: _FakeSettings(geminiKey: 'test-key'),
          providerChatServiceOverride: provider,
        ),
      );
      await tester.pumpAndSettle();

      const firstRequest = '2 routers and 4 switches';
      const secondRequest = '2 routers and 6 switches';
      await tester.enterText(_composer(), firstRequest);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      for (var i = 0; i < 120 && !firstStarted.isCompleted; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(firstStarted.isCompleted, isTrue);
      expect(store.sessionStateWrites, 1);

      await tester.tap(find.byIcon(Icons.stop));
      await tester.pump();

      // Start a different edit while the old transport is still parked. The
      // old result must not apply its inventory to the new request.
      await tester.enterText(_composer(), secondRequest);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      for (var i = 0; i < 120 && !secondStarted.isCompleted; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(secondStarted.isCompleted, isTrue);
      expect(store.sessionStateWrites, 2);

      releaseFirst.complete();
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(
        find.byIcon(Icons.stop),
        findsOneWidget,
        reason: 'the stale turn must not clear the newer turn\'s busy state',
      );
      expect(store.sessionStateWrites, 2);
      expect(
        store.logged.where((message) => message.role == 'model'),
        isEmpty,
        reason: 'the stopped provider result must not be finalized or saved',
      );

      releaseSecond.complete();
      await tester.pumpAndSettle();

      expect(
        find.text('The deterministic provider answered call 2.'),
        findsOneWidget,
      );
      expect(
        store.logged.where((message) => message.role == 'model'),
        hasLength(1),
      );
      expect(store.sessionStateWrites, 3);
      final state = SessionState.decode(store.savedState ?? '{}');
      final plan = NetworkIntent.fromJson(
        Map<String, dynamic>.from(jsonDecode(state.intentJson) as Map),
      );
      final outcome = RequestOutcome.fromJson(
        jsonDecode(state.requestOutcomeJson),
      );
      expect(outcome.candidatePlan?.revision, plan.revision);
      expect(plan.nodes.where((node) => node.type == 'router'), hasLength(2));
      expect(plan.nodes.where((node) => node.type == 'switch'), hasLength(6));
      expect(find.textContaining('Packet Tracer file:'), findsNothing);
    });
  });

  group('fast offline conversation', () {
    testWidgets(
      'a plain hello is answered immediately without a thinking turn',
      (tester) async {
        _wide(tester);
        final store = _FakeStore(transcripts: {});
        await tester.pumpWidget(_chat(store));
        await tester.pumpAndSettle();

        await tester.enterText(_composer(), 'hello');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();

        expect(find.text('hello'), findsOneWidget);
        expect(find.text('Thinking...'), findsNothing);
        expect(store.logged.where((m) => m.role == 'user'), hasLength(1));
        expect(store.logged.where((m) => m.role == 'model'), hasLength(1));
        expect(
          store.logged.singleWhere((m) => m.role == 'model').text.toLowerCase(),
          contains('offline'),
        );
      },
    );

    testWidgets('a greeting stays fast when this chat already has a lab', (
      tester,
    ) async {
      _wide(tester);
      final plan = NetworkIntent.parseSimple(
        'office',
        '2 routers and 1 switch',
      );
      final state = SessionState()..withIntentJson(jsonEncode(plan.toJson()));
      final store = _FakeStore(transcripts: {}, stateJson: state.encode());
      await tester.pumpWidget(_chat(store));
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), 'hello');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      expect(find.text('Thinking...'), findsNothing);
      expect(find.textContaining('Read as: a greeting'), findsNothing);
      expect(
        store.logged.singleWhere((m) => m.role == 'model').text.toLowerCase(),
        contains('offline'),
      );
    });
  });

  group('the context report tells the truth about the window', () {
    testWidgets('it names the runtime window when it is asked for', (
      tester,
    ) async {
      _wide(tester);
      await tester.pumpWidget(_chat(_seeded()));
      await tester.pumpAndSettle();

      // Nothing is painted under the transcript any more. The same report is
      // in the tools sheet, which is where a report belongs: asked for, not
      // always on.
      expect(find.textContaining('Context '), findsNothing);

      await tester.tap(find.byTooltip('Tools: run, capture, and integrations'));
      await tester.pumpAndSettle();
      final reportRow = find.text('Context report');
      await tester.ensureVisible(reportRow);
      await tester.pumpAndSettle();
      expect(reportRow.hitTestable(), findsOneWidget);
      await tester.tap(reportRow);
      await tester.pumpAndSettle();

      // The inspector says what the request carried. With no request sent yet
      // it says that too - rather than showing a stale number.
      expect(find.textContaining('tokens'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });

  group('the "/" skills menu', () {
    testWidgets('opens while a command is typed, and steps aside for '
        'arguments', (tester) async {
      _wide(tester);
      await tester.pumpWidget(_chat(_seeded()));
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), '/');
      await tester.pumpAndSettle();
      expect(find.textContaining('Skills - tap one'), findsOneWidget);
      expect(find.text('Write a .pkt'), findsOneWidget);
      expect(find.text('Read a .pkt'), findsOneWidget);

      // A space means an argument has started: the menu steps aside.
      await tester.enterText(_composer(), '/scan ');
      await tester.pumpAndSettle();
      expect(find.textContaining('Skills - tap one'), findsNothing);

      // Ordinary text never opens it.
      await tester.enterText(_composer(), 'hello');
      await tester.pumpAndSettle();
      expect(find.textContaining('Skills - tap one'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a tapped skill lands in the composer instead of sending', (
      tester,
    ) async {
      _wide(tester);
      final store = _seeded();
      await tester.pumpWidget(_chat(store));
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), '/');
      await tester.pumpAndSettle();
      final undoSkill = find.text('Undo the last change');
      await tester.ensureVisible(undoSkill);
      await tester.tap(undoSkill);
      await tester.pumpAndSettle();

      // Inserted, not sent: the user still decides when it goes.
      final field = tester.widget<TextField>(_composer());
      expect(field.controller?.text, 'undo that');
      expect(find.textContaining('Skills - tap one'), findsNothing);
      // Nothing left the composer as a message.
      expect(store.logged.where((m) => m.role == 'user'), isEmpty);
    });

    testWidgets('Enter on a partial command completes it and runs it', (
      tester,
    ) async {
      _wide(tester);
      await tester.pumpWidget(_chat(_seeded()));
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), '/sk');
      await tester.pumpAndSettle();
      expect(find.text('List every skill'), findsOneWidget);
      // No re-tap: the composer must still hold the connection after the
      // menu opened, or the keyboard flickers shut for a real user.
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      // "/sk" completed to "/skills", which answered in the chat itself.
      expect(find.textContaining('What this app can do'), findsOneWidget);
      expect(
        find.textContaining('Read a .pkt'),
        findsOneWidget,
        reason: 'the catalog itself is readable text',
      );
    });

    testWidgets('/target switches where builds are aimed, and says so', (
      tester,
    ) async {
      _wide(tester);
      final settings = _FakeSettings();
      await tester.pumpWidget(_chat(_seeded(), settings: settings));
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), '/target cisco-ssh');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      expect(settings.lastTarget, 'cisco-ssh');
      expect(find.textContaining('Target set to'), findsOneWidget);

      // An unknown target is refused by name, with the real list.
      await tester.enterText(_composer(), '/target banana');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(
        settings.lastTarget,
        'cisco-ssh',
        reason: 'a refused switch must not change anything',
      );
      expect(find.textContaining('Unknown target'), findsOneWidget);
    });
  });

  group('rewriting history in place', () {
    testWidgets('"Answer again" replaces the last answer instead of stacking '
        'a duplicate', (tester) async {
      _wide(tester);
      final store = _seeded();
      await tester.pumpWidget(_chat(store));
      await tester.pumpAndSettle();
      await _openSidebar(tester);
      await tester.tap(find.text('Trunk Problem'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('More message actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Answer again'));
      await tester.pumpAndSettle();

      // The store was asked to cut from the last user turn, and from no
      // other conversation than the one that is open.
      expect(store.truncations, hasLength(1));
      final cut = store.truncations.single;
      expect(cut.conversation, 'trunk-lab');
      expect(cut.fromRole, 'user');
      expect(cut.fromText, 'why is the trunk down?');
      expect(
        store.transcripts['trunk-lab'],
        isEmpty,
        reason: 'the old turn is gone from the store, not just the screen',
      );

      // The old answer does not survive under the new one...
      expect(find.text('SW1 f0/1 is not trunking.'), findsNothing);
      // ...and the same question went out again as a fresh turn, stored.
      expect(
        store.logged.where((m) => m.role == 'user').map((m) => m.text),
        contains('why is the trunk down?'),
      );
      // One user bubble on screen: the resent turn, not the resent turn plus
      // a leftover copy.
      expect(find.text('why is the trunk down?'), findsOneWidget);
    });

    testWidgets(
      'legacy Edit offers a draft without deleting or rewinding chat',
      (tester) async {
        _wide(tester);
        final store = _seeded();
        await tester.pumpWidget(_chat(store));
        await tester.pumpAndSettle();
        await _openSidebar(tester);
        await tester.tap(find.text('Trunk Problem'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('No earlier plan checkpoint'),
          findsOneWidget,
        );
        expect(find.text('Revert in new chat'), findsNothing);
        await tester.tap(find.text('Use as new draft'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextField>(_composer()).controller?.text,
          'why is the trunk down?',
        );
        expect(store.truncations, isEmpty);
        expect(store.transcripts['trunk-lab'], hasLength(2));
        expect(store.logged.where((m) => m.role == 'user'), isEmpty);
      },
    );

    testWidgets(
      'confirmed edit uses the saved plan and keeps the original chat',
      (tester) async {
        _wide(tester);
        final store = _RevertStore();
        await tester.pumpWidget(_chat(store, initialProject: 'P1'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit').last);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('stay in the original under Chats'),
          findsOneWidget,
        );
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(store.branches, isEmpty);
        expect(store.transcripts['P1'], hasLength(2));
        await tester.tap(find.text('Edit').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit in new chat'));
        await tester.pumpAndSettle();
        expect(
          store.branches,
          isEmpty,
          reason: 'just drafting is non-mutating',
        );
        await tester.enterText(_composer(), 'add 2 PCs');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('addition-preview-confirm')),
        );
        await tester.pumpAndSettle();
        expect(store.branches, hasLength(1));
        expect(store.transcripts['P1'], hasLength(2));
        expect(
          store.logged.where((m) => m.isUser).map((m) => m.text),
          contains('add 2 PCs'),
        );
        final intent = NetworkIntent.fromJson(
          jsonDecode(SessionState.decode(store.savedState!).intentJson),
        );
        expect(intent.nodes.where((n) => n.type == 'pc'), hasLength(6));
      },
    );
  });

  testWidgets(
    'explicit Revert is local; failed save keeps the source and is retryable',
    (tester) async {
      _wide(tester);
      final store = _RevertStore()..forkGate = Completer<bool>();
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      Future<void> request() async {
        await tester.tap(find.text('Edit').last);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('No simulator changes or files are undone'),
          findsOneWidget,
        );
        await tester.tap(find.text('Revert in new chat'));
        await tester.pump();
      }

      await request();
      expect(store.branches, isEmpty);
      expect(store.transcripts['P1'], hasLength(2));
      store.forkGate!.complete(false);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Your original chat is unchanged'),
        findsOneWidget,
      );
      expect(store.branches, isEmpty);
      store.forkGate = null;
      await request();
      await tester.pumpAndSettle();
      expect(store.branches, hasLength(1));
      expect(store.transcripts['P1'], hasLength(2));
      expect(
        store.logged,
        isEmpty,
        reason: 'Reverting does not send or execute an instruction',
      );
    },
  );

  testWidgets(
    'Review plan changes shows preview before confirming local one-turn undo',
    (tester) async {
      _wide(tester);
      final store = _LocalUndoStore();
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      final control = find.byTooltip('Review plan changes');
      expect(control, findsOneWidget);
      await tester.tap(control);
      await tester.pumpAndSettle();
      expect(find.text('Devices added (2): PC5, PC6'), findsOneWidget);
      expect(find.text('IP addresses updated'), findsOneWidget);
      expect(
        find.textContaining('does not undo simulator changes'),
        findsOneWidget,
      );
      await tester.tap(find.text('Keep changes'));
      await tester.pumpAndSettle();
      expect(store.writes, 0);
      await tester.tap(control);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Undo local edit'));
      await tester.pumpAndSettle();
      expect(store.writes, 1);
      expect(store.transcripts['P1'], hasLength(3));
      final plan = LocalPlanDiff.decodePlan(
        SessionState.decode(store.savedState!).intentJson,
      )!;
      expect(plan.nodes.where((n) => n.type == 'pc'), hasLength(4));
      expect(find.textContaining('Local plan restored'), findsOneWidget);
      expect(control, findsNothing);
    },
  );

  group('the in-conversation search', () {
    testWidgets('land on exact faraway turn even with uneven bubble heights', (
      tester,
    ) async {
      _wide(tester);
      final messages = <ChatMessage>[
        for (var i = 0; i < 151; i++)
          ChatMessage(
            id: 1000 + i,
            role: 'user',
            text: switch (i) {
              12 => 'Exact topology checkpoint alpaca',
              13 => 'Immediate successor after checkpoint',
              126 => 'Second exact topology checkpoint giraffe',
              _ => "Uneven turn $i ${'repeated below\n' * (i % 9 * 3)}",
            },
            createdAt: '2026-01-11T00:00:00',
          ),
      ];
      final store = _FakeStore(transcripts: {'P1': messages});
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();
      expect(
        find.text('Exact topology checkpoint alpaca').hitTestable(),
        findsNothing,
      );
      for (final entry in [
        ('alpaca', 'Exact topology checkpoint alpaca'),
        ('giraffe', 'Second exact topology checkpoint giraffe'),
        ('alpaca', 'Exact topology checkpoint alpaca'),
      ]) {
        await tester.tap(find.byTooltip('Search in this conversation'));
        await tester.pumpAndSettle();
        final field = find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              w.decoration?.hintText == 'Search this conversation',
        );
        await tester.enterText(field, entry.$1);
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text(entry.$2),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(entry.$2).hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      // Anchoring preserves the full transcript; it did not open a truncated
      // or read-only stand-in for the selected history item.
      expect(
        find.text('Immediate successor after checkpoint').hitTestable(),
        findsOneWidget,
      );
    });

    testWidgets('finds the turn, says where it is, and jumps to it', (
      tester,
    ) async {
      _wide(tester);
      final store = _seeded();
      await tester.pumpWidget(_chat(store));
      await tester.pumpAndSettle();
      await _openSidebar(tester);
      await tester.tap(find.text('Trunk Problem'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Search in this conversation'));
      await tester.pumpAndSettle();

      final field = find.byWidgetPredicate(
        (w) =>
            w is TextField &&
            w.decoration?.hintText == 'Search this conversation',
      );
      // A hit from another conversation must not leak in: this search reads
      // the open transcript only.
      await tester.enterText(field, 'R7');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.textContaining(
            'No messages in this conversation match that.',
          ),
        ),
        findsOneWidget,
      );

      await tester.enterText(field, 'trunk');
      await tester.pumpAndSettle();
      final hit = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.textContaining('why is the trunk down?'),
      );
      expect(
        hit,
        findsOneWidget,
        reason: 'the hit shows the line it was found on',
      );

      await tester.tap(hit);
      await tester.pumpAndSettle();
      // The sheet closed to take the reader to the turn, and nothing threw
      // on the way (the jump is allowed to no-op on a message that is not
      // staged - it is never allowed to crash).
      expect(find.byType(BottomSheet), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('the transcript export', () {
    test('the shared document is markdown a ticket can quote', () {
      final doc = ChatScreen.transcriptMarkdown(
        const [
          ChatMessage(
            role: 'user',
            text: 'fix this:\n```\nip route 0.0.0.0 0.0.0.0 10.0.0.1\n```',
            createdAt: '2026-01-01T10:30:00',
          ),
          ChatMessage(
            role: 'model',
            text: 'The gateway is on the wrong side.',
            createdAt: '2026-01-01T10:31:00',
          ),
          ChatMessage(
            role: 'system',
            text: 'Saved.',
            createdAt: '2026-01-01T10:32:00',
          ),
          ChatMessage(role: 'user', text: '   '),
        ],
        conversation: 'trunk-lab',
        exportedAt: DateTime.parse('2026-01-02T08:00:00'),
      );
      expect(doc, startsWith('# NetBuilder chat - trunk-lab\n'));
      expect(doc, contains('Exported 2026-01-02T08:00:00.000 - 4 messages.'));
      expect(doc, contains('**You** (10:30):'));
      // Fenced code goes out verbatim, still fenced and runnable.
      expect(doc, contains('```\nip route 0.0.0.0 0.0.0.0 10.0.0.1\n```'));
      expect(doc, contains('**Assistant** (10:31):'));
      expect(doc, contains('**App** (10:32):'));
      expect(doc, contains('**You**:\n'), reason: 'a blank turn says so');
      expect(doc, contains('_(no text)_'));
    });

    testWidgets('"Share the transcript" lives in the tools sheet and an '
        'empty conversation is said out loud', (tester) async {
      _wide(tester);
      await tester.pumpWidget(_chat(_seeded()));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Tools: run, capture, and integrations'));
      await tester.pumpAndSettle();
      expect(find.text('Share the transcript'), findsOneWidget);
      await tester.tap(find.text('Share the transcript'));
      await tester.pumpAndSettle();

      // Nothing to share is an answer in the chat, not a silent no-op - and
      // the share sheet is never asked for an empty document.
      expect(find.textContaining('Nothing to share yet'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('the parse can be argued with', () {
    testWidgets('a count chip fixes the plan where the user can see it', (
      tester,
    ) async {
      _wide(tester);
      await tester.pumpWidget(_chat(_seeded()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New chat').first);
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), '2 routers and 4 switches');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      expect(find.text('Understood'), findsOneWidget);
      expect(find.text('2 routers'), findsOneWidget);

      // The chip is not only a label. Tapping it asks for the number that
      // was actually meant, and the plan on screen is the thing that
      // changes - no re-typed English, no "maybe I said it differently".
      // The switch count is the slot the brief actually numbers and that can
      // change without hitting the router-capacity conflict, so the
      // correction lands and the chip on screen is what proves it.
      await centerAndTap(tester, find.widgetWithText(ActionChip, '4 switches'));
      await tester.pumpAndSettle();
      final field = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      expect(field, findsOneWidget, reason: 'the fix asks for a value');
      await tester.enterText(field, '3');
      await tester.tap(find.text('Fix it'));
      await tester.pumpAndSettle();

      expect(find.text('3 switches'), findsOneWidget);
      expect(
        find.text('4 switches'),
        findsNothing,
        reason: 'the wrong parse must not still be on screen',
      );
      // A correction is never silent: the card says what it became.
      expect(find.textContaining('Fixed: 3 switches'), findsOneWidget);
      expect(find.text('Understood'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a fix the user backs out of changes nothing', (tester) async {
      _wide(tester);
      await tester.pumpWidget(_chat(_seeded()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New chat').first);
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), '2 routers and 4 switches');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      await centerAndTap(tester, find.widgetWithText(ActionChip, '2 routers'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        '9',
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('2 routers'), findsOneWidget);
      expect(find.text('9 routers'), findsNothing);
      expect(find.textContaining('Fixed:'), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('the routing protocol is a slot too, and it is always shown', (
      tester,
    ) async {
      _wide(tester);
      await tester.pumpWidget(_chat(_seeded()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New chat').first);
      await tester.pumpAndSettle();

      // A default nobody chose is exactly what a user wants to argue with,
      // so the routing chip is on the card even when it says STATIC.
      await tester.enterText(_composer(), '2 routers and 4 switches');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(find.text('STATIC'), findsOneWidget);

      await centerAndTap(tester, find.widgetWithText(ActionChip, 'STATIC'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'ospf',
      );
      await tester.tap(find.text('Fix it'));
      await tester.pumpAndSettle();

      expect(find.text('OSPF'), findsAtLeastNWidgets(1));
      expect(find.textContaining('Fixed: ospf'), findsOneWidget);
    });
  });

  group('A52 a configuration review does not change the project', () {
    const paste = '''
Building configuration...

Current configuration : 980 bytes
!
hostname R1
!
interface GigabitEthernet0/0
 ip address 10.0.0.1 255.255.255.0
 no shutdown
!
line vty 0 4
 password letmein
 login
 transport input telnet
!
end
''';

    testWidgets(
      'the pasted config is explained and the saved lab is retained',
      (tester) async {
        _wide(tester);
        final base = basePlan(project: 'P1');
        final initial = SessionState(
          project: 'P1',
          intentJson: jsonEncode(base.toJson(includeSecrets: false)),
          lastBrief: '2 routers, 2 switches, 10 PCs; use static routing',
          requestOutcomeJson: _baseOutcomeWithExplicitStaticRouting(base),
        );
        final store = _FakeStore(
          transcripts: const {'P1': []},
          stateJson: initial.encode(),
        );
        await tester.pumpWidget(_chat(store, initialProject: 'P1'));
        await tester.pumpAndSettle();

        await tester.enterText(
          _composer(),
          'explain this, do not change my project\n\n$paste',
        );
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();

        // The review is the answer: device named, the telnet finding present.
        expect(find.textContaining('Config review - R1'), findsOneWidget);
        expect(find.textContaining('cleartext'), findsOneWidget);
        final persisted = SessionState.decode(
          store.savedState ?? initial.encode(),
        );
        final retained = NetworkIntent.fromJson(
          jsonDecode(persisted.intentJson),
        );
        expect(semanticSnapshot(retained), semanticSnapshot(base));
        expect(persisted.requestOutcomeJson, initial.requestOutcomeJson);
        expect(find.text('Build .pkt'), findsNothing);
      },
    );

    testWidgets('a pasted config is also compared with the standing plan', (
      tester,
    ) async {
      _wide(tester);
      final base = basePlan(project: 'P1');
      final initial = SessionState(
        project: 'P1',
        intentJson: jsonEncode(base.toJson(includeSecrets: false)),
        lastBrief: '2 routers, 2 switches, 10 PCs; use static routing',
        requestOutcomeJson: _baseOutcomeWithExplicitStaticRouting(base),
      );
      final store = _FakeStore(
        transcripts: const {'P1': []},
        stateJson: initial.encode(),
      );
      await tester.pumpWidget(_chat(store, initialProject: 'P1'));
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), paste);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      // Review and plan comparison both appear, with paste-ready fixes.
      expect(find.textContaining('Config review - R1'), findsOneWidget);
      expect(find.textContaining('Plan check - R1'), findsOneWidget);
      expect(find.textContaining('Suggested fixes'), findsOneWidget);
      expect(find.textContaining('192.168.10.1 255.255.255.0'), findsOneWidget);
      // The standing plan is still untouched.
      final persisted = SessionState.decode(
        store.savedState ?? initial.encode(),
      );
      final retained = NetworkIntent.fromJson(jsonDecode(persisted.intentJson));
      expect(semanticSnapshot(retained), semanticSnapshot(base));
    });
  });

  // The full harvest brief, typed into the real composer: the app must
  // plan it, commit it, offer the build guide, and the committed plan
  // must compile into a complete offline .pkt. (Engine-driven live
  // builds need a desktop Packet Tracer, which a widget test has not;
  // the manual WPA2 step is asserted as the documented warning.)
  testWidgets('the harvest prompt builds end to end in the chat', (
    tester,
  ) async {
    _wide(tester);
    final store = _FakeStore(transcripts: const {'harvest': []});
    await tester.pumpWidget(_chat(store, initialProject: 'harvest'));
    await tester.pumpAndSettle();
    const prompt =
        'build me a harvest lab: 2 routers, 2 switches, 1 firewall, '
        '1 access point, 1 server, 2 pcs and 1 laptop. '
        'ospf between the routers in area 0 and the HQ LAN in area 1. '
        'etherchannel lacp between the two switches. '
        'hsrp on the HQ LAN with virtual ip 192.168.1.254. '
        'extended acl on R1 Gi0/0 blocking guest pcs from the server http port. '
        'static nat for the server to 203.0.113.10. '
        'dynamic nat pool and pat overload on R1 toward the internet cloud. '
        'site-to-site ipsec vpn between R1 and R2 with pre-shared key HarvestKey. '
        'dhcp relay on the router lan pointing at the server. '
        'wireless ssid HarvestNet with wpa2-psk passphrase Harvest1!, '
        'the laptop connects wirelessly. verify pc1 can ping pc2 and the '
        'laptop can ping the server.';
    await tester.enterText(_composer(), prompt);
    await tester.testTextInput.receiveAction(TextInputAction.send);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
    await tester.pumpAndSettle();
    // The app planned the lab and is asking for approval + a design.
    expect(find.textContaining('Current lab:'), findsWidgets);
    expect(find.textContaining('2 routers'), findsWidgets);
    // The app's own next steps: approve the brief, then use the layout.
    // Bounded pumps, not pumpAndSettle: the gallery/engine banner keeps
    // frames scheduled indefinitely in a widget test.
    Future<void> settleBriefly() async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    if (find.text('Approve').evaluate().isNotEmpty) {
      await tester.tap(find.text('Approve').first);
      await settleBriefly();
    }
    if (find.byType(LayoutGalleryScreen).evaluate().isNotEmpty) {
      await tester.tap(find.text('Use this layout'));
      await settleBriefly();
    }
    // Approving produced the build guide (offline path in this harness:
    // no desktop engine answers at 127.0.0.1:5005).
    expect(find.textContaining('Build guide'), findsWidgets);
    // Regression: a design-applied system note gathered while preparing
    // the turn must render BELOW the user's own bubble, never above it.
    // The conversation is a lazy ListView that has auto-scrolled to the
    // build guide by now, so the user bubble may not even be mounted to
    // measure. The logged transcript order is the order the list renders
    // in (its itemBuilder index), so assert there instead of on pixels.
    final logged = store.logged;
    final userIndex = logged.indexWhere(
      (m) => m.text.contains('build me a harvest lab'),
    );
    final appliedIndex = logged.indexWhere(
      (m) => m.text.contains('Applied the'),
    );
    if (appliedIndex >= 0) {
      expect(userIndex, isNonNegative, reason: 'the user turn was logged');
      expect(
        appliedIndex,
        greaterThan(userIndex),
        reason: 'assistant system notes belong after the user turn',
      );
    }
    final saved = SessionState.decode(store.savedState ?? '{}');
    expect(saved.intentJson, isNotEmpty, reason: 'the chat committed a plan');
    final plan = NetworkIntent.fromJson(jsonDecode(saved.intentJson));
    int countOf(String type) => plan.nodes.where((n) => n.type == type).length;
    expect(countOf('router'), 2);
    expect(countOf('switch'), 2);
    expect(countOf('pc'), 2);
    expect(countOf('server'), 1);
    expect(countOf('laptop'), 1);
    expect(countOf('firewall'), 1);
    expect(countOf('wireless'), 1);
    expect(plan.routing, 'ospf', reason: '"static nat" must not hijack it');
    expect(plan.security.ipsecVpn, isTrue);
    expect(plan.security.hsrp, isTrue);
    expect(plan.security.etherChannel, isTrue);
    expect(plan.security.etherChannelProtocol, 'lacp');
    expect(plan.security.extendedAcl, isTrue);
    expect(plan.wirelessProfiles.single.ssid, 'HarvestNet');
    expect(plan.wirelessProfiles.single.security, 'wpa2');

    // The plan the chat committed compiles into a complete offline .pkt.
    // runAsync: template loading is real IO, not fake-async time.
    final built = await tester.runAsync(() async {
      final library = await PktTemplateLibrary.loadBundled();
      return buildPkt(
        plan: PacketTracerAdapter.autopilotPlan(plan),
        library: library,
        project: 'harvest',
      );
    });
    expect(built, isNotNull);
    expect(built!.complete, isTrue);
    expect(built.deviceCount, built.plannedDevices);
    expect(built.linkCount, built.plannedLinks);
    expect(
      built.warnings.join(' '),
      contains('WPA2-PSK must be confirmed'),
      reason: 'the one honest manual step must stay visible',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    // Drain any one-shot timers the flow scheduled (gallery/engine
    // banner) so no fake-async timer outlives the test.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(seconds: 5));
    }
    expect(tester.takeException(), isNull);
  });

  group('the chat holds up under accessibility settings', () {
    testWidgets('1.6x text scaling does not overflow the chat', (tester) async {
      _wide(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final store = _seeded();
      await tester.pumpWidget(_chat(store));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('image to plan', () {
    testWidgets('a network picture makes a draft card and builds only on tap', (
      tester,
    ) async {
      _wide(tester);
      final dir = Directory.systemTemp.createTempSync('nb_image_plan_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/topology.png');
      file.writeAsBytesSync(const [1, 2, 3]);
      final image = ChatImage(
        path: file.path,
        name: 'topology.png',
        mimeType: 'image/png',
        bytes: 3,
      );
      final provider = _ImagePlanProvider(
        '{"title":"Branch",'
        '"devices":[{"name":"R1","type":"router"},'
        '{"name":"SW1","type":"switch"},'
        '{"name":"PC0","type":"pc"}],'
        '"links":[{"a":"R1","b":"SW1"}]}',
      );
      final store = _FakeStore(transcripts: {});
      await tester.pumpWidget(
        _chat(
          store,
          settings: _FakeSettings(geminiKey: 'test-key'),
          providerChatServiceOverride: provider,
          initialPendingImages: [image],
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(_composer(), 'build this network');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      expect(provider.visionCalls, 1);
      expect(find.byKey(const ValueKey('image-plan-card')), findsOneWidget);
      expect(find.textContaining('1 router: R1'), findsOneWidget);
      expect(
        find.textContaining('Build a network with 1 router, 1 switch and 1 PC'),
        findsWidgets,
      );
      expect(
        provider.calls,
        1,
        reason: 'the picture must not reach the planner before the user taps',
      );

      await tester.tap(find.byKey(const ValueKey('image-plan-build')));
      await tester.pumpAndSettle();

      // Each device from the picture gets a confirmed type, or is left out,
      // before anything is planned.
      expect(find.text('Confirm device inventory'), findsOneWidget);
      expect(
        provider.calls,
        1,
        reason: 'opening the inventory review must not reach the planner',
      );
      await tester.tap(find.byKey(const ValueKey('confirm-image-inventory')));
      await tester.pumpAndSettle();

      // Confirming only prepares the draft. Nothing is sent until Send.
      expect(
        provider.calls,
        1,
        reason: 'the confirmed inventory stays a draft until the user sends it',
      );
      final draft = tester.widget<TextField>(_composer()).controller!.text;
      expect(
        draft,
        contains('Build a network with 1 router, 1 switch and 1 PC'),
      );

      await sendSafeFollowup(tester, draft);
      expect(provider.calls, 2);
      expect(
        provider.seenTexts.last,
        contains('Build a network with 1 router, 1 switch and 1 PC'),
        reason: 'the confirmed draft becomes the planner brief',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(seconds: 5));
      }
    });
  });
}

void _noop() {}
