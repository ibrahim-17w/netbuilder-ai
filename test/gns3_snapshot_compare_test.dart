import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:file_picker/file_picker.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/gns3_snapshot_compare_screen.dart';
import 'package:net_builder/services/file_dialogs.dart';
import 'package:net_builder/services/gns3_snapshot_compare.dart';

final plan = NetworkIntent(
  projectName: 'Classroom',
  nodes: const [
    NetNode(name: 'SW1', type: 'switch'),
    NetNode(name: 'PC1', type: 'pc'),
  ],
  links: const [NetLink(a: 'SW1', aIf: 'Fa0/1', b: 'PC1', bIf: 'Fa0')],
);
Map<String, dynamic> node(String id, String name, String type) => {
  'node_id': id,
  'name': name,
  'node_type': type,
};
Map<String, dynamic> endpoint(String id, int port) => {
  'node_id': id,
  'adapter_number': 0,
  'port_number': port,
};
String snapshot({
  int port = 0,
  bool includePc = true,
  bool extra = false,
  String pcType = 'vpcs',
  String pcEndpoint = 'p',
}) => jsonEncode({
  'name': 'Offline project',
  'topology': {
    'nodes': [
      node('s', 'SW1', 'ethernet_switch'),
      if (includePc) node('p', 'PC1', pcType),
      if (extra) node('x', 'R9', 'dynamips'),
    ],
    'links': [
      if (includePc)
        {
          'nodes': [endpoint(pcEndpoint, 0), endpoint('s', port)],
        },
    ],
  },
});

class _Picker implements FileDialogs {
  @override
  Future<PickedFile?> pickFile({
    String? dialogTitle,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
  }) async => PickedFile.memory(
    name: 'lab.gns3',
    bytes: Uint8List.fromList(utf8.encode(snapshot(extra: true))),
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'compares reversed endpoints using the exact adapter and port, not labels',
    () {
      final r = Gns3SnapshotCompare.compare(plan, snapshot());
      expect(r.values.expand((x) => x), isEmpty);
      final moved = Gns3SnapshotCompare.compare(plan, snapshot(port: 1));
      expect(moved['Cables missing from snapshot'], ['PC1 [0:0] ↔ SW1 [0:0]']);
      expect(moved['Cables only in snapshot'], ['PC1 [0:0] ↔ SW1 [0:1]']);
    },
  );
  test(
    'spots missing and extra devices; differently typed endpoints are not guessed',
    () {
      final r = Gns3SnapshotCompare.compare(
        plan,
        snapshot(includePc: false, extra: true),
      );
      expect(r['Devices missing from snapshot'], ['PC1']);
      expect(r['Devices only in snapshot'], ['R9']);
      final wrong = Gns3SnapshotCompare.compare(
        plan,
        snapshot(pcType: 'ethernet_switch'),
      );
      expect(wrong['Device types differ'], hasLength(1));
      expect(wrong['Cables only in snapshot'], isEmpty);
    },
  );
  test(
    'does not label an unknown stacked-port mapping as a cable difference',
    () {
      final unknown = NetworkIntent(
        projectName: plan.projectName,
        nodes: plan.nodes,
        links: const [NetLink(a: 'SW1', aIf: 'Gi1/0/1', b: 'PC1', bIf: 'Fa0')],
      );
      final r = Gns3SnapshotCompare.compare(unknown, snapshot(port: 3));
      expect(r['Needs manual review'], hasLength(1));
      expect(r['Cables only in snapshot'], isEmpty);
    },
  );
  test('rejects malformed, oversized, ambiguous and dangling snapshots', () {
    for (final text in [
      '{',
      '{}',
      snapshot(pcEndpoint: 'unknown'),
      '{"nodes":[{"node_id":"1","name":"SW1"},{"node_id":"2","name":"SW1"}],"links":[]}',
      ' ' * (Gns3SnapshotCompare.maxBytes + 1),
    ]) {
      expect(
        () => Gns3SnapshotCompare.compare(plan, text),
        throwsFormatException,
      );
    }
  });
  testWidgets(
    'opens a local file from the same button shown in Build Details, and compares paste',
    (tester) async {
      final before = FileDialogs.instance;
      FileDialogs.instance = _Picker();
      addTearDown(() => FileDialogs.instance = before);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Gns3SnapshotCompareButton(plan: plan)),
        ),
      );
      await tester.tap(find.text('Compare GNS3 snapshot'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open .gns3 or JSON'));
      await tester.pumpAndSettle();
      expect(find.text('Compared with: lab.gns3'), findsOneWidget);
      expect(find.text('Devices only in snapshot (1)'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('gns3SnapshotPaste')),
        snapshot(),
      );
      await tester.tap(find.text('Compare pasted snapshot'));
      await tester.pumpAndSettle();
      expect(
        find.text('Device names and cable endpoints match this snapshot.'),
        findsOneWidget,
      );
    },
  );
  testWidgets(
    'Arabic compare route is RTL; raw JSON and port results are LTR',
    (tester) async {
      tester.view.physicalSize = const Size(390, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: Gns3SnapshotCompareButton(plan: plan)),
          ),
        ),
      );
      await tester.tap(find.text('مقارنة لقطة GNS3'));
      await tester.pumpAndSettle();
      final label = find.text('مقارنة لقطة GNS3');
      expect(Directionality.of(tester.element(label)), TextDirection.rtl);
      final input = find.byKey(const Key('gns3SnapshotPaste'));
      expect(tester.widget<TextField>(input).textDirection, TextDirection.ltr);
      final compare = find.text('قارن اللقطة الملصقة');
      await tester.enterText(input, '{');
      await tester.ensureVisible(compare);
      await tester.tap(compare);
      await tester.pumpAndSettle();
      expect(find.text('تعذّرت قراءة بيانات JSON في اللقطة.'), findsOneWidget);
      await tester.enterText(input, snapshot(port: 1));
      await tester.ensureVisible(compare);
      await tester.tap(compare);
      await tester.pumpAndSettle();
      expect(find.text('تعذّرت قراءة بيانات JSON في اللقطة.'), findsNothing);
      final wires = find.text('كابلات غير موجودة في اللقطة (1)');
      await tester.ensureVisible(wires);
      expect(wires, findsOneWidget);
      final raw = find.byWidgetPredicate(
        (w) => w is SelectableText && (w.data?.contains('PC1 [0:0]') ?? false),
      );
      expect(raw, findsWidgets);
      expect(
        tester.widget<SelectableText>(raw.first).textDirection,
        TextDirection.ltr,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
