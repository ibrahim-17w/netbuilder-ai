import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/file_dialogs.dart';
import 'package:net_builder/widgets/save_expected_checks_button.dart';

class CaptureDialogs implements FileDialogs {
  String? filename;
  Map<String, dynamic>? captured;
  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    String? dialogTitle,
    String? mimeType,
  }) async {
    filename = fileName;
    captured = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    return Uri.file(fileName);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('saves artifact-bound checks without claiming native results', (
    tester,
  ) async {
    final old = FileDialogs.instance;
    addTearDown(() => FileDialogs.instance = old);
    final dialogs = CaptureDialogs();
    FileDialogs.instance = dialogs;
    final checks = buildExpectedChecks(
      hash: 'fixture-hash',
      audit: const {
        'devices': [
          {
            'name': 'PC1',
            'type': 'PC',
            'interfaces': [
              {
                'name': 'FastEthernet0',
                'ip': '192.0.2.1',
                'mask': '255.255.255.0',
              },
            ],
          },
          {
            'name': 'PC2',
            'type': 'PC',
            'interfaces': [
              {
                'name': 'FastEthernet0',
                'ip': '192.0.2.2',
                'mask': '255.255.255.0',
              },
            ],
          },
        ],
      },
      endpointNames: const ['PC1', 'PC2', 'PC1'],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SaveExpectedChecksButton(checks: checks)),
      ),
    );
    await tester.tap(find.text('Save expected checks JSON'));
    await tester.pump();
    expect(dialogs.filename, 'netbuilder-expected-checks.json');
    expect(dialogs.captured!['artifactSha256'], 'fixture-hash');
    expect(dialogs.captured!['nativeStatus'], 'pending');
    final rows = dialogs.captured!['orderedChecks'] as List;
    expect(rows.map((row) => row['id']), [
      'open',
      'round-trip',
      'ping-1',
      'ping-2',
    ]);
    expect(rows.map((row) => row['observed']), everyElement(isNull));
    expect(rows[2]['source'], 'PC1');
    expect(rows[3]['source'], 'PC2');
    expect(rows[2]['nativeCommand'], 'ping 192.0.2.2');
    expect(rows[3]['nativeCommand'], 'ping 192.0.2.1');
  });
  test(
    'native checklist never guesses a dynamic, invalid, multiple or duplicate target',
    () {
      Map<String, String> port(String ip) => {'name': 'Ethernet0', 'ip': ip};
      for (final ports in <List<Map>>[
        [],
        [port('0.0.0.0')],
        [port('224.0.0.1')],
        [port('127.0.0.1')],
        [port('192.0.2.01')],
        [port('192.0.2.1')], // owned by another PC
        [port('192.0.2.2'), port('198.51.100.2')],
        [
          {...port('192.0.2.2'), 'dhcp': true},
        ],
      ]) {
        final json = buildExpectedChecks(
          hash: 'fixture',
          endpointNames: ['A', 'B'],
          audit: {
            'devices': [
              {
                'name': 'A',
                'type': 'PC',
                'interfaces': [port('192.0.2.1')],
              },
              {'name': 'B', 'type': 'PC', 'interfaces': ports},
            ],
          },
        );
        final row = (json['orderedChecks'] as List)[2] as Map;
        expect(row['nativeCommand'], isNull, reason: ports.toString());
        expect(row['destinationIpv4'], isNull);
        expect(row['destinationCheck'], contains('ipconfig'));
        expect(row['observed'], isNull);
      }
    },
  );
}
