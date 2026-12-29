import 'adapter_config_reader.dart';
import 'mac_table_reader.dart';
import 'arp_output_reader.dart';
import 'discovery_neighbor_reader.dart';
import 'ping_output_reader.dart';
import 'trace_output_reader.dart';
import 'ipv6_neighbor_cache_reader.dart';
import 'multi_vendor_reader.dart';
import 'pkt/cli_output_diagnostics.dart';
import 'show_output_reader.dart';

/// Unified report returned by [UnifiedCliAnalyzer.analyze] across Cisco IOS,
/// Packet Tracer/Windows OS diagnostics, and multi-vendor outputs.
class UnifiedCliReport {
  final String command;
  final String vendor;
  final List<String> findings;
  final List<String>? arabicFindings;
  final List<String> nextCommands;
  final Set<String> factTags;
  final List<Map<String, dynamic>> fixes;
  final String summary;
  final String renderedText;

  const UnifiedCliReport({
    required this.command,
    required this.vendor,
    required this.findings,
    this.arabicFindings,
    required this.nextCommands,
    this.factTags = const {},
    this.fixes = const [],
    this.summary = '',
    this.renderedText = '',
  });

  /// Renders the report as chat Markdown.
  ///
  /// [arabic] keeps every finding and every CLI command intact while framing
  /// the answer in Arabic - device commands really are English, so they stay
  /// in backticks and code blocks untouched.
  String toText({int priorChecks = 0, bool arabic = false}) {
    if (renderedText.isNotEmpty && !arabic) return renderedText;
    final b = StringBuffer();
    if (arabic) {
      b
        ..writeln('### نتائج تحليل مخرجات الأمر')
        ..writeln()
        ..writeln(
          vendor == 'Cisco IOS'
              ? '**الأمر:** `$command`'
              : '**الجهاز:** $vendor — **الأمر:** `$command`',
        )
        ..writeln();
      if (renderedText.isNotEmpty) {
        b.writeln(renderedText);
      } else {
        for (final f in arabicFindings ?? findings) {
          b.writeln('- $f');
        }
      }
      if (priorChecks > 0) {
        b
          ..writeln()
          ..writeln(
            'هذا هو الفحص رقم ${priorChecks + 1} في هذه الحالة، وأبقيت '
            'الفحوص السابقة في السياق.',
          );
      }
      if (nextCommands.isNotEmpty) {
        b
          ..writeln()
          ..writeln('**الخطوات التالية المقترحة:**');
        for (final c in nextCommands) {
          b.writeln('- `$c`');
        }
      }
      return b.toString().trim();
    }
    b
      ..writeln(
        vendor == 'Cisco IOS' ? '**$command**' : '**$vendor — $command**',
      )
      ..writeln();
    for (final f in findings) {
      b.writeln('- $f');
    }
    if (priorChecks > 0) {
      b
        ..writeln()
        ..writeln(
          'This is check ${priorChecks + 1} in this case; I kept the earlier '
          'ones in context.',
        );
    }
    if (nextCommands.isNotEmpty) {
      b
        ..writeln()
        ..writeln('Next checks:');
      for (final c in nextCommands) {
        b.writeln('- `$c`');
      }
    }
    return b.toString().trim();
  }
}

class UnifiedCliAnalyzer {
  const UnifiedCliAnalyzer._();

  static UnifiedCliReport? analyze(
    String rawText, {
    Map<String, dynamic>? analysis,
  }) {
    final text = rawText.trim();
    if (text.isEmpty) return null;

    // 1. Explicit non-Cisco multi-vendor outputs (FortiGate, MikroTik, Junos)
    //    must run before generic Cisco show readers so "C ... directly connected"
    //    under "get router info routing-table" isn't mislabeled Cisco IOS.
    final low = text.toLowerCase();
    if (low.contains('get router info ') ||
        low.contains('diagnose sys ') ||
        low.contains('config firewall policy') ||
        low.contains('/ip route') ||
        low.contains('/ip address') ||
        low.contains('/ip firewall') ||
        low.contains('flags: x - disabled') ||
        low.contains('set system ') ||
        low.contains('show interfaces terse')) {
      final explicitMv = MultiVendorReader.analyze(text);
      if (explicitMv != null) {
        return UnifiedCliReport(
          command: explicitMv.command,
          vendor: explicitMv.vendor,
          findings: explicitMv.findings,
          arabicFindings: explicitMv.arabicFindings,
          nextCommands: explicitMv.nextCommands,
          factTags: explicitMv.factTags,
        );
      }
    }

    final neighbor = Ipv6NeighborCacheReader.analyze(text);
    if (neighbor != null) {
      return UnifiedCliReport(
        command: neighbor.command,
        vendor: neighbor.vendor,
        findings: neighbor.findings,
        arabicFindings: neighbor.arabicFindings,
        nextCommands: neighbor.nextCommands,
      );
    }

    final trace = TraceOutputReader.analyze(text);
    if (trace != null) {
      return UnifiedCliReport(
        command: trace.command,
        vendor: trace.vendor,
        findings: trace.findings,
        arabicFindings: trace.arabicFindings,
        nextCommands: trace.nextCommands,
      );
    }

    final ping = PingOutputReader.analyze(text);
    if (ping != null) {
      return UnifiedCliReport(
        command: 'ping',
        vendor: ping.vendor,
        findings: ping.findings,
        arabicFindings: ping.arabicFindings,
        nextCommands: ping.nextCommands,
        factTags: ping.factTags,
      );
    }

    final discovery = DiscoveryNeighborReader.analyze(text);
    if (discovery != null) {
      return UnifiedCliReport(
        command: discovery.command,
        vendor: 'Cisco IOS',
        findings: discovery.findings,
        arabicFindings: discovery.arabicFindings,
        nextCommands: discovery.nextCommands,
      );
    }

    final arp = ArpOutputReader.analyze(text);
    if (arp != null) {
      return UnifiedCliReport(
        command: arp.command,
        vendor: arp.vendor,
        findings: arp.findings,
        arabicFindings: arp.arabicFindings,
        nextCommands: arp.nextCommands,
      );
    }

    final mac = MacTableReader.analyze(text);
    if (mac != null) {
      return UnifiedCliReport(
        command: 'show mac address-table',
        vendor: 'Cisco IOS',
        findings: mac.findings,
        arabicFindings: mac.arabicFindings,
        nextCommands: mac.nextCommands,
      );
    }

    final adapters = AdapterConfigReader.analyze(text);
    if (adapters != null) {
      final devices = CliOutputDiagnostics.dhcpDeviceNames(analysis, adapters);
      return UnifiedCliReport(
        command: 'ipconfig',
        vendor: 'Windows / Packet Tracer',
        findings: [
          ...adapters.findings,
          if (devices.isNotEmpty)
            'The open lab has DHCP configured on ${devices.join(', ')}. This does not confirm a lease for the pasted adapter.',
        ],
        arabicFindings: [
          ...adapters.arabicFindings,
          if (devices.isNotEmpty)
            'يوجد DHCP في المختبر المفتوح على ${devices.join(', ')}. هذا لا يؤكد حصول المحوّل المعروض على عنوان.',
        ],
        nextCommands: adapters.nextCommands,
        factTags: adapters.factTags,
      );
    }

    // 2. New specialized Cisco IOS show-output readers (NAT, BGP, EtherChannel,
    //    Port-Security, DHCP binding/pool) that older readers did not decode.
    final extraCisco = _analyzeExtendedCisco(text);
    if (extraCisco != null) return extraCisco;

    // 2. Existing structured ShowOutputReader (when multi-line Cisco show headers match).
    final showReport = ShowOutputReader.analyze(text);
    if (showReport != null) {
      // If active `.pkt` analysis exists and CliOutputDiagnostics can generate
      // surgical `.pkt` fixes for the same output, attach those fixes!
      final pktDiag = analysis != null
          ? CliOutputDiagnostics.analyze(text, analysis: analysis)
          : null;
      return UnifiedCliReport(
        command: showReport.command,
        vendor: 'Cisco IOS',
        findings: showReport.findings,
        arabicFindings: showReport.arabicFindings,
        nextCommands: showReport.nextCommands,
        factTags: {
          if (!showReport.command.startsWith('show ip route'))
            ..._extractFactTags(showReport.command, showReport.findings, text),
          ...showReport.factTags,
        },
        fixes: pktDiag?.fixes ?? const [],
        summary: pktDiag?.summary ?? '',
      );
    }

    // 3. Existing CliOutputDiagnostics (ipconfig, ping, tracert, trunk, lone lines).
    final cliDiag = CliOutputDiagnostics.analyze(text, analysis: analysis);
    if (cliDiag != null) {
      final cmd = _inferCliCommand(text);
      final lines = cliDiag.text
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.startsWith('- '))
          .map((l) => l.substring(2).trim())
          .toList();
      final findings = lines.isEmpty ? <String>[cliDiag.text] : lines;
      return UnifiedCliReport(
        command: cmd,
        vendor: cmd == 'ipconfig' || cmd == 'ping' || cmd == 'tracert'
            ? 'OS / Host'
            : 'Cisco IOS',
        findings: findings,
        nextCommands: _suggestedNextForCommand(cmd),
        factTags: _extractFactTags(cmd, findings, text),
        fixes: cliDiag.fixes,
        summary: cliDiag.summary,
        renderedText: cliDiag.text,
      );
    }

    // 4. Multi-vendor outputs (MikroTik, Junos, FortiGate, Linux).
    final mv = MultiVendorReader.analyze(text);
    if (mv != null) {
      return UnifiedCliReport(
        command: mv.command,
        vendor: mv.vendor,
        findings: mv.findings,
        arabicFindings: mv.arabicFindings,
        nextCommands: mv.nextCommands,
        factTags: mv.factTags,
      );
    }

    return null;
  }

  // IOS XE "show etherchannel summary": the port-channel and its member
  // columns have separate, case-sensitive flag sets. The legend is not data.
  static UnifiedCliReport? _etherChannelSummary(String text) {
    final heading = RegExp(
      r'^\s*Group[ \t]+Port-channel[ \t]+Protocol[ \t]+Ports\b',
      caseSensitive: false,
      multiLine: true,
    );
    final count = RegExp(
      r'^\s*Number of channel-groups in use:[ \t]*(\d+)',
      caseSensitive: false,
      multiLine: true,
    );
    final row = RegExp(
      r'^\s*(\d+)[ \t]+(Po\d+)\(([A-Za-z]+)\)'
      r'(?:[ \t]+(LACP|PAgP|-)(?=[ \t]|$))?(.*)$',
      caseSensitive: false,
    );
    final member = RegExp(
      r'([A-Za-z][A-Za-z-]*\d+(?:/\d+)*)\(([A-Za-z]+(?:/[A-Za-z]+)?)\)',
    );
    final wrapped = RegExp(
      r'^[ \t]+(?:[A-Za-z][A-Za-z-]*\d+(?:/\d+)*\([A-Za-z]+(?:/[A-Za-z]+)?\)[ \t]*)+$',
    );
    final findings = <String>[];
    final ar = <String>[];
    final facts = <String>{};
    final next = <String>{};
    final counts = count.allMatches(text).toList();
    final noGroups = RegExp(
      r'^%[ \t]+No EtherChannel groups are configured[ \t]*\r?$',
      caseSensitive: false,
      multiLine: true,
    ).hasMatch(text);
    final declaredGroups = counts.length == 1
        ? int.tryParse(counts.single.group(1)!)
        : null;
    if (!heading.hasMatch(text) &&
        counts.isEmpty &&
        !noGroups &&
        !text.split('\n').any((line) => row.hasMatch(line.trimRight()))) {
      return null;
    }
    void add(String english, String arabic) {
      findings.add(english);
      ar.add(arabic);
    }

    Match? current;
    var memberText = '';
    var parsedGroups = 0;
    void finishRow() {
      final group = current;
      if (group == null) return;
      parsedGroups++;
      final number = group.group(1)!;
      final name = group.group(2)!;
      final flags = group.group(3)!;
      final protocol = group.group(4);
      final label = protocol == null || protocol == '-'
          ? name
          : '$name ($protocol)';
      final isLacp = protocol?.toLowerCase() == 'lacp';
      final members = member.allMatches(memberText).toList();
      final (bundleEn, bundleAr) = switch (true) {
        _
            when flags.contains('U') &&
                (flags.contains('M') ||
                    flags.contains('D') ||
                    flags.contains('f')) =>
          ('conflicting bundle flags', 'علامات الحزمة متعارضة'),
        _ when flags.contains('M') => (
          'minimum links not met',
          'لم يتحقق الحد الأدنى لعدد الوصلات',
        ),
        _ when flags.contains('D') => ('down', 'متوقفة'),
        _ when flags.contains('f') => (
          'could not allocate an aggregator',
          'تعذّر تخصيص مجمّع',
        ),
        _ when flags.contains('U') => ('in use', 'قيد الاستخدام'),
        _ => (
          'operational state not established by these flags',
          'هذه العلامات لا تحدد حالة التشغيل',
        ),
      };
      final missingEn = members.isEmpty ? '; no member status was visible' : '';
      final missingAr = members.isEmpty ? '؛ لا تظهر حالة أي منفذ عضو' : '';
      add(
        '$label: $bundleEn ($flags)$missingEn.',
        '$label: $bundleAr ($flags)$missingAr.',
      );
      for (final m in members) {
        final port = m.group(1)!;
        final status = m.group(2)!;
        final (en, arabic) = switch (status) {
          'P' || 'P/bndl' => ('bundled', 'منضم للحزمة'),
          's' || 's/susp' || 'S/susp' => ('suspended', 'معلّق'),
          'I' => ('stand-alone (not bundled)', 'يعمل بشكل مستقل خارج الحزمة'),
          'D' => ('down', 'متوقف'),
          'H' => (
            'hot standby (not an active member)',
            'في وضع الاستعداد وليس عضواً نشطاً',
          ),
          'w' => ('waiting to bundle', 'بانتظار الانضمام للحزمة'),
          'u' => ('unsuitable for bundling', 'غير مؤهل للانضمام للحزمة'),
          'f' => ('could not allocate an aggregator', 'تعذّر تخصيص مجمّع'),
          _ => ('unrecognized member status', 'حالة العضو غير معروفة'),
        };
        if (status == 's' || status == 's/susp' || status == 'S/susp') {
          facts.add('etherchannel_suspended');
        }
        add('$port: $en ($status).', '$port: $arabic ($status).');
      }
      if (next.isEmpty) next.add('show etherchannel detail');
      if (isLacp && !next.any((command) => command.startsWith('show lacp '))) {
        next.add('show lacp $number neighbor');
      }
    }

    for (final input in text.split('\n')) {
      final line = input.trimRight();
      final match = row.firstMatch(line);
      if (match != null) {
        finishRow();
        current = match;
        memberText = match.group(5)!;
      } else if (current != null && wrapped.hasMatch(line)) {
        memberText += ' $line';
      } else {
        finishRow();
        current = null;
      }
    }
    finishRow();
    if (parsedGroups == 0 && (declaredGroups == 0 || noGroups)) {
      add(
        'This switch reports 0 channel groups.',
        'يعرض هذا المبدّل أن عدد مجموعات EtherChannel هو 0.',
      );
    } else if (parsedGroups == 0 ||
        (declaredGroups != null && declaredGroups != parsedGroups)) {
      add(
        'The capture is incomplete or inconsistent. Paste the full summary from one switch before concluding which groups are working.',
        'المخرجات ناقصة أو غير متطابقة. أرسل الملخص الكامل من مبدّل واحد قبل تحديد الحزم التي تعمل.',
      );
      next.add('show etherchannel summary');
    }
    if (facts.contains('etherchannel_suspended')) {
      add(
        'A suspended member does not prove that the whole bundle is down or explain why the member was suspended.',
        'تعليق منفذ عضو لا يعني أن الحزمة كلها متوقفة، ولا يحدد سبب التعليق.',
      );
    }
    return UnifiedCliReport(
      command: 'show etherchannel summary',
      vendor: 'Cisco IOS',
      findings: findings,
      arabicFindings: ar,
      nextCommands: next.toList(),
      factTags: facts,
    );
  }

  static UnifiedCliReport? _bgpSummary(String text) {
    final commandMatch = RegExp(
      r'^(?:[^\s#>]+[#>][ \t]*)?(show[ \t]+(?:ip[ \t]+)?bgp'
      r'(?:[ \t]+(?:ipv[46]|unicast|multicast|vpnv[46]|vrf[ \t]+\S+))*'
      r'[ \t]+summary)[ \t]*$',
      caseSensitive: false,
      multiLine: true,
    ).firstMatch(text);
    final header = RegExp(
      r'^[ \t]*Neighbor[ \t]+V[ \t]+AS[ \t]+MsgRcvd\b[^\r\n]*State/PfxRcd\b',
      caseSensitive: false,
      multiLine: true,
    ).firstMatch(text);
    if (commandMatch == null && header == null) return null;
    final explicitCommand = commandMatch
        ?.group(1)
        ?.replaceAll(RegExp(r'[ \t]+'), ' ');
    final explicitLower = explicitCommand?.toLowerCase();
    final tableScoped =
        RegExp(
          r'\b(?:vrf|vpnv[46]|multicast)\b',
        ).hasMatch(explicitLower ?? '') ||
        RegExp(
          r'^[ \t]*(?:for address family|vrf)[ \t]*:',
          caseSensitive: false,
          multiLine: true,
        ).hasMatch(text);
    final ip6Family = explicitLower?.contains(' ipv6') ?? false;
    final findings = <String>[];
    final ar = <String>[];
    final facts = <String>{};
    final next = <String>{};
    final address = RegExp(
      r'^(?:\d{1,3}(?:\.\d{1,3}){3}|[a-fA-F0-9:.]*:[a-fA-F0-9:.]+)$',
    );
    final counters = RegExp(
      r'^4[ \t]+(\d+(?:\.\d+)?)(?:[ \t]+\d+){5}[ \t]+\S+[ \t]+(.+)$',
    );
    final numeric = RegExp(r'^\d+$');
    var sawIpv6Peer = false;
    String? pendingPeer;
    void add(String en, String arabic) {
      findings.add(en);
      ar.add(arabic);
    }

    for (final raw
        in text.substring(header?.end ?? commandMatch!.end).split('\n')) {
      final line = raw.trim();
      final columns = RegExp(r'^(\S+)(?:[ \t]+(.+))?$').firstMatch(line);
      final first = columns?.group(1);
      if (first == null) {
        pendingPeer = null;
        continue;
      }
      final String peer;
      final String fields;
      if (address.hasMatch(first)) {
        final rest = columns?.group(2);
        if (rest == null) {
          pendingPeer = first;
          continue;
        }
        peer = first;
        fields = rest;
      } else if (pendingPeer != null && raw.startsWith(RegExp(r'[ \t]'))) {
        peer = pendingPeer;
        fields = line;
      } else {
        pendingPeer = null;
        continue;
      }
      pendingPeer = null;
      final match = counters.firstMatch(fields);
      if (match == null) continue;
      final asn = match.group(1)!;
      final state = match.group(2)!;
      final key = state.toLowerCase().replaceAll(RegExp(r'\s+'), '');
      sawIpv6Peer |= peer.contains(':');
      if (numeric.hasMatch(state)) {
        add(
          'BGP peer $peer (AS $asn) is Established ($state prefixes).',
          'جلسة BGP مع $peer ‏(AS $asn) قائمة (عدد البادئات: $state).',
        );
        if (int.tryParse(state) == 0) {
          add(
            '$peer: zero prefixes is not a session failure. Confirm this address family expects routes, then check peer advertisements and import policy.',
            '$peer: عدم استلام بادئات لا يعني فشل الجلسة. تأكد من أن هذه العائلة تتوقع مسارات، ثم افحص إعلانات الطرف الآخر وسياسة الاستيراد.',
          );
        }
      } else if (key == 'idle(admin)') {
        add(
          'BGP peer $peer (AS $asn) is administratively shut down. Check whether the shutdown is intended before changing anything.',
          'جلسة BGP مع $peer ‏(AS $asn) متوقفة إدارياً. تحقق هل الإيقاف مقصود قبل إجراء أي تعديل.',
        );
      } else if (key == 'pfxrcd' ||
          key == 'pfxct' ||
          key == 'idle(pfxct)' ||
          key == 'idle(pfxrcd)') {
        add(
          'BGP peer $peer (AS $asn) shows a maximum-prefix limit condition. Verify the expected route count and policy on both sides before considering a reset or limit change.',
          'تشير حالة $peer ‏(AS $asn) إلى بلوغ حد البادئات. تحقق من عدد المسارات المتوقع والسياسة على الطرفين قبل التفكير في إعادة تشغيل الجلسة أو تغيير الحد.',
        );
      } else if (const {
        'idle',
        'connect',
        'active',
        'opensent',
        'openconfirm',
      }.contains(key)) {
        if (key == 'active' &&
            !tableScoped &&
            !ip6Family &&
            !peer.contains(':')) {
          facts.add('bgp_stuck_active');
        }
        add(
          'BGP peer $peer (AS $asn) is NOT Established (state: $state). One capture does not identify the cause; check this peer in the same routing context.',
          'جلسة BGP مع $peer ‏(AS $asn) غير قائمة (الحالة: $state). لا تكفي لقطة واحدة لتحديد السبب؛ افحص الجار ضمن سياق التوجيه نفسه.',
        );
      } else {
        add(
          'BGP peer $peer (AS $asn) has unrecognized state: $state. Check the full neighbor detail.',
          'حالة جار BGP ‏$peer ‏(AS $asn) غير معروفة: $state. افحص تفاصيل الجار كاملة.',
        );
      }
      if (!tableScoped &&
          explicitCommand != null &&
          next.isEmpty &&
          (ip6Family || !peer.contains(':'))) {
        final base = explicitCommand.substring(
          0,
          explicitCommand.lastIndexOf(' '),
        );
        next.add('$base neighbors $peer');
      }
    }
    final command =
        explicitCommand ??
        (sawIpv6Peer || tableScoped
            ? 'BGP summary (address family or routing context not shown)'
            : 'show ip bgp summary');
    if (findings.isEmpty) {
      add(
        'BGP summary detected; no peer rows parsed. Paste the full table.',
        'تم التعرف على ملخص BGP، لكن لم تظهر صفوف جيران قابلة للقراءة. أرسل الجدول كاملاً.',
      );
      next.add(explicitCommand ?? 'show ip bgp summary');
    } else if (next.isEmpty && !tableScoped && !sawIpv6Peer) {
      next.addAll(['show ip bgp neighbors <peer>', 'show ip route <peer>']);
    }
    return UnifiedCliReport(
      command: command,
      vendor: 'Cisco IOS',
      findings: findings,
      arabicFindings: ar,
      nextCommands: next.toList(),
      factTags: facts,
    );
  }

  static UnifiedCliReport? _natSummary(String text) {
    final header = RegExp(
      r'^[ \t]*Pro[ \t]+Inside global[ \t]+Inside local[ \t]+Outside local[ \t]+Outside global\b',
      caseSensitive: false,
      multiLine: true,
    ).firstMatch(text);
    final countPattern = RegExp(
      r'^[ \t]*Total[ \t]+(?:active[ \t]+)?translations:[ \t]*(\d+)\b',
      caseSensitive: false,
      multiLine: true,
    );
    final totals = countPattern
        .allMatches(text)
        .map((m) => int.tryParse(m.group(1)!))
        .whereType<int>()
        .toSet();
    if (header == null && totals.isEmpty) return null;
    final command = header != null
        ? 'show ip nat translations'
        : 'show ip nat statistics';
    final next = <String>{};
    final facts = <String>{};
    final findings = <String>[];
    final ar = <String>[];
    final endpoint = RegExp(r'^(?:---|\d{1,3}(?:\.\d{1,3}){3}(?::\d+)?)$');
    final protocol = RegExp(
      r'^(?:---|\d+|[a-z][a-z0-9-]*)$',
      caseSensitive: false,
    );
    int countRows() {
      if (header == null) return 0;
      var rows = 0;
      final anyPrompt = RegExp(r'^\S+[#>](?:\s|$)');
      for (final raw in text.substring(header.end).split('\n').skip(1)) {
        final line = raw.trim();
        if (anyPrompt.hasMatch(line)) break;
        final fields = line.split(RegExp(r'\s+'));
        if (fields.length == 5 &&
            protocol.hasMatch(fields.first) &&
            fields.skip(1).every(endpoint.hasMatch) &&
            fields.skip(1).any((field) => field != '---')) {
          rows++;
        }
      }
      return rows;
    }

    final rows = countRows();
    final count = totals.length == 1 ? totals.single : null;
    void add(String en, String arabic) {
      findings.add(en);
      ar.add(arabic);
    }

    if (totals.length > 1 || (count == 0 && rows > 0)) {
      add(
        'The pasted NAT captures have conflicting counts. Repeat the table and statistics on the same router during one test flow.',
        'الأعداد في لقطات NAT متعارضة. أعد عرض الجدول والإحصاءات على الموجّه نفسه أثناء اختبار اتصال واحد.',
      );
      next.addAll(['show ip nat translations', 'show ip nat statistics']);
    } else if (count == 0) {
      facts.add('nat_no_translations');
      add(
        'The router reports 0 active translations in this capture. An idle snapshot alone does not prove a NAT fault. Repeat during a known failing flow.',
        'يعرض الموجّه 0 ترجمة نشطة في هذه اللقطة. عدم وجود حركة وقت القياس لا يثبت وجود عطل في NAT. أعد القياس أثناء اتصال معروف بأنه يفشل.',
      );
      next.addAll([
        'show ip nat translations',
        'show ip nat statistics',
        'show ip route <destination>',
      ]);
    } else if (count == null && rows == 0) {
      add(
        'The capture contains no readable mapping rows. This might be an empty or incomplete table; verify the total and repeat while reproducing the symptom.',
        'لا تظهر صفوف ترجمات قابلة للقراءة. قد يكون الجدول فارغاً أو اللقطة ناقصة؛ تحقق من العدد وأعد القياس أثناء حدوث المشكلة.',
      );
      next.addAll(['show ip nat statistics', 'show ip nat translations']);
    } else {
      if (rows > 0) {
        add(
          'This capture contains $rows mapping row(s). Mappings do not prove traffic crossed in both directions.',
          'تحتوي هذه اللقطة على $rows من صفوف الترجمة. الترجمات لا تثبت مرور الحزم في الاتجاهين.',
        );
      }
      if (count != null) {
        add(
          'The router reports $count active translations in this capture.',
          'يعرض الموجّه $count من الترجمات النشطة في هذه اللقطة.',
        );
      }
      next.addAll(['show ip nat translations', 'show ip nat statistics']);
    }

    final misses = RegExp(
      r'^[ \t]*(?:Hits:[ \t]*\d+[ \t]+)?Misses:[ \t]*(\d+)\b',
      caseSensitive: false,
      multiLine: true,
    ).firstMatch(text);
    final totalMisses = int.tryParse(misses?.group(1) ?? '');
    if (totalMisses != null && totalMisses > 0) {
      add(
        'The misses counter reads $totalMisses. One cumulative reading does not prove that the current flow failed or that the pool is exhausted.',
        'عداد misses يساوي $totalMisses. قراءة تراكمية واحدة لا تثبت أن الاتصال الحالي فشل أو أن عناوين المجمّع نفدت.',
      );
    }
    return UnifiedCliReport(
      command: command,
      vendor: 'Cisco IOS',
      findings: findings,
      arabicFindings: ar,
      nextCommands: next.toList(),
      factTags: facts,
    );
  }

  static UnifiedCliReport? _analyzeExtendedCisco(String text) {
    final lower = text.toLowerCase();

    final nat = _natSummary(text);
    if (nat != null) return nat;

    final bgp = _bgpSummary(text);
    if (bgp != null) return bgp;

    final etherChannel = _etherChannelSummary(text);
    if (etherChannel != null) return etherChannel;

    // show port-security
    if (lower.contains('secure port') ||
        lower.contains('secureport') ||
        (lower.contains('maxsecureaddr') &&
            (lower.contains('securityaction') ||
                lower.contains('security action'))) ||
        lower.contains('port security              :') ||
        lower.contains('psecure_violation')) {
      final findings = <String>[];
      final facts = <String>{};
      final tableViolation = RegExp(
        r'^\s*\S+\s+\d+\s+\d+\s+([1-9]\d*)\s+(shutdown|restrict|protect)',
        multiLine: true,
        caseSensitive: false,
      ).hasMatch(text);
      if (lower.contains('secure-shutdown') ||
          lower.contains('psecure_violation') ||
          tableViolation ||
          RegExp(
            r'security\s+violation\s+count\s*:\s*[1-9]',
            caseSensitive: false,
          ).hasMatch(text)) {
        facts.add('port_security_violation');
        findings.add(
          'Switchport port-security violation recorded — check MAC limit, '
          'authorized MACs, and reset `err-disabled` ports with `shutdown` / `no shutdown`.',
        );
      } else {
        findings.add(
          'Port-security table detected with zero active violations.',
        );
      }
      return UnifiedCliReport(
        command: 'show port-security',
        vendor: 'Cisco IOS',
        findings: findings,
        nextCommands: const [
          'show port-security address',
          'show interfaces status err-disabled',
        ],
        factTags: facts,
      );
    }

    return _analyzeDhcp(text, lower);
  }

  static UnifiedCliReport? _analyzeDhcp(String text, String lower) {
    final pools = RegExp(
      r'^[ \t]*Pool[ \t]+([^:\r\n]+)[ \t]*:[ \t]*\r?$',
      multiLine: true,
      caseSensitive: false,
    ).allMatches(text).toList(growable: false);
    final hasPool =
        pools.isNotEmpty &&
        RegExp(
          r'^[ \t]*(?:Total addresses|Leased addresses|Excluded addresses|Utilization mark\b[^:\r\n]*)[ \t]*:',
          multiLine: true,
          caseSensitive: false,
        ).hasMatch(text);
    final hasBindings =
        lower.contains('bindings from all pools') ||
        (lower.contains('ip address') && lower.contains('client-id'));
    if (!hasPool && !hasBindings) return null;

    final findings = <String>[];
    final arabicFindings = <String>[];
    if (hasPool) {
      final prompt = RegExp(
        r'^[ \t]*[a-z0-9][\w.()/-]*[>#][^\r\n]*$',
        caseSensitive: false,
        multiLine: true,
      );
      List<String> values(String block, String label) => RegExp(
        '^[ \\t]*$label[ \\t]*:[ \\t]*([^\\r\\n]*)',
        caseSensitive: false,
        multiLine: true,
      ).allMatches(block).map((m) => m[1]!.trim()).toList();
      int? count(List<String> rows) =>
          rows.length == 1 && RegExp(r'^\d+$').hasMatch(rows.single)
          ? int.tryParse(rows.single)
          : null;

      for (var i = 0; i < pools.length; i++) {
        final pool = pools[i];
        final name = pool[1]!.trim();
        final tail = text.substring(
          pool.end,
          i + 1 < pools.length ? pools[i + 1].start : text.length,
        );
        final block = tail.substring(0, prompt.firstMatch(tail)?.start);
        final total = count(values(block, 'Total addresses'));
        final leased = count(values(block, 'Leased addresses'));
        final exclusionRows = values(block, 'Excluded addresses');
        final excluded = count(exclusionRows);
        if (total == null ||
            leased == null ||
            total <= 0 ||
            leased > total ||
            (exclusionRows.isNotEmpty && excluded == null) ||
            (excluded != null && excluded > total - leased)) {
          findings.add(
            'DHCP pool $name: counters are incomplete or inconsistent; '
            'no capacity conclusion.',
          );
          arabicFindings.add(
            'نطاق DHCP ‏$name: العدادات ناقصة أو متعارضة، ولا يمكن تحديد السعة المتاحة.',
          );
        } else if (leased == total ||
            (excluded != null && excluded == total - leased)) {
          final extra = excluded == null ? '' : ', $excluded excluded';
          findings.add(
            'DHCP pool $name is exhausted by the listed counters: '
            '$leased leased$extra out of $total total. '
            'Confirm this is the client subnet.',
          );
          final excludedText = excluded == null ? '' : ' و$excluded مستثناة';
          arabicFindings.add(
            'نفدت عناوين نطاق DHCP ‏$name بحسب العدادات: '
            '$leased مؤجرة$excludedText من أصل $total. '
            'تأكد أن النطاق يخص شبكة العميل.',
          );
        } else if (excluded == null) {
          findings.add(
            'DHCP pool $name shows $leased of $total leased; this capture '
            'does not list exclusions, so usable headroom is not established.',
          );
          arabicFindings.add(
            'نطاق DHCP ‏$name: ‏$leased عنواناً مؤجراً من أصل $total. '
            'لا يعرض هذا المقتطف الاستثناءات، فلا يمكن تأكيد السعة المتاحة.',
          );
        } else {
          final remaining = total - leased - excluded;
          findings.add(
            'DHCP pool $name: $remaining addresses are neither leased nor '
            'excluded in these counters. Check conflicts and policy before '
            'assuming they are all allocatable.',
          );
          arabicFindings.add(
            'نطاق DHCP ‏$name: ‏$remaining عنواناً غير مؤجر وغير مستثنى بحسب العدادات. '
            'افحص تعارضات العناوين وسياسة التخصيص قبل اعتبارها جميعاً متاحة.',
          );
        }
      }
    } else {
      findings.add(
        'DHCP bindings show recorded leases, not pool capacity. '
        'Read the counters for the client subnet to check capacity.',
      );
      arabicFindings.add(
        'يعرض جدول DHCP الإيجارات المسجلة، لا سعة النطاق. '
        'اقرأ عدادات نطاق شبكة العميل للتحقق من السعة.',
      );
    }
    return UnifiedCliReport(
      command: hasPool ? 'show ip dhcp pool' : 'show ip dhcp binding',
      vendor: 'Cisco IOS',
      findings: findings,
      arabicFindings: arabicFindings,
      nextCommands: [
        if (!hasPool) 'show ip dhcp pool',
        'show ip dhcp conflict',
        if (hasPool) 'show ip dhcp binding',
      ],
    );
  }

  static String _inferCliCommand(String text) {
    final low = text.toLowerCase();
    if (low.contains('windows ip configuration') ||
        low.contains('ipv4 address')) {
      return 'ipconfig';
    }
    if (low.contains('tracing route')) return 'tracert';
    if (low.contains('pinging ') || low.contains('packets: sent')) {
      return 'ping';
    }
    if (low.contains('vlans allowed on trunk')) return 'show interfaces trunk';
    if (low.contains('neighbor id')) return 'show ip ospf neighbor';
    if (low.contains('gateway of last resort')) return 'show ip route';
    if (low.contains('ip-address')) return 'show ip interface brief';
    return 'CLI output';
  }

  static List<String> _suggestedNextForCommand(String cmd) => switch (cmd) {
    'ipconfig' => const ['ping <default-gateway>', 'show ip dhcp binding'],
    'ping' => const ['tracert <destination>', 'show ip route'],
    'tracert' => const ['show ip route', 'show ip interface brief'],
    'show interfaces trunk' => const ['show vlan brief', 'show spanning-tree'],
    _ => const ['show ip interface brief', 'show ip route'],
  };

  static Set<String> _extractFactTags(
    String command,
    List<String> findings,
    String rawText,
  ) {
    final joined = '${findings.join(' ')}\n$rawText'.toLowerCase();
    final tags = <String>{};
    if (joined.contains('169.254.')) tags.add('apipa_169');
    if (joined.contains('administratively down') ||
        joined.contains('shut in the config')) {
      tags.add('iface_admin_down');
    }
    if (joined.contains('err-disable')) tags.add('err_disabled');
    if (joined.contains('missing') && joined.contains('trunk') ||
        joined.contains('not allowed') && joined.contains('vlan')) {
      tags.add('trunk_missing_vlan');
    }
    if (joined.contains('trunk') && joined.contains('mismatch')) {
      tags.add('trunk_mismatch');
    }
    if (joined.contains('no default route') ||
        joined.contains('gateway of last resort is not set')) {
      tags.add('no_default_route');
    }
    if (joined.contains('timed out') || joined.contains('100% loss')) {
      tags.add('ping_timeout');
    }
    if (joined.contains('deny') &&
        (joined.contains('match') || joined.contains('dropping traffic'))) {
      tags.add('acl_deny_hits');
    }
    if (joined.contains('port-security') && joined.contains('violation')) {
      tags.add('port_security_violation');
    }
    if (joined.contains('active') && command.contains('bgp')) {
      tags.add('bgp_stuck_active');
    }
    return tags;
  }
}
