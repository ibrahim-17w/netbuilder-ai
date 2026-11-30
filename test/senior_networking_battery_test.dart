import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/networking_intellect.dart';

/// The questions a senior network engineer is expected to answer without
/// reaching for a search engine, and the token the answer must contain.
void main() {
  void expectAnswer(String question, String token) {
    final answer = NetworkingIntellect.answer(question);
    expect(answer, isNotNull, reason: question);
    expect(
      answer!.text.toLowerCase(),
      contains(token.toLowerCase()),
      reason: question,
    );
  }

  group('diagnosis: a named fault gets a playbook, not a definition', () {
    test('routing protocols', () {
      expectAnswer('bgp neighbor stuck in active', '179');
      expectAnswer('bgp neighbor stuck in idle', 'idle');
      expectAnswer('bgp peer is up but no prefixes', 'prefix');
      expectAnswer('ospf stuck in exstart', 'mtu');
      expectAnswer('ospf neighbor stuck in init', 'init');
      expectAnswer('ospf stuck in loading', 'lsa');
      expectAnswer('eigrp stuck in active', 'sia');
      expectAnswer('isis adjacency not coming up', 'level');
      expectAnswer('bfd session is down', 'bfd');
      expectAnswer('route missing from the routing table', 'route');
      expectAnswer('routing loop', 'ttl');
      expectAnswer('redistribution loop', 'tag');
    });

    test('switching', () {
      expectAnswer('vlan not passing on a trunk', 'allowed');
      expectAnswer('port is err-disabled', 'err-disabled');
      expectAnswer('mac address flapping', 'flapping');
      expectAnswer('broadcast storm', 'broadcast');
      expectAnswer('lacp bundle not forming', 'lacp');
      expectAnswer('vpc peer link down', 'peer-link');
      expectAnswer('port security violation', 'violation');
    });

    test('services and security', () {
      expectAnswer('dhcp not giving ip addresses', '169.254');
      expectAnswer('dhcp snooping blocking clients', 'trust');
      expectAnswer('dynamic arp inspection dropping traffic', 'binding');
      expectAnswer('hsrp both active', 'priority');
      expectAnswer('ntp not syncing', 'stratum');
      expectAnswer('dns resolution failing', 'dns');
      expectAnswer('ipsec phase 1 not coming up', 'ike');
      expectAnswer('ipsec tunnel flapping', 'phase');
      expectAnswer('nat not translating', 'translation');
      expectAnswer('acl blocking traffic', 'acl');
      expectAnswer('802.1x authentication failing', 'radius');
      expectAnswer('vrf route missing', 'vrf');
    });

    test('wireless, overlay and performance', () {
      expectAnswer('wifi client cannot join', 'ssid');
      expectAnswer('wifi clients keep dropping', 'rssi');
      expectAnswer('vxlan not passing traffic', 'vni');
      expectAnswer('multicast not reaching receivers', 'reverse');
      expectAnswer('voice quality is bad', 'jitter');
      expectAnswer('poe device not powering on', 'poe');
      expectAnswer('aws connectivity failing', 'security group');
      expectAnswer('network is slow', 'latency');
      expectAnswer('packet loss', 'loss');
      expectAnswer('large pings fail but small pings work', 'mtu');
      expectAnswer('traffic works one way only', 'asymmetric');
      expectAnswer('high cpu on the router', 'cpu');
      expectAnswer('interface errors', 'crc');
      expectAnswer('traceroute shows stars', 'icmp');
    });

    test('advanced faults', () {
      expectAnswer('duplex mismatch on a switch port', 'late collisions');
      expectAnswer('interface keeps going down', 'carrier');
      expectAnswer('duplicate ip address conflict', 'dhcp binding');
      expectAnswer('spanning tree root keeps changing', 'root guard');
      expectAnswer('bgp route reflector not reflecting routes', 'cluster id');
      expectAnswer('mpls ldp session down', '646');
      expectAnswer('dhcp relay not working', 'giaddr');
      expectAnswer('ipv6 slaac not working', '133');
      expectAnswer('nat translation table full', 'translation table');
      expectAnswer('firewall ha failed over', 'monitored interface');
      expectAnswer('stack member not joining', 'ring');
      expectAnswer('dmvpn nhrp not resolving', 'nhrp');
      expectAnswer('sdwan tunnel is down', 'certificate');
      expectAnswer('load balancer returns 502', 'health check');
      expectAnswer('certificate expired on the firewall', 'notafter');
      expectAnswer('tcam full on the switch', 'fib');
    });
  });

  group('reference: the number is the answer', () {
    test('timers and distances', () {
      expectAnswer('what is the default ospf hello timer', '10');
      expectAnswer('what is the default bgp keepalive timer', '60');
      expectAnswer('what is the administrative distance of ospf', '110');
      expectAnswer('how many vlans are there', '4094');
      expectAnswer('what is the dscp for ef', '46');
    });

    test('ports, overhead and addresses', () {
      expectAnswer('what port does bgp use', '179');
      expectAnswer('how much overhead does vxlan add', '50');
      expectAnswer('how much overhead does gre add', '24');
      expectAnswer('what is the ospf multicast address', '224.0.0.5');
      expectAnswer('what is the bgp best path order', 'weight');
    });

    test('lifetimes, timers and capacity', () {
      expectAnswer('what are the ipsec lifetimes', '86400');
      expectAnswer('what are the nat timeouts', '86400');
      expectAnswer('what are the lacp timers', '90');
      expectAnswer('how many routes are in the bgp table', 'one million');
      expectAnswer('how many clients per wifi access point', 'airtime');
      expectAnswer(
        'what percent should qos give the priority queue',
        'policed',
      );
      expectAnswer('what is the mac address aging time', '300');
    });
  });

  group('technology: definition, mechanism and the trade-off', () {
    test('the catalog covers the modern stack', () {
      expectAnswer('what is evpn', 'route type');
      expectAnswer('what is mlag', 'peer-link');
      expectAnswer('what is segment routing', 'sid');
      expectAnswer('what is isis', 'net');
      expectAnswer('what is bfd', '3784');
      expectAnswer('what is dmvpn', 'nhrp');
      expectAnswer('what is gre', 'multicast');
      expectAnswer('what is macsec', '802.1ae');
      expectAnswer('what is qinq', 's-vlan');
      expectAnswer('what is lacp', 'lacpdu');
      expectAnswer('what is capwap', '5246');
      expectAnswer('what is wifi 6', 'ofdma');
      expectAnswer('what is wifi 7', 'mlo');
      expectAnswer('what is eap-tls', 'certificate');
    });

    test('design and operations', () {
      expectAnswer('what is a failure domain', 'failure domain');
      expectAnswer('difference between l2 and l3 access', 'stp');
      expectAnswer('what is copp', 'policer');
      expectAnswer('what is urpf', 'strict');
      expectAnswer('what is rpki', 'roa');
      expectAnswer('what is ospfv3', 'link-local');
      expectAnswer('what is slaac', 'router advertisement');
      expectAnswer('what is neighbor discovery', '135');
      expectAnswer('what is dhcp snooping', 'binding');
      expectAnswer('what is a transit gateway', 'attachment');
      expectAnswer('how many access switches per closet', 'poe');
    });

    test('services, security and operations', () {
      expectAnswer('what is pat', 'overload');
      expectAnswer('what is a dhcp relay', 'giaddr');
      expectAnswer('what is dns ttl', 'cache');
      expectAnswer('what is gratuitous arp', 'unsolicited');
      expectAnswer('what is icmp type 3 code 4', 'fragmentation');
      expectAnswer('what is a route target', 'import');
      expectAnswer('what is a rendezvous point', 'shared');
      expectAnswer('what is nat64', 'dns64');
      expectAnswer('what is dhcpv6 prefix delegation', 'ia_pd');
      expectAnswer('what is policy based routing', 'next hop');
      expectAnswer('what is firewall active standby', 'state');
      expectAnswer('what is tls inspection', 'proxy ca');
      expectAnswer('what is rtbh', 'null');
      expectAnswer('what is microsegmentation', 'lateral');
      expectAnswer('what is sd-access', 'lisp');
      expectAnswer('what is an epg', 'contract');
      expectAnswer('how do i secure a switch', 'bpdu guard');
      expectAnswer('what is the throughput of a t1', '1.544');
      expectAnswer('what is the latency budget for voice', '150 ms');
      expectAnswer(
        'how many power outlets for a rack',
        'two independent circuits',
      );
      expectAnswer('how many ntp servers', 'four is the design number');
    });

    test('transport, access and architecture', () {
      expectAnswer('what is esi', 'designated forwarder');
      expectAnswer('what is gpon', 'splitter');
      expectAnswer('what is dwdm', 'wavelength');
      expectAnswer('what is dom in optics', 'rx power');
      expectAnswer('what is fixed wireless', 'cpe');
      expectAnswer('what is switch stacking', 'ring');
      expectAnswer('what is ipam', 'ddi');
      expectAnswer('what is network automation', 'source of truth');
      expectAnswer('what is capacity planning', 'busy hour');
      expectAnswer('what is change management', 'rollback');
      expectAnswer('what is root cause analysis', 'timeline');
      expectAnswer('what is wifi 6e', '6 ghz');
      expectAnswer('what is vrf-lite', 'route leaking');
      expectAnswer('what is hub and spoke', 'full mesh');
      expectAnswer('what is ntp stratum', 'reference clock');
      expectAnswer('what is syslog severity', '514');
      expectAnswer('what is an snmp trap', '162');
    });
  });

  group('the second wave: IPv6, security, fabric, cloud and operations', () {
    test('IPv6', () {
      expectAnswer('why do my ipv6 clients get an address but no dns', 'slaac');
      expectAnswer('how do i do ipv6 subnets for 100 sites', '/48');
      expectAnswer('how do i block rogue ipv6 router advertisements', 'icmpv6');
      expectAnswer('what is the ipv6 loopback address', '::1');
      expectAnswer('why does ipv6 neighbor discovery fail', 'icmpv6');
    });

    test('security', () {
      expectAnswer(
        'how do i stop mac spoofing on access ports',
        'port security',
      );
      expectAnswer('how do i segment iot devices', 'deny');
      expectAnswer('how do i protect the control plane', 'rate-limits');
      expectAnswer('what is sgt and trustsec', 'sgacl');
      expectAnswer('how do i inspect tls traffic', 'proxy ca');
      expectAnswer('how do i prevent arp spoofing', 'binding');
      expectAnswer(
        'how many simultaneous vpn users can a router handle',
        'ipsec sa',
      );
    });

    test('fabric and WAN', () {
      expectAnswer('how does evpn multihoming work', 'designated forwarder');
      expectAnswer('what is anycast gateway', 'nearest');
      expectAnswer('what is a fabric underlay', 'ecmp');
      expectAnswer('what is dmvpn', 'nhrp');
      expectAnswer('how do i get sub second failover on the wan', 'bfd');
      expectAnswer('how do i test path mtu', 'fragmentation');
      expectAnswer('would you run ospf over a wan', 'flood');
    });

    test('cloud', () {
      expectAnswer('how do i connect two vpcs', 'transitive');
      expectAnswer(
        'how do i design a cloud landing zone network',
        'address plan',
      );
      expectAnswer('why can my lambda not reach the internet', 'vpc');
      expectAnswer('what is private link', 'endpoint');
    });

    test('wireless and access', () {
      expectAnswer('how do i stop guests reaching the lan', 'isolation');
      expectAnswer('why do my access points keep rebooting', 'poe');
      expectAnswer('what is wpa3', 'sae');
      expectAnswer('why is my 6ghz coverage bad', '6 ghz');
    });

    test('operations and physical', () {
      expectAnswer('how do i back up switch configs', 'archive');
      expectAnswer('what should i monitor on a switch', 'crc');
      expectAnswer('what is a runbook', 'rollback');
      expectAnswer('how do i document a network', 'ipam');
      expectAnswer('how do i test a fiber link', 'otdr');
      expectAnswer(
        'how do i troubleshoot intermittent connectivity',
        'eliminated',
      );
      expectAnswer(
        'how do i prove the network is not the problem',
        'one variable',
      );
    });

    test('routing judgement', () {
      expectAnswer('is a flat network ever ok', 'broadcast');
      expectAnswer(
        'how do i make the network redundant without doubling cost',
        'recovery time',
      );
      expectAnswer('how do i decide between l2 and l3 to the access', 'stp');
      expectAnswer('why is my default route not working', 'next hop');
      expectAnswer('how do i do conditional default origination', 'route map');
      expectAnswer(
        'what is a floating static route',
        'administrative distance',
      );
      expectAnswer('why is a route in the rib but not the fib', 'forwarding');
      expectAnswer('how do i do anycast dns', 'nearest');
      expectAnswer('users say the network is slow what do i check', 'latency');
      expectAnswer(
        'how do i plan ip addresses for 40 branches',
        '10.20.0.0/16',
      );
      expectAnswer('how do i plan vlans for a building', 'vlan 20');
      expectAnswer('how do i size the wan link for 200 users', 'busy-hour');
      expectAnswer('how many ip addresses do i need for 500 users', '/22');
    });
  });

  group('calculation: the number is computed, not remembered', () {
    test('subnets', () {
      expectAnswer('how many hosts does a /28 subnet support', '14');
      expectAnswer('how many hosts in 10.1.2.0/26', '62');
      expectAnswer('what is the wildcard mask for /27', '0.0.0.31');
      expectAnswer('split 10.0.0.0/22 into /24s', '4');
    });
  });

  group('third wave: arithmetic, design and the newer tickets', () {
    test('calculators show the arithmetic', () {
      expectAnswer(
        'what is the network address of 10.20.30.40/26',
        '10.20.30.0',
      );
      expectAnswer(
        'what is the broadcast address of 192.168.10.128/25',
        '192.168.10.255',
      );
      expectAnswer(
        'what is the first usable address in 172.16.32.0/22',
        '172.16.32.1',
      );
      expectAnswer('how many /24s are in a /20', '16');
      expectAnswer(
        'what is the ospf cost of a 100 megabit link',
        'reference 100 mbps: cost 1',
      );
      expectAnswer('what is the stp cost of a 1 gigabit link', '4');
      expectAnswer('how many poe cameras fit on a 370w switch', '10 devices');
      expectAnswer('what subnet do 10.0.0.1 and 10.0.0.6 share', '10.0.0.0/29');
    });

    test('design questions get a number, not a lecture', () {
      expectAnswer('how many subnets do i need for 5000 employees', '16384');
      expectAnswer(
        'how do i split a /22 for 4 floors with room to grow',
        'growth reserve',
      );
      expectAnswer(
        'what qos markings should i trust at the edge',
        'trust boundary',
      );
      expectAnswer('how many aps for a 40000 sq ft warehouse', 'aisle');
      expectAnswer('what channels for 2.4 ghz dense office', '1, 6 and 11');
      expectAnswer('single area or multi area ospf', 'area 0');
      expectAnswer('how do i multihome to two isps', 'local preference');
      expectAnswer('how do i influence inbound traffic with bgp', 'as-path');
      expectAnswer('what cabling for 10 gig over 100 meters', 'cat6a');
      expectAnswer(
        'how do i handle overlapping addresses after an acquisition',
        'vrf',
      );
      expectAnswer('how do i prepare for a 100g backbone', 'sr4');
      expectAnswer('we are out of ip addresses', 'reclaim');
      expectAnswer('is bgp needed between my cores', 'route reflector');
      expectAnswer(
        'my boss wants to move to the cloud is my network ready',
        'address plan',
      );
      expectAnswer('which switch should be the stp root bridge', '4096');
      expectAnswer('how many vlans do i need for 200 users', '/23');
      expectAnswer(
        'what is the difference between store and forward and cut through',
        'cut-through',
      );
      expectAnswer('how does flow control work on ethernet', 'pause');
      expectAnswer(
        'what is the difference between a trunk and an access port',
        'untagged',
      );
    });

    test('the newer tickets get a playbook', () {
      expectAnswer(
        'ospf neighbor forms on one link but not the other',
        'per-link',
      );
      expectAnswer('traffic is taking the backup link', 'ranking');
      expectAnswer('ssh to the switch times out but ping works', 'tcp 22');
      expectAnswer('wifi is slow in the afternoon', 'airtime');
      expectAnswer('two dhcp servers are both answering', 'first offer');
      expectAnswer('dns works for some names but not others', 'resolver');
      expectAnswer('vrrp is flapping', 'virtual mac');
      expectAnswer('some https sites fail but others work', 'per-site');
      expectAnswer('bgp table is growing fast', 'redistribution');
      expectAnswer(
        'tacacs login fails after a certificate rotation',
        'trust relationship',
      );
      expectAnswer('multicast video freezes at the receiver', 'querier');
      expectAnswer('traffic drops over a gre tunnel', '24 bytes');
      expectAnswer('vpc orphan port', 'peer link');
      expectAnswer('high latency to one host only', 'duplex');
    });

    test('reference facts that used to be generic', () {
      expectAnswer(
        'what is the default ttl for a dns a record',
        'no standard default',
      );
      expectAnswer('what is the size of an 802.1q tag', '4 bytes');
      expectAnswer('how much overhead does ipsec esp add', 'esp header');
      expectAnswer('how does longest prefix match work', 'most specific');
      expectAnswer('what dhcp options matter', 'classless static routes');
      expectAnswer('why is ntp important for logging', 'join key');
      expectAnswer('what is the difference between mtu and mss', '1460');
      expectAnswer('how does bgp route dampening work', 'suppress');
      expectAnswer('what is a private vlan used for', 'isolated');
      expectAnswer(
        'what is the difference between 80 and 160 mhz channels',
        '160 mhz',
      );
      expectAnswer('how does vlan pruning work', 'allowed');
      expectAnswer(
        'what is the difference between a routed port and an svi',
        'no switchport',
      );
      expectAnswer(
        'what is the difference between graceful restart and nsf',
        'non-stop forwarding',
      );
    });

    test('the purchase boundary still holds', () {
      for (final question in const [
        'should i buy a 100g switch for the core',
        'which firewall should i choose for the office',
        'what vpn should i use for two offices',
      ]) {
        expect(NetworkingIntellect.answer(question), isNull, reason: question);
      }
    });
  });

  group('fourth wave: tickets written the way people write them', () {
    test('transfer and optic complaints get arithmetic and a check list', () {
      expectAnswer('our backup takes 14 hours over the wan', 'window');
      expectAnswer('the backup takes all night', 'bandwidth-delay product');
      expectAnswer('sfp is not recognized', 'eeprom');
      expectAnswer(
        'the new 10g link will not come up with a third party optic',
        'fec',
      );
    });

    test(
      'radio and power complaints are not answered with channel advice alone',
      () {
        expectAnswer(
          'wifi drops when someone uses the microwave',
          'noise floor',
        );
        expectAnswer('2.4 ghz is unusable', '5 ghz');
        expectAnswer('phones reboot when the poe budget is exceeded', 'budget');
        expectAnswer('poe ports cycle', 'watts');
      },
    );

    test('timers and paths are named as causes', () {
      expectAnswer('ospf flaps every 30 minutes', 'dead');
      expectAnswer('flaps on a schedule', 'timer');
      expectAnswer('one floor is slow after the vlan change', 'path');
      expectAnswer('our internet failover takes 90 seconds', 'hold');
    });

    test('quality, hashing and state get the right explanation', () {
      expectAnswer('teams calls freeze but ping is fine', 'jitter');
      expectAnswer('calls break up but ping is clean', 'quality');
      expectAnswer(
        'port channel is up but traffic only uses one link',
        'one member',
      );
      expectAnswer('the firewall drops the return traffic', 'symmetric');
    });

    test('lookups, copies and lockouts get the layer that actually limits', () {
      expectAnswer('dns resolves slowly for the first request', 'cache');
      expectAnswer('iperf shows 1 gig but file copy is slow', 'disk');
      expectAnswer(
        'we cannot ssh to the switch after the acl change',
        'console',
      );
      expectAnswer('locked out of the switch', 'out-of-band');
    });

    test('isolation, upgrades and cutovers get the provider-level traps', () {
      expectAnswer(
        'the guest network can reach the management vlan',
        'boundary',
      );
      expectAnswer('the 2960 will not take the new ios', 'boot');
      expectAnswer('inbound mail fails after the isp change', 'ptr');
      expectAnswer('we moved to a new isp and inbound mail fails', 'mx');
    });

    test('the control plane, the carrier and the clock', () {
      expectAnswer('the router cpu is at 100 percent', 'punt');
      expectAnswer('cpu is pegged', 'process');
      expectAnswer(
        'the wan circuit shows no errors but the provider says it is fine',
        'path',
      );
      expectAnswer(
        'ntp is an hour off after the daylight saving change',
        'summer-time',
      );
      expectAnswer('why is ntp an hour off', 'utc');
    });

    test('splitting and units are computed, not recited', () {
      expectAnswer('split 10.0.0.0/22 into four equal subnets', '10.0.3.0/24');
      expectAnswer('divide 172.16.0.0/16 into 16 blocks', '172.16.16.0/20');
      expectAnswer('how many bytes per second is 100 mbps', '12.5 mb/s');
      expectAnswer('how many megabytes per second is 1 gbps', '125 mb/s');
    });

    test('radio counts state their assumptions and their floor', () {
      expectAnswer('how many aps for 120 users at 30 per ap', '180');
      expectAnswer('how many aps for 200 users at 25 per ap', '300');
    });

    test('process questions get a checklist, not a slogan', () {
      expectAnswer('how do i prove the mtu is the problem', 'fragment');
      expectAnswer('how do i capture traffic on a switched port', 'span');
      expectAnswer('how do i roll back a failed change', 'commit');
      expectAnswer(
        'what should i check before a maintenance window',
        'baseline',
      );
      expectAnswer('how do i document an ip plan', 'vlan table');
      expectAnswer('how do i audit a config for security', 'snmp');
      expectAnswer('how do i validate a vlan design before rollout', 'gateway');
    });
  });
  group('fifth wave: triage the way a senior reads a ticket', () {
    test('scope is used before the technology', () {
      expectAnswer(
        'only my laptop cannot reach the file server',
        'only one host is affected',
      );
      expectAnswer(
        'everyone in the office has no internet',
        'everyone is affected',
      );
      expectAnswer(
        'wifi works but the wired ports are dead',
        'only wired clients fail',
      );
      expectAnswer('it works for about 5 minutes then drops', 'timer');
    });

    test('a change is tested before it is believed', () {
      expectAnswer('since we changed the mtu, https hangs', 'prime suspect');
      expectAnswer(
        'after we replaced the core switch, everything is slow',
        'stp root',
      );
      expectAnswer(
        'ever since the firmware upgrade the phones will not register',
        'rollback',
      );
    });

    test('two symptoms are tested for one cause first', () {
      expectAnswer(
        'wifi users cannot join and nobody gets an ip address',
        'one join problem',
      );
    });

    test('a pasted log line is decoded, not searched', () {
      expectAnswer(
        '%SW_MATM-4-MACFLAP_NOTIF: Host 0011.2233.4455 in vlan 20 is '
            'flapping between port Gi1/0/2 and port Gi1/0/9',
        'show mac address-table',
      );
      expectAnswer(
        '%ASA-4-106023: Deny tcp src outside:203.0.113.5/443 dst '
            'inside:10.0.0.10/51515 by access-group "outside-in"',
        'packet-tracer',
      );
    });

    test('a composite complaint gets the order of checks', () {
      expectAnswer('connected to wifi but no internet', '169.254');
      expectAnswer('ping works but the website will not load', 'nslookup');
    });
  });

  group('the boundary holds', () {
    test('definitions owned by the concept layer are not claimed', () {
      for (final question in const [
        'what is bgp',
        'what is ospf',
        'what is mtu',
        'what is a vlan',
        'how do I configure ospf',
      ]) {
        expect(NetworkingIntellect.answer(question), isNull, reason: question);
      }
    });

    test('the planner and the advisor keep their questions', () {
      for (final question in const [
        'build a 2 router lab with ospf',
        'is a poe switch worth it?',
        'do i need a poe switch for 6 cameras?',
        'validate the plan',
        'any duplicate ips?',
      ]) {
        expect(NetworkingIntellect.answer(question), isNull, reason: question);
      }
    });
  });
}
