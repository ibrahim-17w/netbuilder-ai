// These tests and probes print what they measure; the output is the result.
// ignore_for_file: avoid_print
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/pkt_analysis_chat.dart';

Map<String, dynamic> capture(
  String name, {
  bool duplicate = false,
  bool partial = false,
  bool earlier = false,
}) {
  final host = earlier ? 'desk-old' : 'front-desk';
  Map<String, dynamic> pc(String n, String ip) => {
    'name': n,
    'type': 'PC',
    'configObserved': true,
    'interfaces': [
      {
        'name': 'FastEthernet0',
        'status': 'up',
        'ip': ip,
        'mask': '255.255.255.0',
        'dhcp': n.startsWith('PC1') && n != 'PC10',
      },
    ],
  };
  return PktAnalysisChat.snapshot(
    {
      'inventoryComplete': !partial,
      'linkCount': partial ? 175 : 3,
      'summary': {
        'device_count': partial
            ? 150
            : duplicate
            ? 6
            : 5,
      },
      'devices': [
        pc(host, '192.168.55.20'),
        pc('PC1', '192.168.55.21'),
        if (duplicate) pc('pc1', '192.168.55.99'),
        pc('PC10', '192.168.55.10'),
        {
          'name': 'SW1',
          'type': 'Switch',
          'model': '2960',
          'configObserved': true,
          'vlans': [40],
        },
        {
          'name': 'ServerBox',
          'type': 'Server',
          'configObserved': true,
          'services': ['DNS'],
        },
      ],
      'links': [
        for (final (i, n) in [(1, host), (2, 'PC1'), (3, 'PC10')])
          {
            'a': n,
            'aIf': 'FastEthernet0',
            'b': 'SW1',
            'bIf': 'FastEthernet0/$i',
          },
      ],
    },
    path: name,
    name: name,
    forPing: !partial,
  );
}

void main() {
  final current = capture('new-office.pkt');
  final older = capture('old-office.pkt', earlier: true);
  final dup = capture('duplicate.pkt', duplicate: true);
  final partial = capture('partial.pkt', partial: true);
  test('comparing a partial saved snapshot does not manufacture removals', () {
    for (final sides in [(older, partial), (partial, current)]) {
      final reply = PktAnalysisChat.answer(
        'compare before and after',
        sides.$2,
        previousAnalysis: sides.$1,
      )!;
      expect(reply.text, contains('only part'));
      expect(reply.text, isNot(contains('Devices removed')));
      expect(reply.text, isNot(contains('Cables removed')));
      expect(reply.fixes, isEmpty);
    }
  });

  final cases =
      jsonDecode(
            r'''[["alias",0,"Can front-desk reach PC10?"],["alias",1,"Can FRONT-DESK ping pc10?"],["alias",2,"why can't front-desk ping PC10?"],["alias",3,"Check whether front-desk can talk to PC10"],["alias",4,"ping front-desk to PC10"],["alias",5,"Can the box called front-desk reach PC10?"],["alias",6,"Can “front-desk” ping “PC10”?"],["alias",7,"هل front-desk يقدر يوصل لـ PC10؟"],["alias",8,"افحص ping من front-desk إلى PC10"],["alias",9,"Does front-desk see PC10 on this saved network?"],["ambiguous",0,"Can PC1 ping PC10?"],["ambiguous",1,"Can pc1 reach PC10"],["ambiguous",2,"why can't PC1 ping PC10?"],["ambiguous",3,"ping PC1 to PC10"],["ambiguous",4,"Compare PC1 and PC10 by ping"],["ambiguous",5,"Check whether PC1 can talk to PC10"],["ambiguous",6,"هل PC1 بيوصل لـ PC10؟"],["ambiguous",7,"جرب ping من PC1 لـ PC10"],["ambiguous",8,"PC1 should reach PC10, right?"],["ambiguous",9,"Does PC10 see PC1 on the network?"],["unknown",0,"Show cables for SW99"],["unknown",1,"Show switchports on SW99"],["unknown",2,"Show VLANs on SW99"],["unknown",3,"What IPs are on PC99?"],["unknown",4,"Show services on SRV99"],["unknown",5,"What routes are on R99?"],["unknown",6,"Which ports are free on SW99?"],["unknown",7,"اعرض التوصيلات على SW99"],["unknown",8,"اعرض VLANs على SW99"],["unknown",9,"شو عناوين PC99؟"],["falsePositive",0,"Does an elephant have a trunk?"],["falsePositive",1,"Can I store a trunk in a car?"],["falsePositive",2,"Why did this door get stuck?"],["falsePositive",3,"Where do these sewing machines get their serial numbers?"],["falsePositive",4,"شو يعني ترنك السيارة؟"],["falsePositive",5,"What's the latest version of my phone?"],["falsePositive",6,"What other currencies does my store use?"],["falsePositive",7,"Explain why a tree trunk can be hollow"],["falsePositive",8,"Which addresses are on my birthday invitations?"],["falsePositive",9,"Do delivery services operate on Sunday?"],["partial",0,"Show cables here"],["partial",1,"Show links please"],["partial",2,"What's connected in this file?"],["partial",3,"Can I have a list of cables in this save?"],["partial",4,"Which boxes are connected to the others?"],["partial",5,"Show what's cabled to SW1"],["partial",6,"Can you list the wires for SW1?"],["partial",7,"اعرض توصيلات SW1"],["partial",8,"كيف شايف التوصيلات على SW1؟"],["partial",9,"Which devices are plugged into SW1?"],["diff",0,"How is this copy different from my last one?"],["diff",1,"show diff from the old saved file"],["diff",2,"What did we change since the earlier save?"],["diff",3,"Can you compare these copies?"],["diff",4,"قارن النسختين بالنسبة للملف"],["diff",5,"What changed between the versions?"],["diff",6,"compare before and after the edits"],["diff",7,"فرق النسخة الأولى عن الحالية؟"],["diff",8,"Did my exported copy change anything since before?"],["diff",9,"قارنلي النسخ القديمة والجديدة"],["trace",0,"Here's my trace: did it reach the PC?\nTracing route to 192.168.55.10 over a maximum of 30 hops\n 1     1 ms  1 ms  1 ms  192.168.55.1\n 2     *     *     *     Request timed out.\n 3     1 ms  1 ms  1 ms  192.168.55.10\nTrace complete."],["trace",1,"وين وقفت؟\nTracing route to 192.168.55.10 over a maximum of 30 hops\n 1     1 ms  1 ms  1 ms  192.168.55.1\n 2     *     *     *     Request timed out.\n 3     *     *     *     Request timed out."],["trace",2,"Here is my screenshot text\nTracing route to 192.168.55.10 over a maximum of 30 hops"],["trace",3,"Does this mean it's alive?\nTracing route to 192.168.55.10 over a maximum of 30 hops\n 1     1 ms 1 ms 1 ms  192.168.55.1\n 2     2 ms  3 ms  1 ms  192.168.56.1"],["trace",4,"حطيتلك النتيجة هون\nTracing route to 192.168.55.10 over a maximum of 30 hops\n 1     1 ms 1 ms 1 ms  192.168.55.10\nTrace complete."],["trace",5,"Can you tell me what this means?\nPinging 192.168.55.10 with 32 bytes of data:"],["trace",6,"it's not working?\nPinging 192.168.55.10 with 32 bytes of data:\nPackets: Sent = 4, Received = 0, Lost = 4"],["trace",7,"احكيلي شو طلعت\nPinging 192.168.55.10 with 32 bytes of data:\nReply from 192.168.55.1: Destination host unreachable.\nPackets: Sent = 4, Received = 1, Lost = 3"],["trace",8,"do I have a reply here?\nPinging 192.168.55.10 with 32 bytes of data:\nReply from 192.168.55.10: bytes=32 time<1ms TTL=128"],["trace",9,"Only copying the bottom\nPackets: Sent = 2, Received = 1, Lost = 1"],["scoped",0,"Which computers use DHCP, just for PC10?"],["scoped",1,"Is PC10 using DHCP or static?"],["scoped",2,"Which box has the address for PC10?"],["scoped",3,"Which PCs are set to automatic at PC10 only?"],["scoped",4,"Who did you set to automatic, PC10?"],["scoped",5,"أي جهاز بياخد عنوان تلقائي؟ قصدي PC10"],["scoped",6,"وين عنوان جهاز PC10 بالملف؟"],["scoped",7,"Can I see PC10's address not all IPs?"],["scoped",8,"show ips for PC10"],["scoped",9,"show interfaces for PC10"]]''',
          )
          as List;
  test('80 distinct saved-file edge-case questions', () {
    expect(cases.map((r) => r[2]).toSet(), hasLength(80));
    expect(
      cases.where((r) => RegExp(r'[\u0600-\u06ff]').hasMatch(r[2])).length,
      greaterThanOrEqualTo(15),
    );
    final failures = <String>[];
    final success = <String, int>{};
    for (final row in cases) {
      final [group as String, index as int, prompt as String] = row;
      final scan = switch (group) {
        'partial' => partial,
        'ambiguous' => dup,
        _ => current,
      };
      final before = jsonEncode(scan);
      final oldBefore = jsonEncode(older);
      final reply = PktAnalysisChat.answer(
        prompt,
        scan,
        previousAnalysis: group == 'diff' && index != 9 ? older : null,
      );
      final text = reply?.text.toLowerCase() ?? '';
      final (need, forbid) = switch (group) {
        'alias' => (
          ['front-desk', 'pc10', 'packet tracer'],
          ['duplicate', 'unknown'],
        ),
        'ambiguous' => (
          ['duplicat', 'pc1'],
          ['likely reachable', 'ping succeeded', '192.168.55.99'],
        ),
        'unknown' => (
          [
            index < 1 ||
                    index == 1 ||
                    index == 2 ||
                    index == 6 ||
                    index == 7 ||
                    index == 8
                ? 'sw99'
                : index == 3 || index == 9
                ? 'pc99'
                : index == 4
                ? 'srv99'
                : 'r99',
            'not found',
          ],
          ['fastethernet0/', 'lan56', '192.168.55.', 'dns'],
        ),
        'falsePositive' => (
          <String>[],
          [
            'saved',
            'packet tracer',
            'switchports',
            'fastethernet0/',
            'frontend',
            '192.168.55.',
            'no matching',
          ],
        ),
        'partial' => (
          ['partial.pkt', '175', 'link', 'only', '3'],
          ['175 are free', '(3)**', '(3 links)**'],
        ),
        'diff' =>
          index == 9
              ? (['no earlier snapshot'], ['devices added', 'devices removed'])
              : (
                  [
                    'old-office.pkt',
                    'new-office.pkt',
                    'front-desk',
                    'desk-old',
                  ],
                  ['no earlier snapshot'],
                ),
        'trace' => (
          switch (index) {
            0 => ['target responded', 'intermediate'],
            1 => ['not confirmed', '192.168.55.1'],
            2 => ['no hop rows'],
            3 => ['not confirmed', '192.168.56.1'],
            4 => ['target responded', '192.168.55.10'],
            5 => ['no reply lines', 'no packet counts'],
            6 => ['0 of 4'],
            7 => ['unreachable', '192.168.55.1'],
            8 => ['192.168.55.10', 'echo reply'],
            _ => ['1 of 2'],
          },
          [
            'completed without stalled hops',
            'ping output shows replies succeeding',
          ],
        ),
        _ => (
          ['pc10', if (index < 6 && index != 2) 'static' else '192.168.55.10'],
          ['192.168.55.21', '`pc1`', 'front-desk'],
        ),
      };
      final missing = need.where((token) => !text.contains(token)).toList();
      final rejected = forbid.where((token) => text.contains(token)).toList();
      if (missing.isNotEmpty ||
          rejected.isNotEmpty ||
          (reply?.fixes.isNotEmpty ?? false) ||
          before != jsonEncode(scan) ||
          oldBefore != jsonEncode(older)) {
        failures.add(
          '$group#$index: ${prompt.split("\n").first} | missing=$missing forbidden=$rejected | ${reply?.text.split("\n").first}',
        );
      } else {
        success[group] = (success[group] ?? 0) + 1;
      }
    }
    print('Saved-file edge cases: ${80 - failures.length}/80 $success');
    expect(failures, isEmpty, reason: failures.join('\n'));
  });
}
