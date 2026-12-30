import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:net_builder/services/file_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:net_builder/screens/expand_department.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/screens/network_studio_screen.dart';
import 'package:net_builder/services/network_report.dart';
import 'package:net_builder/services/cli_script.dart';
import 'package:net_builder/services/department_expansion.dart';
import 'package:net_builder/services/local_campus_extension.dart';
import 'package:net_builder/services/offline_service_checks.dart';
import 'package:net_builder/l10n/localized_label.dart';
import 'package:net_builder/services/network_studio.dart';
import 'package:net_builder/services/device_cli_simulator.dart';
import 'package:net_builder/services/adapters/cisco_adapter.dart';

import 'package:net_builder/services/routed_branch_vlan_lab.dart';
import 'package:net_builder/services/project_checks.dart';
import 'package:net_builder/services/offline_check_repair.dart';
import 'package:net_builder/services/topology_reasoner.dart';

class _Scripts extends PluginFileDialogs {
  Uint8List? data;
  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    String? dialogTitle,
    String? mimeType,
  }) async {
    data = bytes;
    return Uri.file(fileName);
  }

  @override
  Future<PickedFile?> pickFile({
    String? dialogTitle,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
  }) async => PickedFile.memory(name: 'R1.cfg', bytes: data);
}

void main() {
  test('route repair restores return path and protects explicit denial', () {
    final good = RoutedBranchVlanLab.draft(
      'Lab',
      "Draft two routed branches with 3 PCs at the north branch and 4 at the south branch. Both access networks use VLAN 10, but their broadcasts must stay local. Assign independent IPv4 LAN subnets from 172.20.1.0/24 and a separate /30 router link. Use static routes both ways. Don't collapse the two branches into one LAN and don't export.",
    )!;
    final broken = good.copyWith(
      routingInstances: [
        good.routingInstances.first,
        good.routingInstances.last.copyWith(staticRoutes: []),
      ],
    );
    final row = ProjectChecks.create(broken, 'PC-North-1', 'PC-South-1');
    final trace = TopologyReasoner.explain(
      plan: broken,
      from: row.source,
      to: row.destination,
      target: '',
    );
    final alternatives = OfflineCheckRepair.alternatives(broken, [row], row);
    expect(
      alternatives,
      isNotEmpty,
      reason: trace.ladder.map((s) => s.detail).join('\n'),
    );
    expect(alternatives.first.device, 'R-South');
    final both = good.copyWith(
      routingInstances: [
        for (final table in good.routingInstances)
          table.copyWith(staticRoutes: []),
      ],
    );
    final fix = OfflineCheckRepair.alternatives(both, [row], row).first;
    expect(
      fix.plan.routingInstances.every((t) => t.staticRoutes.isNotEmpty),
      true,
    );
    final ospf = good.copyWith(
      routing: 'ospf',
      routingInstances: [
        for (final (index, table) in good.routingInstances.indexed)
          RoutingInstanceConfig(
            device: table.device,
            protocol: 'ospf',
            processId: 1,
            ospfAreas: [index],
            ospfInterfaceAreas: {
              for (final addr in good.addressing.where(
                (a) => a.node == table.device,
              ))
                addr.iface: index,
            },
          ),
      ],
    );
    final fixes = OfflineCheckRepair.alternatives(ospf, [row], row);
    expect(fixes.map((fix) => fix.after), contains('OSPF area 0'));
    final deny = ProjectChecks.create(
      broken,
      row.destination,
      row.source,
      allow: false,
    );
    expect(OfflineCheckRepair.alternatives(broken, [row, deny], row), isEmpty);
  });
  test('English and Arabic expansion review inputs', () {
    final a = readExpansion(
      'Add a fourth department with 25 computers, two printers and Wi-Fi. Give it its own VLAN and DHCP pool.',
    );
    expect(a?.count, '25');
    expect(a?.printers, '2');
    final b = readExpansion('ضيف قسم الدعم فيه ٢٥ كمبيوتر و٢ طابعات VLAN ٣٠');
    expect(b?.site, 'الدعم');
    expect(b?.count, '25');
    expect(b?.vlan, '30');
    expect(readExpansion('Do not add a department with 4 PCs'), isNull);
  });
  const p = NetworkIntent(
    projectName: 'Campus',
    nodes: [
      NetNode(name: 'R1', type: 'router', model: '2911'),
      NetNode(name: 'AP1', type: 'wireless'),
      NetNode(name: 'AP2', type: 'wireless'),
      NetNode(name: 'Client', type: 'laptop'),
    ],
    addressing: [
      InterfaceAddr(
        node: 'R1',
        iface: 'GigabitEthernet0/0',
        ipCidr: '10.1.1.1/24',
      ),
      InterfaceAddr(
        node: 'R1',
        iface: 'GigabitEthernet0/1',
        ipCidr: '10.1.2.1/24',
      ),
    ],
    vlans: [10, 20],
  );
  testWidgets('const labels follow app language', (tester) async {
    for (final locale in ['ar', 'en']) {
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(locale),
          supportedLocales: const [Locale('en'), Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const Scaffold(body: LocalizedLabel('Save', 'حفظ')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(locale == 'ar' ? 'حفظ' : 'Save'), findsOneWidget);
    }
  });
  test('service repair checks the selected provider', () {
    const initial = NetworkIntent(
      projectName: 'Studio',
      nodes: [NetNode(name: 'R1', type: 'router', model: '2911')],
    );
    final lab = DepartmentExpansion.build(
      ExpansionProposal.prepare(initial, 'Lab', '2')!,
      dhcp: false,
    ).plan;
    final host = lab.nodes.firstWhere((n) => n.type == 'pc').name;
    final fixed = ServiceEdits.dhcp(lab, host, 'R1');
    expect(
      checkOfflineService(
        plan: fixed,
        source: host,
        target: 'R1',
        service: OfflineService.dhcp,
      ).evidence,
      OfflineEvidence.modeled,
    );
    expect(lab.nodes.first.services, isNot(contains('dhcp')));
    final web = p.copyWith(
      nodes: [
        ...p.nodes,
        const NetNode(
          name: 'Web',
          type: 'server',
          serviceRules: {
            'http': {'on': false, 'page': 'index'},
          },
        ),
      ],
    );
    final enabled = ServiceEdits.http(web, 'Web').nodes.last;
    expect(enabled.serviceRules['http'], {'on': true, 'page': 'index'});
    expect(enabled.services, contains('http'));
  });
  test('script previews isolated plan and resumes terminal', () async {
    final result = await CliScript.simulate(
      p,
      'R1',
      'enable\nconfigure terminal\ninterface g0/0\ndescription Library\nexit\nend\nshow running-config',
    );
    expect(result.errors, 0, reason: result.transcript);
    expect(
      result.session.intent.interfaceConfigFor('R1', 'g0/0')?.description,
      'Library',
    );
    expect(
      result.session.handle('show running-config').lines.join('\n'),
      contains('Library'),
    );
    expect(p.interfaces, isEmpty);
    final bad = CliScript.run(
      p,
      'R1',
      'interface g0/0\nshutdown\nnot-a-command',
    );
    expect(bad.errors, greaterThan(0));
    expect(p.interfaces, isEmpty);
    final secret = CliScript.run(p, 'R1', 'enable secret example-only');
    expect(secret.errors, 1);
    expect(secret.transcript, isNot(contains('example-only')));
  });
  test('repair batch addresses independent admin expectations', () async {
    final broken = p.copyWith(
      interfaces: [
        for (final port in ['g0/0', 'g0/1'])
          InterfaceConfig(device: 'R1', iface: port, shutdown: true),
      ],
    );
    final rows = [
      for (final port in ['g0/0', 'g0/1'])
        ProjectCheck(
          id: port,
          kind: 'interface_admin',
          name: port,
          source: 'R1',
          destination: port,
        ),
    ];
    final fix = await OfflineCheckRepair.batch(broken, rows);
    expect(
      fix!.plan.interfaces.every((port) => port.shutdown == false),
      isTrue,
    );
    expect(broken.interfaces.every((port) => port.shutdown == true), isTrue);
    expect(fix.evidence.length, 2);
  });
  test('co-channel interference, separation and measured calibration', () {
    final env = RadioEnvironment();
    const aps = {'AP1': Offset(0, 0), 'AP2': Offset(100, 0)};
    const pt = Offset(50, 0);
    env.radios['AP1'] = (mhz: 2412, power: 15, utilization: .5);
    env.radios['AP2'] = env.radios['AP1']!;
    expect(env.sample(aps, pt)['AP1']!.margin, isNegative);
    env.radios['AP2'] = (mhz: 2462, power: 15, utilization: .5);
    expect(env.sample(aps, pt)['AP1']!.margin, isPositive);
    env.record('AP1', pt, -86);
    final restored = RadioEnvironment.load(
      NetworkIntent.fromJson(env.save(p).toPlannerJson()),
    );
    expect(restored.sample(aps, pt)['AP1']!.dbm, -86);
    expect(restored.sample(aps, pt)['AP2']!.margin, isPositive);
  });
  test('explicit SSID and VLAN beat proximity', () {
    var plan = RadioPlan.assign(p, 'AP1', 'Staff', 'wpa2', 10);
    plan = RadioPlan.assign(plan, 'AP2', 'Guest', 'wpa2', 20);
    plan = RadioPlan.assign(plan, 'Client', 'Staff', 'wpa2', 10);
    const pos = {
      'AP1': Offset(180, 0),
      'AP2': Offset(40, 0),
      'Client': Offset.zero,
    };
    expect(RadioPlan.estimate(plan, pos)['Client']?.ap, 'AP1');
    final env = RadioEnvironment();
    env.partitions.add((
      a: const Offset(90, -20),
      b: const Offset(90, 20),
      loss: 20.0,
    ));
    final saved = NetworkIntent.fromJson(env.save(plan).toPlannerJson());
    expect(saved.buildRevision, isNot(plan.buildRevision));
    expect(RadioPlan.estimate(saved, pos)['Client'], isNull);
    expect(
      env.level(Offset.zero, const Offset(180, 0)),
      closeTo(env.level(const Offset(0, 30), const Offset(180, 30)) - 20, .001),
    );
    expect(RadioPlan.estimate(plan, pos, walls: 6)['Client'], isNull);
  });
  test('directional ACL exports and clears', () {
    final a = p.addressing.first, b = p.addressing.last;
    final plan = ServicePolicy.set(p, a, b, 'HTTPS', 'deny');
    expect(
      CiscoAdapter.render(plan)['R1'],
      contains('deny tcp 10.1.1.0 0.0.0.255 10.1.2.0 0.0.0.255 eq 443'),
    );
    expect(ServicePolicy.decision(plan, b, a, 'HTTPS'), isNull);
    final reset = ServicePolicy.set(plan, a, b, 'HTTPS', null);
    expect(
      CiscoAdapter.render(reset)['R1'],
      isNot(contains('ip access-group')),
    );
  });
  test('domain and relay survive serialization', () {
    final cli = DeviceCliSession(intent: p, deviceName: 'R1');
    for (final cmd in [
      'enable',
      'configure terminal',
      'ip name-server 10.1.2.53',
      'ip domain-name lab.test',
      'interface g0/0',
      'bandwidth 1024',
      'ip helper-address 10.1.2.50',
    ]) {
      cli.handle(cmd);
    }
    final copy = NetworkIntent.fromJson(cli.intent.toPlannerJson());
    final config = CiscoAdapter.render(copy)['R1']!;
    expect(config, contains('ip name-server 10.1.2.53'));
    expect(config, contains('bandwidth 1024'));
    expect(config, contains('ip domain-name lab.test'));
    expect(config, contains('ip helper-address 10.1.2.50'));
  });
  test(
    'DNS correction preserves other records and requires a known address',
    () {
      final base = p.copyWith(
        nodes: [
          ...p.nodes,
          const NetNode(
            name: 'S',
            type: 'server',
            serviceRules: {
              'dns': {
                'records': [
                  {'name': 'old.lab', 'address': '10.1.1.1'},
                ],
              },
            },
          ),
        ],
      );
      final plan = ServiceEdits.dns(base, 'S', 'New.lab', '10.1.2.1');
      final dns = plan.nodes.last.serviceRules['dns'];
      expect(dns['records'].length, 2);
      expect(dns['records'].last['name'], 'new.lab');
      expect(
        () => ServiceEdits.dns(plan, 'S', 'other.lab', '192.0.2.88'),
        throwsFormatException,
      );
    },
  );
  test('PDF exports bilingual report', () async {
    final bytes = await NetworkReport.render(
      p,
      arabic: true,
      costs: {'2911': 10},
    );
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });
  testWidgets('studio applies reviewed changes back to the editor', (
    tester,
  ) async {
    NetworkIntent? applied;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                applied = await Navigator.push<NetworkIntent>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const NetworkStudioScreen(
                      original: p,
                      positions: {},
                      history: [],
                    ),
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Expand network'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Arts');
    await tester.enterText(find.byType(TextFormField).at(1), '٥');
    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();
    expect(applied, isNull);
    await tester.tap(find.text('Use expansion'));
    await tester.pumpAndSettle();
    expect(applied, isNull);
    await tester.tap(find.text('Apply draft'));
    await tester.pumpAndSettle();
    expect(
      applied!.nodes.where((n) => n.siteId == 'Arts' && n.type == 'pc').length,
      5,
    );
  });
  testWidgets('manual IOS file saves and reopens arbitrary text', (
    tester,
  ) async {
    final files = _Scripts();
    final previous = FileDialogs.instance;
    FileDialogs.instance = files;
    addTearDown(() => FileDialogs.instance = previous);
    await tester.pumpWidget(
      const MaterialApp(
        home: NetworkStudioScreen(original: p, positions: {}, history: []),
      ),
    );
    await tester.tap(find.text('Terminals').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('R1').first);
    await tester.pumpAndSettle();
    final open = find.text('Edit or open a local .cfg file');
    await tester.tap(open);
    await tester.pumpAndSettle();
    const script = '! lab\ninterface Loopback10\n description Example\nend';
    await tester.enterText(find.byType(TextField).last, script);
    await tester.tap(find.byIcon(Icons.save_as));
    await tester.pumpAndSettle();
    expect(utf8.decode(files.data!), script);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(open);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.folder_open));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller!.text,
      script,
    );
  });
  for (final lang in ['ar', 'en']) {
    testWidgets('studio phone sections $lang', (tester) async {
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(lang),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const NetworkStudioScreen(
            original: p,
            positions: {},
            history: [],
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final label
          in lang == 'en'
              ? [
                  'Wireless',
                  'Policies',
                  'Terminals',
                  'Diagnose',
                  'Learn',
                  'Export',
                ]
              : ['لاسلكي', 'السياسات', 'الطرفيات', 'تشخيص', 'تعلّم', 'تصدير']) {
        final item = find.text(label).first;
        await tester.ensureVisible(item);
        await tester.pumpAndSettle();
        await tester.tap(item);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  }
}
