import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/pkt/on_device_pkt_builder.dart';
import 'package:net_builder/services/pkt/on_device_pkt_fixer.dart';
import 'package:net_builder/services/pkt/pkt_codec.dart';
import 'package:net_builder/services/pkt/pkt_edit_request_parser.dart';
import 'package:net_builder/services/pkt/pkt_followup_resolver.dart';
import 'package:net_builder/services/pkt/pkt_goal_recipes.dart';
import 'package:net_builder/services/pkt_analysis_chat.dart';
import 'package:net_builder/services/session_state.dart';
import 'package:net_builder/services/troubleshoot_flows.dart';
import 'package:xml/xml.dart' as xml;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  String routerBlock({
    required String name,
    required String ref,
    required List<String> lines,
    required List<({String ip, String mask, String power})> ports,
    String pwsLeafUuid = '',
    String pwsAncestry = '',
  }) {
    final pwsTags = pwsLeafUuid.isEmpty
        ? ''
        : '<WORKSPACE><LOGICAL><X>120</X><Y>120</Y></LOGICAL>'
              '<PHYSICAL>$pwsAncestry,$pwsLeafUuid</PHYSICAL>'
              '<PHYSICAL_CPUR><PARENT_PATH>$pwsAncestry</PARENT_PATH>'
              '<X>4</X><Y>0</Y><ORIGINAL_DEVICE_UUID>{00000000-0000-0000-0000-0000000000$ref}</ORIGINAL_DEVICE_UUID></PHYSICAL_CPUR></WORKSPACE>';
    return '<DEVICE><ENGINE>'
        '<TYPE model="2911" customModel="">Router</TYPE>'
        '<NAME translate="true">$name</NAME>'
        '<SAVE_REF_ID>save-ref-id:$ref</SAVE_REF_ID>'
        '<RUNNINGCONFIG>${lines.map((l) => '<LINE>$l</LINE>').join()}</RUNNINGCONFIG>'
        '<STARTUPCONFIG>${lines.map((l) => '<LINE>$l</LINE>').join()}</STARTUPCONFIG>'
        '<MODULE><SLOT>'
        '${ports.map((p) => '<PORT><TYPE>eCopperGigabitEthernet</TYPE><MACADDRESS>0001.0001.000$ref</MACADDRESS><IP>${p.ip}</IP><SUBNET>${p.mask}</SUBNET><POWER>${p.power}</POWER></PORT>').join()}'
        '</SLOT></MODULE>'
        '</ENGINE>$pwsTags</DEVICE>';
  }

  String switchBlock({
    required String name,
    required String ref,
    List<String> lines = const [],
    String pwsLeafUuid = '',
    String pwsAncestry = '',
  }) {
    final pwsTags = pwsLeafUuid.isEmpty
        ? ''
        : '<WORKSPACE><LOGICAL><X>200</X><Y>200</Y></LOGICAL>'
              '<PHYSICAL>$pwsAncestry,$pwsLeafUuid</PHYSICAL>'
              '<PHYSICAL_CPUR><PARENT_PATH>$pwsAncestry</PARENT_PATH>'
              '<X>8</X><Y>0</Y><ORIGINAL_DEVICE_UUID>{00000000-0000-0000-0000-0000000000$ref}</ORIGINAL_DEVICE_UUID></PHYSICAL_CPUR></WORKSPACE>';
    return '<DEVICE><ENGINE>'
        '<TYPE model="2960-24TT" customModel="">Switch</TYPE>'
        '<NAME translate="true">$name</NAME>'
        '<SAVE_REF_ID>save-ref-id:$ref</SAVE_REF_ID>'
        '<RUNNINGCONFIG>${lines.map((l) => '<LINE>$l</LINE>').join()}</RUNNINGCONFIG>'
        '<VLANS/>'
        '<MODULE><SLOT>'
        '<PORT><TYPE>eCopperFastEthernet</TYPE><MACADDRESS>0002.0001.00$ref</MACADDRESS><POWER>true</POWER></PORT>'
        '<PORT><TYPE>eCopperFastEthernet</TYPE><MACADDRESS>0002.0002.00$ref</MACADDRESS><POWER>true</POWER></PORT>'
        '<PORT><TYPE>eCopperFastEthernet</TYPE><MACADDRESS>0002.0003.00$ref</MACADDRESS><POWER>true</POWER></PORT>'
        '<PORT><TYPE>eCopperFastEthernet</TYPE><MACADDRESS>0002.0004.00$ref</MACADDRESS><POWER>true</POWER></PORT>'
        '<PORT><TYPE>eCopperGigabitEthernet</TYPE><MACADDRESS>0002.0005.00$ref</MACADDRESS><POWER>true</POWER></PORT>'
        '<PORT><TYPE>eCopperGigabitEthernet</TYPE><MACADDRESS>0002.0006.00$ref</MACADDRESS><POWER>true</POWER></PORT>'
        '</SLOT></MODULE>'
        '</ENGINE>$pwsTags</DEVICE>';
  }

  String hostBlock({
    required String name,
    required String ref,
    required String ip,
    required String mask,
    required String gw,
    String dhcp = 'false',
    String model = 'PC-PT',
    String type = 'PC',
    String extra = '',
    String pwsLeafUuid = '',
    String pwsAncestry = '',
  }) {
    final pwsTags = pwsLeafUuid.isEmpty
        ? ''
        : '<WORKSPACE><LOGICAL><X>160</X><Y>320</Y></LOGICAL>'
              '<PHYSICAL>$pwsAncestry,$pwsLeafUuid</PHYSICAL>'
              '<PHYSICAL_CPUR><PARENT_PATH>$pwsAncestry</PARENT_PATH>'
              '<X>86</X><Y>215</Y><ORIGINAL_DEVICE_UUID>{00000000-0000-0000-0000-0000000000$ref}</ORIGINAL_DEVICE_UUID></PHYSICAL_CPUR></WORKSPACE>';
    return '<DEVICE><ENGINE>'
        '<TYPE model="$model" customModel="">$type</TYPE>'
        '<NAME translate="true">$name</NAME>'
        '<SAVE_REF_ID>save-ref-id:$ref</SAVE_REF_ID>'
        '<RUNNINGCONFIG/>'
        '<GATEWAY>$gw</GATEWAY>'
        '<DNS_CLIENT><SERVER_IP/></DNS_CLIENT>'
        '<MODULE><SLOT>'
        '<PORT><TYPE>eCopperFastEthernet</TYPE><MACADDRESS>0003.0001.00$ref</MACADDRESS><IP>$ip</IP><SUBNET>$mask</SUBNET>'
        '<PORT_GATEWAY>$gw</PORT_GATEWAY><PORT_DNS/><PORT_DHCP_ENABLE>$dhcp</PORT_DHCP_ENABLE><POWER>true</POWER></PORT>'
        '<PORT><TYPE>eBluetooth</TYPE></PORT>'
        '</SLOT></MODULE>$extra'
        '</ENGINE>$pwsTags</DEVICE>';
  }

  String linkXml({
    required String fromRef,
    required String fromPort,
    required String toRef,
    required String toPort,
    String type = 'eStraightThrough',
  }) =>
      '<LINK><TYPE>eCopper</TYPE><CABLE><LENGTH>2</LENGTH><FUNCTIONAL>true</FUNCTIONAL>'
      '<THROUGH>0</THROUGH><TYPE>$type</TYPE>'
      '<FROM>save-ref-id:$fromRef</FROM><PORT>$fromPort</PORT>'
      '<TO>save-ref-id:$toRef</TO><PORT>$toPort</PORT></CABLE></LINK>';

  File buildMultiLanPkt(Directory dir) {
    const city = '{11111111-1111-1111-1111-111111111111}';
    const rack = '{22222222-2222-2222-2222-222222222222}';
    const anc = '$city,$rack';
    const r1Leaf = '{aaaa0001-0000-0000-0000-000000000001}';
    const r2Leaf = '{aaaa0002-0000-0000-0000-000000000002}';
    const sw1Leaf = '{aaaa0003-0000-0000-0000-000000000003}';
    const sw2Leaf = '{aaaa0004-0000-0000-0000-000000000004}';
    const pc1Leaf = '{aaaa0005-0000-0000-0000-000000000005}';
    const pc2Leaf = '{aaaa0006-0000-0000-0000-000000000006}';
    const srv1Leaf = '{aaaa0007-0000-0000-0000-000000000007}';

    final pws =
        '<PHYSICALWORKSPACE><NODE><NAME>Root</NAME><TYPE>0</TYPE><UUID_STR>$city</UUID_STR>'
        '<CHILDREN><NODE><NAME>Main Rack</NAME><TYPE>3</TYPE><UUID_STR>$rack</UUID_STR><CHILDREN>'
        '<NODE><NAME translate="true">R1</NAME><TYPE>6</TYPE><UUID_STR>$r1Leaf</UUID_STR><X>4</X><Y>0</Y></NODE>'
        '<NODE><NAME translate="true">R2</NAME><TYPE>6</TYPE><UUID_STR>$r2Leaf</UUID_STR><X>8</X><Y>0</Y></NODE>'
        '<NODE><NAME translate="true">SW1</NAME><TYPE>6</TYPE><UUID_STR>$sw1Leaf</UUID_STR><X>12</X><Y>0</Y></NODE>'
        '<NODE><NAME translate="true">SW2</NAME><TYPE>6</TYPE><UUID_STR>$sw2Leaf</UUID_STR><X>16</X><Y>0</Y></NODE>'
        '<NODE><NAME translate="true">PC1</NAME><TYPE>6</TYPE><UUID_STR>$pc1Leaf</UUID_STR><X>86</X><Y>215</Y></NODE>'
        '<NODE><NAME translate="true">PC2</NAME><TYPE>6</TYPE><UUID_STR>$pc2Leaf</UUID_STR><X>172</X><Y>215</Y></NODE>'
        '<NODE><NAME translate="true">SRV1</NAME><TYPE>6</TYPE><UUID_STR>$srv1Leaf</UUID_STR><X>258</X><Y>215</Y></NODE>'
        '</CHILDREN></NODE></CHILDREN></NODE></PHYSICALWORKSPACE>';

    final r1 = routerBlock(
      name: 'R1',
      ref: '1',
      pwsLeafUuid: r1Leaf,
      pwsAncestry: anc,
      lines: const [
        'hostname R1',
        'interface GigabitEthernet0/0',
        ' ip address 10.0.0.1 255.255.255.252',
        ' no shutdown',
        'exit',
        'interface GigabitEthernet0/1',
        ' ip address 192.168.10.1 255.255.255.0',
        ' no shutdown',
        'exit',
        'interface GigabitEthernet0/2',
        ' no ip address',
        ' shutdown',
        'exit',
        'ip route 192.168.20.0 255.255.255.0 10.0.0.2',
      ],
      ports: const [
        (ip: '10.0.0.1', mask: '255.255.255.252', power: 'true'),
        (ip: '192.168.10.1', mask: '255.255.255.0', power: 'true'),
        (ip: '', mask: '', power: 'false'),
      ],
    );
    final r2 = routerBlock(
      name: 'R2',
      ref: '2',
      pwsLeafUuid: r2Leaf,
      pwsAncestry: anc,
      lines: const [
        'hostname R2',
        'interface GigabitEthernet0/0',
        ' ip address 10.0.0.2 255.255.255.252',
        ' no shutdown',
        'exit',
        'interface GigabitEthernet0/1',
        ' ip address 192.168.20.1 255.255.255.0',
        ' no shutdown',
        'exit',
        'interface GigabitEthernet0/2',
        ' no ip address',
        ' shutdown',
        'exit',
        'ip route 192.168.10.0 255.255.255.0 10.0.0.1',
      ],
      ports: const [
        (ip: '10.0.0.2', mask: '255.255.255.252', power: 'true'),
        (ip: '192.168.20.1', mask: '255.255.255.0', power: 'true'),
        (ip: '', mask: '', power: 'false'),
      ],
    );
    final sw1 = switchBlock(
      name: 'SW1',
      ref: '3',
      pwsLeafUuid: sw1Leaf,
      pwsAncestry: anc,
      lines: const [
        'hostname SW1',
        'interface FastEthernet0/1',
        ' switchport mode access',
        ' switchport access vlan 10',
        'exit',
        'interface FastEthernet0/2',
        ' switchport mode access',
        ' switchport access vlan 10',
        'exit',
        'interface GigabitEthernet0/1',
        ' switchport mode trunk',
        ' switchport trunk allowed vlan 10',
        'exit',
      ],
    );
    final sw2 = switchBlock(
      name: 'SW2',
      ref: '4',
      pwsLeafUuid: sw2Leaf,
      pwsAncestry: anc,
      lines: const ['hostname SW2'],
    );
    final pc1 = hostBlock(
      name: 'PC1',
      ref: '5',
      ip: '192.168.10.10',
      mask: '255.255.255.0',
      gw: '192.168.10.1',
      pwsLeafUuid: pc1Leaf,
      pwsAncestry: anc,
    );
    final pc2 = hostBlock(
      name: 'PC2',
      ref: '6',
      ip: '192.168.20.10',
      mask: '255.255.255.0',
      gw: '192.168.20.1',
      pwsLeafUuid: pc2Leaf,
      pwsAncestry: anc,
    );
    final srv1 = hostBlock(
      name: 'SRV1',
      ref: '7',
      ip: '192.168.10.5',
      mask: '255.255.255.0',
      gw: '192.168.10.1',
      model: 'Server-PT',
      type: 'Server',
      pwsLeafUuid: srv1Leaf,
      pwsAncestry: anc,
      extra:
          '<DHCP_SERVER><ENABLED>1</ENABLED>'
          '<POOL><NAME>LAN10</NAME><DEFAULT_ROUTER>192.168.10.1</DEFAULT_ROUTER>'
          '<DNS_SERVER>192.168.10.5</DNS_SERVER><START_IP>192.168.10.20</START_IP>'
          '<END_IP>192.168.10.200</END_IP><MASK>255.255.255.0</MASK><NETWORK>192.168.10.0</NETWORK>'
          '<MAX_USERS>100</MAX_USERS></POOL></DHCP_SERVER>'
          '<DNS_SERVER><ENABLED>1</ENABLED></DNS_SERVER>',
    );

    final xmlDoc =
        '<PACKETTRACER5><VERSION>8.2.2</VERSION>'
        '<NETWORK>'
        '<DEVICES>$r1$r2$sw1$sw2$pc1$pc2$srv1</DEVICES>'
        '<LINKS>'
        '${linkXml(fromRef: '1', fromPort: 'GigabitEthernet0/0', toRef: '2', toPort: 'GigabitEthernet0/0', type: 'eCrossOver')}'
        '${linkXml(fromRef: '1', fromPort: 'GigabitEthernet0/1', toRef: '3', toPort: 'GigabitEthernet0/1')}'
        '${linkXml(fromRef: '3', fromPort: 'FastEthernet0/1', toRef: '5', toPort: 'FastEthernet0')}'
        '${linkXml(fromRef: '3', fromPort: 'FastEthernet0/2', toRef: '7', toPort: 'FastEthernet0')}'
        '${linkXml(fromRef: '2', fromPort: 'GigabitEthernet0/1', toRef: '4', toPort: 'GigabitEthernet0/1')}'
        '${linkXml(fromRef: '4', fromPort: 'FastEthernet0/1', toRef: '6', toPort: 'FastEthernet0')}'
        '</LINKS>'
        '</NETWORK>$pws</PACKETTRACER5>';

    final file = File('${dir.path}/multi_lan.pkt');
    file.writeAsBytesSync(encryptPkt(xmlDoc), flush: true);
    return file;
  }

  Map<String, dynamic> auditAndSnap(File file) {
    final report = OnDevicePktBuilder.auditReport(
      file.readAsBytesSync(),
      path: file.path,
      project: 'test',
    );
    return PktAnalysisChat.snapshot(
      report,
      path: file.path,
      name: file.uri.pathSegments.last,
    );
  }

  group('7-pillar advanced understanding suite', () {
    test('routes & switchports extracted into auditReport & snapshot', () {
      final dir = Directory.systemTemp.createTempSync('netbuilder_adv_routes');
      addTearDown(() => dir.deleteSync(recursive: true));
      final snap = auditAndSnap(buildMultiLanPkt(dir));
      final devices = [
        for (final d in snap['devices'] as List)
          Map<String, dynamic>.from(d as Map),
      ];
      final r1 = devices.firstWhere((d) => d['name'] == 'R1');
      final sw1 = devices.firstWhere((d) => d['name'] == 'SW1');
      expect((r1['routes'] as List).length, 1);
      expect((r1['routes'] as List).first['network'], '192.168.20.0');
      expect((sw1['switchports'] as List).length, 3);
    });

    test(
      'multi-turn pronoun & repeat resolution + SessionState round-trip',
      () {
        final dir = Directory.systemTemp.createTempSync(
          'netbuilder_adv_pronoun',
        );
        addTearDown(() => dir.deleteSync(recursive: true));
        final snap = auditAndSnap(buildMultiLanPkt(dir));

        final state = SessionState(
          lastCaptureDevice: 'R1',
          lastCaptureEditPrompt: 'create vlan 20 on SW1',
        );
        final restored = SessionState.decode(state.encode());
        expect(restored.lastCaptureDevice, 'R1');
        expect(restored.lastCaptureEditPrompt, 'create vlan 20 on SW1');

        final res1 = PktFollowupResolver.resolve(
          'change its GigabitEthernet0/2 IP to 172.16.0.1/30',
          snap,
          lastDevice: restored.lastCaptureDevice,
        );
        expect(res1.resolvedPrompt, contains('R1'));
        final parsed1 = PktEditRequestParser.parse(res1.resolvedPrompt, snap);
        expect(parsed1, isNotNull);
        expect(parsed1!.fixes.single['device'], 'R1');

        final res2 = PktFollowupResolver.resolve(
          'do the same on SW2',
          snap,
          lastEditPrompt: restored.lastCaptureEditPrompt,
        );
        expect(res2.resolvedPrompt.toLowerCase(), contains('sw2'));
        final parsed2 = PktEditRequestParser.parse(res2.resolvedPrompt, snap);
        expect(parsed2, isNotNull);
        expect(parsed2!.fixes.single['device'], 'SW2');

        final res3 = PktFollowupResolver.resolve(
          'the rest of the PCs too',
          snap,
          lastDevice: 'PC1',
          lastEditPrompt: 'set PC1 IP to DHCP',
        );
        expect(res3.resolvedPrompt, contains('PC2'));
      },
    );

    test('goal recipes: central DHCP, OSPF everywhere, SSH safety & apply', () {
      final dir = Directory.systemTemp.createTempSync('netbuilder_adv_goal');
      addTearDown(() => dir.deleteSync(recursive: true));
      final pkt = buildMultiLanPkt(dir);
      final snap = auditAndSnap(pkt);

      final dhcpPlan = PktGoalRecipes.plan(
        'make all PCs get IPs automatically from SRV1',
        snap,
      );
      expect(dhcpPlan, isNotNull);
      expect(dhcpPlan!.fixes, isNotEmpty);
      expect(
        dhcpPlan.fixes.any(
          (f) =>
              f['device'] == 'SRV1' &&
              (f['server_service'] as Map?)?['action'] == 'dhcp_pool' &&
              (f['server_service'] as Map?)?['network'] == '192.168.20.0',
        ),
        isTrue,
      );
      expect(
        dhcpPlan.fixes.any(
          (f) =>
              f['device'] == 'R2' &&
              '${(f['fix_cli'] as List?)?.join(' ')}'.contains(
                'ip helper-address 192.168.10.5',
              ),
        ),
        isTrue,
      );
      expect(dhcpPlan.fixes.where((f) => f['host_port'] is Map).length, 2);

      final res = OnDevicePktFixer.applyFixes(
        sourcePath: pkt.path,
        fixes: dhcpPlan.fixes,
        outDir: Directory('${dir.path}/out'),
        outName: 'multi_lan.pkt',
      );
      expect(res['afterAudit'], isA<Map>());
      final afterSnap = PktAnalysisChat.snapshot(
        Map<String, dynamic>.from(res['afterAudit'] as Map),
        path: '${res['path']}',
        name: '${res['name']}',
      );
      final srvPools =
          ((afterSnap['devices'] as List).cast<Map>().firstWhere(
                (d) => d['name'] == 'SRV1',
              )['dhcpPools']
              as List);
      expect(srvPools.length, 2);

      final sshAsk = PktGoalRecipes.plan(
        'configure SSH across all routers',
        snap,
      );
      expect(sshAsk, isNotNull);
      expect(sshAsk!.fixes, isEmpty);
      expect(sshAsk.clarificationQuestion, contains('will not invent'));

      final sshReal = PktGoalRecipes.plan(
        'configure SSH across all routers with username admin secret LabPass123',
        snap,
      );
      expect(sshReal, isNotNull);
      expect(sshReal!.fixes.length, 2);

      final ospf = PktGoalRecipes.plan('enable OSPF across all routers', snap);
      expect(ospf, isNotNull);
      expect(ospf!.fixes.length, 2);
    });

    test(
      'deep packet-path reachability catches L2 VLAN, GW, transit, and routes',
      () {
        final analysisClean = {
          'name': 'clean.pkt',
          'path': '/tmp/clean.pkt',
          'devices': [
            {'name': 'PC1', 'type': 'pc'},
            {'name': 'PC2', 'type': 'pc'},
            {
              'name': 'SW1',
              'type': 'switch',
              'switchports': [
                {
                  'interface': 'FastEthernet0/1',
                  'mode': 'access',
                  'accessVlan': 10,
                },
                {
                  'interface': 'FastEthernet0/2',
                  'mode': 'access',
                  'accessVlan': 20,
                },
              ],
            },
          ],
          'interfaces': [
            {
              'device': 'PC1',
              'name': 'FastEthernet0',
              'ip': '192.168.10.10',
              'mask': '255.255.255.0',
              'status': 'up',
            },
            {
              'device': 'PC2',
              'name': 'FastEthernet0',
              'ip': '192.168.10.20',
              'mask': '255.255.255.0',
              'status': 'up',
            },
          ],
          'links': [
            {
              'a': 'PC1',
              'aIf': 'FastEthernet0',
              'b': 'SW1',
              'bIf': 'FastEthernet0/1',
            },
            {
              'a': 'SW1',
              'aIf': 'FastEthernet0/2',
              'b': 'PC2',
              'bIf': 'FastEthernet0',
            },
          ],
          'findings': const [],
        };

        final vlanReply = PktAnalysisChat.answer(
          'can PC1 ping PC2?',
          analysisClean,
        );
        expect(vlanReply, isNotNull);
        expect(vlanReply!.text, contains('VLAN'));
        expect(vlanReply.fixes, isNotEmpty);
        expect(vlanReply.fixes.single['device'], 'SW1');

        final dir = Directory.systemTemp.createTempSync('netbuilder_adv_l3');
        addTearDown(() => dir.deleteSync(recursive: true));
        final snap = auditAndSnap(buildMultiLanPkt(dir));
        final okReply = PktAnalysisChat.answer('can PC1 ping PC2?', snap);
        expect(okReply, isNotNull);
        expect(okReply!.text, contains('default gateways'));

        // Break return route on R2 and ensure reachability detects missing route + offers fix.
        final broken = Map<String, dynamic>.from(snap);
        broken['devices'] = [
          for (final raw in snap['devices'] as List)
            if ((raw as Map)['name'] == 'R2')
              {...raw, 'routes': const []}
            else
              raw,
        ];
        final routeReply = PktAnalysisChat.answer(
          "why can't PC1 ping PC2?",
          broken,
        );
        expect(routeReply, isNotNull);
        expect(routeReply!.text, contains('R2'));
        expect(routeReply.text, contains('return route'));
        expect(routeReply.fixes.single['device'], 'R2');
      },
    );

    test(
      'structural editing: add_device (auto-chained), add_link, remove_device, remove_link',
      () {
        final dir = Directory.systemTemp.createTempSync(
          'netbuilder_adv_struct',
        );
        addTearDown(() => dir.deleteSync(recursive: true));
        final pkt = buildMultiLanPkt(dir);
        final snap = auditAndSnap(pkt);

        final parsedAdd = PktEditRequestParser.parse(
          'add 2 more PCs to SW2',
          snap,
        );
        expect(parsedAdd, isNotNull);
        final resAdd = OnDevicePktFixer.applyFixes(
          sourcePath: pkt.path,
          fixes: parsedAdd!.fixes,
          outDir: Directory('${dir.path}/out'),
          outName: 'multi_lan.pkt',
        );
        final fixedBytes = File('${resAdd['path']}').readAsBytesSync();
        final fixedXml = String.fromCharCodes(decryptPkt(fixedBytes));
        final parsedPws = xml.XmlDocument.parse(
          fixedXml,
        ).findAllElements('PHYSICALWORKSPACE').first;
        final leafNames = parsedPws
            .findAllElements('NODE')
            .where((n) => n.getElement('TYPE')?.innerText.trim() == '6')
            .map((n) => n.getElement('NAME')?.innerText.trim())
            .toSet();
        expect(leafNames.contains('PC3'), isTrue);
        expect(leafNames.contains('PC4'), isTrue);

        final afterAudit = Map<String, dynamic>.from(
          resAdd['afterAudit'] as Map,
        );
        expect((afterAudit['devices'] as List).length, 9);
        expect((afterAudit['links'] as List).length, 8);

        // Chain a second structural op: remove PC4, reusing auto-chained path.
        final snap2 = PktAnalysisChat.snapshot(
          afterAudit,
          path: '${resAdd['path']}',
          name: '${resAdd['name']}',
        );
        final parsedRm = PktEditRequestParser.parse('remove PC4', snap2);
        expect(parsedRm, isNotNull);
        final resRm = OnDevicePktFixer.applyFixes(
          sourcePath: '${resAdd['path']}',
          fixes: parsedRm!.fixes,
          outDir: Directory('${dir.path}/out'),
          outName: '${resAdd['name']}',
        );
        final afterAudit2 = Map<String, dynamic>.from(
          resRm['afterAudit'] as Map,
        );
        expect((afterAudit2['devices'] as List).length, 8);
        expect((afterAudit2['links'] as List).length, 7);
      },
    );

    test('expanded troubleshooting flows and switch-neighbor help', () {
      expect(
        TroubleshootFlows.matchStart('ospf not forming neighbor'),
        'ospf-no-neighbor',
      );
      expect(
        TroubleshootFlows.matchStart('pc is getting 169.254 address'),
        'dhcp-apipa',
      );
      expect(
        TroubleshootFlows.matchStart('inter-vlan not working'),
        'vlan-trunk-broken',
      );
      expect(
        TroubleshootFlows.matchStart('nat not translating'),
        'nat-failing',
      );
      // Must NEVER hijack how-to / verification questions.
      expect(
        TroubleshootFlows.matchStart('how do I verify OSPF neighbors'),
        isNull,
      );
      expect(TroubleshootFlows.matchStart('how do I configure OSPF'), isNull);

      final startTurn = TroubleshootFlows.open('ospf-no-neighbor')!;
      final endTurn = TroubleshootFlowEngine.advance(
        startTurn.state,
        'interface not listed',
      );
      expect(endTurn.done, isTrue);
      expect(endTurn.fix, contains('router ospf'));

      final near = OfflineAssistantService.reply(
        rawText: 'how do I see the neighbors of a switch',
        normalized: 'how do i see the neighbors of a switch',
        target: 'packet-tracer',
      );
      expect(near.text, contains('show cdp neighbors'));
      expect(near.text, contains('show lldp neighbors'));

      final nonNet = OfflineAssistantService.reply(
        rawText: 'how do I set up an email marketing campaign',
        normalized: 'how do i set up an email marketing campaign',
        target: 'packet-tracer',
      );
      // Not networking: the scope decline, never a gap answer and never a
      // line about what the offline material covers.
      expect(nonNet.intent, 'offtopic');
      expect(nonNet.text.toLowerCase(), isNot(contains('offline material')));
    });
  });
}
