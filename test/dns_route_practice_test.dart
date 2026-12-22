import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/dns_route_practice_screen.dart';
import 'package:net_builder/screens/labs_screen.dart';
import 'package:net_builder/services/labs/dns_route_practice.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:provider/provider.dart';

class _Prefs extends MemoryService {
  @override
  Future<String?> readPref(String key) async => null;
}

void main() {
  test('record changes only appear once its cached answer expires', () {
    final dns = TeachingDnsCache();
    expect(
      dns.query(TeachingDnsName.studio).address,
      TeachingDnsCache.originalAddress,
    );
    dns.updateRecord();
    dns.advance();
    final warm = dns.query(TeachingDnsName.studio);
    expect(warm.fromCache, isTrue);
    expect(warm.remaining, 20);
    expect(warm.address, TeachingDnsCache.originalAddress);
    dns.advance();
    dns.advance();
    final fresh = dns.query(TeachingDnsName.studio);
    expect(fresh.fromCache, isFalse);
    expect(fresh.address, TeachingDnsCache.newAddress);
  });

  test('negative cache ages out and a resolver outage is not NXDOMAIN', () {
    final dns = TeachingDnsCache();
    expect(
      dns.query(TeachingDnsName.missing).status,
      TeachingDnsStatus.notFound,
    );
    dns.resolverOnline = false;
    dns.advance();
    expect(
      dns.query(TeachingDnsName.missing).status,
      TeachingDnsStatus.notFound,
    );
    expect(dns.query(TeachingDnsName.missing).fromCache, isTrue);
    dns.advance();
    expect(
      dns.query(TeachingDnsName.missing).status,
      TeachingDnsStatus.resolverUnavailable,
    );
    dns.resolverOnline = true;
    expect(
      dns.query(TeachingDnsName.missing).status,
      TeachingDnsStatus.notFound,
    );
  });

  test(
    'specific wins over broader and default; equally specific is unassessed',
    () {
      final outcomes = <TeachingRouteTarget, String>{
        TeachingRouteTarget.specific: 'specific',
        TeachingRouteTarget.broader: 'broad',
        TeachingRouteTarget.outside: 'default',
      };
      for (final e in outcomes.entries) {
        expect(TeachingRouteWorksheet.winners(e.key, false).single.id, e.value);
      }
      expect(
        TeachingRouteWorksheet.winners(
          TeachingRouteTarget.specific,
          true,
        ).map((r) => r.id),
        ['specific', 'same'],
      );
      expect(
        TeachingRouteWorksheet.winners(
          TeachingRouteTarget.broader,
          true,
        ).single.id,
        'broad',
      );
    },
  );

  testWidgets('actual Labs opens both exercises and checks user choices', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1024, 1300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final m = _Prefs();
    addTearDown(m.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<MemoryService>.value(
        value: m,
        child: MaterialApp(
          home: Scaffold(body: LabsScreen(onUseBrief: (_, _) {})),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Interactive break-fix labs').first);
    await tap(find.text('DNS cache practice').first);
    await tap(find.text('Query'));
    expect(find.text('Address: 192.0.2.10'), findsOneWidget);
    await tap(find.text('Change source record'));
    await tap(find.text('Query'));
    expect(find.text('Cached result · expires in 30s'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tap(find.text('Advance 10 seconds'));
    }
    await tap(find.text('Query'));
    expect(find.text('Address: 192.0.2.20'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(find.text('Route selection practice').first);
    await tap(find.byKey(const Key('route-broad')));
    await tap(find.text('Check my choice'));
    expect(find.text('Matches, but its prefix is shorter'), findsWidgets);
    await tap(find.byKey(const Key('route-specific')));
    await tap(find.text('Check my choice'));
    expect(find.text('Correct.'), findsOneWidget);
  });

  testWidgets('route worksheet remains navigable in compact Arabic', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const MaterialApp(home: RouteSelectionPracticeScreen(arabic: true)),
    );
    final field = find.byKey(const Key('route-dest'));
    expect(Directionality.of(tester.element(field)), TextDirection.rtl);
    expect(find.textContaining(RegExp(r'[\u0600-\u06FF]')), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
