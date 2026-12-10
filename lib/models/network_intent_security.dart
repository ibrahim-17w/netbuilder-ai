part of 'network_intent.dart';

/// [SecurityIntent]: the structured, target-neutral security
/// requirements a brief asked for. Moved verbatim out of
/// network_intent.dart; still one library.

/// Structured security requirements.  This is intentionally target-neutral:
/// adapters decide how to compile each requested control for IOS/Packet
/// Tracer, while the planner keeps the user's intent and open questions
/// visible before execution.
class SecurityIntent {
  final bool portSecurity;
  final bool dhcpSnooping;
  final String? dhcpTrustedInterface;
  final bool aaa;
  final String aaaProtocol;
  final String? aaaServer;
  final String? aaaRouter;
  final String? aaaUsername;

  /// The shared secret the AAA client and the AAA server both know (written
  /// as `tacacs-server key` on the router and as the client entry on the
  /// server).
  ///
  /// Deliberately NOT the account password: a brief that says "add user
  /// netadmin with password X ... using the same shared key on the server and
  /// router" has supplied the account and left the key unsaid, and the app must
  /// not invent one. See [aaaAccountPassword] for the other half.
  final String? aaaPassword;

  /// The password of [aaaUsername] ON THE ACCOUNT SERVER.
  ///
  /// This is what the router needs for its own local login line
  /// (`username <name> secret 0 <password>`), so the account matches what the
  /// server holds.  Keeping it apart from [aaaPassword] is what lets a plan
  /// carry a real account without claiming a shared key nobody supplied.
  final String? aaaAccountPassword;
  final bool telnet;
  final String? managerIp;
  final String? officeHours;
  final bool extendedAcl;
  final String? branchNetwork;
  final String? protectedServerIp;
  final String? allowedWebServerIp;
  final bool ipsecVpn;
  final String? vpnPeerA;
  final String? vpnPeerB;
  final String? vpnEncryption;
  final String? vpnHash;
  final String? vpnPreSharedKey;
  final String? vpnLocalNetwork;
  final String? vpnRemoteNetwork;

  /// Secure device access: SSH replaces Telnet on VTY lines (router AND
  /// switch), with the keys/certificate Packet Tracer can generate locally.
  final bool ssh;

  /// EtherChannel between the switches (or switch and router): LACP by
  /// default, PAgP when the brief says so.
  final bool etherChannel;
  final String etherChannelProtocol; // lacp | pagp

  /// Router-redundancy on the LAN gateways (HSRP; PT also accepts VRRP/GLBP
  /// wording but HSRP is what its images implement).
  final bool hsrp;
  final String? hsrpVirtualIp;

  /// Layer-2 hardening of the access layer: rapid STP root bridge pinned.
  final bool spanningTree;

  /// Router-on-a-stick: one router interface, one dot1Q sub-interface per
  /// VLAN. Turned on automatically when VLANs exist and a router is cabled
  /// to a switch, unless the brief asked for a plain flat LAN.
  final bool interVlanRouting;

  /// Enable-mode password policy the lab briefs keep asking for.
  final bool consolePassword;
  final String? enableSecret;

  final List<String> tests;

  const SecurityIntent({
    this.portSecurity = false,
    this.dhcpSnooping = false,
    this.dhcpTrustedInterface,
    this.aaa = false,
    this.aaaProtocol = 'tacacs+',
    this.aaaServer,
    this.aaaRouter,
    this.aaaUsername,
    this.aaaPassword,
    this.aaaAccountPassword,
    this.telnet = false,
    this.managerIp,
    this.officeHours,
    this.extendedAcl = false,
    this.branchNetwork,
    this.protectedServerIp,
    this.allowedWebServerIp,
    this.ipsecVpn = false,
    this.vpnPeerA,
    this.vpnPeerB,
    this.vpnEncryption,
    this.vpnHash,
    this.vpnPreSharedKey,
    this.vpnLocalNetwork,
    this.vpnRemoteNetwork,
    this.ssh = false,
    this.etherChannel = false,
    this.etherChannelProtocol = 'lacp',
    this.hsrp = false,
    this.hsrpVirtualIp,
    this.spanningTree = false,
    this.interVlanRouting = false,
    this.consolePassword = false,
    this.enableSecret,
    this.tests = const [],
  });

  /// The same intent with [count] fields replaced.
  ///
  /// Every field has a default, so a caller can name only what it changes and
  /// leave the rest standing - which is what keeps the repair pass from having
  /// to restate thirty fields to add one credential.
  SecurityIntent copyWith({
    bool? portSecurity,
    bool? dhcpSnooping,
    String? dhcpTrustedInterface,
    bool? aaa,
    String? aaaProtocol,
    String? aaaServer,
    String? aaaRouter,
    String? aaaUsername,
    String? aaaPassword,
    String? aaaAccountPassword,
    bool? telnet,
    String? managerIp,
    String? officeHours,
    bool? extendedAcl,
    String? branchNetwork,
    String? protectedServerIp,
    String? allowedWebServerIp,
    bool? ipsecVpn,
    String? vpnPeerA,
    String? vpnPeerB,
    String? vpnEncryption,
    String? vpnHash,
    String? vpnPreSharedKey,
    String? vpnLocalNetwork,
    String? vpnRemoteNetwork,
    bool? ssh,
    bool? etherChannel,
    String? etherChannelProtocol,
    bool? hsrp,
    String? hsrpVirtualIp,
    bool? spanningTree,
    bool? interVlanRouting,
    bool? consolePassword,
    String? enableSecret,
    List<String>? tests,
  }) => SecurityIntent(
    portSecurity: portSecurity ?? this.portSecurity,
    dhcpSnooping: dhcpSnooping ?? this.dhcpSnooping,
    dhcpTrustedInterface: dhcpTrustedInterface ?? this.dhcpTrustedInterface,
    aaa: aaa ?? this.aaa,
    aaaProtocol: aaaProtocol ?? this.aaaProtocol,
    aaaServer: aaaServer ?? this.aaaServer,
    aaaRouter: aaaRouter ?? this.aaaRouter,
    aaaUsername: aaaUsername ?? this.aaaUsername,
    aaaPassword: aaaPassword ?? this.aaaPassword,
    aaaAccountPassword: aaaAccountPassword ?? this.aaaAccountPassword,
    telnet: telnet ?? this.telnet,
    managerIp: managerIp ?? this.managerIp,
    officeHours: officeHours ?? this.officeHours,
    extendedAcl: extendedAcl ?? this.extendedAcl,
    branchNetwork: branchNetwork ?? this.branchNetwork,
    protectedServerIp: protectedServerIp ?? this.protectedServerIp,
    allowedWebServerIp: allowedWebServerIp ?? this.allowedWebServerIp,
    ipsecVpn: ipsecVpn ?? this.ipsecVpn,
    vpnPeerA: vpnPeerA ?? this.vpnPeerA,
    vpnPeerB: vpnPeerB ?? this.vpnPeerB,
    vpnEncryption: vpnEncryption ?? this.vpnEncryption,
    vpnHash: vpnHash ?? this.vpnHash,
    vpnPreSharedKey: vpnPreSharedKey ?? this.vpnPreSharedKey,
    vpnLocalNetwork: vpnLocalNetwork ?? this.vpnLocalNetwork,
    vpnRemoteNetwork: vpnRemoteNetwork ?? this.vpnRemoteNetwork,
    ssh: ssh ?? this.ssh,
    etherChannel: etherChannel ?? this.etherChannel,
    etherChannelProtocol: etherChannelProtocol ?? this.etherChannelProtocol,
    hsrp: hsrp ?? this.hsrp,
    hsrpVirtualIp: hsrpVirtualIp ?? this.hsrpVirtualIp,
    spanningTree: spanningTree ?? this.spanningTree,
    interVlanRouting: interVlanRouting ?? this.interVlanRouting,
    consolePassword: consolePassword ?? this.consolePassword,
    enableSecret: enableSecret ?? this.enableSecret,
    tests: tests ?? this.tests,
  );

  bool get requested =>
      portSecurity ||
      dhcpSnooping ||
      aaa ||
      telnet ||
      managerIp != null ||
      extendedAcl ||
      ipsecVpn ||
      ssh ||
      etherChannel ||
      hsrp ||
      spanningTree ||
      interVlanRouting ||
      consolePassword ||
      enableSecret != null;

  Map<String, dynamic> toJson({bool includeSecrets = true}) => {
    'portSecurity': portSecurity,
    'dhcpSnooping': dhcpSnooping,
    if (dhcpTrustedInterface != null)
      'dhcpTrustedInterface': dhcpTrustedInterface,
    'aaa': aaa,
    'aaaProtocol': aaaProtocol,
    if (aaaServer != null) 'aaaServer': aaaServer,
    if (aaaRouter != null) 'aaaRouter': aaaRouter,
    if (aaaUsername != null) 'aaaUsername': aaaUsername,
    // Passwords are needed by the executor, but are never included in
    // notes/search context by the UI.  Keep the intent export explicit.
    if (includeSecrets && aaaPassword != null) 'aaaPassword': aaaPassword,
    if (includeSecrets && aaaAccountPassword != null)
      'aaaAccountPassword': aaaAccountPassword,
    'telnet': telnet,
    if (managerIp != null) 'managerIp': managerIp,
    if (officeHours != null) 'officeHours': officeHours,
    'extendedAcl': extendedAcl,
    if (branchNetwork != null) 'branchNetwork': branchNetwork,
    if (protectedServerIp != null) 'protectedServerIp': protectedServerIp,
    if (allowedWebServerIp != null) 'allowedWebServerIp': allowedWebServerIp,
    'ipsecVpn': ipsecVpn,
    if (vpnPeerA != null) 'vpnPeerA': vpnPeerA,
    if (vpnPeerB != null) 'vpnPeerB': vpnPeerB,
    if (vpnEncryption != null) 'vpnEncryption': vpnEncryption,
    if (vpnHash != null) 'vpnHash': vpnHash,
    if (includeSecrets && vpnPreSharedKey != null)
      'vpnPreSharedKey': vpnPreSharedKey,
    if (vpnLocalNetwork != null) 'vpnLocalNetwork': vpnLocalNetwork,
    if (vpnRemoteNetwork != null) 'vpnRemoteNetwork': vpnRemoteNetwork,
    'ssh': ssh,
    'etherChannel': etherChannel,
    'etherChannelProtocol': etherChannelProtocol,
    'hsrp': hsrp,
    if (hsrpVirtualIp != null) 'hsrpVirtualIp': hsrpVirtualIp,
    'spanningTree': spanningTree,
    'interVlanRouting': interVlanRouting,
    'consolePassword': consolePassword,
    if (includeSecrets && enableSecret != null) 'enableSecret': enableSecret,
    if (tests.isNotEmpty) 'tests': tests,
  };

  factory SecurityIntent.fromJson(Map<String, dynamic> j) => SecurityIntent(
    portSecurity: j['portSecurity'] == true,
    dhcpSnooping: j['dhcpSnooping'] == true,
    dhcpTrustedInterface: j['dhcpTrustedInterface'] as String?,
    aaa: j['aaa'] == true,
    aaaProtocol: j['aaaProtocol'] as String? ?? 'tacacs+',
    aaaServer: _optionalText(j['aaaServer']),
    aaaRouter: _optionalText(j['aaaRouter']),
    aaaUsername: _optionalText(j['aaaUsername']),
    aaaPassword: _optionalText(j['aaaPassword']),
    aaaAccountPassword: _optionalText(j['aaaAccountPassword']),
    telnet: j['telnet'] == true,
    managerIp: _optionalText(j['managerIp']),
    officeHours: _optionalText(j['officeHours']),
    extendedAcl: j['extendedAcl'] == true,
    branchNetwork: _optionalText(j['branchNetwork']),
    protectedServerIp: _optionalText(j['protectedServerIp']),
    allowedWebServerIp: _optionalText(j['allowedWebServerIp']),
    ipsecVpn: j['ipsecVpn'] == true,
    vpnPeerA: _optionalText(j['vpnPeerA']),
    vpnPeerB: _optionalText(j['vpnPeerB']),
    vpnEncryption: _optionalText(j['vpnEncryption']),
    vpnHash: _optionalText(j['vpnHash']),
    vpnPreSharedKey: _optionalText(j['vpnPreSharedKey']),
    vpnLocalNetwork: _optionalText(j['vpnLocalNetwork']),
    vpnRemoteNetwork: _optionalText(j['vpnRemoteNetwork']),
    ssh: j['ssh'] == true,
    etherChannel: j['etherChannel'] == true,
    etherChannelProtocol: (j['etherChannelProtocol'] as String?) == 'pagp'
        ? 'pagp'
        : 'lacp',
    hsrp: j['hsrp'] == true,
    hsrpVirtualIp: _optionalText(j['hsrpVirtualIp']),
    spanningTree: j['spanningTree'] == true,
    interVlanRouting: j['interVlanRouting'] == true,
    consolePassword: j['consolePassword'] == true,
    enableSecret: _optionalText(j['enableSecret']),
    tests: ((j['tests'] as List?) ?? []).map((e) => e.toString()).toList(),
  );

  static String? _optionalText(dynamic value) {
    final text = value?.toString().trim();
    if (text == null || text.isEmpty) return null;
    const placeholders = {
      'only when supplied',
      'only when provided',
      'ip',
      'cidr',
      'string',
    };
    return placeholders.contains(text.toLowerCase()) ? null : text;
  }
}
