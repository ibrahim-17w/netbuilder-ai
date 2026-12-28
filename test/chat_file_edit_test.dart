import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/build_record.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/chat_screen.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/pkt/on_device_pkt_builder.dart';
import 'package:net_builder/services/session_state.dart';
import 'package:net_builder/services/settings_service.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:path_provider_platform_interface/src/method_channel_path_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'request_understanding/fixtures.dart';
import 'support/widget_export_consent.dart';

/// An on-device build writes into the app's documents directory, which no
/// test platform provides: answer the plugin with a scratch path.
class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider([this.path = 'build/test-docs']);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

/// The conversation-level half of "edit it": once a .pkt exists, saying
/// "edit it" must offer a choice instead of quietly building a second file.
///
/// The store is a stand-in (the schema itself is covered against real SQLite
/// in conversation_store_test.dart); what matters here is which turns the
/// screen produces and what it offers.
class _FakeSettings extends SettingsService {
  _FakeSettings(this.exportPath);

  final String exportPath;

  @override
  String get outputDir => exportPath;

  @override
  Future<String?> getApiKey() async => '';
  @override
  Future<String?> getOpenAiKey() async => '';
}

class _FakeStore extends MemoryService {
  final Map<String, List<ChatMessage>> transcripts = {};
  final Map<String, String> state = {};
  final List<ChatMessage> logged = [];
  final List<BuildRecord> builds = [];

  @override
  bool get ready => true;

  @override
  Future<BuildRecord?> latestBuildNamed(String name) async =>
      builds.reversed.where((record) => record.projectName == name).firstOrNull;

  @override
  Future<int> logBuild(BuildRecord record) async {
    builds.add(record);
    return builds.length;
  }

  @override
  Future<List<ChatMessage>> recentChat({
    int limit = 60,
    String conversation = '',
  }) async => transcripts[conversation] ?? const [];

  @override
  Future<List<Map<String, dynamic>>> conversations({
    int limit = 200,
    String query = '',
  }) async => const [];

  @override
  Future<Map<String, dynamic>?> conversationMeta(String id) async => {
    'id': id,
    'title': 'Lab',
    'project': 'lab',
    'summary': '',
    'stateJson': state[id] ?? '{}',
  };

  @override
  Future<List<Map<String, dynamic>>> recentChanges({
    String conversation = '',
    String device = '',
    int limit = 50,
  }) async => const [];

  @override
  Future<int> logChat(
    ChatMessage message, {
    String conversation = 'default',
  }) async {
    logged.add(message);
    transcripts.putIfAbsent(conversation, () => []).add(message);
    return logged.length;
  }

  @override
  Future<void> ensureConversation(
    String id, {
    String project = '',
    String title = '',
  }) async {}

  @override
  Future<void> setSessionState(String id, String stateJson) async {
    state[id] = stateJson;
  }

  @override
  Future<void> setConversationSummary(
    String id,
    String summary, {
    int upToId = 0,
  }) async {}
}

Finder _composer() => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == 'Message',
);

Future<void> _wide(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1500, 950);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// A conversation that already produced a file: the state says so, exactly as
/// it would after the build that wrote it.
_FakeStore _withArtifact({String path = 'C:/out/serial-lab.pkt'}) {
  final store = _FakeStore();
  final name = path.split(RegExp(r'[/\\]')).last;
  final state = SessionState()
      .withArtifact(path, name: name, updatedAt: '2026-09-26T10:00:00')
      .withIntentJson(
        '{"projectName":"serial-lab","routing":"ospf","nodes":[],'
        '"links":[],"notes":[],"vlans":[],"addressing":[],"security":{}}',
      );
  store.state['default'] = state.encode();
  return store;
}

Widget _chat(MemoryService mem, {String exportPath = ''}) => MultiProvider(
  providers: [
    ChangeNotifierProvider<SettingsService>.value(
      value: _FakeSettings(exportPath),
    ),
    ChangeNotifierProvider<MemoryService>.value(value: mem),
  ],
  child: const MaterialApp(home: Scaffold(body: ChatScreen())),
);

/// A turn that ends in an on-device build loads bundled assets through the
/// platform asset channel, which inside a fake-async test only progresses
/// when real time is given back between pumps. Pumps with drains reach the
/// same settled state pumpAndSettle would, while letting that channel run.
Future<void> _send(WidgetTester tester, String text) async {
  await tester.enterText(_composer(), text);
  await tester.testTextInput.receiveAction(TextInputAction.send);
  await _drain(tester);
}

Future<void> _drain(WidgetTester tester, {Finder? until}) async {
  // The on-device compile does real CPU work between pumps (template
  // library, save XML); leave headroom over a loaded machine.
  for (var i = 0; i < 300 && (until?.evaluate().isEmpty ?? true); i++) {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1)),
    );
  }
}

Future<({Directory folder, File original, File? other, _FakeStore store})>
_editFixture(WidgetTester tester, {bool twoFiles = false}) async {
  final folder = Directory.systemTemp.createTempSync('netbuilder-edit-copy-');
  addTearDown(() {
    if (folder.existsSync()) folder.deleteSync(recursive: true);
  });
  PathProviderPlatform.instance = _FakePathProvider(folder.path);
  SharedPreferences.setMockInitialValues({});
  final plan = basePlan(project: 'serial-lab');
  Future<File> writeOriginal(NetworkIntent target, String filename) async {
    final made = await tester.runAsync(
      () => OnDevicePktBuilder.buildFromPlan(
        plan: PacketTracerAdapter.autopilotPlan(target),
        appDir: () async => folder,
        outDir: () async => folder,
        filename: filename,
        project: target.projectName,
      ),
    );
    expect(made, isNotNull);
    expect(made!.file.lengthSync(), greaterThan(0));
    return made.file;
  }

  final original = await writeOriginal(plan, 'serial-lab.pkt');
  final other = twoFiles
      ? await writeOriginal(
          NetworkIntent.parseSimple(
            'two-router-lab',
            '2 routers and 4 switches',
          ),
          'two-router-lab.pkt',
        )
      : null;
  var state = SessionState(project: plan.projectName)
      .withArtifact(
        original.path,
        name: 'serial-lab.pkt',
        updatedAt: '2026-09-26T10:00:00',
      )
      .withIntentJson(jsonEncode(plan.toJson(includeSecrets: false)));
  if (other != null) {
    state = state.withArtifact(
      other.path,
      name: 'two-router-lab.pkt',
      updatedAt: '2026-09-27T10:00:00',
    );
  }
  final store = _FakeStore();
  store.state['default'] = state.encode();
  return (folder: folder, original: original, other: other, store: store);
}

Set<String> _pktPaths(Directory folder) => folder
    .listSync(recursive: true)
    .whereType<File>()
    .where((file) => file.path.toLowerCase().endsWith('.pkt'))
    .map((file) => file.path)
    .toSet();

Set<String> _savedDeviceNames(File file) =>
    (OnDevicePktBuilder.auditReport(file.readAsBytesSync())['devices'] as List)
        .cast<Map<String, dynamic>>()
        .map((device) => device['name'] as String)
        .toSet();

Finder get _copyApproval => find.byKey(const ValueKey('approve-pkt-build'));

Finder get _copyReceipt =>
    find.textContaining('Built a separate copy of the reviewed plan');

String _copyDiagnostics(WidgetTester tester, Directory folder) {
  final visible = tester
      .widgetList<RichText>(find.byType(RichText))
      .map((widget) => widget.text.toPlainText());
  return [
    'Packet Tracer paths: ${_pktPaths(folder)}',
    'Visible chat and controls:',
    ...visible.where((text) => text.trim().isNotEmpty),
  ].join('\n');
}

void main() {
  setUp(() {
    // A reviewed copy on this device uses the bundled
    // template library, which writes into the documents directory.
    PathProviderPlatform.instance = _FakePathProvider();
  });
  tearDown(() => PathProviderPlatform.instance = MethodChannelPathProvider());

  testWidgets('"edit it" reviews and builds a copy of the sole file plan', (
    tester,
  ) async {
    await _wide(tester);
    final fixture = await _editFixture(tester);
    final original = fixture.original;
    final originalBytes = original.readAsBytesSync();
    final before = _pktPaths(fixture.folder);
    await tester.pumpWidget(
      _chat(fixture.store, exportPath: fixture.folder.path),
    );
    await tester.pumpAndSettle();

    await _send(tester, 'edit it');

    expect(find.textContaining('not going to quietly build a'), findsNothing);
    expect(
      find.textContaining('Create a new .pkt from the same plan'),
      findsNothing,
    );
    expect(find.text('Review .pkt build'), findsOneWidget);
    expect(find.text('Build a copy'), findsOneWidget);
    expect(_copyReceipt, findsNothing);
    expect(_pktPaths(fixture.folder), before);
    expect(fixture.store.builds, isEmpty);
    expect(original.readAsBytesSync(), originalBytes);

    await centerAndTap(tester, _copyApproval);
    await _drain(tester, until: _copyReceipt);

    expect(
      _copyReceipt,
      findsOneWidget,
      reason: _copyDiagnostics(tester, fixture.folder),
    );
    expect(
      find.textContaining('serial-lab.pkt was not overwritten'),
      findsOneWidget,
    );
    expect(original.readAsBytesSync(), originalBytes);
    final copies = _pktPaths(fixture.folder).difference(before);
    expect(copies, hasLength(1));
    expect(_savedDeviceNames(File(copies.single)), _savedDeviceNames(original));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a named file is selected even when the conversation has two', (
    tester,
  ) async {
    await _wide(tester);
    final fixture = await _editFixture(tester, twoFiles: true);
    final original = fixture.original;
    final other = fixture.other!;
    final originalBytes = original.readAsBytesSync();
    final otherBytes = other.readAsBytesSync();
    final before = _pktPaths(fixture.folder);
    await tester.pumpWidget(
      _chat(fixture.store, exportPath: fixture.folder.path),
    );
    await tester.pumpAndSettle();

    await _send(tester, 'edit serial-lab.pkt');

    expect(find.textContaining('not going to quietly build a'), findsNothing);
    expect(find.text('Build a copy'), findsOneWidget);
    expect(_copyReceipt, findsNothing);
    expect(_pktPaths(fixture.folder), before);
    expect(fixture.store.builds, isEmpty);
    expect(original.readAsBytesSync(), originalBytes);
    expect(other.readAsBytesSync(), otherBytes);

    await centerAndTap(tester, _copyApproval);
    await _drain(tester, until: _copyReceipt);

    expect(
      _copyReceipt,
      findsOneWidget,
      reason: _copyDiagnostics(tester, fixture.folder),
    );
    expect(
      find.textContaining('serial-lab.pkt was not overwritten'),
      findsOneWidget,
    );
    expect(
      find.textContaining('two-router-lab.pkt was not overwritten'),
      findsNothing,
    );
    expect(fixture.store.logged.where((m) => m.role == 'user'), hasLength(1));
    expect(original.readAsBytesSync(), originalBytes);
    expect(other.readAsBytesSync(), otherBytes);
    final copies = _pktPaths(fixture.folder).difference(before);
    expect(copies, hasLength(1));
    final copiedNames = _savedDeviceNames(File(copies.single));
    expect(copiedNames, _savedDeviceNames(original));
    expect(copiedNames, isNot(_savedDeviceNames(other)));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'an unbound named topology edit does not build an unchanged copy',
    (tester) async {
      await _wide(tester);
      final fixture = await _editFixture(tester, twoFiles: true);
      final original = fixture.original;
      final other = fixture.other!;
      final originalBytes = original.readAsBytesSync();
      final otherBytes = other.readAsBytesSync();
      final before = _pktPaths(fixture.folder);
      await tester.pumpWidget(
        _chat(fixture.store, exportPath: fixture.folder.path),
      );
      await tester.pumpAndSettle();

      await _send(tester, 'edit serial-lab.pkt and make it 3 routers');

      expect(find.textContaining('I did not build a copy'), findsOneWidget);
      expect(
        find.textContaining('Open that file in Review & Repair'),
        findsOneWidget,
      );
      expect(find.text('Review .pkt build'), findsNothing);
      expect(_copyApproval, findsNothing);
      expect(_copyReceipt, findsNothing);
      expect(fixture.store.builds, isEmpty);
      expect(_pktPaths(fixture.folder), before);
      expect(original.readAsBytesSync(), originalBytes);
      expect(other.readAsBytesSync(), otherBytes);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('cancelling the named copy never writes any file', (
    tester,
  ) async {
    await _wide(tester);
    final fixture = await _editFixture(tester);
    final before = _pktPaths(fixture.folder);
    final bytes = fixture.original.readAsBytesSync();
    await tester.pumpWidget(
      _chat(fixture.store, exportPath: fixture.folder.path),
    );
    await tester.pumpAndSettle();

    await _send(tester, 'edit serial-lab.pkt');
    expect(find.text('Build a copy'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Build cancelled before writing'),
      findsOneWidget,
    );
    expect(_copyReceipt, findsNothing);
    expect(_pktPaths(fixture.folder), before);
    expect(fixture.store.builds, isEmpty);
    expect(fixture.original.readAsBytesSync(), bytes);
    expect(tester.takeException(), isNull);
  });

  testWidgets('several files and no name is the one case that asks', (
    tester,
  ) async {
    await _wide(tester);
    final store = _withArtifact();
    final state = SessionState.decode(store.state['default']!).withArtifact(
      'C:/out/two-router-lab.pkt',
      name: 'two-router-lab.pkt',
      updatedAt: '2026-09-27T10:00:00',
    );
    store.state['default'] = state.encode();
    store.transcripts['default'] = [
      ChatMessage(
        role: 'user',
        text: 'compare serial-lab.pkt and two-router-lab.pkt',
      ),
      ChatMessage(
        role: 'model',
        text: '**serial-lab -> two-router-lab**\nDevices added: PC11.',
      ),
    ];
    final artifactPathsBefore = SessionState.decode(
      store.state['default']!,
    ).knownArtifacts.map((artifact) => artifact.path).toList();
    await tester.pumpWidget(_chat(store));
    await tester.pumpAndSettle();

    await _send(tester, 'edit it');

    expect(find.textContaining('which'), findsWidgets);
    final choice = store.logged.lastWhere((message) => message.role == 'model');
    expect(choice.text, contains('serial-lab.pkt'));
    expect(choice.text, contains('two-router-lab.pkt'));
    expect(choice.actions, isEmpty);
    expect(find.text('Create a new file instead'), findsOneWidget);
    expect(find.textContaining('Built a .pkt from your plan'), findsNothing);
    expect(
      SessionState.decode(
        store.state['default']!,
      ).knownArtifacts.map((artifact) => artifact.path).toList(),
      artifactPathsBefore,
    );
  });

  testWidgets('"a new file instead" is not a request to edit', (tester) async {
    await _wide(tester);
    await tester.pumpWidget(_chat(_withArtifact()));
    await tester.pumpAndSettle();

    // A clear "new one" is not a question, so no choice is offered: the plan is
    // planned and the ordinary build card is what appears.
    await _send(tester, 'make a new file with 3 routers');

    expect(find.textContaining('not going to quietly build a'), findsNothing);
    expect(find.textContaining('Edit serial-lab.pkt in place'), findsNothing);
  });

  testWidgets('a file with no saved plan is named, and not overwritten', (
    tester,
  ) async {
    await _wide(tester);
    // An artifact from an older conversation: the file is remembered, the plan
    // it was built from is not. Editing it would mean writing a network nobody
    // can see, so the app says which file it means and stops.
    final store = _FakeStore();
    store.state['default'] = SessionState()
        .withArtifact(
          'C:/out/serial-lab.pkt',
          name: 'serial-lab.pkt',
          updatedAt: '2026-09-26T10:00:00',
        )
        .encode();
    await tester.pumpWidget(_chat(store));
    await tester.pumpAndSettle();

    await _send(tester, 'edit it and make one server an AAA server');

    // The file is named, and the edit words are NOT compiled over it: what
    // this turn parsed is one server, and writing that would replace the lab.
    expect(find.textContaining('will not rewrite a file'), findsOneWidget);
    expect(find.textContaining('serial-lab.pkt'), findsWidgets);
    expect(find.textContaining('Built a .pkt from your plan'), findsNothing);
    expect(find.textContaining('Editing the file in place'), findsNothing);
    // Nothing was parsed into the standing plan either, so the next turn does
    // not build on a fragment nobody asked for.
    expect(find.textContaining('1 server'), findsNothing);
  });

  testWidgets('with no file yet, "edit it" is not a file instruction', (
    tester,
  ) async {
    await _wide(tester);
    final store = _FakeStore();
    await tester.pumpWidget(_chat(store));
    await tester.pumpAndSettle();

    await _send(tester, 'edit it');

    expect(find.textContaining('not going to quietly build a'), findsNothing);
    // The offline assistant still answers, in its own words.
    expect(store.logged.where((m) => m.role == 'user'), hasLength(1));
  });
}
