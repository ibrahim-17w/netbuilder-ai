import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/engineering_doc_export_service.dart';
import 'package:net_builder/services/labs/lab_evidence.dart';
import 'package:net_builder/services/labs/lab_submission_service.dart';

void main() {
  test(
    'EngineeringDocExportService.fromPlan exports redacted CSV, Markdown, Mermaid, and valid SVG',
    () {
      const plan = NetworkIntent(
        projectName: 'HQ-Campus',
        routing: 'ospf',
        vlans: [10, 20],
        nodes: [
          NetNode(name: 'R1', type: 'router'),
          NetNode(name: 'SW1', type: 'switch'),
          NetNode(name: 'PC1', type: 'pc'),
        ],
        links: [
          NetLink(a: 'R1', aIf: 'Gi0/0', b: 'SW1', bIf: 'Gi0/1'),
          NetLink(a: 'SW1', aIf: 'Fa0/1', b: 'PC1', bIf: 'Fa0'),
        ],
        addressing: [
          InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '192.168.10.1/24'),
          InterfaceAddr(node: 'PC1', iface: 'Fa0', ipCidr: '192.168.10.11/24'),
        ],
      );

      final bundle = EngineeringDocExportService.fromPlan(plan);
      expect(
        bundle.ipamCsv,
        contains('Device,Role,Interface,IPv4,SubnetMask,IPv6,VLAN'),
      );
      expect(
        bundle.ipamCsv,
        contains('R1,router,Gi0/0,192.168.10.1/24,255.255.255.0'),
      );
      expect(bundle.cablingCsv, contains('L1,R1,Gi0/0,SW1,Gi0/1,copper'));
      expect(
        bundle.hldLldMarkdown,
        contains('# HQ-Campus — Network Engineering HLD / LLD'),
      );
      expect(bundle.mermaidDiagram, startsWith('flowchart LR'));
      expect(bundle.mermaidDiagram, contains('n_R1'));

      // Verify valid XML SVG with labeled nodes
      final parsedSvg = XmlDocument.parse(bundle.svgDiagram);
      expect(parsedSvg.rootElement.name.local, 'svg');
      expect(bundle.svgDiagram, contains('R1'));
      expect(bundle.svgDiagram, contains('192.168.10.1/24'));

      // The HTML report is one standalone printable file: doctype, the
      // topology inline, and the same tables as the other formats.
      expect(bundle.htmlReport, startsWith('<!DOCTYPE html>'));
      expect(bundle.htmlReport, contains('<svg'));
      expect(bundle.htmlReport, contains('192.168.10.1/24'));
      expect(bundle.htmlReport, contains('SW1:Fa0/1'));
      expect(bundle.htmlReport, contains('</html>'));
    },
  );

  test('HTML report escapes markup in names', () {
    const plan = NetworkIntent(
      projectName: 'A<B>&C',
      nodes: [NetNode(name: 'R<1>', type: 'router')],
      links: [],
    );
    final html = EngineeringDocExportService.fromPlan(plan).htmlReport;
    expect(html, contains('A&lt;B&gt;&amp;C'));
    expect(html, contains('R&lt;1&gt;'));
    expect(html, isNot(contains('<B>')));
  });

  test(
    'EngineeringDocExportService.fromPktInspection exports tables and SVG from LabFileInspection',
    () {
      final ev = LabEvidence(
        decoded: true,
        inventoryComplete: true,
        artifactHash: 'abc123',
        devices: [
          LabDevice(
            name: 'Core&R1',
            type: 'router',
            model: '2911',
            config:
                'interface GigabitEthernet0/0\n ip address 10.1.0.1 255.255.255.0',
            configObserved: true,
            parsed: LabConfig.parse(
              'interface GigabitEthernet0/0\n ip address 10.1.0.1 255.255.255.0',
            ),
            vlanIds: const [10],
            dhcpPools: const [],
            ports: const [],
            serviceStates: const {},
          ),
          LabDevice(
            name: 'SW-Access',
            type: 'switch',
            model: '2960',
            config: 'interface FastEthernet0/1\n switchport access vlan 10',
            configObserved: true,
            parsed: LabConfig.parse(
              'interface FastEthernet0/1\n switchport access vlan 10',
            ),
            vlanIds: const [10],
            dhcpPools: const [],
            ports: const [],
            serviceStates: const {},
          ),
        ],
        links: const [
          LabLink(
            a: 'Core&R1',
            b: 'SW-Access',
            aIf: 'Gi0/0',
            bIf: 'Gi0/1',
            cable: 'copper',
          ),
        ],
      );
      final inspection = LabFileInspection(
        'campus-lab.pkt',
        Uint8List(0),
        ev,
        const {},
      );

      final bundle = EngineeringDocExportService.fromPktInspection(inspection);
      expect(bundle.projectName, 'campus-lab');
      expect(bundle.ipamCsv, contains('10.1.0.1/24'));
      expect(bundle.cablingCsv, contains('Core&R1'));
      expect(bundle.svgDiagram, contains('Core&amp;R1'));
      // XML escaping of '&' preserves strict XML validity
      expect(() => XmlDocument.parse(bundle.svgDiagram), returnsNormally);
    },
  );
}
