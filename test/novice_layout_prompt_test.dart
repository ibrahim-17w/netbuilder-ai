import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'netbuilder_mass_20261224_test.dart' as matrix show typo;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final data = jsonDecode(
    File('test/fixtures/netbuilder_mass_20261224.json').readAsStringSync(),
  );
  for (final d in data['defs']) {
    if (![
      'phones-only',
      'floor-no-wire',
      'remote-shop',
      'moving-office',
    ].contains(d['f'])) {
      continue;
    }
    for (final ar in [false, true]) {
      final lang = ar ? 'ar' : 'en';
      for (final misspelled in [false, true]) {
        final clean = d[lang] as String;
        final q = misspelled
            ? matrix.typo(
                clean,
                data['typos'][lang],
                d['i'] + d['f'].length,
                ar,
              )
            : clean;
        test('${d['f']} ${d['i']} $lang typo=$misspelled', () {
          final r = OfflineAssistantService.reply(
            rawText: q,
            normalized: CasualEnglish.normalize(q),
            target: 'packet-tracer',
          );
          expect(r.repairedPlan, isNull);
          final a = r.text.toLowerCase();
          if (d['f'] == 'phones-only') {
            expect(a, contains(ar ? 'منفذ لكل' : 'port per'));
            expect(a, contains(ar ? 'موصول' : 'wired'));
          } else if (d['f'] == 'moving-office') {
            expect(r.intent, 'howto');
            expect(a, isNot(contains(ar ? 'مزامنة' : 'sync')));
            expect(a, contains(ar ? 'طابع' : 'printer'));
          } else if (d['f'] == 'remote-shop') {
            expect(a, contains(ar ? 'محلي' : 'locally'));
            expect(a, contains(ar ? 'مزامن' : 'sync'));
            expect(a, contains(ar ? 'بدون نت' : 'offline'));
          } else {
            expect(a, contains(ar ? 'حفر' : 'drill'));
            expect(a, contains(ar ? 'فوق' : 'upstairs'));
            expect(a, contains(ar ? 'نفس' : 'same'));
          }
          if (d['i'] == 2) expect(a, contains(ar ? '؟' : '?'));
        });
      }
    }
  }
}
