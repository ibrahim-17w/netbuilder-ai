import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

/// The coverage battery: the questions this app promises to answer offline,
/// asked the way a student asks them.
///
/// This is a ratchet, not a wish list. Every question in [questions] must get
/// a real answer - an entry, a ladder, a method, a fact, a duration - never
/// the plan prompt and never a line about what the material covers. A
/// question that regresses fails here before a user finds it.
///
/// A gap that is real and known is named in [knownGaps] with the reason; the
/// test allows exactly those and nothing else, and the ceiling keeps the list
/// from growing back into a wall. When one is fixed, delete it from the list:
/// the comparison is a subset check, so the battery can only get stricter.
void main() {
  /// The plan prompt and the coverage wall. Neither is an answer to a
  /// networking question, and both are what this battery exists to keep out.
  const deadEnds = [
    'tell me the devices and routing you want',
    'not in my offline material',
    'offline material',
    'does not match a fault state i can name yet',
  ];

  AssistantReply ask(String text, {List<ChatMessage> history = const []}) =>
      OfflineAssistantService.reply(
        rawText: text,
        normalized: CasualEnglish.normalize(text),
        target: 'packet-tracer',
        history: history,
      );

  /// The reply is an answer: a real body, from a branch that answered rather
  /// than from the fall-through, and no dead-end wording.
  ///
  /// An interactive ladder counts as an answer. Its first turn is one
  /// question by design ("what does the port show?"), and the chips under it
  /// are the ways forward - the opposite of a dead end.
  String? gap(String question, AssistantReply reply) {
    final text = reply.text.toLowerCase();
    for (final phrase in deadEnds) {
      if (text.contains(phrase)) return 'dead-end wording: "$phrase"';
    }
    if (reply.intent == 'vague' || reply.intent == 'build') {
      return 'not answered (intent ${reply.intent})';
    }
    final ladder =
        reply.intent == 'troubleshoot' &&
        (reply.flowState?.isNotEmpty ?? false);
    if (!ladder && reply.text.trim().length < 80) {
      return 'too short to answer: "${reply.text.trim()}"';
    }
    return null;
  }

  // --- definitions and explanations ---------------------------------------
  const definitions = [
    'what is ospf',
    'what is bgp',
    'what is eigrp',
    'what is a vlan',
    'what is a trunk port',
    'what is router-on-a-stick',
    'what is the difference between a hub and a switch',
    'what is the difference between a router and a switch',
    'what is a modem',
    'what is a subnet mask',
    'what is cidr',
    'what is the purpose of the ttl field',
    'what is a collision domain',
    'what is a broadcast domain',
    'is a switch layer 2 or layer 3',
    'what happens when i open a website',
    'what is vlan hopping',
    'what is ip sla',
    'how do acls work',
    'what is dhcp',
    'what is dns',
    'what is nat',
    'what is spanning tree',
    'what is etherchannel',
    'what is a default route',
    'what is mtu',
    'what is qos',
    'what is a wildcard mask',
    'what is administrative distance',
    'what is an lsa',
  ];

  // --- why, how, numbers and defaults -------------------------------------
  const howTo = [
    'how do i configure ospf',
    'how do i configure ssh on a switch',
    'how do i configure a trunk port',
    'how do i configure vlan 10 on a switch',
    'how do i set up dhcp on a router',
    'how do i configure pat overload',
    'how do i secure wifi with wpa2',
    'how do i enable port security on a switch',
    'how do i configure hsrp',
    'how do i make a static route',
    'how does spanning tree work',
    'why does stp block a port',
    'what are the spanning tree port roles',
    'what are the ospf timers',
    'what is the ospf cost',
    'how many hosts does a /28 subnet support',
    'what is the wildcard mask for /27',
    'how does route summarization work',
    'how do i verify ospf neighbors',
    'how do i read a routing table',
    'what is the default administrative distance of ospf',
    'is ospf on by default',
    'is spanning tree on by default',
    'what are the port security defaults',
    'what is the default vlan',
    'how many ports does a 2960 switch have',
    'what interfaces does a 2911 have',
    'how do i back up the configuration',
    'how do i reset a switch to factory defaults',
    'how do i subnet 192.168.1.0/24 into four networks',
  ];

  // --- Packet Tracer, the tool itself --------------------------------------
  const packetTracer = [
    'how do i open the cli in packet tracer',
    'where do i type commands in packet tracer',
    'how do i set a static ip on a pc in packet tracer',
    'how do i use simulation mode in packet tracer',
    'how do i add a module to a router in packet tracer',
    'how do i set up wifi in packet tracer',
    'how do i set up a dhcp server in packet tracer',
    'how do i make a web server in packet tracer',
    'how do i connect two routers with a serial cable in packet tracer',
    'how do i save my work in packet tracer',
    'how do i delete a cable in packet tracer',
    'how do i add a note in packet tracer',
    'what is the difference between the logical and physical workspace',
    'which cable connects a router to a switch in packet tracer',
    'what do i type when a router asks about the initial configuration dialog',
    'how do i ping in packet tracer',
  ];

  // --- faults, the way a user reports them ---------------------------------
  const faults = [
    'my pc cannot ping the gateway',
    'pc1 cannot ping pc2',
    'request timed out when pinging across routers',
    'the link between the switches is down',
    'pc3 suddenly lost connection to everything',
    'i can ping 8.8.8.8 but not google.com',
    'the network is slow only at 9am',
    'users say the network drops every hour',
    'i changed the ip on my pc and now nothing works',
    'after adding an acl the network broke',
    'the switch port keeps going into err-disable',
    'gi0/1 is err disabled',
    'ospf neighbors are stuck in exstart',
    'bgp neighbor stuck in active',
    'dhcp clients get 169.254 addresses',
    'the trunk is not passing vlan 20',
    'nat is not translating',
    'wifi clients connect but have no internet',
    'vlan 10 cannot reach vlan 20',
    'a loop took the network down',
    'the router shows red triangle on the link',
    'ping works but the website does not open',
    'the port light is amber',
    'only my laptop cannot reach the file server',
    'what is the first thing to check when a pc has no internet',
    'how do i troubleshoot a slow network',
  ];

  // --- everyday English and typos ------------------------------------------
  const everyday = [
    'what is cdir',
    'our ospf neighbours never form',
    'the vlans are not talking',
    'bundle the two links between the switches',
    'turn off the port fa0/1',
    'put fa0/1 in vlan 20',
    'only one device per port please',
    'the wifi password is not working',
    'traffic dies when it crosses the tunnel',
    'nobody can get an ip address this morning',
    'the internet is down for everyone',
  ];

  // --- follow-ups, with the answer they continue ---------------------------
  final followUps = <({String ask, String answer})>[
    (ask: 'what is ospf', answer: 'why'),
    (ask: 'what is ospf', answer: 'what about the timers'),
    (ask: 'what is ospf', answer: 'and the cost?'),
    (ask: 'what is ospf', answer: 'is it secure'),
    (ask: 'how does spanning tree work', answer: 'and the port roles?'),
    (ask: 'how does spanning tree work', answer: 'is it on by default'),
    (ask: 'how does spanning tree work', answer: 'give me the commands'),
    (ask: 'how does spanning tree work', answer: 'shorter'),
    (ask: 'how does spanning tree work', answer: 'simpler'),
    (ask: 'how does spanning tree work', answer: 'how do i verify it'),
    (ask: 'how do i configure ospf', answer: 'why'),
    (ask: 'how do i configure ssh on a switch', answer: 'give me the commands'),
    (ask: 'what is a vlan', answer: 'and a trunk?'),
    (ask: 'the link between the switches is down', answer: 'its still red'),
    (ask: 'what is router-on-a-stick', answer: 'more detail'),
  ];

  /// Real, known gaps: questions the corpus does not answer yet. Each entry
  /// says what is missing, so the next person knows what to write. This list
  /// may only get shorter.
  const knownGaps = <String, String>{};

  test('the battery is the promised breadth', () {
    final all = [
      ...definitions,
      ...howTo,
      ...packetTracer,
      ...faults,
      ...everyday,
      for (final turn in followUps) '${turn.ask} -> ${turn.answer}',
    ];
    expect(all.length, greaterThanOrEqualTo(100));
    expect(knownGaps.length, lessThanOrEqualTo(4));
  });

  test('every definition gets an entry, not a wall', () {
    final failures = <String, String>{};
    for (final question in definitions) {
      final reason = gap(question, ask(question));
      if (reason != null) failures[question] = reason;
    }
    expect(
      failures.keys.where((q) => !knownGaps.containsKey(q)).toList(),
      isEmpty,
      reason: failures.entries
          .where((e) => !knownGaps.containsKey(e.key))
          .map((e) => '${e.key}: ${e.value}')
          .join('\n'),
    );
  });

  test('every how-to gets the commands or the method', () {
    final failures = <String, String>{};
    for (final question in howTo) {
      final reason = gap(question, ask(question));
      if (reason != null) failures[question] = reason;
    }
    expect(
      failures.keys.where((q) => !knownGaps.containsKey(q)).toList(),
      isEmpty,
      reason: failures.entries
          .where((e) => !knownGaps.containsKey(e.key))
          .map((e) => '${e.key}: ${e.value}')
          .join('\n'),
    );
  });

  test('every Packet Tracer how-to is answered in the tool\'s own terms', () {
    final failures = <String, String>{};
    for (final question in packetTracer) {
      final reason = gap(question, ask(question));
      if (reason != null) failures[question] = reason;
    }
    expect(
      failures.keys.where((q) => !knownGaps.containsKey(q)).toList(),
      isEmpty,
      reason: failures.entries
          .where((e) => !knownGaps.containsKey(e.key))
          .map((e) => '${e.key}: ${e.value}')
          .join('\n'),
    );
  });

  test('every fault gets a ladder or the method', () {
    final failures = <String, String>{};
    for (final question in faults) {
      final reason = gap(question, ask(question));
      if (reason != null) failures[question] = reason;
    }
    expect(
      failures.keys.where((q) => !knownGaps.containsKey(q)).toList(),
      isEmpty,
      reason: failures.entries
          .where((e) => !knownGaps.containsKey(e.key))
          .map((e) => '${e.key}: ${e.value}')
          .join('\n'),
    );
  });

  test('everyday English reaches the same entries', () {
    final failures = <String, String>{};
    for (final question in everyday) {
      final reason = gap(question, ask(question));
      if (reason != null) failures[question] = reason;
    }
    expect(
      failures.keys.where((q) => !knownGaps.containsKey(q)).toList(),
      isEmpty,
      reason: failures.entries
          .where((e) => !knownGaps.containsKey(e.key))
          .map((e) => '${e.key}: ${e.value}')
          .join('\n'),
    );
  });

  test('a follow-up continues the answer before it', () {
    final failures = <String, String>{};
    for (final turn in followUps) {
      final first = ask(turn.ask);
      final history = [
        ChatMessage(role: 'user', text: turn.ask),
        ChatMessage(role: 'model', text: first.text),
      ];
      final reply = ask(turn.answer, history: history);
      final label = '${turn.ask} -> ${turn.answer}';
      final reason = gap(label, reply);
      if (reason != null) failures[label] = reason;
      // A follow-up must answer the follow-up, not repeat the first answer.
      if (reply.text.trim() == first.text.trim()) {
        failures[label] = 'repeated the answer above verbatim';
      }
    }
    expect(
      failures.keys.where((q) => !knownGaps.containsKey(q)).toList(),
      isEmpty,
      reason: failures.entries
          .where((e) => !knownGaps.containsKey(e.key))
          .map((e) => '${e.key}: ${e.value}')
          .join('\n'),
    );
  });

  test('an unrelated question is declined, never claimed', () {
    for (final question in [
      'how do I set up an email marketing campaign',
      'write me a python function',
      'what is the capital of france',
    ]) {
      final reply = ask(question);
      expect(reply.intent, 'offtopic', reason: question);
      expect(
        reply.text.toLowerCase(),
        isNot(contains('offline material')),
        reason: question,
      );
    }
  });
}
