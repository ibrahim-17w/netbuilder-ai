import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/labs/graded_lab_catalog.dart';
import 'package:net_builder/services/labs/lab_file_tools.dart';
import 'package:net_builder/services/pkt/on_device_pkt_fixer.dart';
import 'package:net_builder/services/pkt/pkt_capture_analysis.dart';
import 'package:net_builder/services/pkt/pkt_edit_request_parser.dart';
import 'package:net_builder/services/pkt/saved_gateway_edit.dart';
import 'package:net_builder/services/pkt_analysis_chat.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Map<String, dynamic> saved({
    bool dhcp = false,
    String gateway = '192.168.50.254',
    bool extraPort = false,
    bool duplicateName = false,
    String path = 'before.pkt',
  }) => {
    'path': path,
    'name': 'before.pkt',
    'devices': [
      {'name': 'PC1', 'type': 'PC'},
      if (duplicateName) {'name': 'pc1', 'type': 'PC'},
    ],
    'interfaces': [
      {
        'device': 'PC1',
        'name': 'FastEthernet0',
        'ip': '192.168.50.10',
        'mask': '255.255.255.0',
        'gateway': gateway,
        'dhcp': dhcp,
      },
      if (extraPort) {'device': 'PC1', 'name': 'FastEthernet1'},
    ],
  };

  const request =
      'Change PC1 default gateway from 192.168.50.254 to 192.168.50.1';

  test('file chat proposes a gateway-only edit and shows both values', () {
    final reply = PktAnalysisChat.answer(request, saved())!;
    expect(reply.path, 'before.pkt');
    expect(reply.fixes.single['host_port'], {'gateway': '192.168.50.1'});
    expect(reply.text, contains('192.168.50.254 → 192.168.50.1'));
    expect(reply.text, contains('not live reachability'));
    expect(
      PktAnalysisChat.answer(
        "Please change the gateway on PC1 from 192.168.50.254 to 192.168.50.1.",
        saved(),
      )!.fixes,
      hasLength(1),
    );
    expect(PktEditRequestParser.parse(request, saved()), isNull);
    expect(PktAnalysisChat.answer(request, saved(path: ''))!.fixes, isEmpty);
  });

  test('stale, ambiguous and DHCP addresses never produce a repair action', () {
    final fix = PktAnalysisChat.answer(request, saved())!.fixes.single;
    expect(SavedGatewayEdit.matches(saved(), fix, repaired: false), isTrue);
    for (final input in [
      saved(gateway: '192.168.50.2'),
      saved(dhcp: true),
      saved(extraPort: true),
      saved(duplicateName: true),
    ]) {
      expect(PktAnalysisChat.answer(request, input)!.fixes, isEmpty);
      expect(SavedGatewayEdit.matches(input, fix, repaired: false), isFalse);
    }
    expect(SavedGatewayEdit.matches(saved(), fix, repaired: true), isFalse);
    expect(
      SavedGatewayEdit.matches(
        saved(gateway: '192.168.50.1'),
        fix,
        repaired: true,
      ),
      isTrue,
    );
  });

  test(
    'partial, invalid, hypothetical and unsafe addresses do not stage edits',
    () {
      for (final destination in [
        '192.168.51.1',
        '192.168.50.0',
        '192.168.50.255',
        '192.168.50.10',
        '192.168.50.254',
        '192.168.50.999',
        '192.168.50.1 and change the DNS',
      ]) {
        final candidate = 'Fix PC1 gateway from 192.168.50.254 to $destination';
        expect(
          PktAnalysisChat.answer(candidate, saved())!.fixes,
          isEmpty,
          reason: candidate,
        );
        expect(PktEditRequestParser.parse(candidate, saved()), isNull);
      }
      expect(PktAnalysisChat.answer('What if I $request?', saved()), isNull);
      expect(
        PktAnalysisChat.answer(
          'Change PC1 gateway from 192.168.50.254',
          saved(),
        )!.fixes,
        isEmpty,
      );
    },
  );

  test(
    'generate, approve and reopen a real copy without changing original',
    () async {
      final scratch = await Directory.systemTemp.createTemp(
        'netbuilder_gateway_',
      );
      addTearDown(() async {
        await scratch.delete(recursive: true);
      });
      final generated = await LabFileTools.generate(
        GradedLabCatalog.byId('labs-branch-dhcp')!,
        workedExample: true,
      );
      final seed = File(p.join(scratch.path, 'seed.pkt'));
      await seed.writeAsBytes(generated.bytes);
      final out = Directory(p.join(scratch.path, 'copies'));
      final prepared = OnDevicePktFixer.applyFixes(
        sourcePath: seed.path,
        fixes: [
          {
            'device': 'PC1',
            'host_port': {
              'mode': 'static',
              'ip': '192.168.50.10',
              'mask': '255.255.255.0',
              'gateway': '192.168.50.254',
              'dns': '192.168.50.5',
            },
          },
        ],
        outDir: out,
        outName: 'broken.pkt',
      );
      final original = File('${prepared['path']}');
      final originalBytes = await original.readAsBytes();
      Future<Map<String, dynamic>> audit(File file) =>
          PktCaptureAnalysis.audit(file.path, project: 'gateway_test');
      Map<String, dynamic> snapshot(Map<String, dynamic> report, File file) =>
          PktAnalysisChat.snapshot(
            report,
            path: file.path,
            name: p.basename(file.path),
          );

      final beforeReport = await audit(original);
      final before = snapshot(beforeReport, original);
      final reply = PktAnalysisChat.answer(request, before)!;
      final fix = reply.fixes.single;
      expect(SavedGatewayEdit.matches(before, fix, repaired: false), isTrue);
      final result = OnDevicePktFixer.applyFixes(
        sourcePath: reply.path,
        fixes: reply.fixes,
        outDir: out,
        outName: 'corrected.pkt',
      );
      final fixed = File('${result['path']}');
      expect(fixed.path, isNot(original.path));
      final afterReport = await audit(fixed);
      final after = snapshot(afterReport, fixed);
      expect(SavedGatewayEdit.matches(after, fix, repaired: true), isTrue);
      expect(SavedGatewayEdit.matches(after, fix, repaired: false), isFalse);
      expect(after['devices'], before['devices']);
      expect(after['links'], before['links']);
      final interfaces = (before['interfaces'] as List)
          .map(
            (row) => '${row['device']}' == 'PC1'
                ? {...row as Map, 'gateway': '192.168.50.1'}
                : row,
          )
          .toList();
      expect(after['interfaces'], interfaces);
      expect(await original.readAsBytes(), originalBytes);
    },
  );
}
