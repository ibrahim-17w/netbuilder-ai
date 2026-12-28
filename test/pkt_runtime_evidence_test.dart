import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/pkt/pkt_route_evidence.dart';
import 'package:net_builder/screens/pkt_viewer_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('different masks produce independent forward and return estimates', () {
    final s = <String, dynamic>{
      'devices': [],
      'interfaces': [
        {
          'device': 'A',
          'ip': '192.168.10.16',
          'mask': '255.255.255.192',
          'gateway': '192.168.10.1',
        },
        {
          'device': 'B',
          'ip': '192.168.10.80',
          'mask': '255.255.255.0',
          'gateway': '192.168.10.2',
        },
      ],
    };
    expect(
      PktRouteEvidence.direction(s, 'A', '192.168.10.16', 'B', '192.168.10.80'),
      contains('192.168.10.1'),
    );
    expect(
      PktRouteEvidence.direction(s, 'B', '192.168.10.80', 'A', '192.168.10.16'),
      contains('on-link by source mask'),
    );
    expect(
      PktRouteEvidence.direction(s, 'A', null, 'B', '192.168.10.80'),
      contains('endpoint prefix unknown'),
    );
  });

  test('local records are directional and revision-specific', () async {
    SharedPreferences.setMockInitialValues({});
    final a = 'a' * 64, b = 'b' * 64;
    String k(String hash, String from, String to) =>
        PingObservationStore.keyFor(hash, from, null, to, null)!;
    expect(PingObservationStore.keyFor('', 'A', null, 'B', null), isNull);
    final key = k(a, 'A', 'B');
    await PingObservationStore.save(
      key,
      PingObservation(false, true, ['10.0.0.5', '*'], DateTime.utc(2026)),
    );
    expect((await PingObservationStore.read(key))!.hops, ['10.0.0.5', '*']);
    expect(await PingObservationStore.read(k(b, 'A', 'B')), isNull);
    expect(await PingObservationStore.read(k(a, 'B', 'A')), isNull);
    expect(PingObservation.parseHops('10.0.0.999'), isNull);
    expect(PingObservation.parseHops('10.0.0.5, *, 10.0.0.6'), [
      '10.0.0.5',
      '*',
      '10.0.0.6',
    ]);
    await PingObservationStore.save(key, null);
    expect(await PingObservationStore.read(key), isNull);
  });
  test('prefix warning preserves multiple legitimate router candidates', () {
    Map<String, dynamic> router(String n, String ip, String mask, int v) => {
      'name': n,
      'routerVlanInterfaces': [
        {'name': 'Gi0/1.$v', 'ip': ip, 'mask': mask, 'dot1qVlan': v},
      ],
    };
    final snap = <String, dynamic>{
      'devices': [
        router('R2', '192.168.10.2', '255.255.255.0', 10),
        router('R1', '192.168.10.1', '255.255.255.192', 10),
        router('R3', '192.168.13.1', '255.255.255.0', 30),
      ],
    };
    expect(PktRouteEvidence.warnings(snap), hasLength(1));
    expect(PktRouteEvidence.ownersFor(snap, '192.168.10.16'), contains('R1'));
    expect(PktRouteEvidence.ownersFor(snap, '192.168.10.16'), contains('R2'));
    expect(
      PktRouteEvidence.ownersFor(snap, '192.168.10.16'),
      isNot(contains('R3')),
    );
  });
  testWidgets(
    'actual saved file ping panel keeps manual disagreement on reopening',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      await t.pumpWidget(
        const MaterialApp(
          home: PktViewerScreen(
            filePath: 'assets/labs/starter-trunk-repair.pkt',
            intent: null,
          ),
        ),
      );
      for (
        var i = 0;
        i < 300 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
        i++
      ) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await t.pump(const Duration(milliseconds: 20));
      }
      await t.pumpAndSettle();
      Future<void> tap(String title) async {
        final f = find.text(title).first;
        await t.ensureVisible(f);
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap('Check ping');
      for (final e in [
        ('Choose source', '192.168.20.11'),
        ('Choose destination', '192.168.20.12'),
      ]) {
        await tap(e.$1);
        final search = find.widgetWithText(
          TextField,
          'Device name or IPv4 address',
        );
        await t.enterText(search, e.$2);
        await t.pumpAndSettle();
        await t.tap(find.widgetWithText(ListTile, e.$2));
        await t.pumpAndSettle();
      }
      await tap('Blocked');
      await tap('Import Packet Tracer output');
      await t.enterText(
        find.byKey(const ValueKey('native-output')),
        'Pinging 192.168.20.12 with 32 bytes of data:\nPackets: Sent = 4, Received = 0, Lost = 4 (100% loss)',
      );
      await t.pumpAndSettle();
      await tap('I ran this on the source shown, using this exact saved file.');
      await tap('Use observation');
      expect(find.text('Native ping: 0/4 echo replies'), findsOneWidget);
      await tap('Compare with Packet Tracer');
      await tap('Each PC received a reply from its own default gateway');
      final traceField = find.widgetWithText(
        TextField,
        'Traceroute hops (optional)',
      );
      await t.ensureVisible(traceField);
      await t.enterText(traceField, '192.168.20.12');
      await tap('Record failed ping');
      await tap('Fix with AI');
      expect(find.text('Fix with AI: ping investigation'), findsOneWidget);
      await tap('Keep isolated');
      expect(find.textContaining('Keep the isolation policy'), findsOneWidget);
      await t.tap(find.byType(CloseButton).last);
      await t.pumpAndSettle();
      expect(
        find.textContaining('The traceroute reached the destination address.'),
        findsOneWidget,
      );
      await tap('Record passed ping');
      expect(find.textContaining('Needs investigation:'), findsOneWidget);
      expect(find.textContaining('Offline reverse check:'), findsOneWidget);
      await t.tap(find.byType(CloseButton).last);
      await t.pumpAndSettle();
      await tap('Blocked');
      await tap('Compare with Packet Tracer');
      expect(
        find.textContaining('User-reported simulator result: Passed'),
        findsOneWidget,
      );
      expect(find.textContaining('Offline forward check:'), findsOneWidget);
    },
  );
}
