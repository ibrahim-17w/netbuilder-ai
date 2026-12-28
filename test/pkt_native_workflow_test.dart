import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/labs/lab_submission_service.dart';
import 'package:net_builder/services/pkt/pkt_native_trial.dart';
import 'package:net_builder/services/pkt/pkt_native_export_parity.dart';
import 'package:net_builder/services/pkt_plan_import_service.dart';
import 'package:net_builder/services/pkt/pkt_native_transcript.dart';
import 'package:net_builder/services/pkt/pkt_native_facts.dart';
import 'package:net_builder/services/pkt/pkt_workspace_editor.dart';
import 'package:net_builder/widgets/pkt_native_import_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const ip = '192.168.10.16';
  const ping =
      'Pinging 192.168.10.16 with 32 bytes of data:\nRequest timed out.\nPackets: Sent = 4, Received = 0, Lost = 4 (100% loss)';
  test('pasted PT ping and trace facts cannot cross target or mix commands', () {
    expect(NativeTranscript.parse(ping, ip)!.received, 0);
    expect(NativeTranscript.parse(ping, '192.168.13.1'), isNull);
    expect(NativeTranscript.parse('$ping\n$ping', ip), isNull);
    expect(
      NativeTranscript.parse(
        'Tracing route to $ip over a maximum of 30 hops:\n1 * * * Request timed out.\n2  1 ms  1 ms  0 ms  10.0.0.5',
        ip,
      )!.hops,
      ['*', '10.0.0.5'],
    );
    expect(
      NativeTranscript.parse(
        'Sending 5, 100-byte ICMP Echos to $ip, timeout is 2 seconds:\n.....\nSuccess rate is 0 percent (0/5)',
        ip,
      )!.sent,
      5,
    );
    expect(
      NativeTranscript.parse(
        'Pinging $ip with 32 bytes of data:\nReply from 10.0.0.1: Destination host unreachable.\nPackets: Sent = 1, Received = 1, Lost = 0',
        ip,
      ),
      isNull,
    );
  });
  test('trace stays independent of ping', () async {
    SharedPreferences.setMockInitialValues({});
    await NativeFacts.save(
      'revisionA/direction',
      const NativeTranscript(null, null, ['*', '10.0.0.5']),
    );
    await NativeFacts.save(
      'revisionA/direction',
      const NativeTranscript(4, 0, []),
    );
    expect(await NativeFacts.read('revisionA/direction'), {
      'hops': ['*', '10.0.0.5'],
      'sent': 4,
      'received': 0,
    });
    expect(await NativeFacts.read('revisionB/direction'), isEmpty);
  });
  testWidgets('paste requires file and source confirmation', (t) async {
    NativeTranscript? result;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () async {
                result = await showNativeImport(
                  ctx,
                  'f' * 64,
                  'PC49',
                  '192.168.13.13',
                  'PC92',
                  ip,
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('native-output')), ping);
    await t.pumpAndSettle();
    expect(
      t
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Use observation'),
          )
          .onPressed,
      isNull,
    );
    await t.tap(find.byType(Checkbox));
    await t.pumpAndSettle();
    await t.tap(find.text('Use observation'));
    await t.pumpAndSettle();
    expect(result?.received, 0);
  });
  test(
    'pre-export parity detects wrong VLAN and moved pin in actual file',
    () async {
      final file = File('test/fixtures/labs/trunk-correct.pkt');
      final source = await LabSubmissionService.inspectFile(path: file.path);
      final intent = PktPlanImportService.fromBytes(source.bytes).intent;
      final p = intent.layout.entries.firstWhere((e) => e.value != null);
      final wrong = intent.copyWith(vlans: [...intent.vlans, 4093]);
      final result = await NativeExportParity.inspect(
        file,
        wrong,
        source.audit,
        {
          p.key: [p.value!.dx + 10, p.value!.dy],
        },
      );
      expect(result, contains('VLAN 4093 not found on a saved switch.'));
      expect(result, contains('Position mismatch: ${p.key}'));
    },
  );
  test(
    'native trial uses distinct path and reopens all preserved config and location evidence',
    () async {
      final fixture = await LabSubmissionService.inspectFile(
        path: 'test/fixtures/labs/trunk-correct.pkt',
      );
      final host = fixture.evidence.devices.firstWhere(
        (d) => d.ports.any((p) => p['ip'] == '192.168.20.11'),
      );
      final link = fixture.evidence.links.singleWhere(
        (l) => l.a == host.name || l.b == host.name,
      );
      final sw = link.a == host.name ? link.b : link.a,
          port = link.a == host.name ? link.bIf : link.aIf;
      final original = await PktWorkspaceEditor.editSwitchPort(
        fixture,
        sw,
        port,
        enabled: true,
        mode: 'access',
        vlans: {10},
      );
      final dir = await Directory.systemTemp.createTemp(
        'netbuilder-native-trial-',
      );
      try {
        final sentinel = File('${dir.path}/netbuilder-lab-working-copy.pkt');
        await sentinel.writeAsBytes(original.bytes);
        final file = await NativeTrial.create(
          original: original,
          hash: original.hash,
          destination: host.name,
          switchPort: '$sw $port',
          observed: 10,
          intended: 20,
          folder: dir,
        );
        expect(file.path, isNot(sentinel.path));
        expect(await sentinel.readAsBytes(), original.bytes);
        final reopened = await LabSubmissionService.inspectFile(
          path: file.path,
        );
        expect(reopened.evidence.device(sw)!.portFor(port)!.accessVlan, 20);
        expect(
          () => NativeTrial.create(
            original: original,
            hash: original.hash,
            destination: host.name,
            switchPort: '$sw $port',
            observed: 30,
            intended: 20,
            folder: dir,
          ),
          throwsStateError,
        );
      } finally {
        await dir.delete(recursive: true);
      }
    },
  );
}
