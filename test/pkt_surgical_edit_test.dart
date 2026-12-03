import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/pkt/on_device_pkt_builder.dart';
import 'package:net_builder/services/pkt/on_device_pkt_fixer.dart';
import 'package:net_builder/services/pkt/pkt_codec.dart';
import 'package:net_builder/services/pkt/pkt_edit_request_parser.dart';
import 'package:net_builder/services/pkt_analysis_chat.dart';
import 'package:net_builder/services/pkt_plan_import_service.dart';
import 'package:net_builder/services/validator_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  String routerBlock({
    required String name,
    required String ref,
    required List<String> lines,
    required List<({String ip, String mask, String power})> ports,
  }) =>
      '<DEVICE><ENGINE>'
      '<TYPE model="2911" customModel="">Router</TYPE>'
      '<NAME translate="true">$name</NAME>'
      '<SAVE_REF_ID>save-ref-id:$ref</SAVE_REF_ID>'
      '<RUNNINGCONFIG>${lines.map((l) => '<LINE>$l</LINE>').join()}</RUNNINGCONFIG>'
      '<STARTUPCONFIG>${lines.map((l) => '<LINE>$l</LINE>').join()}</STARTUPCONFIG>'
      '<MODULE><SLOT>'
      '${ports.map((p) => '<PORT><TYPE>eCopperGigabitEthernet</TYPE><IP>${p.ip}</IP><SUBNET>${p.mask}</SUBNET><POWER>${p.power}</POWER></PORT>').join()}'
      '</SLOT></MODULE>'
      '</ENGINE></DEVICE>';

  String switchBlock({
    required String name,
    required String ref,
    List<String> lines = const [],
  }) =>
      '<DEVICE><ENGINE>'
      '<TYPE model="2960-24TT" customModel="">Switch</TYPE>'
      '<NAME translate="true">$name</NAME>'
      '<SAVE_REF_ID>save-ref-id:$ref</SAVE_REF_ID>'
      '<RUNNINGCONFIG>${lines.map((l) => '<LINE>$l</LINE>').join()}</RUNNINGCONFIG>'
      '<VLANS/>'
      '<MODULE><SLOT>'
      '<PORT><TYPE>eCopperFastEthernet</TYPE><POWER>true</POWER></PORT>'
      '<PORT><TYPE>eCopperFastEthernet</TYPE><POWER>true</POWER></PORT>'
      '<PORT><TYPE>eCopperGigabitEthernet</TYPE><POWER>true</POWER></PORT>'
      '</SLOT></MODULE>'
      '</ENGINE></DEVICE>';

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
  }) =>
      '<DEVICE><ENGINE>'
      '<TYPE model="$model" customModel="">$type</TYPE>'
      '<NAME translate="true">$name</NAME>'
      '<SAVE_REF_ID>save-ref-id:$ref</SAVE_REF_ID>'
      '<RUNNINGCONFIG/>'
      '<GATEWAY>$gw</GATEWAY>'
      '<DNS_CLIENT><SERVER_IP/></DNS_CLIENT>'
      '<MODULE><SLOT>'
      '<PORT><TYPE>eCopperFastEthernet</TYPE><IP>$ip</IP><SUBNET>$mask</SUBNET>'
      '<PORT_GATEWAY>$gw</PORT_GATEWAY><PORT_DNS/><PORT_DHCP_ENABLE>$dhcp</PORT_DHCP_ENABLE><POWER>true</POWER></PORT>'
      '<PORT><TYPE>eBluetooth</TYPE></PORT>'
      '</SLOT></MODULE>$extra'
      '</ENGINE></DEVICE>';

  File writeSamplePkt(Directory dir) {
    final r1 = routerBlock(
      name: 'R1',
      ref: '1',
      lines: const [
        'hostname R1',
        'interface GigabitEthernet0/0',
        ' ip address 10.0.0.1 255.255.255.252',
        ' no shutdown',
        'exit',
        'interface GigabitEthernet0/1',
        ' ip address 192.168.1.1 255.255.255.0',
        ' no shutdown',
        'exit',
        'interface GigabitEthernet0/2',
        ' shutdown',
        'exit',
        'router ospf 1',
        ' network 10.0.0.0 0.0.0.3 area 0',
        ' network 192.168.1.0 0.0.0.255 area 0',
        'exit',
      ],
      ports: const [
        (ip: '10.0.0.1', mask: '255.255.255.252', power: 'true'),
        (ip: '192.168.1.1', mask: '255.255.255.0', power: 'true'),
        (ip: '', mask: '', power: 'false'),
      ],
    );
    // Out-of-order config on R2: Gi0/0, Gi0/2, Gi0/1 vs ports 0, 1, 2
    final r2 = routerBlock(
      name: 'R2',
      ref: '2',
      lines: const [
        'hostname R2',
        'interface GigabitEthernet0/0',
        ' ip address 10.0.0.2 255.255.255.252',
        ' no shutdown',
        'exit',
        'interface GigabitEthernet0/2',
        ' ip address 10.0.0.5 255.255.255.252',
        ' no shutdown',
        'exit',
        'interface GigabitEthernet0/1',
        ' ip address 192.168.2.1 255.255.255.0',
        ' no shutdown',
        'exit',
        'router ospf 1',
        ' network 10.0.0.0 0.0.0.3 area 0',
        ' network 10.0.0.4 0.0.0.3 area 0',
        ' network 192.168.2.0 0.0.0.255 area 0',
        'exit',
      ],
      ports: const [
        (ip: '10.0.0.2', mask: '255.255.255.252', power: 'true'),
        (ip: '192.168.2.1', mask: '255.255.255.0', power: 'true'),
        (ip: '10.0.0.5', mask: '255.255.255.252', power: 'true'),
      ],
    );
    // Partial router R3: 3 physical GigE ports, only 2 configured.
    final r3 = routerBlock(
      name: 'R3',
      ref: '3',
      lines: const [
        'hostname R3',
        'interface GigabitEthernet0/0',
        ' ip address 10.0.0.6 255.255.255.252',
        ' no shutdown',
        'exit',
        'interface GigabitEthernet0/1',
        ' ip address 192.168.3.1 255.255.255.0',
        ' no shutdown',
        'exit',
        'router ospf 1',
        ' network 10.0.0.4 0.0.0.3 area 0',
        ' network 192.168.3.0 0.0.0.255 area 0',
        'exit',
      ],
      ports: const [
        (ip: '10.0.0.6', mask: '255.255.255.252', power: 'true'),
        (ip: '192.168.3.1', mask: '255.255.255.0', power: 'true'),
        (ip: '', mask: '', power: 'false'),
      ],
    );

    final sw1 = switchBlock(name: 'SW1', ref: '4');
    final sw2 = switchBlock(name: 'SW2', ref: '5');
    final sw3 = switchBlock(name: 'SW3', ref: '6');

    final pcs = StringBuffer();
    pcs.write(
      hostBlock(
        name: 'PC1',
        ref: '10',
        ip: '192.168.1.10',
        mask: '255.255.255.0',
        gw: '192.168.1.1',
      ),
    );
    for (var i = 8; i <= 13; i++) {
      pcs.write(
        hostBlock(
          name: 'PC$i',
          ref: '${10 + i}',
          ip: '192.168.2.$i',
          mask: '255.255.255.0',
          gw: '192.168.2.1',
        ),
      );
    }
    pcs.write(
      hostBlock(
        name: 'PC14',
        ref: '30',
        ip: '192.168.3.10',
        mask: '255.255.255.0',
        gw: '192.168.3.1',
      ),
    );

    final srv1 = hostBlock(
      name: 'SRV1',
      ref: '40',
      ip: '192.168.1.17',
      mask: '255.255.255.0',
      gw: '192.168.1.1',
      model: 'Server-PT',
      type: 'Server',
      extra:
          '<DHCP_SERVERS><ASSOCIATED_PORTS><ASSOCIATED_PORT><NAME>FastEthernet0</NAME>'
          '<DHCP_SERVER><ENABLED>1</ENABLED><POOLS><POOL><NAME>LAN</NAME>'
          '<NETWORK>192.168.1.0</NETWORK><MASK>255.255.255.0</MASK>'
          '<DEFAULT_ROUTER>192.168.1.1</DEFAULT_ROUTER><START_IP>192.168.1.100</START_IP>'
          '<END_IP>192.168.1.254</END_IP><DNS_SERVER>192.168.1.1</DNS_SERVER></POOL></POOLS>'
          '</DHCP_SERVER></ASSOCIATED_PORT></ASSOCIATED_PORTS></DHCP_SERVERS>'
          '<DNS_SERVER><ENABLED>0</ENABLED><NAMESERVER-DATABASE/></DNS_SERVER>'
          '<HTTP_SERVER><ENABLED>0</ENABLED></HTTP_SERVER>'
          '<HTTPS_SERVER><HTTPSENABLED>0</HTTPSENABLED></HTTPS_SERVER>'
          '<IOX_SEVICE><HTTPSENABLED>1</HTTPSENABLED></IOX_SEVICE>',
    );

    const links =
        '<LINK><FROM>save-ref-id:1</FROM><PORT>GigabitEthernet0/0</PORT><TO>save-ref-id:2</TO><PORT>GigabitEthernet0/0</PORT><TYPE>eCopper</TYPE></LINK>'
        '<LINK><FROM>save-ref-id:2</FROM><PORT>GigabitEthernet0/2</PORT><TO>save-ref-id:3</TO><PORT>GigabitEthernet0/0</PORT><TYPE>eCopper</TYPE></LINK>'
        '<LINK><FROM>save-ref-id:1</FROM><PORT>GigabitEthernet0/1</PORT><TO>save-ref-id:4</TO><PORT>GigabitEthernet0/1</PORT><TYPE>eCopper</TYPE></LINK>'
        '<LINK><FROM>save-ref-id:2</FROM><PORT>GigabitEthernet0/1</PORT><TO>save-ref-id:5</TO><PORT>GigabitEthernet0/1</PORT><TYPE>eCopper</TYPE></LINK>'
        '<LINK><FROM>save-ref-id:3</FROM><PORT>GigabitEthernet0/1</PORT><TO>save-ref-id:6</TO><PORT>GigabitEthernet0/1</PORT><TYPE>eCopper</TYPE></LINK>'
        '<LINK><FROM>save-ref-id:4</FROM><PORT>FastEthernet0/1</PORT><TO>save-ref-id:10</TO><PORT>FastEthernet0</PORT><TYPE>eCopper</TYPE></LINK>'
        '<LINK><FROM>save-ref-id:4</FROM><PORT>FastEthernet0/2</PORT><TO>save-ref-id:40</TO><PORT>FastEthernet0</PORT><TYPE>eCopper</TYPE></LINK>'
        '<LINK><FROM>save-ref-id:5</FROM><PORT>FastEthernet0/1</PORT><TO>save-ref-id:18</TO><PORT>FastEthernet0</PORT><TYPE>eCopper</TYPE></LINK>'
        '<LINK><FROM>save-ref-id:5</FROM><PORT>FastEthernet0/2</PORT><TO>save-ref-id:19</TO><PORT>FastEthernet0</PORT><TYPE>eCopper</TYPE></LINK>'
        '<LINK><FROM>save-ref-id:5</FROM><PORT>FastEthernet0/3</PORT><TO>save-ref-id:20</TO><PORT>FastEthernet0</PORT><TYPE>eCopper</TYPE></LINK>'
        '<LINK><FROM>save-ref-id:5</FROM><PORT>FastEthernet0/4</PORT><TO>save-ref-id:21</TO><PORT>FastEthernet0</PORT><TYPE>eCopper</TYPE></LINK>'
        '<LINK><FROM>save-ref-id:5</FROM><PORT>FastEthernet0/5</PORT><TO>save-ref-id:22</TO><PORT>FastEthernet0</PORT><TYPE>eCopper</TYPE></LINK>'
        '<LINK><FROM>save-ref-id:5</FROM><PORT>FastEthernet0/6</PORT><TO>save-ref-id:23</TO><PORT>FastEthernet0</PORT><TYPE>eCopper</TYPE></LINK>'
        '<LINK><FROM>save-ref-id:6</FROM><PORT>FastEthernet0/1</PORT><TO>save-ref-id:30</TO><PORT>FastEthernet0</PORT><TYPE>eCopper</TYPE></LINK>';

    final xml =
        '<PACKETTRACER5><NETWORK><DEVICES>'
        '$r1$r2$r3$sw1$sw2$sw3${pcs.toString()}$srv1'
        '</DEVICES><LINKS>$links</LINKS></NETWORK></PACKETTRACER5>';
    final file = File('${dir.path}${Platform.pathSeparator}lab.pkt');
    file.writeAsBytesSync(encryptPkt(xml), flush: true);
    return file;
  }

  Map<String, dynamic> snapshotFor(File file) {
    final report = OnDevicePktBuilder.auditReport(
      Uint8List.fromList(file.readAsBytesSync()),
      path: file.path,
    );
    return PktAnalysisChat.snapshot(report, path: file.path, name: 'lab.pkt');
  }

  test(
    'modifies out-of-order R2 and partial R3 interfaces accurately without swapping',
    () {
      final dir = Directory.systemTemp.createTempSync('pkt_surgical_router_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = writeSamplePkt(dir);
      final snap = snapshotFor(file);

      final parsedR2 = PktEditRequestParser.parse(
        'chng R2 g0/1 ip to 192.168.20.1/24 and add dhcp relay pointing to SRV1 on R2 Gi0/1',
        snap,
      );
      expect(parsedR2, isNotNull);
      final parsedR3 = PktEditRequestParser.parse(
        'set R3 gi0/1 ip to 192.168.30.1/24',
        snap,
      );
      expect(parsedR3, isNotNull);
      final parsedR1Shut = PktEditRequestParser.parse('no shut R1 Gi0/2', snap);
      expect(parsedR1Shut, isNotNull);

      final outDir = Directory('${dir.path}${Platform.pathSeparator}out');
      final res = OnDevicePktFixer.applyFixes(
        sourcePath: file.path,
        fixes: [...parsedR2!.fixes, ...parsedR3!.fixes, ...parsedR1Shut!.fixes],
        outDir: outDir,
      );
      expect(res['verification']['verified'], isTrue);

      final afterFile = File('${res['path']}');
      final afterBytes = Uint8List.fromList(afterFile.readAsBytesSync());
      final audit = OnDevicePktBuilder.auditReport(
        afterBytes,
        path: afterFile.path,
      );
      final byName = {
        for (final d in (audit['devices'] as List).cast<Map>())
          '${d['name']}': d,
      };

      final r2Ifs = (byName['R2']!['interfaces'] as List).cast<Map>();
      expect(
        r2Ifs.firstWhere((i) => i['name'] == 'GigabitEthernet0/1')['ip'],
        '192.168.20.1',
      );
      expect(
        r2Ifs.firstWhere((i) => i['name'] == 'GigabitEthernet0/2')['ip'],
        '10.0.0.5',
      );

      final r3Ifs = (byName['R3']!['interfaces'] as List).cast<Map>();
      expect(
        r3Ifs.firstWhere((i) => i['name'] == 'GigabitEthernet0/1')['ip'],
        '192.168.30.1',
      );

      final r1Ifs = (byName['R1']!['interfaces'] as List).cast<Map>();
      expect(
        r1Ifs.firstWhere((i) => i['name'] == 'GigabitEthernet0/2')['status'],
        'up',
      );

      final xmlAfter = String.fromCharCodes(decryptPkt(afterBytes));
      expect(xmlAfter, contains('ip helper-address 192.168.1.17'));
    },
  );

  test('switches PC8-PC13 to DHCP, configures helper + pool + DNS + HTTPS cleanly', () {
    final dir = Directory.systemTemp.createTempSync('pkt_surgical_multi_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = writeSamplePkt(dir);
    final snap = snapshotFor(file);

    final parsed = PktEditRequestParser.parse(
      'can you switch PC8-PC13 to dhcp and add dhcp relay pointing to SRV1 on R2 Gi0/1 '
      'and add dhcp pool LAN2 192.168.2.0/24 start 192.168.2.100 gateway 192.168.2.1 on SRV1 '
      'and add dns record web.lab.test 192.168.1.17 on SRV1 '
      'and enable https on SRV1?',
      snap,
    );
    expect(parsed, isNotNull);
    expect(parsed!.fixes.length, 10); // 6 PCs + R2 + 3 SRV1 ops

    final outDir = Directory('${dir.path}${Platform.pathSeparator}out');
    final res = OnDevicePktFixer.applyFixes(
      sourcePath: file.path,
      fixes: parsed.fixes,
      outDir: outDir,
    );
    expect(res['verification']['verified'], isTrue);

    final afterBytes = Uint8List.fromList(
      File('${res['path']}').readAsBytesSync(),
    );
    final audit = OnDevicePktBuilder.auditReport(afterBytes);
    final byName = {
      for (final d in (audit['devices'] as List).cast<Map>()) '${d['name']}': d,
    };

    // Untouched PC1 & R1 remain unchanged.
    expect(
      ((byName['PC1']!['interfaces'] as List).cast<Map>()).first['ip'],
      '192.168.1.10',
    );
    expect(
      ((byName['PC8']!['interfaces'] as List).cast<Map>()).first['dhcp'],
      isTrue,
    );

    // Leaf <DNS_SERVER> in existing LAN pool must NOT have been turned into <ENABLED>.
    final srv1 = byName['SRV1']!;
    expect((srv1['dhcpPools'] as List).length, 2);
    expect(srv1['services'], containsAll(['dhcp', 'dns', 'https']));

    // Re-importing the modified .pkt produces 0 validator errors and 0 warnings!
    final reimported = PktPlanImportService.fromBytes(afterBytes);
    final pc8 = reimported.intent.nodes.firstWhere((n) => n.name == 'PC8');
    expect(pc8.serviceRules['addressing'], {'mode': 'dhcp'});
    final srvNode = reimported.intent.nodes.firstWhere((n) => n.name == 'SRV1');
    expect(srvNode.services, containsAll(['dhcp', 'dns', 'http']));
    expect(srvNode.services, isNot(contains('https')));

    final issues = ValidatorService.validate(
      reimported.intent,
      target: 'packet-tracer',
    );
    expect(
      issues.where((i) => i.severity == 'error' || i.severity == 'warning'),
      isEmpty,
      reason: issues.map((i) => '${i.severity}: ${i.message}').join('\n'),
    );
  });

  test(
    'supports switch VLANs/trunks, static host edits, and peer-scoped groups',
    () {
      final dir = Directory.systemTemp.createTempSync('pkt_surgical_sw_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = writeSamplePkt(dir);
      final snap = snapshotFor(file);

      final parsed = PktEditRequestParser.parse(
        'create vlan 20 name Staff on SW1 and put SW1 Fa0/1 in vlan 20 '
        'and make SW1 Gi0/1 trunk allowed vlan 10,20 '
        'and set PC14 ip to 192.168.3.50/24 gateway 192.168.3.1 dns SRV1 '
        'and switch all PCs on SW2 to dhcp '
        'and add default route via 10.0.0.5 on R3',
        snap,
      );
      expect(parsed, isNotNull);

      final res = OnDevicePktFixer.applyFixes(
        sourcePath: file.path,
        fixes: parsed!.fixes,
        outDir: Directory('${dir.path}${Platform.pathSeparator}out'),
      );
      final afterBytes = Uint8List.fromList(
        File('${res['path']}').readAsBytesSync(),
      );
      final reimported = PktPlanImportService.fromBytes(afterBytes);
      expect(reimported.intent.vlans, contains(20));

      final pc14Addr = reimported.intent.addressing.firstWhere(
        (a) => a.node == 'PC14',
      );
      expect(pc14Addr.ipCidr, '192.168.3.50/24');

      final pc8 = reimported.intent.nodes.firstWhere((n) => n.name == 'PC8');
      expect(pc8.serviceRules['addressing'], {'mode': 'dhcp'});

      final xmlAfter = String.fromCharCodes(decryptPkt(afterBytes));
      expect(xmlAfter, contains('ip route 0.0.0.0 0.0.0.0 10.0.0.5'));
      expect(xmlAfter, contains('<PORT_DNS>192.168.1.17</PORT_DNS>'));
      expect(xmlAfter, contains('switchport mode trunk'));
    },
  );
}
