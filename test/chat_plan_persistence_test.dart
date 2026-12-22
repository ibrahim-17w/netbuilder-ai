import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/main.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/models/design_brief.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/request_interpretation.dart';
import 'package:net_builder/screens/chat_screen.dart';
import 'package:net_builder/services/ai_provider.dart';
import 'package:net_builder/services/layout_intent.dart';
import 'package:net_builder/services/layout_preference_service.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/provider_chat_service.dart';
import 'package:net_builder/services/session_state.dart';
import 'package:net_builder/services/settings_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _exportCampus0 =
    r'''Build a network for a university with one physical site named Campus.

The Campus contains three departments: Engineering, Administration and Science.

Each department has 100 end devices and its own VLAN and /25 IPv4 subnet. Provide sufficient access switches for all devices.

Use a separate server VLAN containing a central DHCP server. Configure DHCP relay where necessary.

Use OSPF area 0 as the single project-wide routing protocol between routing devices. No independently scoped routing protocols are required.

Ensure inter-VLAN connectivity, valid IP addressing, sufficient switch port capacity and successful DHCP allocation.

Validate the topology and configurations before generating the Cisco Packet Tracer .pkt file.''';

const _exportCampus1 =
    r'''Build a university network with one physical site named Campus.

Use exactly 111 devices:

- 100 PCs: 40 for Engineering, 30 for Administration and 30 for Science.
- 6 Cisco 2960 switches: 2 per department.
- 3 Cisco 2911 routers: 1 per department.
- 2 servers: 1 central DHCP server and 1 DNS and web server.

Network requirements:

- VLAN 10 — Engineering: 192.168.10.0/26.
- VLAN 20 — Administration: 192.168.20.0/26.
- VLAN 30 — Science: 192.168.30.0/26.
- VLAN 40 — Servers: 192.168.40.0/28.
- Connect the servers to the Engineering switching infrastructure using dedicated VLAN 40 access ports.
- Configure VLAN trunks where required.
- Configure router-on-a-stick for Engineering and the server VLAN.
- Connect the three routers in a linear topology using separate /30 transit subnets.
- Use OSPF area 0 as the single project-wide routing protocol.
- Configure centralized DHCP and DHCP relay where necessary.
- Configure DNS and HTTP services.
- Ensure all PCs can communicate across departments and access both servers.
- Organize the visual topology into clearly labeled department groups.

All devices belong to the same physical site, Campus. Departments are logical groups, not separate sites.

Validate IP addressing, switch port capacity, routing, DHCP and connectivity before generating the .pkt file.

Do not reduce the device count or silently change the requirements.''';

class _PersistenceSettings extends SettingsService {
  _PersistenceSettings({required this.enabled});

  final bool enabled;

  @override
  Future<String?> getApiKey() async => enabled ? 'deterministic-test-key' : '';

  @override
  Future<String?> getOpenAiKey() async => '';
}

class _PersistenceProvider extends ProviderChatService {
  _PersistenceProvider({required this.fail})
    : super(
        config: const AiProviderConfig(
          kind: AiProviderKind.gemini,
          model: AiProviderConfig.defaultGeminiModel,
        ),
      );

  final bool fail;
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
    calls++;
    if (fail) throw StateError('synthetic provider failure');
    yield 'The persistence test provider answered.';
  }
}

/// The plan the chat shows must be the plan the conversation keeps.
///
/// The no-key path parses every turn twice: once in the send flow, and once
/// more inside the offline assistant, which is where the user's learned
/// rules are applied. The reply and the build card describe the second
/// parse - and the recorded plan stayed the FIRST one, so a reopened
/// conversation restored a different network than the one on screen: a
/// taught "always use OSPF" answered with an OSPF plan and then, after a
/// restart, rebuilt a static one. These tests drive the real screen over a
/// real store, and read the exact record the reopen path reads.
void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  // The saved drawing is a user preference, so every test here starts from a
  // known store: a style left behind by one test would decide another test's
  // drawing.
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await LayoutPreferenceService.rememberStyle('');
  });

  List<String> drawingStyles(NetworkIntent plan) => <String>[
    for (final note in plan.notes)
      if (LayoutRequest.styleFromNote(note).isNotEmpty)
        LayoutRequest.styleFromNote(note),
  ];

  /// main() is what installs the providers, and a widget test does not call
  /// it - so the providers are installed here, with the store the test owns.
  Widget app(MemoryService memory) => MultiProvider(
    providers: [
      ChangeNotifierProvider<SettingsService>(create: (_) => SettingsService()),
      ChangeNotifierProvider<MemoryService>.value(value: memory),
    ],
    child: const NetBuilderApp(),
  );

  Widget chatApp(
    MemoryService memory, {
    required bool providerEnabled,
    _PersistenceProvider? provider,
  }) => MultiProvider(
    providers: [
      ChangeNotifierProvider<SettingsService>.value(
        value: _PersistenceSettings(enabled: providerEnabled),
      ),
      ChangeNotifierProvider<MemoryService>.value(value: memory),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: ChatScreen(
          initialProject: 'default',
          providerChatServiceOverride: provider,
        ),
      ),
    ),
  );

  /// Bounded pumping, never pumpAndSettle: with a real store behind it the
  /// screen always has one more scheduled frame (status chips, sidebar
  /// refreshes), and a settle that never ends is a timed-out test.
  ///
  /// Real async work (the store writes, the engine probe) only progresses
  /// when time is given back between pumps - and each store write needs its
  /// own window, in order, because every one of them is a round trip to the
  /// ffi isolate. A loaded machine makes each round trip slower, not
  /// optional, so the budget is generous: the property under test is the
  /// plan, never how fast the disk happened to be.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 32; i++) {
      await tester.pump(const Duration(milliseconds: 250));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
  }

  /// Every direct store call in a widget test runs inside the test's fake
  /// async zone, where the ffi isolate's messages never arrive on their own
  /// - each one is given real time explicitly.
  Future<MemoryService> freshMemory(WidgetTester tester) async {
    MemoryService? memory;
    await tester.runAsync(() async {
      // A temp file, not ":memory:": sqflite returns the same cached
      // database for a repeated in-memory path, so a second test would try
      // to create the schema on a database that already has it.
      final dir = await Directory.systemTemp.createTemp('nb-plan-persist');
      addTearDown(() async {
        try {
          await dir.delete(recursive: true);
        } catch (_) {
          // A leftover temp directory is not worth failing a test over.
        }
      });
      final db = await databaseFactoryFfi.openDatabase('${dir.path}/chat.db');
      await MemoryService.createSchema(db);
      memory = MemoryService(injected: db);
    });
    return memory!;
  }

  Future<NetworkIntent?> recordedPlan(
    WidgetTester tester,
    MemoryService memory,
  ) async {
    NetworkIntent? out;
    await tester.runAsync(() async {
      final meta = await memory.conversationMeta('default');
      final raw = (meta?['stateJson'] ?? '').toString();
      if (raw.isEmpty) return;
      final state = jsonDecode(raw) as Map<dynamic, dynamic>;
      final intentJson = (state['intentJson'] ?? '').toString();
      if (intentJson.isEmpty) return;
      out = NetworkIntent.fromJson(
        Map<String, dynamic>.from(jsonDecode(intentJson) as Map),
      );
    });
    return out;
  }

  Future<RequestOutcome?> recordedOutcome(
    WidgetTester tester,
    MemoryService memory,
  ) async {
    RequestOutcome? out;
    await tester.runAsync(() async {
      final meta = await memory.conversationMeta('default');
      final raw = (meta?['stateJson'] ?? '').toString();
      if (raw.isEmpty) return;
      final state = jsonDecode(raw) as Map<dynamic, dynamic>;
      final outcomeJson = (state['requestOutcomeJson'] ?? '').toString();
      if (outcomeJson.isEmpty) return;
      out = RequestOutcome.fromJson(jsonDecode(outcomeJson));
    });
    return out;
  }

  Future<SessionState?> recordedState(
    WidgetTester tester,
    MemoryService memory,
  ) async {
    SessionState? out;
    await tester.runAsync(() async {
      final meta = await memory.conversationMeta('default');
      final raw = (meta?['stateJson'] ?? '').toString();
      if (raw.isNotEmpty) out = SessionState.decode(raw);
    });
    return out;
  }

  /// The stream's `onDone` saves the transcript, the profile and then renames
  /// the conversation, and none of that is awaited by the send gesture. A
  /// test that ends while `renameConversation` is still queued leaves
  /// sqflite's 10-second lock-watchdog timer pending, and the binding fails
  /// the test for it. The rename is the last write of the turn and the only
  /// one with an observable result here, so waiting for the title means the
  /// turn's persistence has finished rather than racing the test teardown.
  Future<void> waitForAutoTitle(
    WidgetTester tester,
    MemoryService memory,
  ) async {
    for (var i = 0; i < 400; i++) {
      String? title;
      await tester.runAsync(() async {
        title = (await memory.conversationMeta(
          'default',
        ))?['title']?.toString();
      });
      if ((title ?? '').trim().isNotEmpty) {
        // One more real turn for the refresh that follows the rename.
        await tester.pump(const Duration(milliseconds: 20));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        return;
      }
      await tester.pump(const Duration(milliseconds: 25));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
    }
  }

  Future<void> send(
    WidgetTester tester,
    String text,
    MemoryService memory,
  ) async {
    final composer = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.labelText == 'Message',
    );
    await tester.enterText(composer, text);
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await settle(tester);
    await waitForAutoTitle(tester, memory);
  }

  testWidgets('exact export campus briefs never replace the existing draft', (
    tester,
  ) async {
    final memory = await freshMemory(tester);
    await tester.pumpWidget(chatApp(memory, providerEnabled: false));
    await settle(tester);
    await send(
      tester,
      'Build a network with 1 router, 1 switch and 2 PCs',
      memory,
    );
    await settle(tester);
    final baseline = await recordedPlan(tester, memory);
    expect(baseline, isNotNull);
    await send(tester, _exportCampus1, memory);
    await settle(tester);
    expect((await recordedPlan(tester, memory))?.revision, baseline!.revision);
    await send(tester, 'fix the plan', memory);
    await settle(tester);
    expect((await recordedPlan(tester, memory))?.revision, baseline.revision);
    await send(tester, _exportCampus0, memory);
    await settle(tester);
    expect((await recordedPlan(tester, memory))?.revision, baseline.revision);
    List<ChatMessage> chat = [];
    await tester.runAsync(
      () async => chat = await memory.recentChat(conversation: 'default'),
    );
    final result = chat.where((m) => !m.isUser).map((m) => m.text).join('\n');
    expect(result, contains('192.168.10.0/26'));
    expect(result, contains('192.168.40.0/28'));
    expect(result, contains('department-to-device and access-port allocation'));
    expect(result, isNot(contains('device count cannot be negative')));
    expect(result, isNot(contains('Fixed 21 issues')));
  });

  testWidgets('the offline answer shows and records the same plan', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1500, 950);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final memory = await freshMemory(tester);
    // A rule the user taught the app. The offline planner applies it to the
    // plan it answers with, so the recorded plan must carry it too.
    await tester.runAsync(() => memory.addRule('always use ospf'));
    await tester.pumpWidget(app(memory));
    await settle(tester);

    await send(tester, '2 routers and 4 switches', memory);

    // The reply names the routing it planned: the taught rule applied to
    // the plan the user is looking at.
    // The answer states routing in the link sentence now ("running OSPF"),
    // not as a 'routing: ospf' label.
    expect(
      find.textContaining(RegExp('ospf', caseSensitive: false)),
      findsWidgets,
    );

    // The record the reopen path restores from (conversationMeta ->
    // stateJson -> intentJson -> NetworkIntent) is the SAME plan.
    final recorded = await recordedPlan(tester, memory);
    expect(
      recorded,
      isNotNull,
      reason: 'a planned turn must leave a plan behind',
    );
    expect(
      recorded!.routing,
      'ospf',
      reason:
          'the plan the reply showed must be the plan that is kept - '
          'the first parse of the turn ran without the taught rule',
    );
    expect(recorded.nodes.where((n) => n.type == 'router').length, 2);
    expect(recorded.nodes.where((n) => n.type == 'switch').length, 4);
    final outcome = await recordedOutcome(tester, memory);
    expect(outcome, isNotNull);
    expect(outcome!.disposition, RequestDisposition.commit);
    expect(outcome.candidatePlan?.revision, recorded.revision);

    // Restart the actual chat widget over the same database. The inspector
    // reads ChatScreen's reopened SessionState, so this verifies the UI loaded
    // the persisted plan instead of merely finding it through a store query.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(app(memory));
    await settle(tester);
    await tester.tap(find.byTooltip('Show the network inspector'));
    await settle(tester);
    expect(find.text('Network inspector'), findsOneWidget);
    expect(find.text('DEVICES (6)'), findsOneWidget);
    expect(find.text('R1'), findsOneWidget);
    expect(find.text('SW4'), findsOneWidget);
    expect(find.text('ospf'), findsWidgets);
  });

  testWidgets('without a taught rule the record still matches the reply', (
    tester,
  ) async {
    final memory = await freshMemory(tester);
    await tester.pumpWidget(app(memory));
    await settle(tester);

    await send(tester, '2 routers and 4 switches', memory);

    final recorded = await recordedPlan(tester, memory);
    expect(recorded, isNotNull);
    // The control case: nothing learned, so the offline plan IS the first
    // parse and the record must not have drifted from it either way.
    expect(recorded!.routing, 'static');
    expect(recorded.nodes.where((n) => n.type == 'router').length, 2);
    expect(recorded.nodes.where((n) => n.type == 'switch').length, 4);
    final outcome = await recordedOutcome(tester, memory);
    expect(outcome, isNotNull);
    expect(outcome!.candidatePlan?.revision, recorded.revision);
  });

  testWidgets('A38 reopened pending state retains the OSPF answer only', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1500, 950);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final memory = await freshMemory(tester);
    await tester.pumpWidget(chatApp(memory, providerEnabled: false));
    await settle(tester);

    await send(tester, '2 routers and 4 switches', memory);
    final beforeAnswer = await recordedState(tester, memory);
    expect(beforeAnswer, isNotNull);
    expect(beforeAnswer!.pendingQuestionIds, contains('routing'));
    expect(beforeAnswer.pendingQuestionIds, contains('scale'));
    final originalPlan = await recordedPlan(tester, memory);
    expect(originalPlan, isNotNull);
    await send(tester, 'OSPF', memory);
    final afterAnswer = await recordedState(tester, memory);
    expect(afterAnswer, isNotNull);
    expect(afterAnswer!.pendingQuestionIds, contains('scale'));
    expect(afterAnswer.pendingQuestionIds, isNot(contains('routing')));
    final answeredPlan = await recordedPlan(tester, memory);
    final answeredOutcome = await recordedOutcome(tester, memory);
    expect(answeredPlan, isNotNull);
    expect(answeredPlan!.routing, 'ospf');
    expect(answeredOutcome, isNotNull);
    final answeredBrief = DesignBrief.fromJson(
      jsonDecode(afterAnswer.briefJson),
    );
    expect(answeredBrief.value(DesignBrief.routing), 'ospf');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(chatApp(memory, providerEnabled: false));
    await settle(tester);

    final reopenedState = await recordedState(tester, memory);
    final reopenedPlan = await recordedPlan(tester, memory);
    final reopenedOutcome = await recordedOutcome(tester, memory);
    expect(reopenedState, isNotNull);
    expect(reopenedState!.intentJson, afterAnswer.intentJson);
    expect(reopenedState.briefJson, afterAnswer.briefJson);
    expect(reopenedState.requestOutcomeJson, afterAnswer.requestOutcomeJson);
    expect(reopenedState.pendingQuestionIds, afterAnswer.pendingQuestionIds);
    expect(
      reopenedState.pendingQuestionContexts
          .map((context) => context.toJson())
          .toList(),
      afterAnswer.pendingQuestionContexts
          .map((context) => context.toJson())
          .toList(),
    );
    expect(reopenedPlan!.toPlannerJson(), answeredPlan.toPlannerJson());
    expect(reopenedPlan.routing, 'ospf');
    final reopenedBrief = DesignBrief.fromJson(
      jsonDecode(reopenedState.briefJson),
    );
    expect(reopenedBrief.toJson(), answeredBrief.toJson());
    expect(
      reopenedOutcome!.interpretation.toJson(),
      answeredOutcome!.interpretation.toJson(),
    );
    expect(
      await tester.runAsync(memory.clarificationAnswers),
      isEmpty,
      reason: 'one local answer must not become a global preference',
    );
  });

  testWidgets('clarification answers write misparse ledger entries', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1500, 950);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final memory = await freshMemory(tester);
    await tester.pumpWidget(chatApp(memory, providerEnabled: false));
    await settle(tester);

    await send(tester, '2 routers and 4 switches', memory);
    await send(tester, '25', memory);
    await send(tester, 'OSPF', memory);

    // The ledger API the Memory screen and the findings export read: the
    // scale answer and the routing answer each corrected the standing
    // parse, so each left a row - previously only tap-to-fix chips did.
    final entries = await tester.runAsync(memory.misparseLedger);
    expect(entries, isNotNull);
    final slots = entries!.map((e) => e.slot).toList();
    expect(slots, containsAll(<String>['count:pc', 'routing']));

    final scaleEntry = entries.firstWhere((e) => e.slot == 'count:pc');
    expect(scaleEntry.original, contains('2 routers and 4 switches'));
    expect(scaleEntry.corrected, contains('25 PCs'));
    expect(scaleEntry.understood, isNot(scaleEntry.corrected));

    final routingEntry = entries.firstWhere((e) => e.slot == 'routing');
    expect(routingEntry.original, contains('2 routers and 4 switches'));
    expect(routingEntry.corrected, contains('routing ospf'));
    expect(routingEntry.corrected, contains('25 PCs'));
  });

  testWidgets(
    'an arabic brief with explicit counts is not re-asked for devices',
    (tester) async {
      tester.view.physicalSize = const Size(1500, 950);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final memory = await freshMemory(tester);
      await tester.pumpWidget(chatApp(memory, providerEnabled: false));
      await settle(tester);

      await send(
        tester,
        'ابن لي شبكة مكونة من 3 راوترات و2 سويتش و 20 حاسوب',
        memory,
      );
      final afterBrief = await recordedState(tester, memory);
      expect(afterBrief, isNotNull);
      // The PCs were parsed and recorded, so scale is answered; only the
      // never-stated routing question is legitimately open.
      expect(afterBrief!.pendingQuestionIds, isNot(contains('scale')));
      expect(afterBrief.pendingQuestionIds, contains('routing'));

      await send(tester, 'OSPF', memory);
      final afterAnswer = await recordedState(tester, memory);
      expect(afterAnswer, isNotNull);
      // Answering routing must not resurrect the device-count question.
      expect(afterAnswer!.pendingQuestionIds, isEmpty);
      final plan = await recordedPlan(tester, memory);
      expect(plan, isNotNull);
      expect(plan!.routing, 'ospf');
      expect(plan.nodes.where((n) => n.type == 'pc'), hasLength(20));
      expect(plan.nodes.where((n) => n.type == 'router'), hasLength(3));
      expect(plan.nodes.where((n) => n.type == 'switch'), hasLength(2));

      final entries = await tester.runAsync(memory.misparseLedger);
      final routingEntry = entries!.firstWhere((e) => e.slot == 'routing');
      expect(routingEntry.corrected, contains('routing ospf'));
      expect(routingEntry.corrected, contains('20 PCs'));
      expect(routingEntry.corrected, isNot(routingEntry.understood));
    },
  );

  testWidgets('a bare total correction resizes PCs to the whole-plan total', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1500, 950);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final memory = await freshMemory(tester);
    await tester.pumpWidget(chatApp(memory, providerEnabled: false));
    await settle(tester);

    await send(tester, '3 routers, 2 switches, 20 PCs', memory);
    await send(tester, 'OSPF', memory);
    final afterRouting = await recordedState(tester, memory);
    expect(afterRouting!.pendingQuestionIds, isEmpty);

    // No question is open now, but this is still a corrective answer to
    // the standing lab: 40 devices TOTAL, not 40 PCs on top of the
    // infrastructure.
    await send(tester, 'make them 40 devices', memory);
    expect(find.textContaining('40 devices total (35 PCs)'), findsWidgets);

    final plan = await recordedPlan(tester, memory);
    expect(plan, isNotNull);
    expect(plan!.nodes, hasLength(40));
    expect(plan.nodes.where((n) => n.type == 'pc'), hasLength(35));
    expect(plan.nodes.where((n) => n.type == 'router'), hasLength(3));
    expect(plan.nodes.where((n) => n.type == 'switch'), hasLength(2));
    expect(plan.routing, 'ospf');

    final entries = await tester.runAsync(memory.misparseLedger);
    final scaleEntry = entries!.firstWhere((e) => e.slot == 'count:pc');
    expect(scaleEntry.original, contains('3 routers 2 switches 20 PCs'));
    expect(scaleEntry.understood, contains('20 PCs'));
    expect(scaleEntry.corrected, contains('35 PCs'));
    expect(scaleEntry.corrected, isNot(scaleEntry.understood));
  });

  testWidgets('the saved drawing style reaches a new chat', (tester) async {
    tester.view.physicalSize = const Size(1500, 950);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final memory = await freshMemory(tester);
    await tester.runAsync(
      () => LayoutPreferenceService.rememberStyle('campus'),
    );
    await tester.pumpWidget(app(memory));
    await settle(tester);

    // The real send gesture, the real parser, the real store.
    await send(tester, '2 routers and 4 switches', memory);

    final recorded = await recordedPlan(tester, memory);
    expect(recorded, isNotNull, reason: 'a planned turn leaves a plan behind');
    expect(
      drawingStyles(recorded!),
      <String>['campus'],
      reason: 'the saved style must be on the plan the chat committed',
    );
    final outcome = await recordedOutcome(tester, memory);
    expect(
      outcome?.candidatePlan?.revision,
      recorded.revision,
      reason: 'the committed plan and the outcome describe the same drawing',
    );
  });

  testWidgets('a follow-up edit keeps exactly one drawing note', (
    tester,
  ) async {
    final memory = await freshMemory(tester);
    await tester.runAsync(
      () => LayoutPreferenceService.rememberStyle('campus'),
    );
    await tester.pumpWidget(app(memory));
    await settle(tester);

    await send(tester, '2 routers and 4 switches', memory);
    await send(tester, 'change routing to ospf', memory);

    final recorded = await recordedPlan(tester, memory);
    expect(recorded, isNotNull);
    expect(recorded!.routing, 'ospf', reason: 'the edit committed');
    expect(
      drawingStyles(recorded),
      <String>['campus'],
      reason: 'the default is stamped once, not once per turn',
    );
  });

  testWidgets('a second, separate chat also gets the saved style', (
    tester,
  ) async {
    await tester.runAsync(
      () => LayoutPreferenceService.rememberStyle('campus'),
    );

    final first = await freshMemory(tester);
    await tester.pumpWidget(app(first));
    await settle(tester);
    await send(tester, '2 routers and 4 switches', first);
    expect(drawingStyles((await recordedPlan(tester, first))!), <String>[
      'campus',
    ]);

    // A new conversation with its own store: the "next time" case.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    final second = await freshMemory(tester);
    await tester.pumpWidget(app(second));
    await settle(tester);
    await send(tester, '3 switches and 6 pcs', second);

    final recorded = await recordedPlan(tester, second);
    expect(recorded, isNotNull);
    expect(drawingStyles(recorded!), <String>['campus']);
  });

  testWidgets('a cleared style is not applied to a new chat', (tester) async {
    await tester.runAsync(() => LayoutPreferenceService.rememberStyle(''));
    final memory = await freshMemory(tester);
    await tester.pumpWidget(app(memory));
    await settle(tester);

    await send(tester, '2 routers and 4 switches', memory);

    final recorded = await recordedPlan(tester, memory);
    expect(recorded, isNotNull);
    expect(
      drawingStyles(recorded!),
      isEmpty,
      reason: 'the control: with no saved style the plan states no drawing',
    );
  });

  testWidgets(
    'T08 offline, provider, and fallback snapshots persist and reopen identically',
    (tester) async {
      tester.view.physicalSize = const Size(1500, 950);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final snapshots = <String>[];
      for (final mode in ['offline', 'provider', 'fallback']) {
        final memory = await freshMemory(tester);
        final provider = mode == 'offline'
            ? null
            : _PersistenceProvider(fail: mode == 'fallback');
        await tester.pumpWidget(
          chatApp(
            memory,
            providerEnabled: mode != 'offline',
            provider: provider,
          ),
        );
        await settle(tester);
        await send(tester, '2 routers and 4 switches', memory);

        if (mode == 'offline') {
          expect(provider, isNull);
        } else {
          expect(provider!.calls, 1, reason: '$mode mode calls once');
        }
        final committed = await recordedPlan(tester, memory);
        final outcome = await recordedOutcome(tester, memory);
        expect(committed, isNotNull, reason: '$mode commits a plan');
        expect(outcome, isNotNull, reason: '$mode stores its request outcome');
        expect(outcome!.candidatePlan?.revision, committed!.revision);
        expect(outcome.disposition, RequestDisposition.commit);
        expect(
          committed.nodes.where((node) => node.type == 'router'),
          hasLength(2),
        );
        expect(
          committed.nodes.where((node) => node.type == 'switch'),
          hasLength(4),
        );
        snapshots.add(jsonEncode(committed.toPlannerJson()));

        // Mount a new ChatScreen over the same SQLite database and verify the
        // state consumed by the reopen path, not just the record queried above.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        await tester.pumpWidget(
          chatApp(
            memory,
            providerEnabled: mode != 'offline',
            provider: provider,
          ),
        );
        await settle(tester);
        await tester.tap(find.byTooltip('Show the network inspector'));
        await settle(tester);
        expect(find.text('Network inspector'), findsOneWidget);
        expect(find.text('DEVICES (6)'), findsOneWidget);
        expect(find.text('R1'), findsOneWidget);
        expect(find.text('SW4'), findsOneWidget);
        expect(find.text('static'), findsWidgets);

        final reopened = await recordedPlan(tester, memory);
        final reopenedOutcome = await recordedOutcome(tester, memory);
        expect(reopened, isNotNull);
        expect(reopened!.toPlannerJson(), committed.toPlannerJson());
        expect(reopenedOutcome?.candidatePlan?.revision, reopened.revision);
        expect(reopenedOutcome?.disposition, RequestDisposition.commit);
        await tester.pumpWidget(const SizedBox.shrink());
      }

      expect(snapshots.toSet(), hasLength(1));
    },
  );

  testWidgets('a misspelled Arabic greeting does not create a plan', (
    tester,
  ) async {
    final memory = await freshMemory(tester);
    await tester.pumpWidget(chatApp(memory, providerEnabled: false));
    await settle(tester);

    await send(tester, 'مرجبا', memory);

    final recorded = await recordedPlan(tester, memory);
    expect(recorded, isNull);
    expect(find.textContaining('1 router'), findsNothing);
  });

  testWidgets('short noise never creates a plan', (tester) async {
    final memory = await freshMemory(tester);
    await tester.pumpWidget(chatApp(memory, providerEnabled: false));
    await settle(tester);

    for (final message in [
      'مرجبا',
      'مرحبااا',
      'asdf qwer',
      'خربطة',
      'مرحبا يا شباب',
      'helo',
      'and',
    ]) {
      await send(tester, message, memory);
      final recorded = await recordedPlan(tester, memory);
      expect(recorded, isNull, reason: message);
      // The answer is in the language of the message. Check it while it is
      // the newest bubble: older ones can be unbuilt in the lazy list.
      if (message == 'خربطة') {
        expect(find.textContaining('لم أفهم'), findsOneWidget);
      }
    }
    expect(find.textContaining('did not understand'), findsWidgets);
  });
}
