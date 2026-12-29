import 'composable_network_knowledge.dart';
import 'dhcp_capacity_evidence.dart';
import 'dhcp_relay_evidence.dart';
import 'ios_route_pair_evidence.dart';
import 'linked_trunk_evidence.dart';
import 'network_tools.dart';
import 'packet_tracer/catalog.dart' show ptPortName;

/// Composes already parsed observations. Never reads live devices, runs a
/// command, modifies a project, or trusts an assistant's previous narrative.
abstract final class ScopedEvidenceReasoning {
  static final _head = RegExp(
    r'^Evidence review:\s*(.*)$',
    caseSensitive: false,
  );
  static final _block = RegExp(
    r'^Evidence ([\w.-]{1,32}): ([\w-]{1,24})\s+(.*)$',
    caseSensitive: false,
  );
  static final _token = RegExp(r'^([\w-]+)=([\w.,:/()+-]+)$');
  static final _name = RegExp(r'^[\w.-]{1,48}$');
  static final _xid = RegExp(r'^0x([0-9a-f]{1,8})$', caseSensitive: false);
  static final _mac = RegExp(
    r'^(?:[0-9a-f]{2}:){5}[0-9a-f]{2}$',
    caseSensitive: false,
  );
  static final _time = RegExp(r'^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$');
  static final _link = RegExp(r'^([\w.-]+):([\w/.-]+),([\w.-]+):([\w/.-]+)$');
  static const _kinds = {'relay', 'pool', 'trunk', 'return'};
  static const _platforms = {'ios', 'ios-xe', 'other'};

  static Map<String, String>? _attrs(String input, Set<String> keys) {
    final out = <String, String>{};
    for (final token in input.trim().split(RegExp(r'\s+'))) {
      final field = _token.firstMatch(token);
      if (field == null ||
          !keys.contains(field[1]) ||
          out.containsKey(field[1])) {
        return null;
      }
      out[field[1]!] = field[2]!;
    }
    return out.keys.toSet().containsAll(keys) ? out : null;
  }

  static DateTime? _instant(String raw) {
    if (!_time.hasMatch(raw)) return null;
    final time = DateTime.tryParse(raw);
    return time?.toIso8601String().replaceFirst('.000Z', 'Z') == raw
        ? time
        : null;
  }

  static bool _usableIp(String value) {
    final ip = NetworkTools.ipToInt(value);
    if (ip == null || NetworkTools.intToIp(ip) != value) return false;
    final first = ip >> 24;
    return first > 0 && first != 127 && first < 224;
  }

  static String _linkEnd(String host, String port) =>
      '${host.toLowerCase()}:${ptPortName(port).replaceFirst(RegExp(r'^portchannel(?=\d)'), 'po')}';

  static String _endKey(String end) {
    final split = end.split(':');
    return _linkEnd(split.first, split.last);
  }

  static String? reply(String raw, {required bool arabic}) {
    String t(String en, String ar) => arabic ? ar : en;
    if (!raw.trimLeft().toLowerCase().startsWith('evidence review:')) {
      return null;
    }
    final guide = t(
      'Use Evidence review: xid=0x41 chaddr=02:00:00:00:00:41 relay=R1 giaddr=192.0.2.1 server=DHCP1 server-ip=198.51.100.5 return=R2 vlan=41 vrf=USERS link=SW1:Gi0/1,SW2:Gi0/2 at=2026-12-29T12:00:00Z. Add unique named blocks: Evidence <id>: <relay|pool|trunk|return> device=<owner> vlan=41 vrf=USERS at=<UTC> platform=<ios|ios-xe|other> version=<version or unknown>. Paste the existing reader format below each header. For trunk, device is the first named switch; for return it is the actual return gateway. Capture within two minutes before or at the review time.',
      'ابدأ بـ Evidence review: xid=0x41 chaddr=02:00:00:00:00:41 relay=R1 giaddr=192.0.2.1 server=DHCP1 server-ip=198.51.100.5 return=R2 vlan=41 vrf=USERS link=SW1:Gi0/1,SW2:Gi0/2 at=2026-12-29T12:00:00Z. لكل مقطع استخدم Evidence <id>: <relay|pool|trunk|return> device=<الجهاز> vlan=41 vrf=USERS at=<UTC> platform=<ios|ios-xe|other> version=<الإصدار أو unknown>، ثم ألصق مخرجاته. جهاز trunk هو المبدّل الأول؛ جهاز return هو بوابة العودة الفعلية. استخدم لقطات ملتقطة في الدقيقتين السابقتين للوقت المحدد.',
    );
    if (raw.length > 32000) return guide;
    final lines = raw.trim().split('\n');
    final header = _head.firstMatch(lines.first.trim());
    final scope = _attrs(header?[1] ?? '', {
      'xid',
      'chaddr',
      'relay',
      'giaddr',
      'server',
      'server-ip',
      'return',
      'vlan',
      'vrf',
      'link',
      'at',
    });
    if (scope == null) return guide;
    final at = _instant(scope['at']!), xidText = _xid.firstMatch(scope['xid']!);
    final vlan = int.tryParse(scope['vlan']!);
    final link = _link.firstMatch(scope['link']!);
    final mac = scope['chaddr']!.toLowerCase();
    final giaddr = scope['giaddr']!, serverIp = scope['server-ip']!;
    final vrf = scope['vrf']!;
    if (at == null ||
        xidText == null ||
        vlan == null ||
        vlan < 1 ||
        vlan > 4094 ||
        link == null ||
        !_mac.hasMatch(mac) ||
        mac == '00:00:00:00:00:00' ||
        int.parse(mac.substring(0, 2), radix: 16).isOdd ||
        !_usableIp(giaddr) ||
        !_usableIp(serverIp) ||
        giaddr == serverIp ||
        [
          'relay',
          'server',
          'return',
          'vrf',
        ].any((key) => !_name.hasMatch(scope[key]!)) ||
        scope['relay']!.toLowerCase() == scope['return']!.toLowerCase() ||
        link[1]!.toLowerCase() == link[3]!.toLowerCase()) {
      return guide;
    }
    final xid = int.parse(xidText[1]!, radix: 16);
    final linkEnds = {
      _linkEnd(link[1]!, link[2]!),
      _linkEnd(link[3]!, link[4]!),
    };
    final blocks = <_Observation>[];
    final seen = <String>{};
    for (final line in lines.skip(1)) {
      final match = _block.firstMatch(line.trim());
      if (match != null) {
        final id = match[1]!;
        if (blocks.length >= 12 || !seen.add(id.toLowerCase())) return guide;
        blocks.add(
          _Observation(
            id,
            match[2]!.toLowerCase(),
            _attrs(match[3]!, {
              'device',
              'vlan',
              'vrf',
              'at',
              'platform',
              'version',
            }),
          ),
        );
      } else if (line.trim().toLowerCase().startsWith('evidence ') ||
          (blocks.isEmpty && line.trim().isNotEmpty)) {
        return guide;
      } else if (blocks.isNotEmpty) {
        blocks.last.lines.add(line);
      }
    }

    final eligible = <_Observation>[];
    final facts = <String>[];
    final unconsumed = <String>[];
    final findings = <NetworkFinding, _Observation>{};
    final observedKinds = <String>{};
    String tag(_Observation b) =>
        '[${b.id}; ${b.attrs!['device']}; VLAN $vlan; VRF $vrf; ${b.attrs!['at']}; '
        '${b.attrs!['platform']} ${b.attrs!['version']}]';
    void fact(_Observation b, NetworkFinding finding, String en, String ar) {
      findings[finding] = b;
      facts.add('${tag(b)} ${t(en, ar)}');
    }

    void gap(_Observation b, String en, String ar) =>
        unconsumed.add('[${b.id}] ${t(en, ar)}');
    for (final b in blocks) {
      final m = b.attrs;
      if (!_kinds.contains(b.kind) || m == null) {
        gap(
          b,
          'Unsupported evidence kind or incomplete scope.',
          'نوع الدليل غير مدعوم أو نطاقه ناقص.',
        );
        continue;
      }
      final expected = switch (b.kind) {
        'relay' => scope['relay']!,
        'pool' => scope['server']!,
        'return' => scope['return']!,
        _ => link[1]!,
      };
      final captured = _instant(m['at']!);
      if (m['device']!.toLowerCase() != expected.toLowerCase() ||
          m['vrf'] != vrf ||
          int.tryParse(m['vlan']!) != vlan ||
          captured == null ||
          captured.isAfter(at) ||
          at.difference(captured) > const Duration(minutes: 2)) {
        gap(
          b,
          'Different device, VLAN, VRF or capture window; not joined.',
          'الجهاز أو VLAN أو VRF أو فترة الالتقاط مختلفة؛ لم تُربط بهذه المعاملة.',
        );
        continue;
      }
      final platform = m['platform']!.toLowerCase();
      if (!_platforms.contains(platform) ||
          (const {'trunk', 'return'}.contains(b.kind) && platform == 'other')) {
        gap(
          b,
          'This platform/output combination is not verified by the scoped reader.',
          'لا يتحقق القارئ المحدد من هذه المنصة أو صيغة المخرجات.',
        );
        continue;
      }
      eligible.add(b);
    }
    final groups = <String, int>{};
    for (final b in eligible) {
      groups.update(b.kind, (n) => n + 1, ifAbsent: () => 1);
    }
    for (final b in eligible) {
      if (groups[b.kind] != 1) {
        gap(
          b,
          'More than one eligible block of this kind; choose one capture explicitly.',
          'أكثر من مقطع صالح لهذا النوع؛ اختر التقاطاً واحداً بوضوح.',
        );
        continue;
      }
      final text = b.lines.join('\n');
      var consumed = false;
      switch (b.kind) {
        case 'relay':
          DhcpRelayEvidence.reply(
            text,
            arabic: arabic,
            onObserved: (obs) {
              if (obs.xid != xid ||
                  obs.mac != mac ||
                  obs.clientDiscovers.length != 1 ||
                  !obs.clientDiscovers.contains('0.0.0.0') ||
                  obs.serverDiscovers.length != 1 ||
                  !obs.serverDiscovers.contains(giaddr)) {
                return;
              }
              consumed = true;
              fact(
                b,
                NetworkFinding.matchingDiscover,
                'The same client and xid appear on both sides; server-side giaddr is $giaddr.',
                'يظهر العميل وxid نفسيهما على الجانبين؛ giaddr بجانب الخادم هو $giaddr.',
              );
              final offer = obs.serverOffers
                  .where((o) => o.$1 == serverIp && o.$3 == giaddr)
                  .toList();
              if (offer.length == 1) {
                fact(
                  b,
                  NetworkFinding.serverOffer,
                  'Server $serverIp offered ${offer.single.$2} for this exchange.',
                  'قدّم الخادم $serverIp عرضاً بالعنوان ${offer.single.$2} لهذه المعاملة.',
                );
                if (obs.matchedOffers.contains(offer.single)) {
                  fact(
                    b,
                    NetworkFinding.clientOffer,
                    'That OFFER matches at both capture points.',
                    'يتطابق OFFER عند نقطتي الالتقاط.',
                  );
                }
              }
              if (obs.serverOffers.length > offer.length || offer.length > 1) {
                gap(
                  b,
                  'Other-server, other-relay or ambiguous OFFER rows were not joined.',
                  'لم تُربط العروض من خادم أو مرحّل مختلف ولا العروض الملتبسة.',
                );
              }
            },
          );
        case 'pool':
          DhcpCapacityEvidence.reply(
            text,
            arabic: arabic,
            onObserved: (obs) {
              if (!obs.selected || obs.giaddr != giaddr || obs.free == null) {
                return;
              }
              consumed = true;
              fact(
                b,
                obs.free! < obs.demand
                    ? NetworkFinding.sameTimeCapacityShort
                    : NetworkFinding.sameTimeCapacityCovers,
                '${obs.scope}: ${obs.free} free / ${obs.eligible} eligible; demand ${obs.demand}. Reported giaddr-only selection, complete same-time inventory.',
                '${obs.scope}: متاح ${obs.free} من ${obs.eligible} عنواناً مؤهلاً؛ الطلب ${obs.demand}. وفق اختيار giaddr فقط وجرد متزامن مكتمل.',
              );
            },
          );
        case 'trunk':
          LinkedTrunkEvidence.reply(
            text,
            arabic: arabic,
            onObserved: (obs) {
              if (obs.vlan != vlan ||
                  !linkEnds.containsAll([
                    _endKey(obs.left),
                    _endKey(obs.right),
                  ])) {
                return;
              }
              consumed = true;
              final finding = !obs.bothForward
                  ? NetworkFinding.vlanNotForwarding
                  : !obs.nativeKnown || obs.nativeMismatch
                  ? NetworkFinding.nativeTaggingUnknown
                  : NetworkFinding.bothTrunkPortsForwarding;
              fact(
                b,
                finding,
                obs.bothForward
                    ? 'Both declared ports list VLAN $vlan as forwarding. ${finding == NetworkFinding.nativeTaggingUnknown ? "Native tagging remains unverified." : "This is not end-to-end proof."}'
                    : 'At least one declared port does not list VLAN $vlan as forwarding.',
                obs.bothForward
                    ? 'يظهر VLAN $vlan في حالة تمرير على الطرفين. ${finding == NetworkFinding.nativeTaggingUnknown ? "وسم VLAN الأصلي غير مؤكد." : "لا يثبت ذلك وصول الحزمة."}'
                    : 'لا يظهر VLAN $vlan في حالة تمرير على منفذ واحد على الأقل.',
              );
            },
          );
        case 'return':
          IosRoutePairEvidence.reply(
            text,
            arabic: arabic,
            onObservedVrf: (obs) {
              if (obs.vrf != vrf ||
                  obs.left.toLowerCase() != scope['relay']!.toLowerCase() ||
                  obs.right.toLowerCase() != scope['return']!.toLowerCase() ||
                  obs.from != giaddr ||
                  obs.to != serverIp) {
                return;
              }
              consumed = true;
              final (finding, en, ar) = switch (obs.reverse) {
                'missing' => (
                  NetworkFinding.reverseRouteMissing,
                  'has no route',
                  'لا يجد مساراً',
                ),
                'discard' => (
                  NetworkFinding.reverseRouteDiscard,
                  'selects Null0',
                  'يختار Null0',
                ),
                _ => (
                  NetworkFinding.reverseRouteSelected,
                  'has a selected route (not a forwarding proof)',
                  'يحتوي مساراً منتخباً (ليس إثباتاً للتمرير)',
                ),
              };
              fact(
                b,
                finding,
                'Return lookup to $giaddr on ${obs.right} $en.',
                'فحص العودة إلى $giaddr على ${obs.right} $ar.',
              );
            },
          );
      }
      if (consumed) {
        observedKinds.add(b.kind);
      } else {
        final reason = switch (b.kind) {
          'relay' => t(
            'Need one matching client/xid and both DISCOVER observations for the stated relay.',
            'يلزم عميل وxid متطابقان وملاحظتا DISCOVER للمرحّل المحدد.',
          ),
          'pool' => t(
            'Need matching giaddr-only selection, complete same-time bindings/conflicts and verified peer ownership; expected capacity alone is unconsumed.',
            'يلزم اختيار مطابق بـ giaddr فقط وجرد متزامن للارتباطات والتعارضات وملكية مؤكدة للمجال؛ السعة المتوقعة وحدها لا تكفي.',
          ),
          'trunk' => t(
            'Need both declared trunk ports and one VLAN in complete output.',
            'يلزم إخراج كامل لمنفذي الوصلة المصرح بهما وVLAN واحدة.',
          ),
          _ => t(
            'Need the exact VRF lookups for relay IP and server IP on the named gateways.',
            'يلزم فحص VRF المطابق لعنوان المرحّل والخادم على البوابتين المحددتين.',
          ),
        };
        unconsumed.add('[${b.id}] $reason');
      }
    }

    final inferences = <String>[], needed = <String>{};
    final present = findings.keys.toSet();
    for (final rule in ComposableNetworkKnowledge.facts) {
      final supporting = rule.requires.map((f) => findings[f]).nonNulls.toSet();
      if (supporting.isEmpty) continue;
      final platform = supporting
          .firstWhere(
            (b) => b.kind == 'return' || b.kind == 'trunk',
            orElse: () => supporting.first,
          )
          .attrs!['platform']!
          .toLowerCase();
      if (!rule.applies(present, platform: platform)) continue;
      final labels = supporting.map((b) => b.id).join(', ');
      final conclusion = rule.conclusion,
          caveat = rule.versionBoundary,
          missing = rule.missing;
      inferences.add(
        '[${rule.id}; $labels] ${t(conclusion.en, conclusion.ar)} ${t(caveat.en, caveat.ar)}\nSource: ${rule.source}',
      );
      needed.add(t(missing.en, missing.ar));
    }
    for (final kind in _kinds.difference(observedKinds)) {
      needed.add(switch (kind) {
        'relay' => t(
          'Matching captures on both relay interfaces.',
          'التقاطان مطابقان على واجهتي المرحّل.',
        ),
        'pool' => t(
          'A complete, same-time inventory for the actually selected DHCP pool.',
          'جرد متزامن مكتمل لتجمع DHCP المختار فعلياً.',
        ),
        'trunk' => t(
          'Complete trunk output for the two declared ports and selected VLAN.',
          'مخرجات الوصلة كاملة للمنفذين المحددين وVLAN المختارة.',
        ),
        _ => t(
          'Named reverse lookup toward giaddr in the actual server-gateway VRF.',
          'فحص مسار عودة محدد إلى giaddr في VRF الفعلية لبوابة الخادم.',
        ),
      });
    }
    return [
      t(
        'Facts from matching pasted evidence',
        'حقائق من الأدلة الملصقة المطابقة',
      ),
      if (facts.isEmpty)
        t('None scoped tightly enough.', 'لا يوجد دليل بنطاق كافٍ.')
      else
        ...facts,
      t(
        'Inferences (not an end-to-end verdict)',
        'استنتاجات (ليست حكماً على المسار كاملاً)',
      ),
      if (inferences.isEmpty)
        t(
          'No cross-layer conclusion is supported.',
          'لا يوجد استنتاج مدعوم عبر الطبقات.',
        )
      else
        ...inferences,
      t('Unconsumed evidence', 'أدلة لم تُستخدم'),
      if (unconsumed.isEmpty) t('None.', 'لا يوجد.') else ...unconsumed,
      if (needed.isNotEmpty) ...[
        t('What to verify next', 'ما ينبغي التحقق منه لاحقاً'),
        ...needed,
      ],
      t(
        'No network request or lab change was made.',
        'لم يُرسل أي طلب عبر الشبكة ولم يُعدّل المختبر.',
      ),
    ].join('\n');
  }
}

class _Observation {
  final String id;
  final String kind;
  final Map<String, String>? attrs;
  final List<String> lines = [];
  _Observation(this.id, this.kind, this.attrs);
}
