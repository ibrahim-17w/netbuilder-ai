import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/dhcp_troubleshooter.dart';
import 'package:net_builder/services/labs/graded_lab_catalog.dart';
import 'package:net_builder/services/labs/lab_evidence.dart';
import 'package:net_builder/services/labs/lab_grading.dart';
import 'package:net_builder/services/pkt/on_device_pkt_builder.dart';
import 'package:net_builder/services/pkt/on_device_pkt_fixer.dart';
import 'package:net_builder/services/pkt/pkt_codec.dart';
import 'package:net_builder/services/pkt_analysis_chat.dart';
import 'package:net_builder/services/pkt_import_request.dart';

String _deviceXml({
  required String name,
  required String type,
  String model = '2911',
  String ref = '',
  List<String> configLines = const [],
  List<int> vlans = const [],
  String portsXml = '',
  String servicesXml = '',
}) {
  final cfg = configLines
      .map(
        (l) =>
            '<LINE>${l.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;')}</LINE>',
      )
      .join();
  final vlanXml = vlans.isEmpty
      ? '<VLANS/>'
      : '<VLANS>${vlans.map((v) => '<VLAN><ID>$v</ID><NAME>VLAN$v</NAME></VLAN>').join()}</VLANS>';
  return '<DEVICE><ENGINE>'
      '<TYPE customModel="" model="$model">$type</TYPE>'
      '<NAME translate="true">$name</NAME>'
      '${ref.isEmpty ? '' : '<SAVE_REF_ID>save-ref-id:$ref</SAVE_REF_ID>'}'
      '<RUNNINGCONFIG>$cfg</RUNNINGCONFIG>'
      '<STARTUPCONFIG>$cfg</STARTUPCONFIG>'
      '$vlanXml'
      '$portsXml'
      '$servicesXml'
      '</ENGINE></DEVICE>';
}

String _portXml({
  required String type,
  String name = '',
  String power = 'true',
  String ip = '',
  String mask = '',
  String gateway = '',
  bool? dhcp,
}) =>
    '<SLOT><PORT>'
    '<TYPE>$type</TYPE>'
    '${name.isEmpty ? '' : '<NAME>$name</NAME>'}'
    '<POWER>$power</POWER>'
    '${ip.isEmpty ? '' : '<IP>$ip</IP>'}'
    '${mask.isEmpty ? '' : '<SUBNET>$mask</SUBNET>'}'
    '${gateway.isEmpty ? '' : '<PORT_GATEWAY>$gateway</PORT_GATEWAY>'}'
    '${dhcp == null ? '' : '<PORT_DHCP_ENABLE>$dhcp</PORT_DHCP_ENABLE>'}'
    '</PORT></SLOT>';

String _linkXml(String aRef, String aIf, String bRef, String bIf) =>
    '<LINK><FROM>save-ref-id:$aRef</FROM><PORT>$aIf</PORT>'
    '<TO>save-ref-id:$bRef</TO><PORT>$bIf</PORT>'
    '<TYPE>eCopper</TYPE><TYPE>eCrossOver</TYPE></LINK>';

Uint8List _pktBytes(String devicesXml, String linksXml) => encryptPkt(
  '<PACKETTRACER5><NETWORK><DEVICES>$devicesXml</DEVICES>'
  '<LINKS>$linksXml</LINKS></NETWORK></PACKETTRACER5>',
);

void main() {
  group('zero dead-end quick replies across capture archetypes', () {
    void assertChipsHandled(
      Map<String, dynamic> analysis, {
      required String archetype,
    }) {
      final chips = PktAnalysisChat.quickRepliesFor(analysis);
      expect(chips, isNotEmpty, reason: archetype);
      for (final chip in chips) {
        final byAnalysis = PktAnalysisChat.answer(chip, analysis);
        final byImport = PktImportRequest.matches(chip);
        final byDhcp = DhcpTroubleshooter.read(chip) != null;
        expect(
          byAnalysis != null || byImport || byDhcp,
          isTrue,
          reason: 'Chip "$chip" for "$archetype" had no offline handler!',
        );
        if (byAnalysis != null) {
          expect(
            byAnalysis.text,
            isNot(contains("I don't have that one offline")),
            reason: chip,
          );
          expect(
            byAnalysis.text,
            isNot(contains('Tell me what to add to')),
            reason: chip,
          );
        }
      }
    }

    test('clean L2 switch topology', () {
      final snapshot = PktAnalysisChat.snapshot(
        {
          'summary': {'device_count': 2, 'links': 1},
          'devices': [
            {'name': 'SW1', 'type': 'Switch', 'interfaces': [], 'findings': []},
            {'name': 'SW2', 'type': 'Switch', 'interfaces': [], 'findings': []},
          ],
          'links': [
            {'a': 'SW1', 'aIf': 'Fa0/24', 'b': 'SW2', 'bIf': 'Fa0/24'},
          ],
        },
        path: 'l2.pkt',
        name: 'l2.pkt',
      );
      expect(
        PktAnalysisChat.quickRepliesFor(snapshot),
        isNot(contains('Troubleshoot DHCP')),
      );
      assertChipsHandled(snapshot, archetype: 'clean L2');
    });

    test('clean L3 + DHCP topology', () {
      final snapshot = PktAnalysisChat.snapshot(
        {
          'summary': {'device_count': 2, 'links': 1},
          'devices': [
            {'name': 'R1', 'type': 'Router', 'interfaces': [], 'findings': []},
            {
              'name': 'SRV1',
              'type': 'Server',
              'interfaces': [],
              'findings': [],
            },
          ],
          'links': [
            {'a': 'R1', 'aIf': 'g0/0', 'b': 'SRV1', 'bIf': 'f0'},
          ],
        },
        path: 'l3.pkt',
        name: 'l3.pkt',
      );
      expect(
        PktAnalysisChat.quickRepliesFor(snapshot),
        contains('Troubleshoot DHCP'),
      );
      assertChipsHandled(snapshot, archetype: 'clean L3 + DHCP');
    });

    test('graded lab snapshot with labReview', () {
      final snapshot = {
        ...PktAnalysisChat.snapshot(
          {
            'summary': {'device_count': 2, 'links': 1},
            'devices': [
              {
                'name': 'SW1',
                'type': 'Switch',
                'interfaces': [],
                'findings': [],
              },
              {
                'name': 'SW2',
                'type': 'Switch',
                'interfaces': [],
                'findings': [],
              },
            ],
            'links': const [],
          },
          path: 'lab.pkt',
          name: 'lab.pkt',
        ),
        'labReview': '0 of 50 points\nVLAN 10 missing',
      };
      assertChipsHandled(snapshot, archetype: 'graded lab');
    });

    test('faulty snapshot with connected_interface_down and safe repairs', () {
      final bytes = File(
        'assets/labs/starter-trunk-repair.pkt',
      ).readAsBytesSync();
      final report = OnDevicePktBuilder.auditReport(
        Uint8List.fromList(bytes),
        path: 'assets/labs/starter-trunk-repair.pkt',
      );
      final snapshot = PktAnalysisChat.snapshot(
        report,
        path: 'assets/labs/starter-trunk-repair.pkt',
        name: 'starter-trunk-repair.pkt',
      );
      expect(PktAnalysisChat.safeRepairs(snapshot), isNotEmpty);
      expect(
        PktAnalysisChat.quickRepliesFor(snapshot),
        contains('Fix all supported findings'),
      );
      assertChipsHandled(snapshot, archetype: 'faulty starter');
    });
  });

  group('clean lab fixtures produce zero high/medium false positives', () {
    for (final path in const [
      'sidecar/demo-lab.pkt',
      'test/fixtures/labs/trunk-correct.pkt',
      'test/fixtures/labs/dhcp-correct.pkt',
      'test/fixtures/labs/ospf-correct.pkt',
    ]) {
      test('$path audits cleanly without false-positive faults', () {
        final bytes = Uint8List.fromList(File(path).readAsBytesSync());
        final report = OnDevicePktBuilder.auditReport(bytes, path: path);
        final rows = (report['findingRows'] as List).cast<Map>();
        final realFaults = rows
            .where((r) => r['severity'] == 'high' || r['severity'] == 'medium')
            .toList();
        expect(
          realFaults,
          isEmpty,
          reason:
              '$path flagged: ${realFaults.map((f) => '${f['kind']}: ${f['text']}').join(' | ')}',
        );
      });
    }
  });

  group('real .pkt diagnose -> on-device fix -> re-audit / re-grade', () {
    late Directory tmp;

    setUp(() => tmp = Directory.systemTemp.createTempSync('nb_fixer_guard_'));
    tearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });

    test(
      'starter-trunk-repair.pkt is diagnosed, fixed on-device, and re-grades 100/100',
      () {
        const sourcePath = 'assets/labs/starter-trunk-repair.pkt';
        final sourceBytes = Uint8List.fromList(
          File(sourcePath).readAsBytesSync(),
        );
        final beforeAudit = OnDevicePktBuilder.auditReport(
          sourceBytes,
          path: sourcePath,
        );
        final snapshot = PktAnalysisChat.snapshot(
          beforeAudit,
          path: sourcePath,
          name: 'starter-trunk-repair.pkt',
        );
        final fixes = PktAnalysisChat.safeRepairs(snapshot);
        expect(fixes, isNotEmpty);
        expect(
          (beforeAudit['findingRows'] as List).any(
            (r) => r['kind'] == 'vlan_trunk_mismatch',
          ),
          isTrue,
        );

        final result = OnDevicePktFixer.applyFixes(
          sourcePath: sourcePath,
          fixes: fixes,
          outDir: tmp,
          outName: 'starter-trunk-repair.pkt',
        );
        expect(result['onDevice'], isTrue);
        final verification = result['verification'] as Map;
        expect(
          verification['verified'],
          isTrue,
          reason: '${verification['summary']}',
        );

        final fixedFile = File(result['path'] as String);
        expect(fixedFile.existsSync(), isTrue);
        final fixedBytes = Uint8List.fromList(fixedFile.readAsBytesSync());
        final afterAudit = OnDevicePktBuilder.auditReport(
          fixedBytes,
          path: fixedFile.path,
          includeConfigs: true,
        );
        expect(
          (afterAudit['findingRows'] as List).where(
            (r) => r['kind'] == 'vlan_trunk_mismatch',
          ),
          isEmpty,
        );

        final repairLab = GradedLabCatalog.byId('labs-trunk-repair')!;
        final beforeGrade = LabGrader.grade(
          labId: repairLab.id,
          labTitle: repairLab.title,
          labTitleAr: repairLab.titleAr,
          rubricVersion: repairLab.rubricVersion,
          objectives: repairLab.objectives,
          evidence: LabEvidence.fromAudit(
            OnDevicePktBuilder.auditReport(sourceBytes, includeConfigs: true),
          ),
          fileHash: crypto.sha256.convert(sourceBytes).toString(),
          fileName: 'starter-trunk-repair.pkt',
        );
        final afterGrade = LabGrader.grade(
          labId: repairLab.id,
          labTitle: repairLab.title,
          labTitleAr: repairLab.titleAr,
          rubricVersion: repairLab.rubricVersion,
          objectives: repairLab.objectives,
          evidence: LabEvidence.fromAudit(afterAudit),
          fileHash: crypto.sha256.convert(fixedBytes).toString(),
          fileName: fixedFile.path.split(Platform.pathSeparator).last,
        );
        expect(beforeGrade.earned, 40);
        expect(afterGrade.earned, 100);
        expect(afterGrade.allPassed, isTrue);
      },
    );

    test(
      'fixes shutdown, undefined access VLAN, OSPF area mismatch, DHCP relay, and duplex in one batch',
      () {
        final bytes = _pktBytes(
          [
            _deviceXml(
              name: 'R1',
              type: 'Router',
              ref: '1',
              portsXml:
                  _portXml(
                    type: 'eCopperGigabitEthernet',
                    power: 'false',
                    ip: '10.0.0.1',
                    mask: '255.255.255.252',
                  ) +
                  _portXml(
                    type: 'eCopperGigabitEthernet',
                    power: 'true',
                    ip: '192.168.10.1',
                    mask: '255.255.255.0',
                  ),
              configLines: const [
                'hostname R1',
                'interface GigabitEthernet0/0',
                ' ip address 10.0.0.1 255.255.255.252',
                ' duplex half',
                ' shutdown',
                ' exit',
                'interface GigabitEthernet0/1',
                ' ip address 192.168.10.1 255.255.255.0',
                ' no shutdown',
                ' exit',
                'router ospf 1',
                ' network 10.0.0.0 0.0.0.3 area 0',
                ' exit',
                'end',
              ],
            ),
            _deviceXml(
              name: 'R2',
              type: 'Router',
              ref: '2',
              portsXml: _portXml(
                type: 'eCopperGigabitEthernet',
                power: 'true',
                ip: '10.0.0.2',
                mask: '255.255.255.252',
              ),
              configLines: const [
                'hostname R2',
                'interface GigabitEthernet0/0',
                ' ip address 10.0.0.2 255.255.255.252',
                ' duplex full',
                ' no shutdown',
                ' exit',
                'router ospf 1',
                ' network 10.0.0.0 0.0.0.3 area 1',
                ' exit',
                'end',
              ],
            ),
            _deviceXml(
              name: 'SW1',
              type: 'Switch',
              model: '2960-24TT',
              ref: '3',
              vlans: const [1],
              configLines: const [
                'hostname SW1',
                'interface FastEthernet0/1',
                ' switchport mode access',
                ' switchport access vlan 30',
                ' exit',
                'end',
              ],
            ),
            _deviceXml(
              name: 'DHCP-SRV',
              type: 'Server',
              model: 'Server-PT',
              ref: '4',
              portsXml: _portXml(
                type: 'eCopperFastEthernet',
                power: 'true',
                ip: '172.16.0.10',
                mask: '255.255.255.0',
              ),
              servicesXml:
                  '<DHCP_SERVER><ENABLED>1</ENABLED>'
                  '<POOL><NAME>LAN10</NAME><NETWORK>192.168.10.0</NETWORK>'
                  '<MASK>255.255.255.0</MASK><DEFAULT_ROUTER>192.168.10.1</DEFAULT_ROUTER>'
                  '<START_IP>192.168.10.50</START_IP></POOL></DHCP_SERVER>',
            ),
          ].join(),
          [
            _linkXml('1', 'GigabitEthernet0/0', '2', 'GigabitEthernet0/0'),
            _linkXml('1', 'GigabitEthernet0/1', '3', 'FastEthernet0/24'),
            _linkXml('2', 'GigabitEthernet0/0', '4', 'FastEthernet0'),
          ].join(),
        );

        final srcFile = File('${tmp.path}/multi-fault.pkt')
          ..writeAsBytesSync(bytes);
        final report = OnDevicePktBuilder.auditReport(
          bytes,
          path: srcFile.path,
        );
        final kinds = {
          for (final r in (report['findingRows'] as List).cast<Map>())
            '${r['kind']}',
        };
        expect(
          kinds,
          containsAll([
            'connected_interface_down',
            'duplex_mismatch',
            'ospf_area_mismatch',
            'vlan_undefined_access',
            'dhcp_relay_missing',
          ]),
        );

        final snapshot = PktAnalysisChat.snapshot(
          report,
          path: srcFile.path,
          name: 'multi-fault.pkt',
        );
        final repairs = PktAnalysisChat.safeRepairs(snapshot);
        final fixResult = OnDevicePktFixer.applyFixes(
          sourcePath: srcFile.path,
          fixes: repairs,
          outDir: tmp,
          outName: 'multi-fault.pkt',
        );
        final verification = fixResult['verification'] as Map;
        expect(
          verification['verified'],
          isTrue,
          reason: '${verification['summary']}',
        );

        final afterBytes = File(fixResult['path'] as String).readAsBytesSync();
        final afterXml = utf8.decode(
          decryptPkt(afterBytes),
          allowMalformed: true,
        );
        expect(afterXml, contains('<POWER>true</POWER>'));
        expect(afterXml, contains('<ID>30</ID>'));
        expect(afterXml, contains('ip helper-address 172.16.0.10'));
        expect(afterXml, contains('duplex full'));

        final afterReport = OnDevicePktBuilder.auditReport(afterBytes);
        expect(afterReport['findingRows'], isEmpty);
      },
    );
  });

  group('detects non-auto-repairable faults and answers inspection queries', () {
    test(
      'detects ACL missing, NAT direction, subnet mismatch, gateway mismatch, and empty DHCP pool',
      () {
        final bytes = _pktBytes(
          [
            _deviceXml(
              name: 'R1',
              type: 'Router',
              ref: '1',
              configLines: const [
                'hostname R1',
                'interface GigabitEthernet0/0',
                ' ip address 10.0.0.1 255.255.255.252',
                ' ip access-group EDGE_IN in',
                ' ip nat inside',
                ' exit',
                'end',
              ],
            ),
            _deviceXml(
              name: 'R2',
              type: 'Router',
              ref: '2',
              configLines: const [
                'hostname R2',
                'interface GigabitEthernet0/0',
                ' ip address 10.0.9.2 255.255.255.252',
                ' exit',
                'end',
              ],
            ),
            _deviceXml(
              name: 'PC1',
              type: 'Pc',
              model: 'PC-PT',
              ref: '3',
              portsXml: _portXml(
                type: 'eCopperFastEthernet',
                ip: '192.168.10.25',
                mask: '255.255.255.0',
                gateway: '192.168.99.1',
                dhcp: false,
              ),
            ),
            _deviceXml(
              name: 'DHCP1',
              type: 'Server',
              model: 'Server-PT',
              ref: '4',
              servicesXml: '<DHCP_SERVER><ENABLED>1</ENABLED></DHCP_SERVER>',
            ),
          ].join(),
          [
            _linkXml('1', 'GigabitEthernet0/0', '2', 'GigabitEthernet0/0'),
            _linkXml('2', 'GigabitEthernet0/1', '3', 'FastEthernet0'),
            _linkXml('2', 'GigabitEthernet0/2', '4', 'FastEthernet0'),
          ].join(),
        );

        final report = OnDevicePktBuilder.auditReport(
          bytes,
          path: 'faults.pkt',
        );
        final rows = (report['findingRows'] as List).cast<Map>();
        final kinds = {for (final r in rows) '${r['kind']}'};
        expect(
          kinds,
          containsAll([
            'acl_reference_missing',
            'nat_missing_direction',
            'link_subnet_mismatch',
            'gateway_subnet_mismatch',
            'dhcp_empty_pools',
          ]),
        );

        final snapshot = PktAnalysisChat.snapshot(
          report,
          path: 'faults.pkt',
          name: 'faults.pkt',
        );
        expect(
          PktAnalysisChat.answer('show devices', snapshot)!.text,
          contains('`R1` (Router)'),
        );
        expect(
          PktAnalysisChat.answer('what is connected to R1?', snapshot)!.text,
          contains('`R1` GigabitEthernet0/0 <-> `R2` GigabitEthernet0/0'),
        );
        expect(
          PktAnalysisChat.answer('show ips', snapshot)!.text,
          contains('192.168.10.25'),
        );
        expect(
          PktAnalysisChat.answer('explain the acl issue', snapshot)!.text,
          contains('undefined ACL'),
        );
      },
    );

    test(
      '"can tou fix it ?" on repairable scan produces batch card, while "fix the plan" hands off',
      () {
        final bytes = File(
          'assets/labs/starter-trunk-repair.pkt',
        ).readAsBytesSync();
        final report = OnDevicePktBuilder.auditReport(
          Uint8List.fromList(bytes),
          path: 'assets/labs/starter-trunk-repair.pkt',
        );
        final snapshot = PktAnalysisChat.snapshot(
          report,
          path: 'assets/labs/starter-trunk-repair.pkt',
          name: 'starter-trunk-repair.pkt',
        );
        final fixReply = PktAnalysisChat.answer('can tou fix it ?', snapshot);
        expect(fixReply, isNotNull);
        expect(fixReply!.fixes, isNotEmpty);
        expect(PktAnalysisChat.answer('fix the plan', snapshot), isNull);
      },
    );

    test(
      'auditReport matches out-of-order router ports by IP, fills partial routers & host links, and scopes HTTPSENABLED',
      () {
        final r2Ports =
            '<PORT><TYPE>eCopperGigabitEthernet</TYPE><IP>10.0.0.2</IP><SUBNET>255.255.255.252</SUBNET><POWER>true</POWER></PORT>'
            '<PORT><TYPE>eCopperGigabitEthernet</TYPE><IP>192.168.2.1</IP><SUBNET>255.255.255.0</SUBNET><POWER>true</POWER></PORT>'
            '<PORT><TYPE>eCopperGigabitEthernet</TYPE><IP>10.0.0.5</IP><SUBNET>255.255.255.252</SUBNET><POWER>true</POWER></PORT>';
        final r3Ports =
            '<PORT><TYPE>eCopperGigabitEthernet</TYPE><IP>10.0.0.6</IP><SUBNET>255.255.255.252</SUBNET><POWER>true</POWER></PORT>'
            '<PORT><TYPE>eCopperGigabitEthernet</TYPE><IP>192.168.3.1</IP><SUBNET>255.255.255.0</SUBNET><POWER>true</POWER></PORT>'
            '<PORT><TYPE>eCopperGigabitEthernet</TYPE><POWER>false</POWER></PORT>';
        final pcPorts =
            '<PORT><TYPE>eCopperFastEthernet</TYPE><IP>192.168.2.10</IP><SUBNET>255.255.255.0</SUBNET><PORT_DHCP_ENABLE>false</PORT_DHCP_ENABLE></PORT>'
            '<PORT><TYPE>eBluetooth</TYPE></PORT>';
        final srvPorts =
            '<PORT><TYPE>eCopperFastEthernet</TYPE><IP>192.168.2.17</IP><SUBNET>255.255.255.0</SUBNET><PORT_DHCP_ENABLE>false</PORT_DHCP_ENABLE></PORT>';

        String dev(
          String name,
          String model,
          String type,
          String ref,
          String portsXml, {
          List<String> lines = const [],
          String extra = '',
        }) =>
            '<DEVICE><ENGINE><TYPE model="$model">$type</TYPE>'
            '<NAME translate="true">$name</NAME>'
            '<SAVE_REF_ID>save-ref-id:$ref</SAVE_REF_ID>'
            '<RUNNINGCONFIG>${lines.map((l) => '<LINE>$l</LINE>').join()}</RUNNINGCONFIG>'
            '<MODULE><SLOT>$portsXml</SLOT></MODULE>$extra</ENGINE></DEVICE>';

        final bytes = _pktBytes(
          dev(
                'R2',
                '2911',
                'Router',
                '1',
                r2Ports,
                lines: const [
                  'interface GigabitEthernet0/0',
                  ' ip address 10.0.0.2 255.255.255.252',
                  'exit',
                  'interface GigabitEthernet0/2',
                  ' ip address 10.0.0.5 255.255.255.252',
                  'exit',
                  'interface GigabitEthernet0/1',
                  ' ip address 192.168.2.1 255.255.255.0',
                  'exit',
                ],
              ) +
              dev(
                'R3',
                '2911',
                'Router',
                '2',
                r3Ports,
                lines: const [
                  'interface GigabitEthernet0/0',
                  ' ip address 10.0.0.6 255.255.255.252',
                  'exit',
                  'interface GigabitEthernet0/1',
                  ' ip address 192.168.3.1 255.255.255.0',
                  'exit',
                ],
              ) +
              dev('PC1', 'PC-PT', 'PC', '3', pcPorts) +
              dev(
                'SRV1',
                'Server-PT',
                'Server',
                '4',
                srvPorts,
                extra:
                    '<HTTP_SERVER><ENABLED>0</ENABLED></HTTP_SERVER>'
                    '<HTTPS_SERVER><HTTPSENABLED>0</HTTPSENABLED></HTTPS_SERVER>'
                    '<IOX_SEVICE><HTTPSENABLED>1</HTTPSENABLED></IOX_SEVICE>',
              ),
          '<LINK><FROM>save-ref-id:1</FROM><PORT>GigabitEthernet0/2</PORT><TO>save-ref-id:2</TO><PORT>GigabitEthernet0/0</PORT><TYPE>eCopper</TYPE></LINK>'
          '<LINK><FROM>save-ref-id:1</FROM><PORT>GigabitEthernet0/1</PORT><TO>save-ref-id:3</TO><PORT>FastEthernet0</PORT><TYPE>eCopper</TYPE></LINK>'
          '<LINK><FROM>save-ref-id:2</FROM><PORT>GigabitEthernet0/1</PORT><TO>save-ref-id:4</TO><PORT>FastEthernet0</PORT><TYPE>eCopper</TYPE></LINK>',
        );

        final report = OnDevicePktBuilder.auditReport(bytes, path: 'mixed.pkt');
        final byName = {
          for (final d in (report['devices'] as List).cast<Map>())
            '${d['name']}': d,
        };

        final r2Ifaces = (byName['R2']!['interfaces'] as List).cast<Map>();
        expect(
          r2Ifaces.firstWhere((i) => i['name'] == 'GigabitEthernet0/1')['ip'],
          '192.168.2.1',
        );
        expect(
          r2Ifaces.firstWhere((i) => i['name'] == 'GigabitEthernet0/2')['ip'],
          '10.0.0.5',
        );

        final r3Ifaces = (byName['R3']!['interfaces'] as List).cast<Map>();
        expect(
          r3Ifaces.firstWhere((i) => i['name'] == 'GigabitEthernet0/0')['ip'],
          '10.0.0.6',
        );
        expect(
          r3Ifaces.firstWhere((i) => i['name'] == 'GigabitEthernet0/1')['ip'],
          '192.168.3.1',
        );

        final pc1Ifaces = (byName['PC1']!['interfaces'] as List).cast<Map>();
        expect(
          pc1Ifaces.firstWhere((i) => i['ip'] == '192.168.2.10')['name'],
          'FastEthernet0',
        );

        final srv1 = byName['SRV1']!;
        expect((srv1['serviceStates'] as Map)['https'], isFalse);
        expect(srv1['services'], isNot(contains('https')));
      },
    );
  });
}
