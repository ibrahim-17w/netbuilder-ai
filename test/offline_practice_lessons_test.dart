import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/labs_screen.dart';
import 'package:net_builder/services/labs/offline_practice_lessons.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:provider/provider.dart';

class _Preferences extends MemoryService {
  @override
  Future<String?> readPref(String key) async => null;
}

void main() {
  test(
    'DHCP DORA assigns only on the matching scope, then reaches exhaustion',
    () {
      final lab = DhcpWalkthrough();
      expect(
        lab.request('PC-A', matchingScope: false, oneAddress: true).outcome,
        DhcpOutcome.wrongScope,
      );
      expect(lab.leases, isEmpty);
      final run = lab.request('PC-A', matchingScope: true, oneAddress: true);
      expect(run.frames, [
        DhcpFrame.discover,
        DhcpFrame.offer,
        DhcpFrame.request,
        DhcpFrame.ack,
      ]);
      expect(lab.leases.single.address, '192.0.2.100');
      expect(
        lab.request('PC-B', matchingScope: true, oneAddress: true).outcome,
        DhcpOutcome.exhausted,
      );
      expect(lab.leases.single.client, 'PC-A');
    },
  );

  test('lease renew keeps address; release and aging allow real reuse', () {
    final lab = DhcpWalkthrough();
    lab.request('PC-A', matchingScope: true, oneAddress: true);
    expect(lab.request('PC-A', matchingScope: true, oneAddress: true).frames, [
      DhcpFrame.renew,
      DhcpFrame.ack,
    ]);
    expect(lab.release('PC-A').outcome, DhcpOutcome.released);
    expect(
      lab.request('PC-B', matchingScope: true, oneAddress: true).ip,
      '192.0.2.100',
    );
    lab.advance();
    expect(lab.leases, isEmpty);
    expect(lab.time, 60);
    expect(
      lab.request('PC-C', matchingScope: true, oneAddress: true).outcome,
      DhcpOutcome.assigned,
    );
    lab.reset();
    expect(lab.leases, isEmpty);
    expect(lab.time, 0);
  });

  test(
    'IPv6 solicits the exact multicast group; cached repeat is echo-only',
    () {
      final lab = NeighborWalkthrough();
      final a = lab.ping(NeighborWalkthrough.targets.first);
      expect(a.before, isEmpty);
      expect(a.group, 'ff02::1:ff00:b');
      expect(a.frames, NeighborFrame.values);
      final b = lab.ping(NeighborWalkthrough.targets.first);
      expect(b.before, a.after);
      expect(b.frames, [NeighborFrame.echoRequest, NeighborFrame.echoReply]);
      final c = lab.ping(NeighborWalkthrough.targets.last);
      expect(c.group, 'ff02::1:ff00:10c');
      expect(c.frames.first, NeighborFrame.solicit);
      expect(a.after, hasLength(1));
      expect(c.after, hasLength(2));
      lab.reset();
      expect(lab.cache, isEmpty);
    },
  );

  test(
    'same seed recreates both faults; all varieties grade independently',
    () {
      for (var seed = 0; seed < 8; seed++) {
        final a = SeededFaultLab(seed), b = SeededFaultLab(seed);
        expect(
          (a.linkFault, a.ipFault, a.gateway, a.clientCidr),
          (b.linkFault, b.ipFault, b.gateway, b.clientCidr),
        );
        expect(a.grade(), (link: false, address: false, localPing: false));
        a.plugged = true;
        a.enabled = true;
        expect(a.grade(), (link: true, address: false, localPing: false));
        a.gateway = a.routerIp;
        a.clientCidr = a.routerIp;
        expect(
          a.grade().address,
          false,
          reason: 'the gateway IP cannot also be the host IP',
        );
        a.clientCidr = '10.12.${a.octet}.11/24';
        a.enabled = false;
        expect(a.grade(), (link: false, address: true, localPing: false));
        a.enabled = true;
        expect(a.grade(), (link: true, address: true, localPing: true));
        expect(SeededFaultLab(seed).grade(), (
          link: false,
          address: false,
          localPing: false,
        ));
      }
    },
  );

  testWidgets(
    'real Practice navigation opens DHCP, IPv6, and reproducible lab',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1450);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ChangeNotifierProvider<MemoryService>.value(
          value: _Preferences(),
          child: MaterialApp(
            home: Scaffold(body: LabsScreen(onUseBrief: (_, _) {})),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String text) async {
        final f = find.text(text).first;
        await tester.ensureVisible(f);
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      Future<void> back() async {
        await tester.pageBack();
        await tester.pumpAndSettle();
      }

      await tap('Interactive break-fix labs');
      await tap('DHCP Lease Walkthrough');
      await tap('Request or renew lease');
      expect(find.text('Lease assigned'), findsOneWidget);
      expect(find.textContaining('Discover:'), findsOneWidget);
      await back();
      await tap('IPv6 Neighbor Discovery');
      await tap('Simulate IPv6 ping');
      expect(find.textContaining('ff02::1:ff00:b'), findsOneWidget);
      await tap('Simulate IPv6 ping');
      expect(find.text('Warm cache: solicitation skipped.'), findsOneWidget);
      await back();
      await tap('Repeatable Two-Fault Lab');
      await tap('Check both repairs');
      expect(find.textContaining('Modeled path blocked'), findsOneWidget);
      await tap('PC-A cable connected');
      await tap('Check both repairs');
      expect(find.text('Link: passed'), findsOneWidget);
      expect(find.textContaining('IPv4 setup: check'), findsOneWidget);
      await tap('Load or reset this seed');
      await tap('Check both repairs');
      expect(find.text('Link: passed'), findsNothing);
    },
  );
}
