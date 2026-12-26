import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/text_normalization_pipeline.dart';

int count(NetworkIntent plan, String type) =>
    plan.nodes.where((node) => node.type == type).length;

String describe(NetworkIntent plan) {
  final kinds = <String, int>{};
  for (final n in plan.nodes) {
    kinds[n.type] = (kinds[n.type] ?? 0) + 1;
  }
  final inv = kinds.entries.map((e) => '${e.value} ${e.key}').join(', ');
  return '[$inv] links=${plan.links.length} routing=${plan.routing} '
      'vlans=${plan.vlans}';
}

AssistantReply rep(String text, {NetworkIntent? plan}) =>
    OfflineAssistantService.reply(
      rawText: text,
      normalized: TextNormalizationPipeline.run(text).canonical,
      target: 'packet-tracer',
      plan: plan,
    );

void show(String text, NetworkIntent plan) {
  // ignore: avoid_print
  print('PLAN  $text\n      => ${describe(plan)}');
}

void main() {
  test('probe', () {
    final plans = <String>[
      'hey netbuilder build 2 routers and 4 pcs',
      'hi um so i was wondering like can you make me a network with three routers and um six pcs',
      'sure, 2 routers 2 switches and 6 pcs',
      'three routers running O S P F',
      '3 routers with e i g r p and 3 switches',
      '1 router 1 switch 4 pcs with v l a n 10 and v l a n 20',
      '2 routers 2 switches 4 pcs with d h c p',
      'a hundred and twenty pcs and six switches',
      'one hundred and twenty pcs',
      'two hundred and fifty pcs',
      'fifteen hundred pcs',
      '2 routers 2 switches 4 pcs on ten dot ten dot ten dot zero slash twenty four',
      'i need four pcs for each switch and there are three switches',
      '3 routers each with a switch and 2 pcs',
      '4 classrooms each with 6 pcs and a switch, plus a router in the it room',
      '3 floors each with a switch and 10 pcs, and one router for the whole building',
      'a few routers and a couple of switches',
      'several pcs connected to a switch',
      'a bunch of pcs like maybe twenty and two switches',
      'many pcs and 3 switches',
      '6 wireless laptops and a router',
      '6 wifi laptops and a router',
      '6 wireless pcs and a router',
      'a dozen computers um and two of those wireless access points',
      'a file server and a dhcp server',
      'a dhcp server and a file server',
      'a file server and a web server',
      '3 separate servers for dns dhcp and web',
      'separate dns dhcp and web servers',
      'a server for dhcp and dns',
      'six pcs one switch one router one server two vlans',
      '2 switches and 8 pcs with 3 vlans',
      'divided into 4 vlans',
      'vlan 10',
      'vlans 10 and 20',
      '15 thin clients a switch and a server',
      '20 machines and a switch',
      '30 clients and 3 access points',
      'a router a switch 4 pcs and 2 ip cameras',
      '3 labs each lab has its own switch',
      'two (2) routers three (3) switches and six (6) pcs',
      'routers:2 switches:3 pcs:6',
      'router-2 switch-3 pc-6',
      'two 24 port switches with 20 pcs',
      'a core layer switch with two access switches and 20 pcs',
      '10 machines and a router',
      'a network with 4 pcs where pc1 is a web server',
      'a ring topology with three switches',
      '3 switches in a triangle with trunks',
      'a hub with 4 pcs and a printer',
      '2 hubs and 4 pcs',
      'a modem a wireless router 2 pcs and a smart tv',
      '2 routers 2 switches 4 pcs running ospf',
    ];
    for (final p in plans) {
      try {
        show(p, NetworkIntent.parseSimple('lab', p));
      } catch (e) {
        // ignore: avoid_print
        print('PLAN  $p\n      => ERROR $e');
      }
    }

    final follow = '2 routers 2 switches 4 pcs running ospf';
    for (final f in [
      'remove ospf',
      'remove ospf from r1',
      'use static instead of ospf',
      'add wifi',
      'no 4 switches',
      'no servers',
      'without a firewall',
      'no four switches',
      'no, 4 switches',
    ]) {
      final previous = NetworkIntent.parseSimple('lab', follow);
      try {
        final out = NetworkIntent.followUp(
          previous: previous,
          previousBrief: follow,
          brief: f,
          parsed: NetworkIntent.parseSimple('lab', f),
        );
        show('FOLLOW "$f"', out.plan);
      } catch (e) {
        // ignore: avoid_print
        print('FOLLOW "$f" => ERROR $e');
      }
    }

    final replies = <String>[
      'Hi, what is OSPF?',
      'okay so what is ospf',
      'y is my ping failing',
      'you said ospf is link state, what about eigrp',
      'what is o s p f',
      "what's the broadcast address of 192 dot 168 dot 10 dot 64 slash 26",
      'how many hosts are in like a slash twenty six',
      'what is the mask for slash twenty four',
      'what can i ask you?',
      'how do i use this app?',
      'which model are you using?',
      'what languages do you speak?',
      'is my data private?',
      'do you need an api key?',
      'write me a python script to ping a host',
      'how do i write an acl to block telnet',
      'a few routers and a couple of switches',
    ];
    for (final r in replies) {
      final a = rep(r);
      final first = a.text.split('\n').first;
      final clip = first.length > 220 ? first.substring(0, 220) : first;
      // ignore: avoid_print
      print('REPLY "${a.intent}"  $r\n      => $clip');
    }
    for (final r in [
      'how many hosts are in like a slash twenty six',
      "what's the broadcast address of 192 dot 168 dot 10 dot 64 slash 26",
      'what is the mask for slash twenty four',
      'slash thirty two',
    ]) {
      final a = rep(r);
      final clip = a.text.length > 300 ? a.text.substring(0, 300) : a.text;
      // ignore: avoid_print
      print('REPLY "${a.intent}"  $r\n      => $clip');
    }
    // ignore: avoid_print
    print(
      'CANON slash: ${TextNormalizationPipeline.run('how many hosts are in like a slash twenty six').canonical}',
    );
    // ignore: avoid_print
    print(
      'CANON addr: ${TextNormalizationPipeline.run("what's the broadcast address of 192 dot 168 dot 10 dot 64 slash 26").canonical}',
    );
    // ignore: avoid_print
    print(
      'NORM addr: ${CasualEnglish.normalize("what's the broadcast address of 192 dot 168 dot 10 dot 64 slash 26")}',
    );
    // ignore: avoid_print
    print(
      'BRIDGE addr: ${NetworkIntent.bridgeBrief('2 routers 2 switches 4 pcs on ten dot ten dot ten dot zero slash twenty four')}',
    );
    // ignore: avoid_print
    print(
      'BRIDGE ospf: ${NetworkIntent.bridgeBrief('three routers running O S P F')}',
    );
    // ignore: avoid_print
    print(
      'BRIDGE hundred: ${NetworkIntent.bridgeBrief('a hundred and twenty pcs and six switches')}',
    );
  });
}
