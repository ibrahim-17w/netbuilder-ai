import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/pkt/pkt_capture_analysis.dart';
import 'package:net_builder/services/pkt_analysis_chat.dart';

void main() {
  // Optional real-save regression. The supplied project file does not live
  // in source control; the small synthetic routing cases run unconditionally.
  final path = Platform.environment['NETBUILDER_EXACT_PKT_FIXTURE'];
  test(
    '111-device save retains router-on-a-stick evidence in both views',
    () async {
      final report = await PktCaptureAnalysis.audit(
        path!,
        includeConfigs: true,
      );
      final analysis = PktAnalysisChat.snapshot(
        report,
        path: '',
        name: 'lab.pkt',
        forPing: true,
      );
      expect(analysis['deviceCount'], 111);
      final r3 = (report['devices'] as List).whereType<Map>().singleWhere(
        (row) => row['name'] == 'R3',
      );
      expect(
        r3['routerVlanInterfaces'],
        contains(
          allOf(
            containsPair('name', 'GigabitEthernet0/1.30'),
            containsPair('ip', '192.168.13.1'),
            containsPair('dot1qVlan', 30),
          ),
        ),
      );
      final ordinary = await PktCaptureAnalysis.audit(path);
      final design = PktAnalysisChat.designChecks(
        PktAnalysisChat.snapshot(ordinary, path: '', name: 'lab.pkt'),
      );
      expect(design.where((item) => item.contains('is a trunk to')), isEmpty);
      final verdict = PktAnalysisChat.checkPing(
        analysis,
        source: 'PC49',
        destination: 'PC92',
      );
      expect(verdict.pingStatus, PktPingStatus.likelyReachable);
      expect(verdict.text, contains('segment PC49-R3 is in VLAN 30'));
      expect(verdict.text, contains('in VLAN 10'));
      expect(verdict.text, contains('No packets were sent'));
    },
    skip: path == null,
  );
}
