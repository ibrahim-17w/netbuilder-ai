/// Reusable evidence prerequisites. These describe scoped observations, not
/// device state fetched by the app.
enum NetworkFinding {
  matchingDiscover,
  serverOffer,
  clientOffer,
  sameTimeCapacityCovers,
  sameTimeCapacityShort,
  bothTrunkPortsForwarding,
  vlanNotForwarding,
  nativeTaggingUnknown,
  reverseRouteMissing,
  reverseRouteDiscard,
  reverseRouteSelected,
}

typedef FactText = ({String en, String ar});

class ComposableNetworkFact {
  final String id;
  final String source;
  final Set<NetworkFinding> requires;
  final Set<NetworkFinding> exceptions;
  final Set<String> platforms;
  final FactText versionBoundary;
  final FactText conclusion;
  final FactText missing;

  const ComposableNetworkFact({
    required this.id,
    required this.source,
    required this.requires,
    this.exceptions = const {},
    this.platforms = const {},
    required this.versionBoundary,
    required this.conclusion,
    required this.missing,
  });

  bool applies(Set<NetworkFinding> facts, {required String platform}) =>
      (platforms.isEmpty || platforms.contains(platform)) &&
      facts.containsAll(requires) &&
      !exceptions.any(facts.contains);
}

abstract final class ComposableNetworkKnowledge {
  static const _dhcp =
      'https://www.rfc-editor.org/rfc/rfc2131.html#section-4.1';
  static const _selection =
      'https://www.rfc-editor.org/rfc/rfc3527.html#section-2';
  static const _trunk =
      'https://www.cisco.com/c/en/us/td/docs/switches/lan/catalyst2960xr/software/15-2_4_e/command_reference/b_1524e_consolidated_2960xr_cr.pdf';
  static const _protocol = (
    en: 'DHCPv4 protocol behavior; vendor and server selection policy still matter.',
    ar: 'سلوك بروتوكول DHCPv4؛ تبقى سياسة اختيار الخادم والمنصة مهمة.',
  );
  static const _ios = (
    en: 'Cisco IOS/IOS XE only when the pasted output format was recognized, not a claim that all releases support the same commands.',
    ar: 'ينطبق على Cisco IOS أو IOS XE فقط عند التعرّف على تنسيق المخرجات؛ لا يعني أن الأوامر مدعومة في جميع الإصدارات.',
  );

  static const facts = [
    ComposableNetworkFact(
      id: 'dhcp.offer-to-relay-route',
      source: _dhcp,
      requires: {
        NetworkFinding.matchingDiscover,
        NetworkFinding.serverOffer,
        NetworkFinding.reverseRouteMissing,
      },
      exceptions: {NetworkFinding.clientOffer},
      platforms: {'ios', 'ios-xe'},
      versionBoundary: _ios,
      conclusion: (
        en: 'The matching OFFER is visible on the server side, and the named return lookup has no route to giaddr. That is a return-path candidate, not proof the captured packet was dropped there.',
        ar: 'يظهر OFFER المطابق بجانب الخادم ولا يظهر مسار إلى giaddr في فحص العودة المحدد. هذه قرينة لمسار العودة، وليست إثباتاً لإسقاط الحزمة هناك.',
      ),
      missing: (
        en: 'Capture the same OFFER on both relay interfaces and verify the actual server gateway and VRF.',
        ar: 'التقط OFFER نفسه على واجهتي المرحّل وتحقّق من البوابة الفعلية للخادم ومن VRF.',
      ),
    ),
    ComposableNetworkFact(
      id: 'dhcp.offer-to-relay-discard',
      source: _dhcp,
      requires: {
        NetworkFinding.matchingDiscover,
        NetworkFinding.serverOffer,
        NetworkFinding.reverseRouteDiscard,
      },
      exceptions: {NetworkFinding.clientOffer},
      platforms: {'ios', 'ios-xe'},
      versionBoundary: _ios,
      conclusion: (
        en: 'The matching OFFER is visible on the server side, and the scoped return lookup selects Null0 for giaddr. If this is its actual forwarding table, that lookup indicates discard; it is not a packet trace.',
        ar: 'يظهر OFFER المطابق بجانب الخادم ويختار فحص العودة المحدد Null0 إلى giaddr. إذا كان هذا هو جدول التوجيه الفعلي للحزمة، يشير الفحص إلى إسقاط محتمل؛ وليس تتبّعاً للحزمة.',
      ),
      missing: (
        en: 'Verify the actual forwarding table and the matching OFFER at each relay interface before changing a route.',
        ar: 'تحقّق من جدول التوجيه الفعلي والتقط OFFER المطابق على واجهتي المرحّل قبل تعديل أي مسار.',
      ),
    ),
    ComposableNetworkFact(
      id: 'dhcp.vlan-return-obstacle',
      source: _trunk,
      requires: {
        NetworkFinding.matchingDiscover,
        NetworkFinding.serverOffer,
        NetworkFinding.vlanNotForwarding,
      },
      exceptions: {NetworkFinding.clientOffer},
      platforms: {'ios', 'ios-xe'},
      versionBoundary: _ios,
      conclusion: (
        en: 'The declared client path does not list the target VLAN as forwarding at both ends. Inspect this link alongside the relay return path; the snapshots do not identify the sole cause.',
        ar: 'لا يظهر VLAN المحدد في حالة تمرير على طرفي وصلة العميل المعلنة. افحص الوصلة إلى جانب مسار عودة المرحّل؛ لا تحدد اللقطات السبب الوحيد.',
      ),
      missing: (
        en: 'Check the same named ports and VLAN again, then capture the transaction on either side of that link.',
        ar: 'أعد فحص المنفذين وVLAN نفسيهما ثم التقط المعاملة على جانبي الوصلة.',
      ),
    ),
    ComposableNetworkFact(
      id: 'dhcp.capacity-vs-delivery',
      source: _selection,
      requires: {
        NetworkFinding.matchingDiscover,
        NetworkFinding.sameTimeCapacityCovers,
      },
      versionBoundary: _protocol,
      conclusion: (
        en: 'The selected local pool covers the stated demand in the matched inventory snapshot. That only rules out the stated shortage in this snapshot; it does not establish delivery or a bound lease.',
        ar: 'يغطي التجمع المحلي المختار الطلب المحدد في لقطة الجرد المطابقة. هذا يستبعد النقص الموصوف في اللقطة فقط، ولا يثبت وصول الحزمة أو تثبيت الإيجار.',
      ),
      missing: (
        en: 'Confirm the server-selected pool if link selection, policies, or overlapping scopes are possible.',
        ar: 'تحقّق من التجمع الذي اختاره الخادم عند احتمال وجود خيار اختيار الوصلة أو سياسات أو نطاقات متداخلة.',
      ),
    ),
    ComposableNetworkFact(
      id: 'dhcp.scoped-capacity-short',
      source: _selection,
      requires: {
        NetworkFinding.matchingDiscover,
        NetworkFinding.sameTimeCapacityShort,
      },
      versionBoundary: _protocol,
      conclusion: (
        en: 'The selected local pool is short of the stated demand in the matched inventory snapshot. That does not explain an individual OFFER or NAK.',
        ar: 'لا يغطي التجمع المحلي المختار الطلب المحدد في لقطة الجرد المطابقة. لا يفسر ذلك بمفرده عرض OFFER أو رفض NAK بعينه.',
      ),
      missing: (
        en: 'Verify bindings and conflict inventory before changing the pool; a server offer and client lease state are separate evidence.',
        ar: 'تحقّق من الارتباطات والتعارضات قبل تعديل التجمع؛ عرض الخادم وحالة إيجار العميل دليلان مختلفان.',
      ),
    ),
    ComposableNetworkFact(
      id: 'dhcp.client-offer-not-lease',
      source: _dhcp,
      requires: {NetworkFinding.clientOffer},
      versionBoundary: _protocol,
      conclusion: (
        en: 'The matched OFFER is already visible at the client-side capture point. Investigate the same transaction’s REQUEST and ACK/NAK instead of assuming the OFFER never arrived.',
        ar: 'يظهر OFFER المطابق بالفعل عند نقطة الالتقاط بجانب العميل. افحص REQUEST وACK أو NAK للمعاملة نفسها بدلاً من افتراض أن العرض لم يصل.',
      ),
      missing: (
        en: 'Provide the subsequent REQUEST, ACK/NAK, and client lease state. An ACK alone does not prove the address was installed.',
        ar: 'قدّم REQUEST ثم ACK أو NAK وحالة الإيجار لدى العميل؛ لا يثبت ACK وحده تثبيت العنوان.',
      ),
    ),
  ];
}
