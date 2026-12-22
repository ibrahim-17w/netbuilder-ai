import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/home_screen.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/file_dialogs.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/network_block_service.dart';
import 'package:net_builder/services/project_package.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const fragment = NetworkIntent(
  projectName: 'Preview fixture',
  nodes: [
    NetNode(
      name: 'R1',
      type: 'router',
      model: '2911',
      mgmtIp: '192.0.2.1/24',
      services: ['dns'],
      serviceRules: {'customSecret': 'do-not-copy'},
    ),
    NetNode(name: 'SW1', type: 'switch', model: '2960-24TT'),
    NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
  ],
  links: [
    NetLink(a: 'R1', aIf: 'g0/0', b: 'SW1', bIf: 'f0/1', exactPorts: true),
    NetLink(a: 'SW1', aIf: 'f0/2', b: 'PC1', bIf: 'f0'),
  ],
  addressing: [
    InterfaceAddr(
      node: 'R1',
      iface: 'g0/0',
      ipCidr: '192.0.2.1/24',
      ip6Cidr: '2001:db8::1/64',
    ),
    InterfaceAddr(
      node: 'PC1',
      iface: 'f0',
      ipCidr: '192.0.2.1/32',
      ip6Cidr: '2001:0db8:0:0:0:0:0:1/64',
    ),
  ],
  layout: {
    'R1': Offset(150, 170),
    'SW1': Offset(350, 170),
    'PC1': Offset(820, 280),
  },
);

class _OpenZip implements FileDialogs {
  _OpenZip(this.bytes);
  final Uint8List bytes;
  @override
  Future<PickedFile?> pickFile({
    String? dialogTitle,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
  }) async => PickedFile.memory(name: 'design.zip', bytes: bytes);
  @override
  dynamic noSuchMethod(Invocation request) => super.noSuchMethod(request);
}

/// A standards-shaped fixture built separately from the reader; both
/// stored and raw-deflated entries are tested.
Uint8List zip(
  Uint8List payload, {
  String name = 'design.nbproject',
  bool deflate = true,
}) {
  final data = deflate ? ZLibEncoder(raw: true).convert(payload) : payload;
  final label = utf8.encode(name);
  var crc = 0xffffffff;
  for (final byte in payload) {
    crc ^= byte;
    for (var i = 0; i < 8; i++) {
      crc = (crc >>> 1) ^ ((crc & 1) == 1 ? 0xedb88320 : 0);
    }
  }
  crc ^= 0xffffffff;
  final out = BytesBuilder();
  void short(int v) => out.add([v & 255, (v >> 8) & 255]);
  void long(int v) {
    short(v);
    short(v >> 16);
  }

  void entry() {
    short(20);
    short(0);
    short(deflate ? 8 : 0);
    short(0);
    short(33);
    long(crc);
    long(data.length);
    long(payload.length);
    short(label.length);
    short(0);
  }

  long(0x04034b50);
  entry();
  out.add(label);
  out.add(data);
  final central = out.length;
  long(0x02014b50);
  short(20);
  entry();
  short(0);
  short(0);
  short(0);
  long(0);
  long(0);
  out.add(label);
  final length = out.length - central;
  long(0x06054b50);
  short(0);
  short(0);
  short(1);
  short(1);
  long(length);
  long(central);
  short(0);
  return out.takeBytes();
}

Future<void> tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'ZIP preserves old checks and refuses unsafe names, entry counts and decompression bounds',
    () {
      final payload = ProjectPackage.encode(fragment);
      for (final deflate in [false, true]) {
        final preview = ProjectPackage.inspect(zip(payload, deflate: deflate));
        expect(preview.zipWrapped, isTrue);
        expect(preview.duplicateAddresses, 2);
        expect(preview.plan.links.length, 2);
      }
      expect(
        () => ProjectPackage.inspect(zip(payload, name: '../design.nbproject')),
        throwsFormatException,
      );
      final multiple = zip(payload);
      ByteData.sublistView(
        multiple,
      ).setUint16(multiple.length - 12, 2, Endian.little);
      expect(() => ProjectPackage.inspect(multiple), throwsFormatException);
      final oversize = zip(payload);
      final header = ByteData.sublistView(oversize);
      final offset = header.getUint32(oversize.length - 6, Endian.little);
      header.setUint32(22, ProjectPackage.maxBytes + 1, Endian.little);
      header.setUint32(offset + 24, ProjectPackage.maxBytes + 1, Endian.little);
      expect(() => ProjectPackage.inspect(oversize), throwsFormatException);
      final invalid = Uint8List.fromList(payload)..[0] = 0;
      expect(() => ProjectPackage.inspect(zip(invalid)), throwsFormatException);
      final badCrc = zip(payload, deflate: false);
      badCrc[55] ^= 1;
      expect(() => ProjectPackage.inspect(badCrc), throwsFormatException);
    },
  );

  test(
    'fragment comparison compares actual v6 addresses and keeps the safe family',
    () {
      final base = fragment.copyWith(
        addressing: const [
          InterfaceAddr(
            node: 'PC1',
            iface: 'f0',
            ipCidr: '',
            ip6Cidr: '2001:0db8:0:0:0:0:0:1/64',
          ),
        ],
      );
      const block = NetworkBlock(
        name: 'a fragment',
        nodes: [NetNode(name: 'new', type: 'pc')],
        addressing: [
          InterfaceAddr(
            node: 'new',
            iface: 'f0',
            ipCidr: '198.51.100.10/24',
            ip6Cidr: '2001:db8::1/64',
          ),
        ],
        links: [],
        layout: {},
      );
      final result = NetworkBlockService.addTo(base, block);
      expect(result.addressConflicts, contains('new / f0: 2001:db8::1/64'));
      expect(result.intent.addressing.last.ipCidr, '198.51.100.10/24');
      expect(result.intent.addressing.last.ip6Cidr, isNull);
    },
  );

  testWidgets(
    'actual canvas group preview, cancel, insert and undo preserve external cables',
    (t) async {
      t.view.physicalSize = const Size(1400, 1000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(home: TopologyPreviewScreen(intent: fragment)),
      );
      await t.pumpAndSettle();
      await tap(t, find.text('Edit'));
      await tap(t, find.byTooltip('More network tools'));
      await tap(t, find.text('Select a device group'));
      TopologyCanvas board() =>
          t.widget<TopologyCanvas>(find.byType(TopologyCanvas));
      expect(board().marqueeSelection, isTrue);
      final a = find.bySemanticsLabel(RegExp(r'^router R1\.')).first;
      final b = find.bySemanticsLabel(RegExp(r'^switch SW1\.')).first;
      final start = t.getCenter(a) - const Offset(15, 25);
      final stop = t.getCenter(b) + const Offset(20, 25);
      final drag = await t.startGesture(start);
      await drag.moveTo(stop);
      await t.pump();
      expect(find.byKey(const ValueKey('topology-marquee')), findsOneWidget);
      await drag.up();
      await t.pumpAndSettle();
      await tap(t, find.text('Duplicate'));
      expect(find.text('Preview selected fragment'), findsOneWidget);
      expect(find.text('2 devices and 1 internal cable'), findsOneWidget);
      expect(
        find.text('1 cable to unselected devices will not be copied.'),
        findsOneWidget,
      );
      expect(find.textContaining('management: 192.0.2.1/24'), findsOneWidget);
      expect(board().intent.nodes.length, 3);
      await tap(t, find.text('Cancel'));
      expect(board().intent.nodes.length, 3);
      await tap(t, find.text('Duplicate'));
      await tap(t, find.text('Insert copy'));
      expect(board().intent.nodes.length, 5);
      final newRouter = board().intent.nodes.lastWhere(
        (node) => node.type == 'router',
      );
      expect(newRouter.name, isNot('R1'));
      expect(newRouter.mgmtIp, isNull);
      expect(newRouter.serviceRules, isEmpty);
      expect(
        board().intent.links
            .where(
              (link) => link.a == newRouter.name || link.b == newRouter.name,
            )
            .length,
        1,
      );
      expect(
        board().intent.links.any((link) => link.b == 'PC1' && link.a == 'SW1'),
        isTrue,
      );
      await tap(t, find.byTooltip('Undo').first);
      expect(board().intent.nodes.length, 3);
    },
  );

  testWidgets(
    'Home ZIP preview is inert on cancel and imports only after confirmation',
    (t) async {
      t.view.physicalSize = const Size(1200, 1100);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final db = (await t.runAsync(() async {
        final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
        await MemoryService.createSchema(db);
        return db;
      }))!;
      final memory = MemoryService(injected: db);
      addTearDown(db.close);
      addTearDown(memory.dispose);
      final former = FileDialogs.instance;
      FileDialogs.instance = _OpenZip(
        zip(
          ProjectPackage.encode(
            fragment,
            artifacts: {
              'design.pkt': Uint8List.fromList([9, 8, 7]),
            },
          ),
        ),
      );
      addTearDown(() => FileDialogs.instance = former);
      final opened = <String>[];
      await t.pumpWidget(
        ChangeNotifierProvider.value(
          value: memory,
          child: MaterialApp(
            home: Scaffold(
              body: HomeScreen(onOpen: (row) => opened.add(row.projectName)),
            ),
          ),
        ),
      );
      await t.runAsync(() async {
        for (
          var i = 0;
          i < 60 && find.text('Import project').evaluate().isEmpty;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 35));
          await t.pump();
        }
      });
      await t.pumpAndSettle();
      final import = find.text('Import project').first;
      await tap(t, import);
      expect(find.text('ZIP project preview'), findsOneWidget);
      expect(find.textContaining('2 duplicate addresses'), findsOneWidget);
      expect(
        find.textContaining('bundled .pkt is a separate, unverified file'),
        findsOneWidget,
      );
      expect(await t.runAsync(memory.recentBuilds), isEmpty);
      await tap(t, find.text('Cancel'));
      expect(await t.runAsync(memory.recentBuilds), isEmpty);
      expect(await t.runAsync(memory.allPrefs), isEmpty);
      expect(opened, isEmpty);
      await tap(t, import);
      await t.tap(find.text('Import as new project'));
      await t.pump();
      await t.runAsync(() async {
        for (var i = 0; i < 60 && opened.isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 35));
          await t.pump();
        }
      });
      expect(opened, hasLength(1));
      final row = (await t.runAsync(memory.recentBuilds))!.single;
      expect(row.status, 'planned');
      expect(row.success, isFalse);
    },
  );
}
