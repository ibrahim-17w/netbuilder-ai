import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/declared_capacity_math.dart';

void main() {
  String? ask(String p, [bool ar = false]) =>
      DeclaredCapacityMath.answer(p, arabic: ar);

  const mac =
      'MAC table capacity: 83 learned entries, using 19 distinct entries. How much headroom is left?';
  const ups =
      'UPS delivered 50.5 usable Wh at the output. Base load: 15.2 watts, extra device draws 10.05 watts. Whole minutes?';
  const domain =
      'There are 5 distinct VLANs on each floor across 7 floors. No VLANs are shared between floors. One additional isolated management network. How many broadcast domains?';
  test('Extracts semantic roles with new wording, order and values', () {
    expect(ask(mac), startsWith('Headroom: 64 additional MAC entries.'));
    expect(
      ask(
        'Using 82 distinct entries, MAC table limit: 83 learned entries. How many remain available?',
      ),
      startsWith('Headroom: 1 additional MAC entry.'),
    );
    expect(ask(ups), startsWith('Runtime: 120 whole minutes.'));
    expect(
      ask(ups.replaceFirst('50.5', '50.499')),
      startsWith('Runtime: 119 whole minutes.'),
    );
    expect(ask(domain), startsWith('Total: 36 broadcast domains.'));
    expect(
      ask(
        domain.replaceFirst(
          'One additional isolated management network',
          'No separate management network',
        ),
      ),
      startsWith('Total: 35 broadcast domains.'),
    );
    expect(
      ask('سعته ۷۱ عنوان MAC وموجود ۴ عنوان مختلف. كم عنوان متبق؟', true),
      startsWith('المتاح: 67 عنوان MAC'),
    );
    expect(
      ask(
        'بطارية تعطينا ۵۰ واط ساعة فعلي عند الخرج. الحمل الاساسي ۱۰ واط وحمل اضافي ۵ واط. كم دقيقة كاملة؟',
        true,
      ),
      startsWith('وقت التشغيل: 200 دقيقة'),
    );
    expect(
      ask(
        'في ۲ شبكات VLAN مستقلة لكل طابق من أصل ۶ طوابق. ما في VLAN مشتركة بين الطوابق، ولا توجد شبكة ادارة منفصلة. كم نطاق بث؟',
        true,
      ),
      startsWith('العدد: 12 نطاق بث.'),
    );
  });
  test('Boundary conditions, not extrapolations', () {
    expect(ask(mac.replaceFirst('19', '83')), startsWith('Headroom: 0 '));
    expect(ask(mac.replaceFirst('19', '0')), startsWith('Headroom: 83 '));
    expect(ask(ups.replaceFirst('50.5', '0')), startsWith('Runtime: 0 '));
    expect(ask(ups.replaceFirst('10.05', '0')), startsWith('Runtime: 199 '));
  });
  test('Incomplete, contradictory, uncertain or action requests defer', () {
    for (final p in [
      mac.replaceFirst('19', '84'),
      mac.replaceFirst('83', '83.1'),
      mac.replaceFirst('19', '-19'),
      mac.replaceFirst('83', 'at least 83'),
      mac.replaceFirst('19 distinct entries', '19 minutes'),
      mac.replaceFirst('83', '88888888'),
      '$mac Build the network.',
      ups.replaceFirst('output', 'input'),
      ups.replaceFirst('Wh', 'VAh'),
      ups.replaceFirst('10.05 watts', '10.05 kW'),
      ups.replaceFirst('15.2 watts', '15.2 Wh'),
      ups.replaceFirst('15.2', '0').replaceFirst('10.05', '0'),
      ups.replaceFirst('50.5', '50.56789'),
      ups
          .replaceFirst('whole minutes', 'hours')
          .replaceFirst('Whole minutes', 'hours'),
      domain.replaceFirst('No VLANs are shared', 'VLANs are shared'),
      domain.replaceFirst('One additional isolated management network.', ''),
      domain.replaceFirst('7 floors', '0 floors'),
      '$domain Except the guest VLAN.',
      '$domain Configure the site.',
      'My switch holds 40 entries but I need a new laptop.',
    ]) {
      expect(ask(p), isNull, reason: p);
    }
  });

  // Optional local frozen-fixture replay: the core tests don't depend on an
  // untracked file, and an explicitly requested replay fails if it is missing.
  const fixture = String.fromEnvironment('CAPACITY_FIXTURE');
  if (fixture.isNotEmpty) {
    final rows = (jsonDecode(File(fixture).readAsStringSync()) as List)
        .cast<Map>();
    for (final family in [
      'mac-table-headroom',
      'dedicated-power-margin',
      'distinct-broadcast-count',
    ]) {
      test('frozen $family: 40 distinct ids against exact answer and unit', () {
        final cases = rows.where((r) => r['family'] == family).toList();
        expect(cases.map((r) => r['id']).toSet(), hasLength(40));
        expect(cases, hasLength(40));
        for (final row in cases) {
          final ar = row['lang'] == 'ar', n = row['expected'];
          final prefix = switch (family) {
            'mac-table-headroom' =>
              ar
                  ? 'المتاح: $n عنوان MAC إضافي.'
                  : 'Headroom: $n additional MAC ${n == 1 ? 'entry' : 'entries'}.',
            'dedicated-power-margin' =>
              ar
                  ? 'وقت التشغيل: $n دقيقة كاملة.'
                  : 'Runtime: $n whole minutes.',
            _ => ar ? 'العدد: $n نطاق بث.' : 'Total: $n broadcast domains.',
          };
          expect(
            ask(row['prompt'] as String, ar),
            startsWith(prefix),
            reason: row['id'].toString(),
          );
        }
      });
    }
  }
}
