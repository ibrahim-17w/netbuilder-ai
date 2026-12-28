import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/services/pkt_semantic_verifier.dart';
import 'package:net_builder/services/request_understanding/saved_artifact_audit.dart';

NetworkIntent dhcpPlan() => NetworkIntent(
  projectName: 'Readback contract',
  routing: 'none',
  nodes: const [
    NetNode(
      name: 'R1',
      type: 'router',
      model: '2811',
      exactModel: true,
      serviceRules: {
        'dhcp': {
          'pools': [
            {
              'poolName': 'BRANCH',
              'network': '192.168.50.0',
              'mask': '255.255.255.0',
              'gateway': '192.168.50.1',
            },
          ],
        },
      },
    ),
    NetNode(name: 'SW1', type: 'switch', model: '2960'),
    NetNode(
      name: 'PC1',
      type: 'pc',
      serviceRules: {
        'addressing': {'mode': 'dhcp'},
      },
    ),
    NetNode(
      name: 'PC2',
      type: 'pc',
      serviceRules: {
        'addressing': {'mode': 'dhcp'},
      },
    ),
  ],
  links: const [
    NetLink(a: 'SW1', aIf: 'Fa0/1', b: 'R1', bIf: 'Fa0/0', cable: 'copper'),
    NetLink(a: 'SW1', aIf: 'Fa0/2', b: 'PC1', bIf: 'Fa0', cable: 'copper'),
    NetLink(a: 'SW1', aIf: 'Fa0/3', b: 'PC2', bIf: 'Fa0', cable: 'copper'),
  ],
  addressing: const [
    InterfaceAddr(node: 'R1', iface: 'Fa0/0', ipCidr: '192.168.50.1/24'),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'supported readback compares a known saved DHCP lab without launching it',
    () async {
      final out = await PktSemanticVerifier.audit(
        requested: dhcpPlan(),
        savedBytes: await File(
          'test/fixtures/labs/dhcp-correct.pkt',
        ).readAsBytes(),
      );
      expect(out.fileReadability, PktVerificationStatus.verified);
      expect(out.packetTracerLaunch, PktVerificationStatus.notVerified);
      expect(
        out.status,
        PktVerificationStatus.verified,
        reason: jsonEncode(out.toJson()),
      );
      final restored = PktSemanticReport.fromJson(
        jsonDecode(jsonEncode(out.toJson())) as Map<String, dynamic>,
      );
      expect(restored.toJson(), out.toJson());
    },
  );
  test(
    'a readable, saved lab still reports wrong gateway and non-DHCP client',
    () async {
      final out = await PktSemanticVerifier.audit(
        requested: dhcpPlan(),
        savedBytes: await File(
          'test/fixtures/labs/dhcp-incomplete.pkt',
        ).readAsBytes(),
      );
      expect(out.fileReadability, PktVerificationStatus.verified);
      expect(out.status, PktVerificationStatus.mismatch);
      final mismatches = out.checks.where(
        (r) => r.status == PktVerificationStatus.mismatch,
      );
      expect(
        mismatches.map((r) => r.label),
        containsAll([
          'R1: DHCP pool BRANCH: gateway',
          'PC2: DHCP client enabled',
        ]),
      );
    },
  );
  test(
    'readability, missing evidence and mismatches are three separate claims',
    () async {
      final bad = await PktSemanticVerifier.audit(
        requested: dhcpPlan(),
        savedBytes: Uint8List(0),
      );
      expect(bad.fileReadability, PktVerificationStatus.notVerified);
      expect(bad.status, PktVerificationStatus.notVerified);
      final plan = dhcpPlan().copyWith(
        addressing: const [
          InterfaceAddr(
            node: 'R1',
            iface: 'Fa0/0',
            ipCidr: '192.168.50.1/24',
            ip6Cidr: '2001:db8::1/64',
          ),
        ],
        vlans: [20],
        interfaces: const [
          InterfaceConfig(
            device: 'SW1',
            iface: 'Fa0/2',
            mode: 'trunk',
            nativeVlan: 20,
            trunkAllowedVlans: [20, 30],
          ),
        ],
        routingInstances: const [
          RoutingInstanceConfig(
            device: 'R1',
            protocol: 'ospf',
            processId: 4,
            ospfAreas: [1],
            staticRoutes: [
              StaticRouteConfig(
                prefix: '0.0.0.0',
                prefixLength: 0,
                nextHop: '192.168.50.253',
                administrativeDistance: 200,
              ),
            ],
          ),
        ],
      );
      final out = PktSemanticVerifier.compare(
        requested: plan,
        evidence: const SavedArtifactAudit({
          'mode': 'offline',
          'inventoryComplete': true,
          'linkCount': 3,
          'links': [
            {'a': 'R1', 'aIf': 'Fa0/0', 'b': 'SW1', 'bIf': 'Fa0/1'},
            {'a': 'SW1', 'aIf': 'Fa0/2', 'b': 'PC1', 'bIf': 'Fa0'},
            {'a': 'SW1', 'aIf': 'Fa0/3', 'b': 'PC2', 'bIf': 'Fa0'},
          ],
          'devices': [
            {
              'name': 'R1',
              'type': 'router',
              'model': '2811',
              'interfaces': [
                {'name': 'Fa0/0', 'ip': '192.168.50.1', 'maskObserved': false},
              ],
              'routes': [
                {'kind': 'ospf', 'processId': '4', 'area': '0.0.0.1'},
                {
                  'kind': 'static',
                  'network': '0.0.0.0',
                  'mask': '0.0.0.0',
                  'nextHop': '192.168.50.254',
                },
              ],
            },
            {
              'name': 'SW1',
              'type': 'switch',
              'model': '2960-24TT',
              'vlans': [20],
              'switchports': [
                {
                  'interface': 'FastEthernet0/2',
                  'mode': 'trunk',
                  'nativeVlan': 20,
                  'allowedVlans': [20, 30],
                },
              ],
            },
            {
              'name': 'PC1',
              'type': 'pc',
              'interfaces': [
                {'name': 'Fa0', 'dhcp': true},
              ],
            },
            {'name': 'PC2', 'type': 'pc'},
          ],
          'rawText': 'password SHOULD_NOT_LEAK',
        }),
      );
      expect(out.status, PktVerificationStatus.mismatch);
      PktVerificationStatus check(String k) =>
          out.checks.singleWhere((c) => c.label == k).status;
      expect(check('R1 Fa0/0: IPv4 address'), PktVerificationStatus.verified);
      expect(check('R1 Fa0/0: IPv4 prefix'), PktVerificationStatus.notVerified);
      expect(
        check('R1 Fa0/0: IPv6 address and prefix'),
        PktVerificationStatus.notVerified,
      );
      expect(
        check('SW1 Fa0/2: trunk allowed VLANs'),
        PktVerificationStatus.verified,
      );
      expect(check('R1: ospf area 1'), PktVerificationStatus.verified);
      expect(check('R1: IPv4 static route'), PktVerificationStatus.mismatch);
      expect(jsonEncode(out.toJson()), isNot(contains('SHOULD_NOT_LEAK')));
    },
  );
}
