import 'bidi_text.dart';
import 'config_paste_reader.dart';
import 'labs/lab_evidence.dart';

typedef _Gateway = ({
  LabDevice device,
  LabInterface port,
  int vlan,
  LabIpv4 ip,
});
typedef _Hop = ({String a, String b, String? denied, bool readable});

/// A local, read-only investigation of IPv4 DHCP on a numbered VLAN.
class DhcpTroubleshooter {
  final int? vlan;
  final bool arabic;
  final String configPaste;

  const DhcpTroubleshooter(
    this.vlan, {
    this.arabic = false,
    this.configPaste = '',
  });

  static DhcpTroubleshooter? read(String text) {
    final lines = text.trim().split('\n');
    final q = lines.first.toLowerCase().replaceAll('’', "'");
    final explicit = RegExp(
      r'^(?:/?troubleshoot\s+dhcp\b|diagnose\s+dhcp\b|'
      r'(?:شخّص|شخص|حلّل|حلل)\s+(?:مشكلة\s+)?dhcp\b)',
    ).hasMatch(q);
    final symptom = RegExp(
      r"\b(?:pcs?|clients?|hosts?|devices?|guests?|laptops?)\b.*"
      r"\b(?:aren't|are not|isn't|is not|can't|cannot|won't|don't|doesn't|not)\s+"
      r"(?:getting|get|receive|receiving|obtain|obtaining)\s+"
      r"(?:an?\s+)?(?:dhcp\b|ips?\b|addresses?\b|leases?\b)|"
      r'(?:أجهزة|اجهزة|حاسوب|كمبيوتر|ضيوف|العملاء).*'
      r'(?:ما عم تاخد|ما عم تأخذ|ما عم ياخد|لا تحصل|ما بتاخد).*(?:dhcp|ip|عنوان)',
    ).hasMatch(q);
    if (!explicit && !symptom) return null;
    final digits = String.fromCharCodes(
      q.runes.map(
        (rune) => switch (rune) {
          >= 0x0660 && <= 0x0669 => rune - 0x0660 + 48,
          >= 0x06f0 && <= 0x06f9 => rune - 0x06f0 + 48,
          _ => rune,
        },
      ),
    );
    final paste = lines.skip(1).join('\n').trim();
    return DhcpTroubleshooter(
      int.tryParse(
        RegExp(r'\bvlan[\s:#-]*(\d+)\b').firstMatch(digits)?.group(1) ?? '',
      ),
      arabic: BidiText.isRtl(q),
      configPaste: paste,
    );
  }

  String _t(String en, String ar) => arabic ? ar : en;
  String get missingEvidence => _t(
    'Attach the affected Packet Tracer save with the router button or use `/scan <path>`. '
        'Then tell me the VLAN, for example **Troubleshoot DHCP on VLAN 20**. '
        'You can also include the switch’s IOS configuration below that request.',
    'أرفق ملف Packet Tracer للشبكة المتأثرة بزر الراوتر أو بأمر `/scan <path>`. '
        'ثم اذكر رقم الشبكة، مثل **شخّص DHCP على VLAN 20**. '
        'يمكنك أيضاً لصق إعداد السويتش تحت هذا الطلب.',
  );

  String get _unverified => _t(
    'Live DHCP lease: not checked.',
    'لم يُتحقق من الحصول على عنوان DHCP فعلياً.',
  );

  String review(
    LabEvidence evidence, {
    required String fileName,
    required String readAt,
  }) {
    final source = [
      _code(fileName),
      if (readAt.isNotEmpty) readAt,
      if (evidence.artifactHash.length >= 12)
        'SHA-256 ${evidence.artifactHash.substring(0, 12)}',
    ].join(' · ');
    String report(String title, String detail, String next) =>
        '**$title**\n\n$detail\n\n${_t('Next check', 'الفحص التالي')} · $next'
        '\n\n${_t('Saved file', 'الملف المحفوظ')} · $source\n$_unverified';

    final gateways = _gateways(evidence);
    final ids = gateways.map((item) => item.vlan).toSet();
    final id = vlan ?? (ids.length == 1 ? ids.single : null);
    if (id == null || id < 1 || id > 4094) {
      final hasRouter = evidence.devices.any((d) => d.isRouter);
      final hasDhcpServer = evidence.devices.any(
        (d) => d.dhcpPools.isNotEmpty || d.serviceStates['dhcp'] == true,
      );
      if (vlan == null &&
          ids.isEmpty &&
          evidence.inventoryComplete &&
          !hasRouter &&
          !hasDhcpServer) {
        final switchCount = evidence.devices.where((d) => d.isSwitch).length;
        final hostCount = evidence.devices.where((d) => d.isHost).length;
        return report(
          _t(
            'No DHCP server or Layer-3 gateway found',
            'لا يوجد خادم DHCP أو بوابة طبقة ثالثة في الملف',
          ),
          _t(
            'This saved file has ${evidence.devices.length} devices '
                '($switchCount ${switchCount == 1 ? 'switch' : 'switches'}, '
                '$hostCount ${hostCount == 1 ? 'host' : 'hosts'}) with no '
                'router or SVI gateway and no DHCP server or pool configured, '
                'so clients cannot receive a DHCP lease from this topology yet.',
            'يحتوي الملف المحفوظ على ${evidence.devices.length} أجهزة '
                '($switchCount سويتش، $hostCount جهاز مضيف) ولا يوجد فيه '
                'راوتر أو واجهة SVI كبوابة، ولا خادم أو تجمع DHCP مهيّأ، '
                'لذا لا يمكن للعملاء الحصول على عنوان DHCP من هذه الطوبولوجيا حالياً.',
          ),
          _t(
            'Add a router or DHCP server with a pool for the client subnet, or '
                'attach the Packet Tracer save that includes your DHCP server and '
                'tell me the affected VLAN (for example, '
                '`Troubleshoot DHCP on VLAN 20`).',
            'أضف راوتراً أو خادم DHCP مع تجمع عناوين لشبكة العملاء، أو أرفق ملف '
                'Packet Tracer الذي يحتوي خادم DHCP ثم اذكر رقم VLAN المتأثرة '
                '(مثلاً `شخّص DHCP على VLAN 20`).',
          ),
        );
      }
      return report(
        _t('Which VLAN is affected?', 'ما رقم VLAN المتأثرة؟'),
        _t(
          'The file doesn’t identify a single affected VLAN.',
          'الملف لا يحدد شبكة VLAN متأثرة واحدة.',
        ),
        _t(
          'Tell me the VLAN ID, for example `Troubleshoot DHCP on VLAN 20`.',
          'اذكر رقم VLAN، مثل `شخّص DHCP على VLAN 20`.',
        ),
      );
    }
    final scoped = gateways.where((gateway) => gateway.vlan == id).toList();
    if (scoped.length != 1) {
      return report(
        _t('Gateway evidence needed', 'نحتاج معلومات البوابة'),
        _t(
          'The save identifies ${scoped.length} IPv4 gateway interfaces for VLAN $id.',
          'عدد واجهات بوابة IPv4 لـ VLAN $id في الملف هو ${scoped.length}.',
        ),
        _t(
          'Share the intended gateway interface configuration and its IPv4 subnet.',
          'أرسل إعداد واجهة البوابة المقصودة وشبكة IPv4 الخاصة بها.',
        ),
      );
    }
    final gateway = scoped.single;
    final port = '${_code(gateway.device.name)} ${_code(gateway.port.name)}';
    final subnet = '${LabIpv4.text(gateway.ip.network)}/${gateway.ip.prefix}';
    final hops = _hops(evidence, gateway);
    final clients = _clients(evidence, id);
    if (evidence.inventoryComplete) {
      final physical = _reachable(gateway.device.name, hops);
      for (final client in clients) {
        if (!physical.contains(client.switchName)) continue;
        // Unknown trunks are kept in the possible graph. A known deny only
        // explains this path when no alternate path could carry the VLAN.
        final possible = _reachable(
          client.switchName,
          hops.where((hop) => hop.denied == null),
        );
        if (possible.contains(gateway.device.name)) continue;
        final denied = hops
            .where(
              (hop) =>
                  hop.denied != null &&
                  physical.contains(hop.a) &&
                  physical.contains(hop.b) &&
                  possible.contains(hop.a) != possible.contains(hop.b),
            )
            .firstOrNull;
        if (denied == null) continue;
        return report(
          _t(
            'The saved trunk path blocks VLAN $id',
            'مسار الترنك المحفوظ يمنع VLAN $id',
          ),
          _t(
            '${_code(client.name)} is attached to VLAN $id. The path to $port '
                'is blocked by a saved allow-list on ${denied.denied}.',
            'الجهاز ${_code(client.name)} متصل بـ VLAN $id. قائمة السماح '
                'على ${denied.denied} تمنع وصوله إلى $port.',
          ),
          _t(
            'Compare both ends with `show interfaces trunk`. After correcting '
                'the intended VLAN list, renew the client’s address.',
            'قارن الطرفين بأمر `show interfaces trunk`، ثم جدّد عنوان العميل بعد التصحيح.',
          ),
        );
      }
    }
    final helperIps = _helpers(gateway.port);
    final hasRelayCommand = gateway.port.lines.any(
      (line) =>
          RegExp(r'^ip helper-address\b', caseSensitive: false).hasMatch(line),
    );
    final otherPools = evidence.devices
        .where((d) => d != gateway.device && d.dhcpPools.isNotEmpty)
        .toList();
    final targets = otherPools
        .where((d) => _ips(d).any(helperIps.contains))
        .toList();
    if (evidence.inventoryComplete &&
        !hasRelayCommand &&
        gateway.device.dhcpPools.isEmpty &&
        otherPools.length == 1) {
      final server = otherPools.single;
      final addresses = _ips(server);
      final matching = server.dhcpPools.any(
        (pool) =>
            _poolMatches(pool, gateway.ip) &&
            (pool.enabled == 'true' ||
                (pool.enabled == null && server.serviceStates['dhcp'] == true)),
      );
      if (server.kind == 'server' &&
          matching &&
          addresses.length == 1 &&
          (addresses.single & gateway.ip.mask) != gateway.ip.network) {
        final serverIp = _code(LabIpv4.text(addresses.single));
        return report(
          _t(
            'The saved gateway has no DHCP relay',
            'ترحيل DHCP غير موجود على البوابة المحفوظة',
          ),
          _t(
            '$port serves $subnet and has no `ip helper-address`. '
                '${_code(server.name)} sits outside this subnet at $serverIp '
                'and has a matching enabled pool.',
            'الواجهة $port تخدم $subnet دون `ip helper-address`. '
                'الخادم ${_code(server.name)} على $serverIp خارج الشبكة وله نطاق مفعّل مطابق.',
          ),
          _t(
            'Confirm $serverIp is the intended DHCP server and check the running config for $port.',
            'تأكد أن $serverIp هو خادم DHCP المقصود وراجع الإعداد الجاري للواجهة $port.',
          ),
        );
      }
    }

    final provider = !hasRelayCommand && gateway.device.dhcpPools.isNotEmpty
        ? gateway.device
        : helperIps.length == 1 && targets.length == 1
        ? targets.single
        : null;
    if (provider != null) {
      final pools = provider.dhcpPools;
      final matching = pools
          .where((pool) => _poolMatches(pool, gateway.ip))
          .toList();
      final noPool =
          matching.isEmpty && pools.every((pool) => pool.cidr != null);
      final wrongGateway =
          matching.isNotEmpty &&
          matching.every((pool) {
            final ip = LabIpv4.tryParse(pool.gateway);
            return ip != null &&
                (ip.address & gateway.ip.mask) != gateway.ip.network;
          });
      if (noPool || wrongGateway) {
        final values =
            (noPool
                    ? pools.map((pool) => pool.cidr!)
                    : matching.map((pool) => pool.gateway))
                .toSet()
                .map(_code)
                .join(', ');
        return report(
          noPool
              ? _t(
                  'DHCP pool does not match the client subnet',
                  'نطاق DHCP لا يطابق شبكة العميل',
                )
              : _t(
                  'DHCP pool advertises an off-subnet gateway',
                  'نطاق DHCP يعلن عن بوابة خارج شبكة العميل',
                ),
          _t(
            '$port serves $subnet. Saved ${noPool ? 'pool subnets' : 'pool gateways'} '
                'on ${_code(provider.name)}: $values.',
            'الواجهة $port تخدم $subnet. القيم المحفوظة في نطاقات DHCP '
                'على ${_code(provider.name)} هي $values.',
          ),
          _t(
            'Check the intended subnet and default-router settings on ${_code(provider.name)}.',
            'راجع الشبكة والبوابة المقصودتين في إعدادات ${_code(provider.name)}.',
          ),
        );
      }
      if (matching.any((pool) => pool.enabled == 'true') &&
          clients.isNotEmpty &&
          clients.every(
            (client) => _reachable(
              client.switchName,
              hops.where((hop) => hop.readable && hop.denied == null),
            ).contains(gateway.device.name),
          )) {
        return report(
          _t(
            'The saved path and pool match VLAN $id',
            'المسار والنطاق المحفوظان يطابقان VLAN $id',
          ),
          _t(
            '$port serves $subnet and ${_code(provider.name)} has a matching enabled pool.',
            'الواجهة $port تخدم $subnet، وعلى ${_code(provider.name)} نطاق مفعّل مطابق.',
          ),
          _t(
            'Renew one affected client’s lease and share its `ipconfig /all` output.',
            'جدّد عنوان جهاز متأثر وأرسل نتيجة `ipconfig /all`.',
          ),
        );
      }
    }
    return report(
      _t(
        'More DHCP evidence is needed for VLAN $id',
        'نحتاج أدلة DHCP إضافية لـ VLAN $id',
      ),
      _t(
        '$port serves $subnet. The saved evidence doesn’t establish a trunk, relay, or pool fault.',
        'الواجهة $port تخدم $subnet. الملف لا يثبت خللاً في الترنك أو الترحيل أو نطاق DHCP.',
      ),
      clients.isEmpty
          ? _t(
              'Share `show vlan brief` from the affected client’s switch.',
              'أرسل نتيجة `show vlan brief` من سويتش الجهاز المتأثر.',
            )
          : provider == null
          ? _t(
              'Share the intended DHCP server address and its pool for $subnet.',
              'أرسل عنوان خادم DHCP المقصود ونطاقه لشبكة $subnet.',
            )
          : _t(
              'Share `show interfaces trunk` from the affected client’s switch.',
              'أرسل نتيجة `show interfaces trunk` من سويتش الجهاز المتأثر.',
            ),
    );
  }

  String reviewPaste() {
    final id = vlan;
    if (id == null || id < 1 || id > 4094) {
      return _t(
        'Which VLAN should I check in the pasted configuration?',
        'ما رقم VLAN التي تريد فحصها في الإعداد الملصق؟',
      );
    }
    final lease = _readClientLease(configPaste);
    if (lease != null) {
      final ip = _code(lease.ip);
      final server = _code(lease.server);
      return _t(
        '**DHCP lease reported by the client**\n\n'
            'The pasted `ipconfig /all` output reports IPv4 address $ip and '
            'DHCP server $server. Confirm this was collected after renewal from '
            'the affected VLAN $id client.',
        '**أظهر جهاز العميل عنواناً من DHCP**\n\n'
            'تُظهر نتيجة `ipconfig /all` الملصقة عنوان IPv4 ‏$ip وخادم DHCP ‏$server. '
            'تأكد أن النتيجة جُمعت بعد تجديد عنوان الجهاز المتأثر على VLAN $id.',
      );
    }
    final table = _readTrunkTable(configPaste, id);
    if (table.isNotEmpty) {
      final excluded = table.entries
          .where((row) => !row.value)
          .map((row) => _code(row.key))
          .join(', ');
      final permitted = table.entries
          .where((row) => row.value)
          .map((row) => _code(row.key))
          .join(', ');
      final detail = [
        if (excluded.isNotEmpty)
          _t(
            'VLAN $id is excluded on $excluded.',
            'شبكة VLAN $id مستثناة على $excluded.',
          ),
        if (permitted.isNotEmpty)
          _t(
            'VLAN $id is allowed on $permitted.',
            'شبكة VLAN $id مسموحة على $permitted.',
          ),
      ].join(' ');
      return '**${_t('Pasted trunk output', 'نتيجة فحص الترنك الملصقة')}**\n\n$detail\n\n'
          '${_t('Next check · Confirm which port is on the client’s path.', 'الفحص التالي · حدد أي منفذ يقع على مسار جهاز العميل.')}\n$_unverified';
    }
    if (!ConfigPasteReader.matches(configPaste)) {
      return _t(
        'I couldn’t identify a saved IOS configuration or a '
            '`show interfaces trunk` table. Include the command header and its output.',
        'تعذّرت قراءة إعداد IOS أو جدول `show interfaces trunk`. '
            'أرسل ترويسة الأمر ونتيجته.',
      );
    }
    final config = LabConfig.parse(configPaste);
    final blocked = config.interfaces.values
        .where((port) => _allows(port, id) == false)
        .map((port) => _code(port.name))
        .join(', ');
    final device = _code(
      ConfigPasteReader.deviceName(configPaste) ??
          _t('pasted device', 'الجهاز الملصق'),
    );
    final finding = blocked.isEmpty
        ? _t(
            'The pasted configuration for $device doesn’t establish a DHCP fault for VLAN $id.',
            'الإعداد الملصق للجهاز $device لا يثبت خللاً في DHCP لـ VLAN $id.',
          )
        : _t(
            '$device excludes VLAN $id on $blocked. That can block DHCP if the '
                'link is on the affected client’s path to the gateway.',
            'الجهاز $device يستثني VLAN $id على $blocked. قد يعطّل ذلك DHCP '
                'إذا كانت الوصلة على مسار العميل المتأثر إلى البوابة.',
          );
    return '$finding\n\n${_t('Next check · Compare `show interfaces trunk` on both ends of the uplink.', 'الفحص التالي · قارن نتيجة `show interfaces trunk` على طرفي الوصلة.')}\n$_unverified';
  }

  static Iterable<_Gateway> _gateways(LabEvidence evidence) sync* {
    for (final device in evidence.devices.where(
      (d) => d.isRouter || d.isSwitch,
    )) {
      if (device.isSwitch &&
          !RegExp(
            r'^\s*ip routing\s*$',
            multiLine: true,
            caseSensitive: false,
          ).hasMatch(device.config)) {
        continue;
      }
      for (final port in device.parsed.interfaces.values) {
        final ip = LabIpv4.tryParse(port.ipCidr ?? '');
        if (ip == null || port.isShutdown) continue;
        final svi = RegExp(
          r'^vlan(\d+)$',
        ).firstMatch(canonicalInterface(port.name));
        final dot1q = port.lines
            .map(
              (line) => RegExp(
                r'^encapsulation dot1q\s+(\d+)\b',
                caseSensitive: false,
              ).firstMatch(line),
            )
            .whereType<RegExpMatch>()
            .firstOrNull;
        final vlan = int.tryParse(svi?.group(1) ?? dot1q?.group(1) ?? '');
        if (vlan != null && vlan >= 1 && vlan <= 4094) {
          yield (device: device, port: port, vlan: vlan, ip: ip);
        }
      }
    }
  }

  static List<({String name, String switchName})> _clients(
    LabEvidence evidence,
    int vlan,
  ) {
    final clients = <({String name, String switchName})>[];
    for (final link in evidence.links) {
      final a = evidence.device(link.a);
      final b = evidence.device(link.b);
      if (a == null || b == null) continue;
      final host = a.isHost && b.isSwitch
          ? a
          : b.isHost && a.isSwitch
          ? b
          : null;
      if (host == null || host.kind == 'server' || host.dhcpClient == false) {
        continue;
      }
      final sw = host == a ? b : a;
      final port = sw.parsed.interfaceNamed(host == a ? link.bIf : link.aIf);
      if (port != null &&
          port.accessVlan == vlan &&
          !port.isTrunk &&
          !port.isShutdown) {
        clients.add((name: host.name, switchName: sw.name));
      }
    }
    return clients;
  }

  static List<_Hop> _hops(LabEvidence evidence, _Gateway gateway) {
    final hops = <_Hop>[];
    final parent = canonicalInterface(gateway.port.name).split('.').first;
    for (final link in evidence.links) {
      final a = evidence.device(link.a);
      final b = evidence.device(link.b);
      if (a == null || b == null) continue;
      final leftRouter =
          a == gateway.device &&
          a.isRouter &&
          canonicalInterface(link.aIf) == parent;
      final rightRouter =
          b == gateway.device &&
          b.isRouter &&
          canonicalInterface(link.bIf) == parent;
      if (!(a.isSwitch || leftRouter) || !(b.isSwitch || rightRouter)) continue;
      final left = leftRouter
          ? true
          : _allows(a.parsed.interfaceNamed(link.aIf), gateway.vlan);
      final right = rightRouter
          ? true
          : _allows(b.parsed.interfaceNamed(link.bIf), gateway.vlan);
      final denied = [
        if (left == false) '${_code(a.name)} ${_code(link.aIf)}',
        if (right == false) '${_code(b.name)} ${_code(link.bIf)}',
      ].join(' / ');
      hops.add((
        a: a.name,
        b: b.name,
        denied: denied.isEmpty ? null : denied,
        readable: left == true && right == true,
      ));
    }
    return hops;
  }

  static bool? _allows(LabInterface? port, int vlan) {
    if (port == null || !port.isTrunk || port.isShutdown) return null;
    final lines = port.lines
        .where(
          (line) => RegExp(
            r'^switchport trunk allowed vlan\b',
            caseSensitive: false,
          ).hasMatch(line),
        )
        .toList();
    if (lines.isEmpty) return true;
    // Incremental allow-list commands do not establish a final set.
    if (lines.length != 1 ||
        !RegExp(
          r'^switchport trunk allowed vlan\s+(?:all|none|\d+(?:-\d+)?(?:,\s*\d+(?:-\d+)?)*)$',
          caseSensitive: false,
        ).hasMatch(lines.single)) {
      return null;
    }
    return port.trunkAllowed?.contains(vlan) ?? true;
  }

  static Map<String, bool> _readTrunkTable(String text, int vlan) {
    final lines = text.split('\n');
    final start = lines.indexWhere(
      (line) => RegExp(
        r'^Port\s+Vlans allowed on trunk$',
        caseSensitive: false,
      ).hasMatch(line.trim()),
    );
    if (start < 0) return const {};
    final result = <String, bool>{};
    for (final line in lines.skip(start + 1)) {
      final match = RegExp(
        r'^(\S+)\s+(all|none|[\d,-]+)$',
        caseSensitive: false,
      ).firstMatch(line.trim());
      if (match == null) break;
      final port = LabInterface(match.group(1)!, [
        'switchport mode trunk',
        'switchport trunk allowed vlan ${match.group(2)}',
      ]);
      if (_allows(port, vlan) case final allows?) result[port.name] = allows;
    }
    return result;
  }

  static ({String ip, String server})? _readClientLease(String text) {
    if (!RegExp(
      r'^\s*(?:[^\r\n>]*>\s*)?ipconfig\s+/all\s*$',
      multiLine: true,
      caseSensitive: false,
    ).hasMatch(text)) {
      return null;
    }
    // Keep interface sections separate so a static IP from one adapter
    // cannot pick up the DHCP server of a different adapter.
    final sections = text.split(
      RegExp(
        r'^\S[^\r\n]*adapter[^\r\n]*:\s*$',
        multiLine: true,
        caseSensitive: false,
      ),
    );
    for (final section in sections) {
      if (!RegExp(
        r'^\s*DHCP Enabled[ .]*:\s*Yes\s*$',
        multiLine: true,
        caseSensitive: false,
      ).hasMatch(section)) {
        continue;
      }
      final client = RegExp(
        r'^\s*(?:IPv4 Address|IP Address)[ .]*:\s*(\d+(?:\.\d+){3})',
        multiLine: true,
        caseSensitive: false,
      ).firstMatch(section)?.group(1);
      final server = RegExp(
        r'^\s*DHCP Servers?[ .]*:\s*(\d+(?:\.\d+){3})',
        multiLine: true,
        caseSensitive: false,
      ).firstMatch(section)?.group(1);
      if (client != null &&
          server != null &&
          client != '0.0.0.0' &&
          server != '0.0.0.0' &&
          !client.startsWith('169.254.') &&
          LabIpv4.tryParse(client) != null &&
          LabIpv4.tryParse(server) != null) {
        return (ip: client, server: server);
      }
    }
    return null;
  }

  static Set<String> _reachable(String start, Iterable<_Hop> hops) {
    final graph = <String, List<String>>{};
    for (final hop in hops) {
      (graph[hop.a] ??= []).add(hop.b);
      (graph[hop.b] ??= []).add(hop.a);
    }
    final seen = <String>{start};
    final pending = <String>[start];
    while (pending.isNotEmpty) {
      for (final next in graph[pending.removeLast()] ?? const <String>[]) {
        if (seen.add(next)) pending.add(next);
      }
    }
    return seen;
  }

  static Set<int> _helpers(LabInterface port) => {
    for (final line in port.lines)
      if (RegExp(
            r'^ip helper-address\s+(\S+)$',
            caseSensitive: false,
          ).firstMatch(line)?.group(1)
          case final value?)
        if (LabIpv4.tryParse(value) case final ip?) ip.address,
  };

  static Set<int> _ips(LabDevice device) => {
    for (final port in device.parsed.interfaces.values)
      if (LabIpv4.tryParse(port.ipCidr ?? '') case final ip?) ip.address,
    for (final port in device.ports)
      if (LabIpv4.tryParse('${port['ip'] ?? ''}') case final ip?)
        if (ip.address != 0) ip.address,
  };

  static bool _poolMatches(LabDhcpPool pool, LabIpv4 gateway) {
    final cidr = LabIpv4.tryParse(pool.cidr ?? '');
    return cidr != null && LabIpv4.sameSubnet(cidr, gateway);
  }

  static String _code(String value) =>
      '`${value.replaceAll(RegExp(r'[\x00-\x1f\x60]'), '').trim()}`';
}
