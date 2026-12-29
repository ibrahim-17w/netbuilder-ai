import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/interface_counter_trend.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

const sample = '''
Interface counter trend:
Elapsed seconds: 90
CoreA/Gi1/1 crc 50000 50000 epoch1 epoch1
CoreA/Gi1/2 crc 9 309 epoch9 epoch9
CoreA/Gi1/3 crc 5 900 epoch3 epoch4
CoreA/Gi1/4 crc 900 1 epoch7 epoch7
CoreB/Te1/5 output-drops 30 60 unknown unknown
''';

void main() {
  test('actual offline chat ranks fresh CRC growth before stale totals', () {
    final a = OfflineAssistantService.reply(
      rawText: sample,
      normalized: sample,
      target: 'packet-tracer',
    );
    expect(a.text, contains('CoreA/Gi1/2 crc: +300 over 90 s (200.00/min)'));
    expect(a.text, contains('CoreA/Gi1/1 crc: +0'));
    expect(a.text.indexOf('Gi1/2'), lessThan(a.text.indexOf('Gi1/1')));
    expect(a.text, contains('CoreA/Gi1/3 crc: no rate'));
    expect(a.text, contains('CoreA/Gi1/4 crc: no rate'));
    expect(a.text, contains('CoreB/Te1/5 output-drops: no rate'));
    expect(a.readOnlyDiagnostics, isTrue);
    expect(a.repairedPlan, isNull);
  });

  test('subtracts 64-bit counters before display conversion', () {
    final result = InterfaceCounterTrend.reply('''
Interface counter trend:
Elapsed seconds: 60
Core01/Gi1 crc 18446744073709551610 18446744073709551615 c1 c1
''', arabic: false);
    expect(result, contains('+5 over 60 s (5.00/min)'));
  });

  for (final invalid in [
    sample.replaceFirst('seconds: 90', 'seconds: 0'),
    '$sample\ncorea/gi1/2 crc 10 15 epoch9 epoch9',
    sample.replaceFirst('50000 50000', '50000 18446744073709551616'),
  ]) {
    test(
      'requests corrected evidence instead of computing an invalid rate: $invalid',
      () {
        final result = InterfaceCounterTrend.reply(invalid, arabic: false);
        expect(result, contains('Use elapsed seconds'));
        expect(result, isNot(contains('/min')));
      },
    );
  }

  test('ranks the supplied interval in Arabic too', () {
    final a = OfflineAssistantService.reply(
      rawText: 'وين زادت الأخطاء؟\n$sample',
      normalized: 'وين زادت الأخطاء؟\n$sample',
      target: 'packet-tracer',
    );
    expect(a.text, contains('200.00/دقيقة'));
  });
}
