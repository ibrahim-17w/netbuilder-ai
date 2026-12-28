import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/declared_measurement_math.dart';

String? answer(String t, {bool ar = false}) =>
    DeclaredMeasurementMath.answer(t, arabic: ar);
void main() {
  const distance =
      'Two sites are 142.5 metres apart. Fiber path up to 142.5 metres, copper cable rated for 120 metres. Which qualifies?';
  const bands =
      'Wi-Fi: current interval 400-410 MHz inclusive. B occupies 410-417; A occupies 385-399. Which ranges do not overlap?';
  const latency =
      'Observed latency readings: 12.5, 33.25 and 19.5 milliseconds. What is the spread?';
  test('reordered media labels, endpoint equality and declared ratings', () {
    expect(answer(distance), startsWith('Eligible media: optical.'));
    expect(
      answer(distance.replaceFirst('142.5 metres apart', '150 metres apart')),
      startsWith('Eligible media: neither.'),
    );
    expect(
      answer(distance.replaceFirst('142.5 metres apart', '110 metres apart')),
      startsWith('Eligible media: copper and optical.'),
    );
  });
  test('inclusive interval contact and label order', () {
    expect(answer(bands), startsWith('Non-overlapping candidates: A.'));
    expect(
      answer(bands.replaceFirst('385-399', '400-400')),
      startsWith('Non-overlapping candidates: neither.'),
    );
    expect(
      answer(bands.replaceFirst('410-417', '411-417')),
      startsWith('Non-overlapping candidates: A and B.'),
    );
  });
  test('latency spread works for reordered, equal and fractional samples', () {
    expect(answer(latency), startsWith('Observed latency range: 20.75 ms.'));
    expect(answer(latency), contains('does not establish the cause'));
    expect(
      answer(latency.replaceFirst('12.5, 33.25 and 19.5', '7 and 7')),
      startsWith('Observed latency range: 0 ms.'),
    );
    expect(
      answer(
        'القياسات ۳٫۵ و٥٫٧٥ و٤ ملي ثانية. ما الفرق في زمن التأخير؟',
        ar: true,
      ),
      startsWith('مدى التأخير المقاس: 2.25 ملي ثانية.'),
    );
  });
  test('ambiguous or unsupported cases fall through instead of guessing', () {
    final controls = [
      distance.replaceFirst('120 metres', '120 yards'),
      distance.replaceFirst('120 metres', '120-130 metres'),
      distance.replaceFirst('up to', 'under'),
      distance.replaceFirst('142.5 metres apart', '-142.5 metres apart'),
      '$distance Unless the switch is indoors.',
      '$distance Build a topology.',
      bands.replaceFirst('MHz', 'GHz'),
      bands.replaceFirst('inclusive', 'exclusive'),
      bands.replaceFirst('385-399', '399-385'),
      bands.replaceFirst('B occupies', 'A occupies'),
      bands.replaceFirst('410-417', '410-417 GHz'),
      '$bands Allow a 5 MHz guard band.',
      latency.replaceFirst('milliseconds', 'seconds'),
      latency.replaceFirst('33.25', '-33.25'),
      latency.replaceFirst('33.25', '33.25 seconds'),
      latency.replaceFirst('12.5, 33.25 and 19.5', '5'),
      '$latency Also give the average.',
      '$latency Configure the router.',
    ];
    for (final s in controls) {
      expect(answer(s), isNull, reason: s);
    }
  });
  // Frozen fixtures are local audit inputs, never runtime dependencies.
  final file = File('.dart_tool/netbuilder_advanced_alt1000/fixture.json');
  if (file.existsSync()) {
    final rows = jsonDecode(file.readAsStringSync()) as List;
    for (final family in [
      'uplink-medium-feasible',
      'wifi-channel-width',
      'latency-jitter-review',
    ]) {
      test('frozen $family: all 40 answers & reasoning', () {
        final subset = rows.where((x) => x['family'] == family).toList();
        expect(subset.length, 40);
        for (final x in subset) {
          final ar = x['lang'] == 'ar', id = x['id'] as String;
          final reply = answer(x['prompt'] as String, ar: ar);
          expect(reply, isNotNull, reason: id);
          final e = x['expected'].toString();
          if (family == 'uplink-medium-feasible') {
            final expected = (ar
                ? {
                    'copper optical': 'النحاس والألياف الضوئية',
                    'optical': 'الألياف الضوئية',
                    'copper': 'النحاس',
                    'neither': 'لا واحد منهما',
                  }
                : {
                    'copper optical': 'copper and optical',
                    'optical': 'optical',
                    'copper': 'copper',
                    'neither': 'neither',
                  })[e]!;
            expect(
              reply,
              startsWith(
                ar
                    ? 'الوسائط المناسبة: $expected.'
                    : 'Eligible media: $expected.',
              ),
              reason: id,
            );
            expect(
              reply,
              contains(ar ? 'المساواة' : 'equal to a maximum'),
              reason: id,
            );
          } else if (family == 'wifi-channel-width') {
            final expected = e == 'AB'
                ? (ar ? 'A وB' : 'A and B')
                : e == 'neither' && ar
                ? 'لا واحد منهما'
                : e;
            expect(
              reply,
              startsWith(
                ar
                    ? 'المجالات غير المتداخلة: $expected.'
                    : 'Non-overlapping candidates: $expected.',
              ),
              reason: id,
            );
            expect(
              reply,
              contains(ar ? 'الحدود شاملة' : 'Endpoints are included'),
              reason: id,
            );
          } else {
            expect(
              reply,
              startsWith(
                ar
                    ? 'مدى التأخير المقاس: $e ملي ثانية.'
                    : 'Observed latency range: $e ms.',
              ),
              reason: id,
            );
            expect(
              reply,
              contains(ar ? 'لا يثبت السبب' : 'does not establish the cause'),
              reason: id,
            );
          }
        }
      });
    }
  }
}
