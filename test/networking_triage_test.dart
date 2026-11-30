import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/services/networking_intellect.dart';
import 'package:net_builder/services/networking_language.dart';
import 'package:net_builder/services/networking_playbooks.dart';
import 'package:net_builder/services/networking_triage.dart';

/// The triage layer is judged on the reasoning, not the prose: a scope must
/// rule something out, a change must name its first test, two symptoms must
/// be tested for one shared cause, and a syslog line must decode to a state.
/// These tests phrase everything the way a user would, because that is the
/// half that used to be missing.
void main() {
  String text(String question) {
    final answer = NetworkingIntellect.answer(question);
    expect(answer, isNotNull, reason: 'must answer offline: $question');
    return answer!.text.toLowerCase();
  }

  group('scope narrows before the technology does', () {
    test('one host is worked from the edge, not the core', () {
      final answer = text('only my laptop cannot reach the file server');
      expect(answer, contains('only one host is affected'));
      expect(answer, contains('second host'));
      expect(answer, contains('ipconfig /all'));
    });

    test('everyone points at a shared dependency', () {
      final answer = text('everyone in the office has no internet');
      expect(answer, contains('everyone is affected'));
      expect(answer, contains('gateway'));
    });

    test('wireless-only proves the wired path good', () {
      final answer = text('wifi works but the wired ports are dead');
      expect(answer, contains('only wired clients fail'));
      expect(answer, contains('show interface'));
    });

    test('one VLAN is a boundary, not an outage', () {
      final answer = NetworkingIntellect.answer(
        'the trunk is not passing vlan 20 and only that vlan is affected',
      );
      expect(answer, isNotNull);
      expect(answer!.topic, 'vlan-trunk');
      expect(
        answer.text.toLowerCase(),
        contains('only one vlan or subnet fails'),
      );
      expect(
        answer.text.toLowerCase(),
        contains('what your report already narrows'),
      );
    });

    test('a fixed delay names a timer', () {
      final answer = text('it works for about 5 minutes then drops');
      expect(answer, contains('works for a while, then fails'));
      expect(answer, contains('lease'));
      expect(answer, contains('timer'));
    });

    test('two scopes are reported together', () {
      final answer = text('only my laptop is randomly dropping packets');
      expect(answer, contains('only one host is affected'));
      expect(answer, contains('the fault is intermittent'));
    });

    test('a healthy scope is not invented when the report has none', () {
      final answer = NetworkingIntellect.answer('bgp keeps bouncing');
      expect(answer, isNotNull);
      expect(
        answer!.text.toLowerCase(),
        isNot(contains('what your report already narrows')),
      );
    });
  });

  group('a named change is the prime suspect', () {
    test('an MTU change is tested with the path MTU', () {
      final answer = text('since we changed the mtu, https hangs');
      expect(answer, contains('prime suspect'));
      expect(answer, contains('ping -m do'));
      expect(answer, contains('path mtu'));
    });

    test('a switch replacement is checked against STP and the old config', () {
      final answer = text(
        'after we replaced the core switch, everything is slow',
      );
      expect(answer, contains('prime suspect'));
      expect(answer, contains('stp root'));
      expect(answer, contains('show spanning-tree root'));
      expect(answer, contains('rollback'));
    });

    test('a firmware upgrade is not fixed forward', () {
      final answer = text(
        'ever since the firmware upgrade the phones will not register',
      );
      expect(answer, contains('prime suspect'));
      expect(answer, contains('show boot'));
      expect(answer, contains('rollback'));
    });

    test('an unnamed change asks for the object', () {
      final direct = NetworkingTriage.change('since the change the app hangs');
      expect(direct, isNotNull);
      expect(
        direct!.text.toLowerCase(),
        contains('mentioned a change but not what changed'),
      );
      expect(direct.text.toLowerCase(), contains('mtu'));
    });
  });

  group('two symptoms are tested for one cause', () {
    test('a WLAN that joins and never gets an address is one fault', () {
      final answer = text(
        'wifi users cannot join and nobody gets an ip address',
      );
      expect(answer, contains('two symptoms'));
      expect(answer, contains('one join problem'));
      expect(answer, contains('dhcp'));
    });

    test('one fault does not become two tickets', () {
      final answer = NetworkingIntellect.answer(
        'ospf neighbours are not forming',
      );
      expect(answer, isNotNull);
      expect(answer!.text.toLowerCase(), isNot(contains('two symptoms')));
    });

    test('two symptoms from one family stay a single ladder', () {
      final answer = text('bgp keeps bouncing and the session keeps resetting');
      expect(answer, isNot(contains('two symptoms')));
    });
  });

  group('a pasted syslog line is decoded', () {
    test('a MAC flap explains the loop and the check', () {
      final answer = text(
        '%SW_MATM-4-MACFLAP_NOTIF: Host 0011.2233.4455 in vlan 20 is '
        'flapping between port Gi1/0/2 and port Gi1/0/9',
      );
      expect(answer, contains('warning'));
      expect(answer, contains('loop'));
      expect(answer, contains('show mac address-table'));
    });

    test('an OSPF adjacency change names the reason to read', () {
      final answer = text(
        '%OSPF-5-ADJCHG: Process 1, Nbr 10.0.0.2 on Gi0/1 from LOADING to '
        'FULL, Loading Done',
      );
      expect(answer, contains('dead timer'));
      expect(answer, contains('show ip ospf neighbor'));
    });

    test('an ASA deny decodes to the rule and the flow test', () {
      final answer = text(
        '%ASA-4-106023: Deny tcp src outside:203.0.113.5/443 dst '
        'inside:10.0.0.10/51515 by access-group "outside-in"',
      );
      expect(answer, contains('denied'));
      expect(answer, contains('show access-list'));
      expect(answer, contains('packet-tracer'));
    });

    test('an unknown mnemonic still decodes severity and next step', () {
      final answer = text('%FOO-3-BAR: interface Gi0/1 went down');
      expect(answer, contains('severity 3'));
      expect(answer, contains('foo'));
      expect(answer, contains('show logging'));
    });
  });

  group('a composite report gets a ladder, not a guess', () {
    test('connected but no internet starts with the address', () {
      final answer = text('connected to wifi but no internet');
      expect(answer, contains('checkpoints'));
      expect(answer, contains('169.254'));
      expect(answer, contains('ipconfig /all'));
    });

    test('ping works but the browser does not splits DNS, port and TLS', () {
      final answer = text('ping works but the website will not load');
      expect(answer, contains('nslookup'));
      expect(answer, contains('test-netconnection'));
      expect(answer, contains('never a cable fault'));
    });

    test('a vague complaint asks the three questions that narrow it', () {
      final answer = text('the network is acting weird');
      expect(answer, contains('three answers'));
      expect(answer, contains('scope'));
      expect(answer, contains('layer'));
    });
  });

  group('English folds onto the corpus', () {
    test('connected-with-no-internet becomes the connectivity index', () {
      expect(
        NetworkingLanguage.understand('connected to wifi but no internet'),
        contains('no connectivity'),
      );
    });

    test('a duplicate address is named the way the playbook indexes it', () {
      expect(
        NetworkingLanguage.understand('two devices have the same ip'),
        contains('duplicate ip'),
      );
    });

    test('an expired certificate reaches the certificate playbook', () {
      final answer = NetworkingIntellect.answer('cert expired');
      expect(answer, isNotNull);
      expect(answer!.topic, 'certificate-expiry');
      expect(answer.text.toLowerCase(), contains('openssl'));
    });

    test('a phone that will not register reaches the voice playbook', () {
      final answer = NetworkingIntellect.answer('the phones will not register');
      expect(answer, isNotNull);
      expect(answer!.topic, 'voice-registration');
    });

    test('the new rules stay idempotent', () {
      const samples = [
        'connected to wifi but no internet',
        'two devices have the same ip',
        'cert expired',
        'will not register',
        'calls keep dropping',
        'audio only goes one way',
      ];
      for (final sample in samples) {
        final once = NetworkingLanguage.understand(sample);
        expect(NetworkingLanguage.understand(once), once, reason: sample);
      }
    });
  });

  group('the ticket vocabulary reaches its playbook', () {
    String topic(String question) {
      final answer = NetworkingIntellect.answer(question);
      expect(answer, isNotNull, reason: question);
      return answer!.topic;
    }

    test('printing and access points', () {
      expect(topic('nobody can print since this morning'), 'printer-offline');
      expect(topic('one of the access points keeps rebooting'), 'ap-reboot');
    });

    test('a device that keeps dropping off', () {
      expect(topic('the camera keeps going offline'), 'device-offline');
    });

    test('a client that cannot see the SSID reaches the join playbook', () {
      expect(
        topic('the new laptop cannot see the corporate wifi'),
        'wifi-join',
      );
    });

    test('where to start is a method answer, not a definition', () {
      final answer = text(
        'what should i check first, the switch or the firewall',
      );
      expect(answer, contains('scope'));
      expect(answer, contains('layer 2'));
      expect(answer, contains('ping'));
    });

    test('DNS silence and a BGP peer with no routes', () {
      expect(
        topic('the dns server is not answering for guest vlan'),
        'dns-failing',
      );
      expect(
        topic('the bgp session to our isp is up but we get no routes'),
        'bgp-no-prefixes',
      );
    });

    test('voice, service state and the link LED', () {
      expect(
        topic('the phones sound like robots when we call the branch'),
        'voice-quality',
      );
      expect(topic('the phone says no service'), 'voice-registration');
      expect(topic('the access point shows amber'), 'amber-link');
    });

    test('address and trunk phrasings', () {
      expect(topic('the pcs get a 169 address'), 'dhcp-client-no-ip');
      expect(topic('the trunk shows vlan 30 not forwarding'), 'vlan-trunk');
    });

    test('connecting but no internet takes the ladder', () {
      final answer = text('the laptop connects to wifi but says no internet');
      expect(answer, contains('checkpoints'));
      expect(answer, contains('169.254'));
    });

    test('IP but not name is a name-resolution scope', () {
      final answer = text('the server is reachable by ip but not by name');
      expect(answer, contains('ip works and the name does not'));
      expect(answer, contains('nslookup'));
    });

    test('an internal app is an application scope', () {
      final answer = text('internet works but our internal app times out');
      expect(answer, contains('only one application fails'));
    });

    test('a scheduled flap is a schedule, not a random fault', () {
      final answer = text('every day at 2 am the wan flaps');
      expect(answer, contains('the fault keeps a schedule'));
      expect(answer, contains('backup'));
    });

    test('an ISP upgrade is not misread as firmware', () {
      final answer = text('after the isp upgrade inbound email stopped');
      expect(answer, contains('provider or wan change'));
      expect(answer, isNot(contains('firmware or software change')));
    });
  });

  group('the second ticket vocabulary', () {
    String topic(String question) {
      final answer = NetworkingIntellect.answer(question);
      expect(answer, isNotNull, reason: question);
      return answer!.topic;
    }

    test('an address without a gateway is a local ARP problem', () {
      expect(
        topic('the laptop gets an ip but cannot ping the gateway'),
        'gateway-unreachable',
      );
    });

    test('a device that reloads without a command', () {
      expect(topic('the router reloaded by itself'), 'device-reloads');
    });

    test('a vPC peer link is not an ordinary interface flap', () {
      expect(topic('the vpc peer link is down'), 'vpc-mlag');
    });

    test(
      'the controller says the AP is down, and an AP that will not join',
      () {
        expect(
          topic('the wireless controller shows the ap as down'),
          'ap-reboot',
        );
        expect(topic('the ap is not joining the controller'), 'ap-capwap-join');
      },
    );

    test('console access and a shared drive are reachability first', () {
      expect(topic('the new switch has no console access'), 'mgmt-lockout');
      expect(
        topic('users cannot access the shared drive'),
        'cannot-reach-host',
      );
    });

    test('late collisions name the duplex fault even on an uplink', () {
      expect(topic('we see late collisions on the uplink'), 'duplex-mismatch');
    });

    test('NTP one hour off and split DNS', () {
      expect(topic('ntp is off by one hour'), 'clock-drift-dst');
      expect(
        topic('the dns answer is different from inside and outside'),
        'dns-selective',
      );
    });

    test('missing, invisible and dropped BGP prefixes', () {
      expect(topic('our ospf routes are missing from bgp'), 'bgp-no-prefixes');
      expect(
        topic(
          'our bgp prefix is advertised but not visible on the looking glass',
        ),
        'bgp-no-prefixes',
      );
      expect(
        topic('the edge router is dropping bgp prefixes'),
        'bgp-no-prefixes',
      );
    });

    test('pruning, rejecting calls and a PoE phone at night', () {
      expect(topic('the trunk is pruning vlan 40'), 'vlan-trunk');
      expect(
        topic('the voice gateway is rejecting calls'),
        'voice-registration',
      );
      expect(topic('the poe phone reboots at night'), 'poe-failing');
    });

    test('a guest network join is still a join', () {
      expect(topic('the laptop cannot join the guest network'), 'wifi-join');
    });

    test('a session that dies after 30 minutes is a timer', () {
      final answer = text('the firewall drops sessions after 30 minutes');
      expect(answer, contains('works for a while'));
      expect(answer, contains('session timeout'));
    });

    test('a camera that pings but has no image is a service path', () {
      final answer = text('the camera has no image but pings');
      expect(answer, contains('ping proves the path'));
      expect(answer, contains('port'));
    });

    test('a guest portal that does not load is DNS and the walled garden', () {
      final answer = text('the guest portal does not load');
      expect(answer, contains('walled garden'));
    });

    test('work from one vlan but not another is the inter-vlan path', () {
      final answer = text('the printer prints from one vlan but not another');
      expect(answer, contains('return route'));
    });

    test('a link that is up with no traffic walks forwarding', () {
      final answer = text('the link is up but there is no traffic');
      expect(answer, contains('arp'));
      expect(answer, contains('forwarding'));
    });

    test('a firewall rule that does not work, and a subnet but not a host', () {
      expect(topic('the new firewall rule does not work'), 'acl-blocking');
      expect(
        topic('the acl allows the subnet but not the host'),
        'acl-blocking',
      );
    });

    test('a backup window that is too short is a transfer problem', () {
      expect(topic('the backup window is too short'), 'slow-wan-transfer');
    });
  });

  group('the playbook list is ordered, not just filtered', () {
    test('the most specific match is first', () {
      final matches = NetworkingPlaybooks.matches(
        'bgp neighbour stuck in active',
        limit: 3,
      );
      expect(matches, isNotEmpty);
      expect(matches.first.playbook.id, 'bgp-active');
      expect(matches.first.signalLength, greaterThan(0));
    });

    test('a technology without its symptom is not a match', () {
      expect(NetworkingPlaybooks.matches('stuck in active'), isEmpty);
    });
  });

  group('boundaries still hold', () {
    test('definitions are not triaged', () {
      expect(NetworkingIntellect.answer('what is ospf'), isNull);
      expect(NetworkingIntellect.answer('what is mtu'), isNull);
    });

    test('build briefs are still the planner', () {
      expect(
        NetworkingIntellect.answer('build a 2 router lab with ospf'),
        isNull,
      );
      expect(
        NetworkingIntellect.answer('2 routers, 2 switches and 10 pcs'),
        isNull,
      );
    });

    test('purchases are still the advisor', () {
      expect(NetworkingIntellect.answer('is a poe switch worth it?'), isNull);
      expect(
        NetworkingIntellect.answer('which is better, fiber or copper?'),
        isNull,
      );
    });
  });
}
