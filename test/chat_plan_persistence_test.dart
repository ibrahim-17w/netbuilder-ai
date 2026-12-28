import 'support/multi_site_serial_briefs.dart';
import 'package:net_builder/services/dhcp_pool_plan.dart';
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

  /// One store read in real time, taken in bounded slices.
  ///
  /// The screen's own writes run on the fake clock, and a transaction it has
  /// open (the session-state save, for one) only advances while frames are
  /// pumped. A read issued inside `runAsync` while such a transaction holds
  /// the store lock waits for a pump that cannot come - `runAsync` has
  /// frozen the fake clock - so it waits until the 10-minute widget timeout,
  /// and every later `runAsync` in the test is then refused as reentrant.
  /// On a loaded machine that interleaving does happen: the same 60 files
  /// that pass in four minutes on an idle one have lost half an hour to it.
  /// Each attempt gives the read a short slice of real time; when the store
  /// has not answered, a frame is pumped so the open transaction can finish,
  /// and the read is repeated. Reads only - a write that times out may still
  /// land later and must not be repeated.
  Future<T> storeRead<T>(
    WidgetTester tester,
    Future<T> Function() read, {
    int attempts = 600,
  }) async {
    for (var i = 0; i < attempts; i++) {
      T? value;
      Object? error;
      StackTrace? errorStack;
      var answered = false;
      await tester.runAsync(() async {
        try {
          value = await read().timeout(const Duration(milliseconds: 100));
          answered = true;
        } on TimeoutException {
          // The store is still busy: give the fake clock a frame below.
        } catch (e, s) {
          error = e;
          errorStack = s;
        }
      });
      if (answered) return value as T;
      if (error != null) Error.throwWithStackTrace(error!, errorStack!);
      await tester.pump(const Duration(milliseconds: 25));
    }
    throw StateError('The store did not answer a read in $attempts attempts.');
  }

  Future<NetworkIntent?> recordedPlan(
    WidgetTester tester,
    MemoryService memory,
  ) => storeRead(tester, () async {
    final meta = await memory.conversationMeta('default');
    final raw = (meta?['stateJson'] ?? '').toString();
    if (raw.isEmpty) return null;
    final state = jsonDecode(raw) as Map<dynamic, dynamic>;
    final intentJson = (state['intentJson'] ?? '').toString();
    if (intentJson.isEmpty) return null;
    return NetworkIntent.fromJson(
      Map<String, dynamic>.from(jsonDecode(intentJson) as Map),
    );
  });

  Future<RequestOutcome?> recordedOutcome(
    WidgetTester tester,
    MemoryService memory,
  ) => storeRead(tester, () async {
    final meta = await memory.conversationMeta('default');
    final raw = (meta?['stateJson'] ?? '').toString();
    if (raw.isEmpty) return null;
    final state = jsonDecode(raw) as Map<dynamic, dynamic>;
    final outcomeJson = (state['requestOutcomeJson'] ?? '').toString();
    if (outcomeJson.isEmpty) return null;
    return RequestOutcome.fromJson(jsonDecode(outcomeJson));
  });

  Future<SessionState?> recordedState(
    WidgetTester tester,
    MemoryService memory,
  ) => storeRead(tester, () async {
    final meta = await memory.conversationMeta('default');
    final raw = (meta?['stateJson'] ?? '').toString();
    return raw.isNotEmpty ? SessionState.decode(raw) : null;
  });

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
      final title = await storeRead(
        tester,
        () async =>
            (await memory.conversationMeta('default'))?['title']?.toString(),
      );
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

  const beginnerConversations = <(String, List<(String, String, String)>)>[
    (
      'company from scratch',
      [
        ("I'm starting a company, what stuff do I need?", 'router', 'empty'),
        ('12', '12 staff', 'empty'),
        ('We have 12 employees.', '12', 'empty'),
        ('Everyone works in one office.', 'one', 'empty'),
        ('Yes', 'no network or file was created', 'empty'),
        ('Yes, build the starter plan.', '12', 'twelve'),
      ],
    ),
    (
      'café guest privacy',
      [
        (
          "I'm opening a café. What networking gear should I start with?",
          'wi-fi',
          'empty',
        ),
        ('Around 25 guests in one café.', '25', 'empty'),
        (
          'Customers need Wi-Fi but the till should stay private.',
          'guest',
          'empty',
        ),
        ('Show me the starter design.', 'guest', 'empty'),
      ],
    ),
    (
      'small retail, advice only',
      [
        (
          "I'm setting up a small shop. What do I need to get online?",
          'internet',
          'empty',
        ),
        ('We have 4 employees and no Wi-Fi needed.', '4', 'empty'),
        ("Let's keep it as advice for now.", 'advice', 'empty'),
        ('Okay, thanks.', '', 'empty'),
      ],
    ),
    (
      'multi-office needs a split before design',
      [
        (
          "I'm starting a business. What network equipment do I need?",
          'switch',
          'empty',
        ),
        ('12 people split between two offices.', 'office', 'empty'),
        ('15 at each office.', 'office', 'empty'),
        ('Build the starter plan.', 'office', 'empty'),
      ],
    ),
    (
      'advice for a new office cannot replace the old lab',
      [
        (
          'Build 1 router, 1 switch and 3 PCs on LAN 10.28.5.0/29.',
          '',
          'three',
        ),
        (
          "I'm opening an office. What equipment do I need?",
          'router',
          'unchanged',
        ),
        ('8 staff in one room.', '8', 'unchanged'),
        ('Build a starter plan.', 'existing', 'unchanged'),
      ],
    ),
  ];
  for (final scenario in beginnerConversations) {
    testWidgets('beginner conversation: ${scenario.$1}', (tester) async {
      final memory = await freshMemory(tester);
      await tester.pumpWidget(chatApp(memory, providerEnabled: false));
      await settle(tester);
      final errors = <String>[];
      Map<String, dynamic>? previous;
      for (final turn in scenario.$2) {
        await send(tester, turn.$1, memory);
        final plan = await recordedPlan(tester, memory);
        final messages = await storeRead(
          tester,
          () => memory.recentChat(conversation: 'default'),
        );
        final response =
            messages.where((m) => !m.isUser).lastOrNull?.text.toLowerCase() ??
            '';
        if (turn.$2.isNotEmpty && !response.contains(turn.$2)) {
          errors.add('"${turn.$1}" expected "${turn.$2}"; got "$response"');
        }
        final pcs = plan?.nodes.where((n) => n.type == 'pc').length;
        final ok = switch (turn.$3) {
          'empty' => plan == null,
          'three' => pcs == 3,
          'twelve' => pcs == 12,
          _ => jsonEncode(plan?.toJson()) == jsonEncode(previous),
        };
        if (!ok) {
          errors.add(
            '"${turn.$1}" expected plan state ${turn.$3}; got ${plan?.nodes.length} devices, $pcs PCs',
          );
        }
        if (plan != null && turn.$3 == 'three') previous = plan.toJson();
        expect(response, isNot(contains('.pkt saved')));
        final state = await recordedState(tester, memory);
        expect(
          state?.knownArtifacts,
          isEmpty,
          reason: 'No turn requested file export: ${turn.$1}',
        );
      }
      expect(errors, isEmpty, reason: errors.join('\n\n'));
    });
  }

  const hardChats = <(String, List<(String, int?, int?)>)>[
    (
      'corrected headcount retains three floors',
      [
        (
          "We're setting up a company. Which equipment should we buy first?",
          null,
          null,
        ),
        (
          '18 employees in one physical location, spread across 3 floors.',
          null,
          null,
        ),
        ('Actually 14 employees, not 18.', null, null),
        ('Create the starter plan.', 14, 3),
      ],
    ),
    (
      'visitor wireless approval still needs policy',
      [
        ("I'm opening a clinic. What gear would we need?", null, null),
        ('Our 7 staff share one clinic.', null, null),
        ('Visitors need their own Wi-Fi, off the staff network.', null, null),
        ('Build the starter lab.', null, null),
      ],
    ),
    (
      'cancelled additions cannot be exported by a question',
      [
        ('Set up 1 router, 1 switch and 4 PCs on LAN 192.168.67.40/29.', 4, 0),
        ('Add more computers please.', 4, 0),
        ('Cancel addition.', 4, 0),
        ('Could you export the file once I finish checking it?', 4, 0),
      ],
    ),
  ];
  for (final scenario in hardChats) {
    testWidgets('held-out multi-turn planning: ${scenario.$1}', (tester) async {
      final memory = await freshMemory(tester);
      await tester.pumpWidget(chatApp(memory, providerEnabled: false));
      await settle(tester);
      NetworkIntent? old;
      final issues = <String>[];
      for (final turn in scenario.$2) {
        await send(tester, turn.$1, memory);
        final current = await recordedPlan(tester, memory);
        final pc = current?.nodes.where((n) => n.type == 'pc').length;
        final aps = current?.nodes.where((n) => n.type == 'wireless').length;
        if (pc != turn.$2 || aps != turn.$3) {
          issues.add(
            '${turn.$1}: expected PCs/APs ${turn.$2}/${turn.$3}, got $pc/$aps',
          );
        }
        if (scenario.$1.startsWith('cancelled') &&
            old != null &&
            jsonEncode(old.toJson()) != jsonEncode(current?.toJson())) {
          issues.add('${turn.$1}: altered the already-saved lab');
        }
        old = current;
        final stored = await recordedState(tester, memory);
        if (stored?.knownArtifacts.isNotEmpty ?? false) {
          issues.add('${turn.$1}: produced a file without consent');
        }
      }
      expect(issues, isEmpty, reason: issues.join('\n'));
    });
  }

  for (final scenario in [
    (
      'catalog model plus a quantity of them',
      'Build a lab with Catalyst 2960 switches, 3 of them and 6 PCs.',
      'switch',
      3,
    ),
    (
      'wide subnet belongs to the only router link',
      'Build 2 routers on 10.0.0.0/8.',
      'router',
      2,
    ),
  ]) {
    testWidgets('model-count real chat: ${scenario.$1}', (tester) async {
      final memory = await freshMemory(tester);
      await tester.pumpWidget(chatApp(memory, providerEnabled: false));
      await settle(tester);
      await send(tester, scenario.$2, memory);
      final plan = await recordedPlan(tester, memory);
      final messages = await storeRead(
        tester,
        () => memory.recentChat(conversation: 'default'),
      );
      final reply = messages.where((m) => !m.isUser).lastOrNull?.text;
      expect(plan, isNotNull, reason: reply);
      expect(
        plan!.nodes.where((d) => d.type == scenario.$3),
        hasLength(scenario.$4),
        reason: reply,
      );
      if (scenario.$3 == 'switch') {
        expect(plan.nodes.where((d) => d.type == 'pc'), hasLength(6));
      } else {
        expect(plan.addressing.map((a) => a.ipCidr).toSet(), {
          '10.0.0.1/8',
          '10.0.0.2/8',
        });
      }
      final state = await recordedState(tester, memory);
      expect(state?.knownArtifacts, isEmpty);
    });
  }

  testWidgets(
    'study DHCP reservation reaches real chat and persisted build plan',
    (tester) async {
      final memory = await freshMemory(tester);
      await tester.pumpWidget(chatApp(memory, providerEnabled: false));
      await settle(tester);
      await send(
        tester,
        'Build 1 router, 1 switch, 1 PC and 1 server on LAN '
        '192.168.8.0/24. SRV1: DHCP and DNS. Exclude 192.168.8.100 through '
        '192.168.8.200 from DHCP.',
        memory,
      );
      await settle(tester);
      final plan = await recordedPlan(tester, memory);
      expect(plan, isNotNull);
      final cfg = DhcpPoolPlan.configFor(plan!, 'SRV1')!;
      expect(
        cfg['designEvidence'],
        contains('op-edge-dhcp-pool-explicit-static-spacing'),
      );
      final pool = (cfg['pools'] as List).single as Map;
      expect(
        int.parse((pool['endIp'] as String).split('.').last),
        lessThan(100),
      );
    },
  );

  testWidgets(
    'an explicit switch-placement edit cannot recable the saved plan',
    (tester) async {
      final memory = await freshMemory(tester);
      await tester.pumpWidget(chatApp(memory, providerEnabled: false));
      await settle(tester);
      await send(
        tester,
        'Build 2 routers, 2 switches, 4 PCs and 1 server.',
        memory,
      );
      final original = await recordedPlan(tester, memory);
      expect(original, isNotNull);
      await send(tester, 'Add 1 PC to SW2', memory);
      final after = await recordedPlan(tester, memory);
      expect(after, isNotNull);
      expect(after!.nodes, hasLength(original!.nodes.length + 1));
      expect(
        after.links.take(original.links.length).map((link) => link.toJson()),
        original.links.map((link) => link.toJson()),
      );
      expect(
        after.addressing
            .take(original.addressing.length)
            .map((row) => row.toJson()),
        original.addressing.map((row) => row.toJson()),
      );
      expect(after.links.last.a, 'SW2');
      expect(after.links.last.b, 'PC5');
      expect(after.links.last.exactPorts, isTrue);
      final conversation = await storeRead(
        tester,
        () => memory.recentChat(conversation: 'default'),
      );
      final reply = conversation.where((m) => !m.isUser).last.text;
      expect(reply.toLowerCase(), contains('added 1 pc to sw2'));
      expect(
        reply.toLowerCase(),
        contains('existing links and addresses were not changed'),
      );
      expect(reply.toLowerCase(), contains('no file was exported'));
    },
  );

  for (final entry in [
    ('full', multiCampusFull),
    ('short', multiCampusShort),
  ]) {
    testWidgets('serial campus inventory review: ${entry.$1} real chat', (
      tester,
    ) async {
      final memory = await freshMemory(tester);
      await tester.pumpWidget(chatApp(memory, providerEnabled: false));
      await settle(tester);
      await send(tester, entry.$2, memory);
      await settle(tester);
      final messages = await storeRead(
        tester,
        () => memory.recentChat(conversation: 'default'),
      );
      final reply = messages.where((m) => !m.isUser).last.text;
      final plan = await recordedPlan(tester, memory);
      expect(
        reply,
        contains('HQ: 120 PCs, 6 switches, 2 routers, 4 servers'),
        reason: 'Reply: $reply; saved plan: ${plan?.nodes.length} devices',
      );
      expect(
        reply,
        contains('North Campus: 90 PCs, 4 switches, 2 routers, 0 servers'),
      );
      expect(
        reply,
        contains('South Campus: 90 PCs, 4 switches, 2 routers, 1 server'),
      );
      expect(reply, contains('325 devices'));
      expect(reply, contains('serial ring'));
      expect(plan, isNull, reason: 'Must not commit a partial/incorrect plan.');
      expect(reply, isNot(contains('no network plan to rearrange')));
    });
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
    final chat = await storeRead(
      tester,
      () => memory.recentChat(conversation: 'default'),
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

  testWidgets(
    'brief card previews and cancels without mutation, then applies routing',
    (tester) async {
      tester.view.physicalSize = const Size(1500, 950);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final memory = await freshMemory(tester);
      await tester.pumpWidget(chatApp(memory, providerEnabled: false));
      await settle(tester);
      await send(tester, '2 routers and 4 switches', memory);
      final before = await recordedPlan(tester, memory);
      expect(before, isNotNull);
      Future<void> preview() async {
        await tester.tap(
          find.byTooltip('Tools: run, capture, and integrations'),
        );
        await settle(tester);
        final edit = find.text('Edit current design brief');
        await tester.ensureVisible(edit);
        await tester.tap(edit);
        await settle(tester);
        await tester.tap(find.textContaining('routing:').last);
        await settle(tester);
        await tester.enterText(find.byType(TextField).last, 'OSPF');
        await tester.tap(find.text('Preview'));
        await settle(tester);
        expect(find.text('Review brief change'), findsOneWidget);
        expect(find.textContaining('Devices: 6 -> 6'), findsOneWidget);
      }

      await preview();
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect((await recordedPlan(tester, memory))!.revision, before!.revision);
      await preview();
      await tester.tap(find.text('Apply to this lab'));
      await settle(tester);
      final after = await recordedPlan(tester, memory);
      expect(after!.routing, 'ospf');
      expect(after.nodes.map((n) => n.name), before.nodes.map((n) => n.name));
      await tester.tap(find.byTooltip('Tools: run, capture, and integrations'));
      await settle(tester);
      await tester.tap(find.text('Edit current design brief'));
      await settle(tester);
      await tester.tap(find.textContaining('venue:').last);
      await settle(tester);
      await tester.enterText(find.byType(TextField).last, 'Campus');
      await tester.tap(find.text('Preview'));
      await settle(tester);
      expect(
        find.textContaining('The two versions carry the same network.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Apply to this lab'));
      await settle(tester);
      final siteState = await recordedState(tester, memory);
      expect(
        DesignBrief.fromJson(
          jsonDecode(siteState!.briefJson),
        ).fact(DesignBrief.venue)?.value,
        'campus',
      );
      expect((await recordedPlan(tester, memory))!.revision, after.revision);
    },
  );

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
      await storeRead(tester, memory.clarificationAnswers),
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
    final entries = await storeRead(tester, memory.misparseLedger);
    final slots = entries.map((e) => e.slot).toList();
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

      final entries = await storeRead(tester, memory.misparseLedger);
      final routingEntry = entries.firstWhere((e) => e.slot == 'routing');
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

    final entries = await storeRead(tester, memory.misparseLedger);
    final scaleEntry = entries.firstWhere((e) => e.slot == 'count:pc');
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
