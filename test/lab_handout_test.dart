import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/file_dialogs.dart';
import 'package:net_builder/services/lab_handout.dart';
import 'package:shared_preferences/shared_preferences.dart';

const plan = NetworkIntent(
  projectName: 'private-title',
  nodes: [
    NetNode(
      name: 'private-node',
      type: 'pc',
      serviceRules: {'password': 'private-password'},
    ),
    NetNode(name: 'PC-b', type: 'pc'),
  ],
  links: [NetLink(a: 'private-node', aIf: 'f0', b: 'PC-b', bIf: 'f0')],
  addressing: [
    InterfaceAddr(node: 'private-node', iface: 'f0', ipCidr: '192.168.0.2/24'),
    InterfaceAddr(node: 'PC-b', iface: 'f0', ipCidr: '192.168.0.3/24'),
  ],
  notes: ['private-note'],
  wirelessProfiles: [
    WirelessProfileConfig(
      device: 'private-node',
      ssid: 'private-network',
      psk: 'private-key',
    ),
  ],
);

class _SaveCapture implements FileDialogs {
  final files = <String, String>{};
  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    String? dialogTitle,
    String? mimeType,
  }) async {
    files[fileName] = utf8.decode(bytes);
    return Uri.file('/fake/$fileName');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('handout is separate from expected results and never reads secrets', () {
    final docs = LabHandout.fromPlan(plan);
    expect(docs.student, contains('PC1 --- PC2'));
    expect(docs.student, contains('PC1 f0: 192.168.0.2/24'));
    expect(docs.student, isNot(contains('expected reachable')));
    expect(docs.answerKey, contains('expected reachable'));
    expect(docs.answerKey, isNot(contains('Topology diagram')));
    expect(docs.student + docs.answerKey, isNot(contains('private-')));
    final disconnected = LabHandout.fromPlan(plan.copyWith(links: const []));
    expect(disconnected.answerKey, contains('expected blocked (Link)'));
  });

  testWidgets('actual topology menu copies only the selected document', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final save = _SaveCapture();
    final oldDialogs = FileDialogs.instance;
    FileDialogs.instance = save;
    addTearDown(() => FileDialogs.instance = oldDialogs);
    final copied = <String>[];
    final channel = tester.binding.defaultBinaryMessenger;
    channel.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(
      () => channel.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      const MaterialApp(home: TopologyPreviewScreen(intent: plan)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More actions'));
    await tester.pumpAndSettle();
    // The menu lists more tools than a 1000 px window shows. A person scrolls
    // it to reach the handout entry, so this test does too.
    await tester.ensureVisible(find.text('Lab handout and answer key'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lab handout and answer key'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save student handout'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy student handout'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Instructor answer key'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save answer key'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy answer key'));
    await tester.pumpAndSettle();
    expect(save.files, {
      'lab-student-handout.md': LabHandout.fromPlan(plan).student,
      'lab-answer-key.md': LabHandout.fromPlan(plan).answerKey,
    });
    expect(copied, [
      LabHandout.fromPlan(plan).student,
      LabHandout.fromPlan(plan).answerKey,
    ]);
  });
}
