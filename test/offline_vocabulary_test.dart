import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';

/// The offline vocabulary is the whole product when there is no model: a
/// sentence the bridge does not read is a lab that is not built. These tests
/// pin the second-pass English and Arabic vocabulary - casual spellings,
/// device synonyms, dialect words and spelled-out Arabic compounds.
void main() {
  int countOf(NetworkIntent intent, String type) =>
      intent.nodes.where((n) => n.type == type).length;

  group('English casual spellings', () {
    test('shorthand and dropped apostrophes reach the parser words', () {
      expect(
        NetworkIntent.bridgeBrief('4 puters and 2 rtrs'),
        contains('4 pcs'),
      );
      expect(
        NetworkIntent.bridgeBrief('4 puters and 2 rtrs'),
        contains('2 routers'),
      );
      expect(
        NetworkIntent.bridgeBrief('i didnt add the swtches'),
        contains('did not add the switches'),
      );
      expect(
        NetworkIntent.bridgeBrief('nvm, turn off the vpn'),
        contains('never mind'),
      );
    });

    test('common typos are corrected whole-token only', () {
      expect(
        NetworkIntent.bridgeBrief('the ruter is down'),
        contains('router'),
      );
      expect(
        NetworkIntent.bridgeBrief('one swicth and two cabels'),
        contains('switch'),
      );
      expect(NetworkIntent.bridgeBrief('the dhpc server'), contains('dhcp'));
      // Literal values are still never rewritten.
      expect(
        NetworkIntent.bridgeBrief('password ruter123'),
        contains('ruter123'),
      );
    });

    test('spelled-out numbers go past twelve', () {
      expect(
        NetworkIntent.bridgeBrief('thirteen switches'),
        contains('13 switches'),
      );
      expect(NetworkIntent.bridgeBrief('a hundred pcs'), contains('100 pcs'));
      expect(
        NetworkIntent.bridgeBrief('one thousand hosts'),
        contains('1000 hosts'),
      );
    });

    test('dual homes, extenders and computers are real devices', () {
      final home = NetworkIntent.parseSimple(
        'home',
        '2 wifi extenders and 4 computers and 1 router',
      );
      expect(countOf(home, 'wireless'), 2);
      expect(countOf(home, 'pc'), 4);
      expect(countOf(home, 'router'), 1);
    });

    test('"computer network" is a network, not an extra PC', () {
      final intent = NetworkIntent.parseSimple(
        'net',
        'a small computer network with 2 routers',
      );
      expect(countOf(intent, 'router'), 2);
      expect(countOf(intent, 'pc'), 0);
    });
  });

  group('Arabic vocabulary', () {
    test('the definite article is read on device nouns', () {
      final bridged = NetworkIntent.bridgeBrief(
        'الراوتر والطابعة واللاب توب والحاسوب',
      );
      expect(bridged, contains('router'));
      expect(bridged, contains('printer'));
      expect(bridged, contains('laptop'));
      expect(bridged, contains('pc'));
    });

    test('longer Arabic phrases still win over the noun inside them', () {
      expect(
        NetworkIntent.bridgeBrief('بدي راوتر لاسلكي'),
        contains('wireless router'),
      );
      expect(
        NetworkIntent.bridgeBrief('بدي راوتر لاسلكي'),
        isNot(contains('1 router')),
      );
      expect(
        NetworkIntent.bridgeBrief('السويتش الطبقي'),
        contains('layer 3 switch'),
      );
    });

    test('spelled Arabic compounds are summed, not split', () {
      expect(NetworkIntent.bridgeBrief('خمسة وعشرين جهاز'), contains('25 pc'));
      expect(
        NetworkIntent.bridgeBrief('احد وعشرين راوتر'),
        contains('21 router'),
      );
      expect(
        NetworkIntent.bridgeBrief('خمسة عشر سويتش'),
        contains('15 switch'),
      );
      expect(NetworkIntent.bridgeBrief('خمسة و عشرين جهاز'), contains('25 pc'));
    });

    test('Egyptian and Gulf numbers and verbs are understood', () {
      expect(
        NetworkIntent.bridgeBrief('عايز تلاته سويتشات وتمانية كمبيوترات'),
        contains('3 switches'),
      );
      expect(
        NetworkIntent.bridgeBrief('عايز تلاته سويتشات وتمانية كمبيوترات'),
        contains('8 pcs'),
      );
      expect(NetworkIntent.bridgeBrief('بدك تضيف راوتر'), contains('want'));
      expect(
        NetworkIntent.bridgeBrief('لازم نشيل السويتش القديم'),
        contains('remove'),
      );
    });

    test('dialect questions and symptoms land on parser vocabulary', () {
      final question = NetworkIntent.bridgeBrief('ازاي اقارن OSPF و static');
      expect(question, contains('how'));
      expect(question, contains('compare'));
      // Technical names keep their case through the bridge on purpose.
      expect(question, contains('OSPF'));

      final fault = NetworkIntent.bridgeBrief('النت مقطوع وما بيلاقي الايبي');
      expect(fault, contains('no internet'));
      expect(fault, contains('cannot find'));
      expect(fault, contains('ip address'));
    });

    test('an Arabic brief still builds counts after the new words', () {
      final intent = NetworkIntent.parseSimple(
        'ar-lab',
        'بدي راوتر و٢ سويتشات و١٢ جهاز',
      );
      expect(countOf(intent, 'router'), 1);
      expect(countOf(intent, 'switch'), 2);
      expect(countOf(intent, 'pc'), 12);
    });
  });
}
