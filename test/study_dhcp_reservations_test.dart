import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/network_study.dart';
import 'package:net_builder/services/study_dhcp_reservations.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/pkt/on_device_pkt_builder.dart';
import 'package:net_builder/services/pkt/pkt_capture_analysis.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const brief =
      'Build 1 router, 1 switch, 1 PC and 1 server on LAN 192.168.8.0/24. SRV1: DHCP and DNS.';
  NetworkIntent plan([String extra = '']) =>
      NetworkIntent.parseSimple('office', '$brief $extra');
  Map<String, dynamic> dhcp(NetworkIntent n) =>
      PacketTracerAdapter.serverServices(n, 'SRV1')['dhcp']!;
  Map pool(NetworkIntent n) => (dhcp(n)['pools'] as List).single as Map;
  test(
    'parsed reservation changes saved server pool, not device addresses',
    () async {
      SharedPreferences.setMockInitialValues({});
      final baseline = plan();
      final explicit = plan(
        'Exclude 192.168.8.100 through 192.168.8.200 from DHCP.',
      );
      expect(NetworkStudy.byId(StudyDhcpReservations.lessonId), isNotNull);
      expect(pool(baseline)['startIp'], '192.168.8.100');
      expect(
        dhcp(baseline)['designEvidence'],
        isNot(contains(StudyDhcpReservations.lessonId)),
      );
      expect(
        dhcp(explicit)['designEvidence'],
        contains(StudyDhcpReservations.lessonId),
      );
      expect(
        explicit.addressing.map((a) => a.toJson()),
        baseline.addressing.map((a) => a.toJson()),
      );
      final restored = NetworkIntent.fromJson(explicit.toJson());
      final expected = pool(restored);
      expect(
        int.parse((expected['endIp'] as String).split('.').last),
        lessThan(100),
      );
      final folder = await Directory.systemTemp.createTemp(
        'nb-reserved-range-',
      );
      addTearDown(() => folder.delete(recursive: true));
      final built = await OnDevicePktBuilder.buildFromPlan(
        plan: PacketTracerAdapter.autopilotPlan(restored),
        appDir: () async => folder,
        outDir: () async => folder,
        filename: 'reserved-range.pkt',
      );
      final audit = await PktCaptureAnalysis.audit(built!.file.path);
      final srv = (audit['devices'] as List).cast<Map>().singleWhere(
        (n) => n['name'] == 'SRV1',
      );
      final actual = (srv['dhcpPools'] as List).single as Map;
      for (final k in ['mask', 'startIp', 'endIp', 'gateway']) {
        expect(actual[k], expected[k]);
      }
      expect(actual['source'], 'server-panel');
    },
  );
  test(
    'out-of-scope, reversed, full, overlapping, unrelated and negated cases',
    () {
      final base = plan();
      for (final clause in [
        'Exclude 192.168.7.1 from DHCP.',
        'Exclude 192.168.8.120 to 192.168.8.50 from DHCP.',
      ]) {
        final n = plan(clause);
        expect(n.questions.join(' '), contains('not applied'));
        expect(pool(n), pool(base));
      }
      final full = plan('Reserve 192.168.8.1-192.168.8.254 from DHCP.');
      expect(dhcp(full)['pools'], isEmpty);
      expect(full.questions.join(' '), contains('No contiguous'));
      final overlap = plan(
        'Exclude 192.168.8.20-192.168.8.120 from DHCP. Exclude 192.168.8.30-192.168.8.40 from DHCP.',
      );
      expect(pool(overlap)['startIp'], '192.168.8.121');
      expect(
        StudyDhcpReservations.read(
          'Do not exclude 192.168.8.100 from DHCP.',
        ).ranges,
        isEmpty,
      );
      expect(
        StudyDhcpReservations.read('Explain OSPF graceful restart.').ranges,
        isEmpty,
      );
      final ar = plan('احجز 192.168.8.20 إلى 192.168.8.120 من DHCP.');
      expect(pool(ar)['startIp'], '192.168.8.121');
    },
  );
}
