part of 'diagnostic_playbooks.dart';

/// The two faults a first lab produces, which no engineer wrote a playbook
/// for because no engineer calls them that:
///
/// * "the link between the switches is down" - the physical layer never
///   came up, or was shut on purpose. The corpus had playbooks for a link
///   that flaps, glows amber or refuses an EtherChannel, and nothing for the
///   plain state, so the report came back as a near miss.
///
/// * "pc3 suddenly lost connection to everything" - one device, nothing
///   reachable. The scope is the whole diagnosis: everything failing from
///   one device puts the fault on that device's own path.
///
/// Both are keyed on phrases long enough not to collide with the more
/// specific playbooks (a longer signal always outranks these), and both
/// exclude the technologies that have a ladder of their own.
const _foundationPlaybooks = <DiagnosticPlaybook>[
  DiagnosticPlaybook(
    id: 'link-down',
    title: 'A link between two devices is down',
    signals: [
      'link between',
      'link is down',
      'link down',
      'link is not up',
      'link never comes up',
      "link won't come up",
    ],
    excludes: [
      // Packet Tracer's red link has its own answer (cable types and link
      // lights) in the knowledge battery, which runs after this layer.
      'packet tracer',
      'red link',
      'red triangle',
      'trunk',
      'uplink',
      'internet',
      'bgp',
      'ospf',
      'eigrp',
      'neighbor',
      'neighbour',
      'adjacency',
      'vpn',
      'tunnel',
      'sd-wan',
      'etherchannel',
      'lacp',
      'port-channel',
      'bundle',
      'flapping',
      'flaps',
      'amber',
      'orange',
      'err-disable',
      'err disabled',
      'fiber',
      'fibre',
      'optic',
      'sfp',
      'fec',
      'speed mismatch',
      'duplex',
      'routing',
    ],
    meaning:
        'Down means the physical layer never came up, or was shut on '
        'purpose. Nothing above it - the VLANs, the trunking, the routing - '
        'has been tested yet, so those are not where to look first.',
    causes: [
      'One end is shut: `shutdown` is still on the interface, or it was '
          'never opened with `no shutdown`.',
      'The cable is in the wrong port, is the wrong type, or is not seated. '
          'In Packet Tracer the link light stays red until both ends are up.',
      'The module is missing or unpowered: an interface added to a router '
          'needs the module seated and the power on before it exists.',
      'Speed or duplex forced on one end only, or a port in err-disable on '
          'the far side.',
      'The far device is off, or still booting - a switch or router takes '
          'up to a minute before its ports come up.',
    ],
    checks: [
      PlaybookCheck(
        'show ip interface brief',
        'every line must read up/up: administratively down means shutdown on '
            'this end, down/down means the physical layer or the far end',
      ),
      PlaybookCheck(
        'show interfaces status',
        'notconnect is the cable or the far device; err-disabled means a '
            'protection feature shut the port and the reason is in the same '
            'line',
      ),
      PlaybookCheck(
        'show running-config interface <iface>',
        'a shutdown line under the interface is the most common cause of all',
      ),
      PlaybookCheck(
        'show interfaces <iface>',
        'the first line names the state outright: "line protocol is down" '
            'with "link not connected" is the cable or the far end',
      ),
    ],
    fix:
        'Where it says administratively down: `interface <iface>` then '
        '`no shutdown`. Where down/down: reseat both ends of the cable, try '
        'another port, and make sure both devices are powered on and have '
        'finished booting. Where err-disabled: read the reason first, then '
        '`shutdown` and `no shutdown` on the port - re-enabling it without '
        'the cause just repeats it.',
    rule:
        'Bring the link up before configuring anything on top of it. A trunk '
        'or an address on a down interface is untested configuration, and '
        'every later check will point back here.',
  ),
  DiagnosticPlaybook(
    id: 'host-offline',
    title: 'One device lost connection to everything',
    signals: [
      'lost connection to everything',
      'lost connection',
      'lost connectivity',
      'lost network',
      'cannot reach anything',
      "can't reach anything",
      'cant reach anything',
      'cannot ping anything',
      "can't ping anything",
      'nothing is reachable',
      'cannot connect to anything',
      'completely offline',
      'went offline',
    ],
    excludes: [
      'internet',
      'vpn',
      'wi-fi',
      'wifi',
      'wireless',
      'server',
      'printer',
      'gateway',
      'remote desktop',
      'bluetooth',
      'session',
      'calls',
      'phone',
    ],
    meaning:
        'One device reaches nothing at all - not its gateway, not its '
        'neighbours, not the internet. When everything fails from one '
        'device, the fault is on that device\'s own path: its cable and '
        'port, its address, or its switch port. The network beyond is '
        'working for everyone else, or they would be in the report too.',
    causes: [
      'The cable or the port: unplugged, in the wrong port, or the switch '
          'port shut and err-disabled - port security does that after a MAC '
          'address change.',
      'The address changed: a static IP typed wrongly, a DHCP lease that '
          'failed and left 169.254.x.x, or a wrong mask or gateway left '
          'behind by an address change.',
      'The access VLAN on the switch port changed, so the device is now in '
          'a different network from its gateway.',
      'The adapter is off: the interface is administratively down, the '
          'wireless is switched off, or the device was moved to a network '
          'it has no configuration for.',
      'The gateway port itself went down - but then every device on that '
          'segment is affected, not just this one.',
    ],
    checks: [
      PlaybookCheck(
        'ipconfig /all',
        'on the device: an address in the expected subnet, with the right '
            'mask and gateway. 169.254.x.x means DHCP failed and nothing '
            'else matters yet',
      ),
      PlaybookCheck(
        'ping <gateway>',
        'a reply proves the cable, the port, the VLAN and the address are '
            'all fine; a failure keeps the fault local to this device',
      ),
      PlaybookCheck(
        'show interfaces status',
        'on the switch: notconnect is the cable or the device, err-disabled '
            'is a protection feature, and the VLAN column must match the '
            "device's network",
      ),
      PlaybookCheck(
        'show mac address-table',
        'whether the switch has learned the device at all: no entry means it '
            'has never sent a frame the switch could see',
      ),
    ],
    fix:
        'Where the address is wrong or missing, set it - or renew it with '
        '`ipconfig /renew` - and check the mask and gateway. Where the port '
        'is notconnect, reseat both ends of the cable and try another port. '
        'Where err-disabled, find the reason (`show interfaces status`) and '
        'then `shutdown` and `no shutdown` on the port. Where the VLAN is '
        'wrong, `switchport access vlan <n>` on the port.',
    rule:
        'Prove the local path before touching anything shared. One device '
        'that cannot reach its own gateway is never fixed on the router.',
  ),
];
