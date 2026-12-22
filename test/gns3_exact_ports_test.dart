import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/adapters/gns3_adapter.dart';
import 'package:net_builder/widgets/gns3_cabling_preview.dart';

NetworkIntent plan({
  String left = 'Fa0/1',
  String right = 'FastEthernet0',
  List<NetLink>? links,
}) => NetworkIntent(
  projectName: 'classroom',
  nodes: const [
    NetNode(name: 'S', type: 'switch', model: '2960'),
    NetNode(name: 'P', type: 'pc', model: 'PC-PT'),
    NetNode(name: 'R', type: 'router', model: '2911'),
  ],
  links: links ?? [NetLink(a: 'S', aIf: left, b: 'P', bIf: right)],
);
void main() {
  test(
    'template profiles identify physical ports and export matches preview',
    () {
      final p = plan(
        links: const [
          NetLink(a: 'S', aIf: 'Fa0/8', b: 'P', bIf: 'Eth0'),
          NetLink(a: 'R', aIf: 'Gi0/1', b: 'S', bIf: 'Ethernet0'),
        ],
      );
      final v = Gns3Adapter.cablingPreview(p);
      expect(v['valid'], true);
      expect(v['links'][0]['a']['port_number'], 7);
      expect(v['links'][0]['b']['port_number'], 0);
      expect(v['links'][1]['a']['port_number'], 1);
      expect(v['links'][1]['b']['port_number'], 0);
      expect(Gns3Adapter.projectPayload(p)['cabling_preview'], v);
    },
  );
  test(
    'unmapped, stacked, duplicate or unknown endpoints produce zero HTTP calls',
    () async {
      for (final p in [
        plan(left: 'Gi1/0/1'),
        plan(left: 'Gi1/0/2'),
        plan(left: 'garbage0/1'),
        plan(left: 'Fa0/24'),
        plan(right: 'Fa7'),
        plan(
          links: const [
            NetLink(a: 'S', aIf: 'Fa0/1', b: 'P', bIf: 'Fa0'),
            NetLink(a: 'S', aIf: 'Ethernet0', b: 'R', bIf: 'Gi0/0'),
          ],
        ),
        plan(
          links: const [
            NetLink(a: 'missing', aIf: 'Fa0/1', b: 'P', bIf: 'Fa0'),
          ],
        ),
      ]) {
        var calls = 0;
        final report = await Gns3Adapter.push(
          p,
          endpoint: 'http://example.invalid',
          client: MockClient((_) async {
            calls++;
            return http.Response('', 500);
          }),
        );
        expect(calls, 0);
        expect(report, startsWith('FAIL cabling preflight'));
      }
    },
  );
  test('a mismatching advertised port inventory refuses ALL links', () async {
    var posted = 0;
    final p = plan(left: 'Fa0/8');
    final result = await Gns3Adapter.push(
      p,
      endpoint: 'http://example.invalid',
      client: MockClient((req) async {
        final path = req.url.path;
        if (path == '/v2/projects') {
          return http.Response('{"project_id":"p"}', 201);
        }
        if (path == '/v2/templates') {
          return http.Response(
            jsonEncode([
              for (final name in ['VPCS', 'Ethernet switch', 'c3725'])
                {
                  'name': name,
                  'template_id': name == 'Ethernet switch' ? 'sw' : name,
                },
            ]),
            200,
          );
        }
        if (path.contains('/templates/')) {
          return http.Response(
            jsonEncode({
              'node_id': path.split('/').last,
              'ports': [
                {'adapter_number': 0, 'port_number': 0},
              ],
            }),
            201,
          );
        }
        if (path.endsWith('/links')) posted++;
        return http.Response('unexpected', 500);
      }),
    );
    expect(result, contains('no links sent'));
    expect(posted, 0);
  });
  testWidgets(
    'both users and validator see exact mappings; invalid plan cannot push',
    (tester) async {
      var p = plan(left: 'Fa0/8');
      bool? accepted;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  accepted = await confirmGns3Cabling(context, p, 'local lab');
                },
                child: const Text('Preview'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Preview'));
      await tester.pumpAndSettle();
      expect(find.textContaining('adapter 0, port 7'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(accepted, false);
      p = plan(left: 'Gi1/0/1');
      await tester.tap(find.text('Preview'));
      await tester.pumpAndSettle();
      expect(find.text('Push to GNS3'), findsNothing);
      expect(find.textContaining('Gi1/0/1'), findsOneWidget);
    },
  );
}
