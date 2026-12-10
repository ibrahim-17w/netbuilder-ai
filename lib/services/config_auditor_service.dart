import '../models/network_intent.dart';
import 'labs/lab_evidence.dart';
import 'labs/lab_submission_service.dart';
import 'network_tools.dart';

/// Supported network operating systems for running-config security &
/// misconfiguration auditing.
enum ConfigVendor { ciscoIos, mikrotik, fortigate, junos, unknown }

/// Severity level for an audited configuration finding.
enum AuditSeverity { critical, high, medium, info }

/// Single security or topology-consistency finding detected in a device config.
class ConfigAuditFinding {
  final String id;
  final String device;
  final ConfigVendor vendor;
  final AuditSeverity severity;
  final String title;
  final String evidence;
  final String explanation;
  final String remediation;

  const ConfigAuditFinding({
    required this.id,
    required this.device,
    required this.vendor,
    required this.severity,
    required this.title,
    required this.evidence,
    required this.explanation,
    required this.remediation,
  });
}

class _DeviceBlock {
  final String name;
  final ConfigVendor vendor;
  final String text;
  final List<String> lines;

  const _DeviceBlock({
    required this.name,
    required this.vendor,
    required this.text,
    required this.lines,
  });
}

class _RoutedIf {
  final String device;
  final String iface;
  final String ip;
  final int prefix;
  final String network;

  const _RoutedIf({
    required this.device,
    required this.iface,
    required this.ip,
    required this.prefix,
    required this.network,
  });
}

class _OspfNet {
  final String device;
  final String network;
  final int prefix;
  final String area;

  const _OspfNet({
    required this.device,
    required this.network,
    required this.prefix,
    required this.area,
  });
}

/// Complete audit summary, findings list, score, and copyable remediation CLI.
class ConfigAuditReport {
  final ConfigVendor vendor;
  final List<String> devicesAudited;
  final List<ConfigAuditFinding> findings;
  final String remediationScript;
  final int score;

  const ConfigAuditReport({
    required this.vendor,
    required this.devicesAudited,
    required this.findings,
    required this.remediationScript,
    required this.score,
  });

  int countBySeverity(AuditSeverity s) =>
      findings.where((f) => f.severity == s).length;

  /// Renders the audit as chat Markdown.
  ///
  /// With [arabic] the report is framed in Arabic (headings, labels and
  /// severity tags) while remediation blocks stay English/LTR inside code
  /// fences and every secret stays redacted to `<STRONG-SECRET>`.
  String toMarkdown({bool arabic = false}) {
    if (arabic) return _toMarkdownArabic();
    final b = StringBuffer()
      ..writeln('### Multi-Vendor Configuration Security & Consistency Audit')
      ..writeln()
      ..writeln(
        '- **Score:** `$score/100` · **Devices:** '
        '${devicesAudited.isEmpty ? 'unknown' : devicesAudited.join(', ')} '
        '(${_vendorLabel(vendor)})',
      )
      ..writeln(
        '- **Findings:** '
        '${countBySeverity(AuditSeverity.critical)} critical, '
        '${countBySeverity(AuditSeverity.high)} high, '
        '${countBySeverity(AuditSeverity.medium)} medium, '
        '${countBySeverity(AuditSeverity.info)} info',
      );

    if (findings.isEmpty) {
      b
        ..writeln()
        ..writeln(
          'No security weaknesses or cross-device mismatches were detected in '
          'the inspected configuration.',
        );
      return b.toString().trimRight();
    }

    b.writeln();
    for (final f in findings) {
      final tag = f.severity.name.toUpperCase();
      b.writeln(
        '- **[$tag]** `${f.device}` — **${f.title}**: ${f.explanation}',
      );
      if (f.evidence.isNotEmpty) {
        final safeEv = ConfigAuditorService._redactKeepingPlaceholder(
          f.evidence,
        );
        b.writeln('  - Evidence: `$safeEv`');
      }
    }

    if (remediationScript.trim().isNotEmpty) {
      b
        ..writeln()
        ..writeln('**Copyable Remediation Script:**')
        ..writeln('```')
        ..writeln(
          ConfigAuditorService._redactKeepingPlaceholder(
            remediationScript.trim(),
          ),
        )
        ..writeln('```');
    }
    return b.toString().trimRight();
  }

  String _toMarkdownArabic() {
    final b = StringBuffer()
      ..writeln('### تدقيق أمان وتطابق إعدادات الشبكة')
      ..writeln()
      ..writeln(
        '- **النتيجة:** `$score/100` · **الأجهزة:** '
        '${devicesAudited.isEmpty ? 'غير محددة' : devicesAudited.join(', ')} '
        '(${_vendorLabel(vendor)})',
      )
      ..writeln(
        '- **الملاحظات:** '
        '${countBySeverity(AuditSeverity.critical)} حرج، '
        '${countBySeverity(AuditSeverity.high)} عالٍ، '
        '${countBySeverity(AuditSeverity.medium)} متوسط، '
        '${countBySeverity(AuditSeverity.info)} معلوماتي',
      );

    if (findings.isEmpty) {
      b
        ..writeln()
        ..writeln(
          'لم يتم العثور على نقاط ضعف أمنية أو تعارضات بين الأجهزة في '
          'التكوين المفحوص.',
        );
      return b.toString().trimRight();
    }

    b.writeln();
    for (final f in findings) {
      final tag = _severityLabelAr(f.severity);
      b.writeln(
        '- **[$tag]** `${f.device}` — **${f.title}**: ${f.explanation}',
      );
      if (f.evidence.isNotEmpty) {
        final safeEv = ConfigAuditorService._redactKeepingPlaceholder(
          f.evidence,
        );
        b.writeln('  - **الدليل:** `$safeEv`');
      }
    }

    if (remediationScript.trim().isNotEmpty) {
      b
        ..writeln()
        ..writeln('**سكربت الإصلاح القابل للنسخ:**')
        ..writeln('```')
        ..writeln(
          ConfigAuditorService._redactKeepingPlaceholder(
            remediationScript.trim(),
          ),
        )
        ..writeln('```');
    }
    return b.toString().trimRight();
  }

  static String _severityLabelAr(AuditSeverity s) => switch (s) {
    AuditSeverity.critical => 'حرج',
    AuditSeverity.high => 'عالٍ',
    AuditSeverity.medium => 'متوسط',
    AuditSeverity.info => 'معلوماتي',
  };

  static String _vendorLabel(ConfigVendor v) => switch (v) {
    ConfigVendor.ciscoIos => 'Cisco IOS',
    ConfigVendor.mikrotik => 'MikroTik RouterOS',
    ConfigVendor.fortigate => 'FortiGate FortiOS',
    ConfigVendor.junos => 'Juniper Junos',
    ConfigVendor.unknown => 'Mixed / Unknown',
  };
}

/// Deterministic offline security & cross-device misconfiguration auditor for
/// Cisco IOS, MikroTik RouterOS, FortiGate FortiOS, and Juniper Junos configs.
class ConfigAuditorService {
  const ConfigAuditorService._();

  static final RegExp _showPromptLead = RegExp(
    r'^\s*(?:[a-z0-9_.-]+[>#]\s*)?(?:show\s+|ipconfig\b|ifconfig\b|ping\b|tracert\b|traceroute\b|mtr\b)',
    caseSensitive: false,
  );

  /// Strict detector distinguishing pasted device running-configurations from
  /// `show` command outputs and natural-language networking questions.
  static bool looksLikeRunningConfig(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return false;
    final lines = trimmed
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.length < 3) return false;

    final firstLine = lines.first;
    if (_showPromptLead.hasMatch(firstLine) &&
        !trimmed.toLowerCase().contains('building configuration') &&
        !trimmed.toLowerCase().contains('current configuration')) {
      return false;
    }

    final low = trimmed.toLowerCase();
    // Question check without config syntax markers
    if (RegExp(
          r'^\s*(?:what|how|why|when|where|can|should|explain|ما|كيف|لماذا)\b',
        ).hasMatch(low) &&
        !low.contains('\ninterface ') &&
        !low.contains('/ip ') &&
        !low.contains('config system ')) {
      return false;
    }

    // FortiGate
    if (low.contains('config system ') ||
        low.contains('config firewall policy')) {
      return true;
    }
    // MikroTik RouterOS export
    if ((low.contains('/ip ') || low.contains('/interface ')) &&
        lines
                .where(
                  (l) =>
                      l.startsWith('/') ||
                      l.startsWith('add ') ||
                      l.startsWith('set '),
                )
                .length >=
            2) {
      return true;
    }
    // Juniper Junos set-style or stanza config
    if (low.contains('set system ') ||
        (low.contains('system {') && low.contains('interfaces {'))) {
      return true;
    }

    // Cisco IOS config markers (require >= 2 distinct markers across >= 3 lines)
    final ciscoMarkers = <RegExp>[
      RegExp(r'^\s*hostname\s+\S+', multiLine: true, caseSensitive: false),
      RegExp(r'^\s*interface\s+\S+', multiLine: true, caseSensitive: false),
      RegExp(
        r'^\s*line\s+(?:vty|con)\b',
        multiLine: true,
        caseSensitive: false,
      ),
      RegExp(
        r'^\s*router\s+(?:ospf|bgp|eigrp)\b',
        multiLine: true,
        caseSensitive: false,
      ),
      RegExp(
        r'^\s*enable\s+(?:password|secret)\b',
        multiLine: true,
        caseSensitive: false,
      ),
      RegExp(r'^\s*snmp-server\b', multiLine: true, caseSensitive: false),
      RegExp(r'^\s*switchport\b', multiLine: true, caseSensitive: false),
      RegExp(r'^\s*ip\s+route\b', multiLine: true, caseSensitive: false),
      RegExp(
        r'^\s*(?:ip\s+)?access-list\b',
        multiLine: true,
        caseSensitive: false,
      ),
    ];
    var hits = 0;
    for (final re in ciscoMarkers) {
      if (re.hasMatch(trimmed)) hits++;
    }
    return hits >= 2;
  }

  static ConfigVendor detectVendor(String block) {
    final low = block.toLowerCase();
    if (low.contains('config system ') ||
        low.contains('config firewall policy')) {
      return ConfigVendor.fortigate;
    }
    if (low.contains('/ip service') ||
        low.contains('/ip firewall') ||
        low.contains('/system identity') ||
        (low.contains('/ip address') && low.contains('add '))) {
      return ConfigVendor.mikrotik;
    }
    if (low.contains('set system ') ||
        (low.contains('system {') && low.contains('services {'))) {
      return ConfigVendor.junos;
    }
    if (RegExp(
      r'^\s*(?:hostname|interface|line\s+vty|enable\s+(?:password|secret)|'
      r'router\s+(?:ospf|bgp|eigrp)|switchport|snmp-server|service\s+)',
      multiLine: true,
      caseSensitive: false,
    ).hasMatch(block)) {
      return ConfigVendor.ciscoIos;
    }
    return ConfigVendor.unknown;
  }

  /// Splits concatenated multi-device configs, detects vendor(s), and runs
  /// security + cross-device consistency checks.
  static ConfigAuditReport audit(String rawText) {
    final blocks = _splitDevices(rawText);
    final findings = <ConfigAuditFinding>[];
    final remediationChunks = <String>[];

    final routedIfs = <_RoutedIf>[];
    final ospfNets = <_OspfNet>[];
    final trunkNatives = <({String device, String iface, int nativeVlan})>[];

    for (final dev in blocks) {
      final devFixes = <String>[];
      switch (dev.vendor) {
        case ConfigVendor.ciscoIos:
          _auditCisco(
            dev,
            findings,
            devFixes,
            routedIfs,
            ospfNets,
            trunkNatives,
          );
        case ConfigVendor.mikrotik:
          _auditMikrotik(dev, findings, devFixes);
        case ConfigVendor.fortigate:
          _auditFortigate(dev, findings, devFixes);
        case ConfigVendor.junos:
          _auditJunos(dev, findings, devFixes);
        case ConfigVendor.unknown:
          break;
      }
      if (devFixes.isNotEmpty) {
        remediationChunks.add('! --- ${dev.name} ---\n${devFixes.join('\n')}');
      }
    }

    if (blocks.length >= 2) {
      _crossDeviceChecks(
        findings: findings,
        remediationChunks: remediationChunks,
        routedIfs: routedIfs,
        ospfNets: ospfNets,
        trunkNatives: trunkNatives,
      );
    }

    final primaryVendor = blocks.isEmpty
        ? ConfigVendor.unknown
        : blocks.first.vendor;
    var penalty = 0;
    for (final f in findings) {
      penalty += switch (f.severity) {
        AuditSeverity.critical => 25,
        AuditSeverity.high => 15,
        AuditSeverity.medium => 8,
        AuditSeverity.info => 2,
      };
    }
    final score = (100 - penalty).clamp(0, 100);

    return ConfigAuditReport(
      vendor: primaryVendor,
      devicesAudited: [for (final d in blocks) d.name],
      findings: List.unmodifiable(findings),
      remediationScript: _redactKeepingPlaceholder(
        remediationChunks.join('\n\n'),
      ),
      score: score,
    );
  }

  /// Audits every device saved inside a `.pkt` inspection.
  ///
  /// The device configs are combined into one multi-device running-config so
  /// the cross-device checks (duplicate IP, mask mismatch, OSPF area, native
  /// VLAN) see the same evidence a pasted combined config would. Hosts whose
  /// addresses exist only in saved port panels (PCs/servers with no IOS
  /// text) are added to the duplicate-IP sweep afterwards, and only a finding
  /// the config audit did not already report is appended.
  static ConfigAuditReport auditPktInspection(LabFileInspection file) {
    final devices = file.evidence.devices;
    final blocks = <String>[];
    for (final dev in devices) {
      final cfg = dev.config.trim();
      if (cfg.isEmpty) continue;
      final hasHostname = RegExp(
        r'^\s*hostname\s+\S+',
        multiLine: true,
        caseSensitive: false,
      ).hasMatch(cfg);
      blocks.add(hasHostname ? cfg : 'hostname ${dev.name}\n$cfg');
    }

    final base = blocks.isEmpty
        ? const ConfigAuditReport(
            vendor: ConfigVendor.unknown,
            devicesAudited: [],
            findings: [],
            remediationScript: '',
            score: 100,
          )
        : audit(blocks.join('\n!\n'));

    final byIp = <String, List<String>>{};
    for (final dev in devices) {
      for (final iface in dev.parsed.interfaces.values) {
        final cidr = iface.ipCidr;
        if (cidr == null) continue;
        final ip = cidr.split('/').first.trim();
        if (!_isIpv4(ip)) continue;
        byIp.putIfAbsent(ip, () => []).add('${dev.name}(${iface.name})');
      }
      for (final port in dev.ports) {
        final ip = '${port['ip'] ?? ''}'.trim();
        if (!_isIpv4(ip)) continue;
        final portName = '${port['name'] ?? 'port'}'.trim();
        final ref = '${dev.name}($portName)';
        final known = byIp[ip] ?? const <String>[];
        if (known.contains(ref)) continue;
        byIp.putIfAbsent(ip, () => []).add(ref);
      }
    }

    final findings = <ConfigAuditFinding>[...base.findings];
    final reported = findings.map((f) => f.id).toSet();
    for (final entry in byIp.entries) {
      final refs = entry.value;
      final names = refs.map((r) => r.split('(').first).toSet();
      if (names.length < 2) continue;
      final id = 'cross-dup-ip-${entry.key}';
      if (reported.contains(id)) continue;
      reported.add(id);
      findings.add(
        ConfigAuditFinding(
          id: id,
          device: names.join(' / '),
          vendor: base.vendor,
          severity: AuditSeverity.critical,
          title: 'Duplicate IPv4 address ${entry.key}',
          evidence: refs.join(' & '),
          explanation:
              'Two devices claim the same IP `${entry.key}`, breaking ARP and '
              'routing stability.',
          remediation: 'Assign unique interface IPs on ${refs.join(' & ')}.',
        ),
      );
    }

    final allDevices = [for (final d in devices) d.name];
    if (findings.length == base.findings.length) {
      return ConfigAuditReport(
        vendor: base.vendor,
        devicesAudited: allDevices.isEmpty
            ? base.devicesAudited
            : List.unmodifiable(allDevices),
        findings: base.findings,
        remediationScript: base.remediationScript,
        score: base.score,
      );
    }

    var penalty = 0;
    for (final f in findings) {
      penalty += switch (f.severity) {
        AuditSeverity.critical => 25,
        AuditSeverity.high => 15,
        AuditSeverity.medium => 8,
        AuditSeverity.info => 2,
      };
    }
    return ConfigAuditReport(
      vendor: base.vendor,
      devicesAudited: allDevices.isEmpty
          ? base.devicesAudited
          : List.unmodifiable(allDevices),
      findings: List.unmodifiable(findings),
      remediationScript: base.remediationScript,
      score: (100 - penalty).clamp(0, 100),
    );
  }

  static bool _isIpv4(String text) =>
      RegExp(r'^\d{1,3}(?:\.\d{1,3}){3}$').hasMatch(text);

  static String _redactKeepingPlaceholder(String text) {
    const sentinel = '__NETBUILDER_ENABLE_SECRET_TEMPLATE__';
    final guarded = text.replaceAll('enable secret <STRONG-SECRET>', sentinel);
    return NetworkIntent.redactSecrets(
      guarded,
    ).replaceAll(sentinel, 'enable secret <STRONG-SECRET>');
  }

  static List<_DeviceBlock> _splitDevices(String rawText) {
    final lines = rawText.replaceAll('\r\n', '\n').split('\n');
    final splits = <({int start, String name})>[];

    final iosHost = RegExp(r'^\s*hostname\s+(\S+)', caseSensitive: false);
    final mtHost = RegExp(
      r'^\s*set\s+name="?([A-Za-z0-9_.-]+)"?',
      caseSensitive: false,
    );
    final fgHost = RegExp(
      r'^\s*set\s+hostname\s+"?([A-Za-z0-9_.-]+)"?',
      caseSensitive: false,
    );
    final junosHost = RegExp(
      r'^\s*set\s+system\s+host-name\s+(\S+)',
      caseSensitive: false,
    );

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      String? name;
      final m1 = iosHost.firstMatch(line);
      if (m1 != null) {
        name = m1.group(1);
      } else {
        final m2 = fgHost.firstMatch(line);
        final m3 = junosHost.firstMatch(line);
        final m4 =
            i > 0 && lines[i - 1].toLowerCase().contains('/system identity')
            ? mtHost.firstMatch(line)
            : null;
        name = m2?.group(1) ?? m3?.group(1) ?? m4?.group(1);
      }
      if (name != null && name.isNotEmpty) {
        final anchor = (i > 0 && lines[i - 1].trim() == '!') ? i - 1 : i;
        if (splits.isEmpty || (anchor - splits.last.start) >= 2) {
          splits.add((start: anchor, name: name));
        }
      }
    }

    if (splits.length <= 1) {
      final name = splits.isEmpty ? 'Device-1' : splits.first.name;
      return [
        _DeviceBlock(
          name: name,
          vendor: detectVendor(rawText),
          text: rawText,
          lines: lines,
        ),
      ];
    }

    final blocks = <_DeviceBlock>[];
    for (var i = 0; i < splits.length; i++) {
      final start = i == 0 ? 0 : splits[i].start;
      final end = i + 1 < splits.length ? splits[i + 1].start : lines.length;
      final slice = lines.sublist(start, end);
      final chunk = slice.join('\n');
      blocks.add(
        _DeviceBlock(
          name: splits[i].name,
          vendor: detectVendor(chunk),
          text: chunk,
          lines: slice,
        ),
      );
    }
    return blocks;
  }

  static void _auditCisco(
    _DeviceBlock dev,
    List<ConfigAuditFinding> findings,
    List<String> fixes,
    List<_RoutedIf> routedIfs,
    List<_OspfNet> ospfNets,
    List<({String device, String iface, int nativeVlan})> trunkNatives,
  ) {
    final low = dev.text.toLowerCase();

    // Global security posture checks
    if (RegExp(r'^\s*enable\s+password\b', multiLine: true).hasMatch(low) &&
        !RegExp(r'^\s*enable\s+secret\b', multiLine: true).hasMatch(low)) {
      findings.add(
        ConfigAuditFinding(
          id: 'cisco-enable-password',
          device: dev.name,
          vendor: ConfigVendor.ciscoIos,
          severity: AuditSeverity.high,
          title: 'Weak plain/type-7 enable password',
          evidence: 'enable password <redacted>',
          explanation:
              'Legacy `enable password` uses weak reversible encoding instead '
              'of `enable secret` salted hashing.',
          remediation: 'enable secret <STRONG-SECRET>',
        ),
      );
      fixes.add('no enable password\nenable secret <STRONG-SECRET>');
    }

    if (!low.contains('service password-encryption')) {
      findings.add(
        ConfigAuditFinding(
          id: 'cisco-password-encryption',
          device: dev.name,
          vendor: ConfigVendor.ciscoIos,
          severity: AuditSeverity.medium,
          title: 'service password-encryption is disabled',
          evidence: 'no service password-encryption',
          explanation:
              'Line and username passwords remain cleartext in running-config '
              'without `service password-encryption`.',
          remediation: 'service password-encryption',
        ),
      );
      fixes.add('service password-encryption');
    }

    if (RegExp(r'^\s*ip\s+http\s+server\b', multiLine: true).hasMatch(low) &&
        !low.contains('no ip http server')) {
      findings.add(
        ConfigAuditFinding(
          id: 'cisco-http-server',
          device: dev.name,
          vendor: ConfigVendor.ciscoIos,
          severity: AuditSeverity.medium,
          title: 'Unencrypted HTTP management server enabled',
          evidence: 'ip http server',
          explanation:
              'Plain HTTP exposes management credentials in cleartext; use HTTPS '
              'only when web UI is required.',
          remediation: 'no ip http server',
        ),
      );
      fixes.add('no ip http server');
    }

    for (final m in RegExp(
      r'^\s*snmp-server\s+community\s+(\S+)(.*)$',
      multiLine: true,
      caseSensitive: false,
    ).allMatches(dev.text)) {
      final comm = m.group(1)!.toLowerCase();
      final tail = (m.group(2) ?? '').toLowerCase();
      final isDefault = comm == 'public' || comm == 'private';
      final isRw = RegExp(r'\brw\b').hasMatch(tail);
      final hasAcl = RegExp(
        r'\b(?:\d{1,3}|[a-z_-]{3,})\s*$',
      ).hasMatch(tail.replaceAll(RegExp(r'\b(?:ro|rw)\b'), '').trim());
      if (isDefault || (isRw && !hasAcl)) {
        findings.add(
          ConfigAuditFinding(
            id: 'cisco-snmp-community',
            device: dev.name,
            vendor: ConfigVendor.ciscoIos,
            severity: AuditSeverity.high,
            title: isDefault
                ? 'Default SNMP community string ($comm)'
                : 'Unrestricted SNMP Read-Write access',
            evidence: 'snmp-server community <redacted>',
            explanation:
                'Default SNMP community strings or unrestricted RW access allow '
                'unauthorized telemetry reads or configuration writes.',
            remediation: 'no snmp-server community $comm',
          ),
        );
        fixes.add('no snmp-server community $comm');
      }
    }

    // Parse blocks: line vty, interface, router ospf
    String? currentIf;
    var ifBody = <String>[];
    var inVty = false;
    var vtyLabel = 'line vty 0 4';
    var vtyBody = <String>[];
    var inOspf = false;

    var hasAccessPort = false;
    var hasDhcpSnooping = low.contains('ip dhcp snooping');

    void flushInterface() {
      if (currentIf == null) return;
      final bodyText = ifBody.join('\n').toLowerCase();
      final isShutdown = RegExp(
        r'^\s*shutdown\b',
        multiLine: true,
      ).hasMatch(bodyText);

      // Access port checks
      final isAccess = bodyText.contains('switchport mode access');
      final isTrunk = bodyText.contains('switchport mode trunk');
      if (isAccess) {
        hasAccessPort = true;
        final accessVlanMatch = RegExp(
          r'switchport\s+access\s+vlan\s+(\d+)',
        ).firstMatch(bodyText);
        if (accessVlanMatch == null || accessVlanMatch.group(1) == '1') {
          findings.add(
            ConfigAuditFinding(
              id: 'cisco-vlan1-$currentIf',
              device: dev.name,
              vendor: ConfigVendor.ciscoIos,
              severity: AuditSeverity.medium,
              title: 'Access port $currentIf uses default VLAN 1',
              evidence: 'interface $currentIf',
              explanation:
                  'Leaving user ports in VLAN 1 shares the control/management '
                  'broadcast domain with user traffic.',
              remediation:
                  'interface $currentIf\n switchport access vlan <USER_VLAN>',
            ),
          );
        }
        if (!bodyText.contains('bpduguard') ||
            !bodyText.contains('port-security')) {
          findings.add(
            ConfigAuditFinding(
              id: 'cisco-l2-hardening-$currentIf',
              device: dev.name,
              vendor: ConfigVendor.ciscoIos,
              severity: AuditSeverity.medium,
              title:
                  'Access port $currentIf missing BPDU Guard or Port Security',
              evidence: 'interface $currentIf',
              explanation:
                  'Access ports should enable `spanning-tree bpduguard enable` and '
                  '`switchport port-security` to prevent rogue switches or MAC flooding.',
              remediation:
                  'interface $currentIf\n spanning-tree portfast\n spanning-tree bpduguard enable\n switchport port-security',
            ),
          );
          fixes.add(
            'interface $currentIf\n spanning-tree portfast\n '
            'spanning-tree bpduguard enable\n switchport port-security',
          );
        }
      }

      if (isTrunk) {
        final nativeMatch = RegExp(
          r'switchport\s+trunk\s+native\s+vlan\s+(\d+)',
        ).firstMatch(bodyText);
        final nativeVlan = int.tryParse(nativeMatch?.group(1) ?? '') ?? 1;
        trunkNatives.add((
          device: dev.name,
          iface: currentIf!,
          nativeVlan: nativeVlan,
        ));
      }

      // Routed IP parsing
      final ipMatch = RegExp(
        r'ip\s+address\s+(\d{1,3}(?:\.\d{1,3}){3})\s+(\d{1,3}(?:\.\d{1,3}){3})',
      ).firstMatch(bodyText);
      if (ipMatch != null) {
        final ip = ipMatch.group(1)!;
        final mask = ipMatch.group(2)!;
        final prefix = LabIpv4.prefixOfMask(mask);
        if (prefix != null) {
          final info = NetworkTools.subnet('$ip/$prefix');
          if (info != null) {
            routedIfs.add(
              _RoutedIf(
                device: dev.name,
                iface: currentIf!,
                ip: ip,
                prefix: prefix,
                network: info.network,
              ),
            );
          }
        }
        if (!isShutdown && !bodyText.contains('description ')) {
          findings.add(
            ConfigAuditFinding(
              id: 'cisco-desc-$currentIf',
              device: dev.name,
              vendor: ConfigVendor.ciscoIos,
              severity: AuditSeverity.info,
              title: 'Active routed interface $currentIf lacks description',
              evidence: 'interface $currentIf',
              explanation:
                  'Adding interface descriptions speeds troubleshooting and port tracing.',
              remediation:
                  'interface $currentIf\n description Link-Description',
            ),
          );
        }
      }

      currentIf = null;
      ifBody = <String>[];
    }

    void flushVty() {
      if (!inVty) return;
      final body = vtyBody.join('\n').toLowerCase();
      if (RegExp(
            r'transport\s+input\s+(?:.*\btelnet\b|\ball\b)',
          ).hasMatch(body) ||
          !body.contains('transport input')) {
        findings.add(
          ConfigAuditFinding(
            id: 'cisco-vty-telnet',
            device: dev.name,
            vendor: ConfigVendor.ciscoIos,
            severity: AuditSeverity.critical,
            title: 'Telnet allowed on $vtyLabel',
            evidence: vtyLabel,
            explanation:
                'Telnet transmits management passwords in plaintext; restrict VTY '
                'to SSHv2 only (`transport input ssh`).',
            remediation: '$vtyLabel\n transport input ssh',
          ),
        );
        fixes.add('$vtyLabel\n transport input ssh');
      }
      if (!body.contains('access-class') || !body.contains('login local')) {
        findings.add(
          ConfigAuditFinding(
            id: 'cisco-vty-acl',
            device: dev.name,
            vendor: ConfigVendor.ciscoIos,
            severity: AuditSeverity.high,
            title: '$vtyLabel missing ACL restriction or local/AAA auth',
            evidence: vtyLabel,
            explanation:
                'VTY lines should enforce `login local` (or AAA) and restrict '
                'management sources with `access-class <ACL> in`.',
            remediation:
                'ip access-list standard MGMT-SSH\n permit 10.0.0.0 0.255.255.255\n'
                '$vtyLabel\n login local\n access-class MGMT-SSH in',
          ),
        );
        fixes.add('$vtyLabel\n login local');
      }
      inVty = false;
      vtyBody = <String>[];
    }

    for (final rawLine in dev.lines) {
      final line = rawLine.trimRight();
      final trimmed = line.trim();
      final isIndented = rawLine.startsWith(' ') || rawLine.startsWith('\t');

      if (!isIndented) {
        flushInterface();
        flushVty();
        inOspf = false;

        if (RegExp(
          r'^interface\s+\S+',
          caseSensitive: false,
        ).hasMatch(trimmed)) {
          currentIf = trimmed.split(RegExp(r'\s+')).skip(1).join(' ');
          continue;
        }
        if (RegExp(r'^line\s+vty\b', caseSensitive: false).hasMatch(trimmed)) {
          inVty = true;
          vtyLabel = trimmed;
          continue;
        }
        if (RegExp(
          r'^router\s+ospf\b',
          caseSensitive: false,
        ).hasMatch(trimmed)) {
          inOspf = true;
          continue;
        }
      } else {
        if (currentIf != null) {
          ifBody.add(trimmed);
        } else if (inVty) {
          vtyBody.add(trimmed);
        } else if (inOspf) {
          final m = RegExp(
            r'^network\s+(\d{1,3}(?:\.\d{1,3}){3})\s+(\d{1,3}(?:\.\d{1,3}){3})\s+area\s+(\S+)',
            caseSensitive: false,
          ).firstMatch(trimmed);
          if (m != null) {
            final netIp = m.group(1)!;
            final wildcard = m.group(2)!;
            final area = m.group(3)!;
            final mask = _maskFromWildcard(wildcard);
            final prefix = mask == null ? null : LabIpv4.prefixOfMask(mask);
            if (prefix != null) {
              final info = NetworkTools.subnet('$netIp/$prefix');
              if (info != null) {
                ospfNets.add(
                  _OspfNet(
                    device: dev.name,
                    network: info.network,
                    prefix: prefix,
                    area: area,
                  ),
                );
              }
            }
          }
        }
      }
    }
    flushInterface();
    flushVty();

    if (hasAccessPort && !hasDhcpSnooping) {
      findings.add(
        ConfigAuditFinding(
          id: 'cisco-dhcp-snooping',
          device: dev.name,
          vendor: ConfigVendor.ciscoIos,
          severity: AuditSeverity.medium,
          title: 'Access switch missing DHCP Snooping',
          evidence: 'ip dhcp snooping absent',
          explanation:
              'Without `ip dhcp snooping`, a rogue host on an access port can '
              'hand out spoofed gateway/DNS leases.',
          remediation: 'ip dhcp snooping\nip dhcp snooping vlan 10,20',
        ),
      );
      fixes.add('ip dhcp snooping');
    }
  }

  static void _auditMikrotik(
    _DeviceBlock dev,
    List<ConfigAuditFinding> findings,
    List<String> fixes,
  ) {
    final low = dev.text.toLowerCase();
    for (final svc in const ['telnet', 'ftp', 'www', 'api']) {
      final enabledMatch = RegExp(
        'set\\s+$svc\\b[^\n]*?(?:disabled=no|port=\\d+)',
        caseSensitive: false,
      ).firstMatch(low);
      if (enabledMatch != null &&
          !enabledMatch.group(0)!.contains('disabled=yes')) {
        findings.add(
          ConfigAuditFinding(
            id: 'mikrotik-svc-$svc',
            device: dev.name,
            vendor: ConfigVendor.mikrotik,
            severity: AuditSeverity.high,
            title: 'Insecure MikroTik /ip service enabled: $svc',
            evidence: enabledMatch.group(0)!,
            explanation:
                'Unencrypted management service `$svc` exposes credentials or '
                'control plane access.',
            remediation: '/ip service set $svc disabled=yes',
          ),
        );
        fixes.add('/ip service set $svc disabled=yes');
      }
    }
    if (!RegExp(
      r'chain=input[^\n]*action=drop',
      caseSensitive: false,
    ).hasMatch(low)) {
      findings.add(
        ConfigAuditFinding(
          id: 'mikrotik-input-drop',
          device: dev.name,
          vendor: ConfigVendor.mikrotik,
          severity: AuditSeverity.high,
          title: 'MikroTik /ip firewall filter missing default input drop rule',
          evidence: 'chain=input action=drop absent',
          explanation:
              'RouterOS input chain accepts management and Winbox/SSH traffic on '
              'all interfaces unless an explicit drop rule closes the chain.',
          remediation:
              '/ip firewall filter add chain=input action=drop comment="drop-all-input"',
        ),
      );
      fixes.add('/ip firewall filter add chain=input action=drop');
    }
  }

  static void _auditFortigate(
    _DeviceBlock dev,
    List<ConfigAuditFinding> findings,
    List<String> fixes,
  ) {
    final low = dev.text.toLowerCase();
    if (low.contains('allowaccess') &&
        RegExp(r'set\s+allowaccess[^\n]*\b(?:telnet|http)\b').hasMatch(low)) {
      findings.add(
        ConfigAuditFinding(
          id: 'fg-allowaccess',
          device: dev.name,
          vendor: ConfigVendor.fortigate,
          severity: AuditSeverity.high,
          title:
              'FortiGate interface permits plaintext HTTP or Telnet admin access',
          evidence: 'set allowaccess ... telnet/http',
          explanation:
              'Restrict administrative interface `allowaccess` to `https ssh ping`.',
          remediation: 'set allowaccess https ssh ping',
        ),
      );
      fixes.add('# On affected interface:\nset allowaccess https ssh ping');
    }
    if (low.contains('config firewall policy') &&
        RegExp(r'srcaddr\s+"?all"?').hasMatch(low) &&
        RegExp(r'dstaddr\s+"?all"?').hasMatch(low) &&
        RegExp(r'service\s+"?all"?').hasMatch(low) &&
        RegExp(r'action\s+accept').hasMatch(low)) {
      findings.add(
        ConfigAuditFinding(
          id: 'fg-any-any-accept',
          device: dev.name,
          vendor: ConfigVendor.fortigate,
          severity: AuditSeverity.critical,
          title: 'Overly permissive any-to-any ALL accept firewall policy',
          evidence:
              'srcaddr "all" / dstaddr "all" / service "ALL" / action accept',
          explanation:
              'Permitting all sources, destinations, and services bypasses '
              'zone segmentation.',
          remediation:
              'Narrow srcaddr, dstaddr, and service to explicit required ports.',
        ),
      );
    }
  }

  static void _auditJunos(
    _DeviceBlock dev,
    List<ConfigAuditFinding> findings,
    List<String> fixes,
  ) {
    final low = dev.text.toLowerCase();
    if (RegExp(
          r'system\s+services\s+(?:telnet|web-management\s+http\b)',
        ).hasMatch(low) ||
        (low.contains('services {') &&
            (low.contains('telnet;') || RegExp(r'\bhttp;').hasMatch(low)))) {
      findings.add(
        ConfigAuditFinding(
          id: 'junos-plaintext-svc',
          device: dev.name,
          vendor: ConfigVendor.junos,
          severity: AuditSeverity.high,
          title: 'Junos plaintext Telnet/HTTP management service enabled',
          evidence: 'system services telnet/http',
          explanation: 'Disable Telnet/HTTP and manage Junos over SSH/NETCONF.',
          remediation: 'delete system services telnet',
        ),
      );
      fixes.add('delete system services telnet');
    }
    if (low.contains('root-login allow')) {
      findings.add(
        ConfigAuditFinding(
          id: 'junos-ssh-root',
          device: dev.name,
          vendor: ConfigVendor.junos,
          severity: AuditSeverity.high,
          title: 'SSH direct root-login allowed on Junos',
          evidence: 'set system services ssh root-login allow',
          explanation:
              'Deny direct root SSH logins (`root-login deny`) and use named '
              'operator accounts.',
          remediation: 'set system services ssh root-login deny',
        ),
      );
      fixes.add('set system services ssh root-login deny');
    }
  }

  static void _crossDeviceChecks({
    required List<ConfigAuditFinding> findings,
    required List<String> remediationChunks,
    required List<_RoutedIf> routedIfs,
    required List<_OspfNet> ospfNets,
    required List<({String device, String iface, int nativeVlan})> trunkNatives,
  }) {
    // 1. Duplicate IP across devices
    final byIp = <String, List<_RoutedIf>>{};
    for (final r in routedIfs) {
      byIp.putIfAbsent(r.ip, () => []).add(r);
    }
    for (final entry in byIp.entries) {
      final devices = entry.value.map((e) => e.device).toSet();
      if (devices.length >= 2) {
        final refs = entry.value
            .map((e) => '${e.device}(${e.iface})')
            .join(' & ');
        findings.add(
          ConfigAuditFinding(
            id: 'cross-dup-ip-${entry.key}',
            device: devices.join(' / '),
            vendor: ConfigVendor.ciscoIos,
            severity: AuditSeverity.critical,
            title: 'Duplicate IPv4 address ${entry.key}',
            evidence: refs,
            explanation:
                'Two devices claim the same IP `${entry.key}`, breaking ARP '
                'and routing stability.',
            remediation: 'Assign unique interface IPs on $refs.',
          ),
        );
      }
    }

    // 2. Subnet mask mismatch on overlapping IPv4 subnets
    for (var i = 0; i < routedIfs.length; i++) {
      for (var j = i + 1; j < routedIfs.length; j++) {
        final a = routedIfs[i];
        final b = routedIfs[j];
        if (a.device == b.device || a.prefix == b.prefix) continue;
        final wider = a.prefix < b.prefix ? a : b;
        final narrower = a.prefix < b.prefix ? b : a;
        final overlaps = NetworkTools.contains(
          '${wider.network}/${wider.prefix}',
          narrower.ip,
        );
        if (overlaps) {
          findings.add(
            ConfigAuditFinding(
              id: 'cross-mask-${a.device}-${b.device}-${a.ip}',
              device: '${a.device} / ${b.device}',
              vendor: ConfigVendor.ciscoIos,
              severity: AuditSeverity.high,
              title:
                  'Subnet mask mismatch on shared link (${a.ip}/${a.prefix} vs ${b.ip}/${b.prefix})',
              evidence: '${a.device} ${a.iface} vs ${b.device} ${b.iface}',
              explanation:
                  'Peer interfaces on the same link disagree on prefix length '
                  '(/${a.prefix} vs /${b.prefix}), causing asymmetric ARP or OSPF failure.',
              remediation:
                  'Match subnet masks on both ends of the transit link.',
            ),
          );
        }
      }
    }

    // 3. OSPF area mismatch across devices on matching/overlapping network statements
    for (var i = 0; i < ospfNets.length; i++) {
      for (var j = i + 1; j < ospfNets.length; j++) {
        final a = ospfNets[i];
        final b = ospfNets[j];
        if (a.device == b.device || a.area == b.area) continue;
        final overlap =
            NetworkTools.contains('${a.network}/${a.prefix}', b.network) ||
            NetworkTools.contains('${b.network}/${b.prefix}', a.network);
        if (overlap) {
          findings.add(
            ConfigAuditFinding(
              id: 'cross-ospf-area-${a.device}-${b.device}',
              device: '${a.device} / ${b.device}',
              vendor: ConfigVendor.ciscoIos,
              severity: AuditSeverity.high,
              title: 'OSPF area mismatch (Area ${a.area} vs Area ${b.area})',
              evidence:
                  '${a.device}: ${a.network}/${a.prefix} area ${a.area}; '
                  '${b.device}: ${b.network}/${b.prefix} area ${b.area}',
              explanation:
                  'Routers sharing a subnet must advertise matching OSPF area '
                  'IDs or adjacencies will be rejected.',
              remediation: 'Set matching OSPF area on both peer interfaces.',
            ),
          );
        }
      }
    }

    // 4. Trunk native VLAN mismatch across switches
    if (trunkNatives.map((t) => t.device).toSet().length >= 2) {
      final natives = trunkNatives.map((t) => t.nativeVlan).toSet();
      if (natives.length >= 2) {
        final desc = trunkNatives
            .map((t) => '${t.device}(${t.iface}:VLAN${t.nativeVlan})')
            .join(', ');
        findings.add(
          ConfigAuditFinding(
            id: 'cross-native-vlan',
            device: trunkNatives.map((t) => t.device).toSet().join(' / '),
            vendor: ConfigVendor.ciscoIos,
            severity: AuditSeverity.high,
            title: 'Trunk Native VLAN mismatch across switches',
            evidence: desc,
            explanation:
                'Mismatched native VLANs leak untagged frames across VLANs and '
                'cause CDP/STP blocking.',
            remediation:
                'Match `switchport trunk native vlan <ID>` across trunk peers.',
          ),
        );
      }
    }
  }

  static String? _maskFromWildcard(String wildcard) {
    final parts = wildcard.trim().split('.');
    if (parts.length != 4) return null;
    final out = <int>[];
    for (final p in parts) {
      final v = int.tryParse(p);
      if (v == null || v < 0 || v > 255) return null;
      out.add(255 - v);
    }
    return out.join('.');
  }
}
