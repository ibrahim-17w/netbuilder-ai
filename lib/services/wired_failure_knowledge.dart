import 'phrase_match.dart';

part 'enterprise_failure_cases.dart';
part 'operations_failure_cases.dart';

typedef WiredFailureText = ({String en, String ar});

WiredFailureText _l(String en, String ar) => (en: en, ar: ar);

/// A symptom is a lead, not proof. What follows it is a concrete observation,
/// interpretation and conditional repair, never an assertion about a .pkt.
class WiredFailureCase {
  const WiredFailureCase({
    required this.id,
    required this.title,
    required this.signals,
    this.requiredSignalGroups = const [],
    this.preferBeforeConcept = false,
    required this.symptom,
    required this.lookalikes,
    required this.observe,
    required this.example,
    required this.fix,
    required this.verify,
    required this.source,
  });

  final String id, source;
  final WiredFailureText title,
      symptom,
      lookalikes,
      observe,
      example,
      fix,
      verify;
  final List<String> signals;

  /// An exact operational symptom should be handled before generic theory.
  /// Captured command output and active plan questions still take priority.
  final bool preferBeforeConcept;

  /// Alternative symptom wording. One phrase in every group must be present.
  /// Keep groups narrow enough to distinguish a symptom from a topic.
  final List<List<String>> requiredSignalGroups;

  String _words(WiredFailureText t, bool arabic) => arabic ? t.ar : t.en;
  String get indexTitle => '${title.en} | ${title.ar}';
  String get indexBody => [
    symptom,
    lookalikes,
    observe,
    example,
    fix,
    verify,
  ].map((e) => '${e.en}\n${e.ar}').join('\n');
  String answer({required bool arabic}) => [
    _words(title, arabic),
    _words(symptom, arabic),
    '${arabic ? "علامات تفصل بين الأسباب" : "What separates the lookalikes"}: ${_words(lookalikes, arabic)}',
    '${arabic ? "ابدأ بفحص للقراءة فقط" : "Start with read-only evidence"}: ${_words(observe, arabic)}',
    '${arabic ? "مثال توضيحي، ليس نتيجة فحص شبكتك" : "Worked example, not a finding about your network"}: ${_words(example, arabic)}',
    '${arabic ? "الإصلاح بعد تأكيد السبب" : "Fix only after confirming the cause"}: ${_words(fix, arabic)}',
    '${arabic ? "التحقق بعد الإصلاح" : "Verify after the fix"}: ${_words(verify, arabic)}',
    '${arabic ? "مرجع" : "Reference"}: $source',
  ].join('\n\n');
}

class WiredFailureKnowledge {
  const WiredFailureKnowledge._();

  // Whole practical phrases, deliberately narrower than protocol names. Leave
  // generic theory, clearly requested builds and ambiguous cases to their
  // existing handlers even if they contain a familiar symptom somewhere.
  static final _differentTask = RegExp(
    r'^(?:(?:please|now|can you|could you)\s+)*(?:build|create|design|generate|add|apply|replace|configure|simulate|patch|edit|remove|enable|disable)\b|^(?:ابن|انشئ|صمم|ولد|اضف|طبق|استبدل|اضبط)|\b(?:what is|define|compare|multiple choice|write me|make me)\b|ما (?:هو|هي)|قارن',
    caseSensitive: false,
  );
  static String _norm(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670ـ]'), '')
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('’', "'")
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static final _numberedVlan = RegExp(r'\b(vlan)\s+[0-9]{1,4}\b');

  static String _forMatching(String text) => _norm(text)
      .replaceAllMapped(RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'), (m) {
        final n = m[0]!.codeUnitAt(0);
        return (n >= 0x06f0 ? n - 0x06f0 : n - 0x0660).toString();
      })
      .replaceAllMapped(_numberedVlan, (m) => m[1]!);

  // Exact symptom phrases from the corpus can be used together without
  // turning either symptom into a diagnosis. Do not process pasted evidence.
  static List<WiredFailureCase> matchSymptoms(String raw) {
    if (raw.length > 700 ||
        raw.contains('===') ||
        raw.contains('\u0060\u0060\u0060')) {
      return const [];
    }
    final t = _forMatching(raw);
    if (t.isEmpty || _differentTask.hasMatch(t)) return const [];
    return [
      for (final c in cases)
        if (c.signals.any((p) => PhraseMatch.has(t, _norm(p))) ||
            (c.requiredSignalGroups.isNotEmpty &&
                c.requiredSignalGroups.every(
                  (group) => group.any((p) => PhraseMatch.has(t, _norm(p))),
                )))
          c,
    ];
  }

  static WiredFailureCase? find(String raw) {
    final matches = matchSymptoms(raw);
    return matches.length == 1 ? matches.single : null;
  }

  static String? triage(String raw, {required bool arabic}) {
    final matches = matchSymptoms(raw);
    if (matches.isEmpty) return null;
    if (matches.length == 1) return matches.single.answer(arabic: arabic);
    if (matches.length > 3) {
      return arabic
          ? 'أي عرض تريد البدء به؟ أرسل اسم الجهاز أو الواجهة المعنية وأول نتيجة فحص.'
          : 'Which symptom should we start with? Send the device or interface and its first check result.';
    }
    return [
      arabic
          ? 'هذه أعراض مختلفة. افحص كل عرض على حدة قبل افتراض سبب مشترك أو تغيير الإعدادات.'
          : 'These symptoms need separate checks. Do not assume a shared cause or change settings yet.',
      for (final c in matches) ...[
        arabic ? c.title.ar : c.title.en,
        arabic ? c.observe.ar : c.observe.en,
      ],
      arabic
          ? 'أرسل النتيجة مع اسم الجهاز أو الواجهة حتى نربط الدليل بالعرض الصحيح.'
          : 'Send the result with its device or interface so it can be tied to the right symptom.',
    ].join('\n\n');
  }

  static final List<WiredFailureCase> cases = List.unmodifiable([
    WiredFailureCase(
      id: 'wired-case-trunk-one-vlan',
      title: _l(
        'One VLAN fails across an otherwise working trunk',
        'شبكة VLAN واحدة لا تعبر وصلة Trunk تعمل لبقية الشبكات',
      ),
      signals: [
        'same vlan works locally but not across switches',
        'vlan works on one switch but not across the trunk',
        'one vlan fails across the trunk',
        'one vlan not crossing the trunk',
        'only vlan fails across the trunk',
        "only vlan doesn't cross the trunk",
        'only one vlan fails between switches',
        'الشبكة تعمل على نفس السويتش لكن لا تعبر الترنك',
        'فيلان واحدة لا تمر بين السويتشات',
        'vlan واحدة لا تعبر الترنك',
      ],
      symptom: _l(
        'When other VLANs cross the same uplink, a link fault is less likely, but the affected VLAN can still be missing, inactive or not forwarding.',
        'إذا كانت شبكات VLAN الأخرى تعبر الوصلة نفسها، يقل احتمال عطل الوصلة، لكن الشبكة المتأثرة قد تكون غير مسموحة أو غير نشطة أو ممنوعة من التمرير.',
      ),
      lookalikes: _l(
        'Missing in the allowed list = trunk policy. Allowed but not active = check the local VLAN database. Active but missing from the forwarding list = check STP state or pruning. A native VLAN mismatch is a separate problem with untagged traffic; compare native IDs on both ends.',
        'إذا غابت عن قائمة السماح فافحص سياسة الوصلة. إذا كانت مسموحة وغير نشطة فافحص قاعدة VLAN المحلية. إذا كانت نشطة ولا تظهر في قائمة التمرير فافحص STP أو الاستبعاد. اختلاف الـ Native VLAN مشكلة مستقلة تخص الإطارات غير الموسومة؛ قارن الرقم عند الطرفين.',
      ),
      observe: _l(
        'Run `show interfaces trunk` at both ends of the same uplink. For the exact VLAN, compare allowed, active, and forwarding/not-pruned lists. If the VLAN is active but not forwarding, check `show spanning-tree vlan <id>` and record the actual blocking port.',
        'نفّذ `show interfaces trunk` عند طرفي الوصلة نفسها. قارن قوائم السماح والنشاط والتمرير للرقم المتأثر. إذا كانت VLAN نشطة لكن لا تمرر، نفّذ `show spanning-tree vlan <id>` وحدد المنفذ المحجوب فعلياً.',
      ),
      example: _l(
        'VLAN 40 is allowed on the first switch but missing from the allowed list on its peer, while VLAN 10 forwards. That evidence supports an allowed-list mismatch, not proof of a bad cable.',
        'الشبكة VLAN 40 مسموحة على المبدّل الأول لكنها غائبة عن قائمة الطرف الآخر، بينما VLAN 10 تمر. هذه النتيجة تدعم اختلاف قائمة السماح، لا عطل الكابل.',
      ),
      fix: _l(
        'If the approved design carries this VLAN, add only that VLAN on the affected trunk using the additive IOS form `switchport trunk allowed vlan add <id>`. Preserve the rest of the list. If native IDs differ, confirm the intended native VLAN before changing either end; do not disable STP.',
        'إذا كانت VLAN مطلوبة في التصميم، أضف رقمها فقط إلى الوصلة المتأثرة بالأمر الإضافي `switchport trunk allowed vlan add <id>` دون استبدال القائمة. إن اختلف الرقمان الأصليان فتأكد من التصميم قبل تعديل أي طرف، ولا تعطل STP.',
      ),
      verify: _l(
        'Recheck both trunk outputs and test two hosts in that VLAN on opposite switches. Confirm the VLANs that worked before still pass.',
        'أعد فحص الوصلة من الطرفين واختبر مضيفين ضمن VLAN نفسها عبر المبدّلين. تأكد من استمرار عمل الشبكات الأخرى.',
      ),
      source:
          'https://www.cisco.com/c/en/us/td/docs/switches/lan/catalyst9300/software/release/16-5/configuration_guide/vlan/b_165_vlan_9300_cg.pdf#page=52',
    ),
    WiredFailureCase(
      id: 'wired-case-dhcp-remote-vlan',
      title: _l(
        'DHCP works next to the server but not on a routed VLAN',
        'يعمل DHCP بجوار الخادم لكن ليس في VLAN بعيدة',
      ),
      signals: [
        'dhcp works on the server vlan but not the client vlan',
        'dhcp works locally but not on the remote vlan',
        "dhcp works on the server vlan but won't give clients an address",
        'dhcp works locally but not across the router',
        'dhcp works on the same subnet but not across the router',
        'dhcp works beside the server but not in a different vlan',
        'dhcp يعمل محليا لكن لا يعمل في الفيلان البعيدة',
        'dhcp يعمل على شبكة الخادم لكن لا يعمل في شبكة العملاء',
        'dhcp يشتغل جنب السيرفر لكن لا يعمل في vlan ثانية',
      ],
      symptom: _l(
        'A working local lease proves the server can answer some clients. It does not prove the other VLAN relays a broadcast, has an available scope, or receives replies.',
        'نجاح التأجير محلياً يثبت أن الخادم يجيب بعض العملاء، لا أن VLAN الأخرى ترحّل البث أو أن لها نطاقاً متاحاً أو أن الرد يصل إليها.',
      ),
      lookalikes: _l(
        'No Discover at the client gateway points toward access VLAN/trunk/link. Discover received but not relayed points toward the relay. Discover at the server without Offer points toward scope/pool or server policy. Offer leaving the server but not arriving at the relay points toward return routing or a filter.',
        'إذا لم يصل Discover إلى بوابة العميل فافحص منفذ الوصول والـTrunk. وصوله دون ترحيل يوجّه الفحص إلى المُرحّل. وصوله إلى الخادم دون Offer يوجّه الفحص إلى نطاق العناوين أو سياسة الخادم. خروج Offer دون وصوله للمُرحّل يوجّه الفحص إلى مسار العودة أو الفلترة.',
      ),
      observe: _l(
        'At the client-facing gateway, read `show running-config interface <client-SVI-or-subinterface>` for `ip helper-address` and that interface address. Inspect the server scope and free leases for the relayed subnet. If your simulator records DHCP events, check where Discover or Offer stops and note giaddr on a relayed Discover.',
        'على بوابة شبكة العملاء اقرأ `show running-config interface <client-SVI-or-subinterface>` وابحث عن `ip helper-address` وعنوان الواجهة. افحص نطاق الخادم والعناوين المتاحة لشبكة العميل. إن أظهر المحاكي أحداث DHCP فحدد أين يتوقف Discover أو Offer، واقرأ giaddr في الطلب المُرحّل.',
      ),
      example: _l(
        'A Discover reaches VLAN 30’s router interface, the interface has no helper, and the server is on a separate routed subnet. That supports a missing relay. If Discover reaches the server with the correct giaddr but the pool is exhausted, do not change the helper.',
        'يصل Discover إلى واجهة الموجّه لـVLAN 30 بلا أمر helper، والخادم في شبكة أخرى؛ هذا يدعم غياب المُرحّل. أما إذا وصل الطلب إلى الخادم بقيمة giaddr صحيحة ونفد النطاق فلا تغيّر المُرحّل.',
      ),
      fix: _l(
        'If the relay is missing or points to the wrong server, set the intended server address on the client-facing L3 interface, not the server-facing uplink. Preserve any deliberately redundant targets. If evidence shows pool or return-path failure, fix only that confirmed cause.',
        'إذا كان المُرحّل مفقوداً أو يشير إلى خادم خاطئ، اضبط عنوان الخادم المقصود على واجهة الطبقة الثالثة التي تستقبل بث العملاء، لا وصلة الخادم. أبقِ الوجهات الاحتياطية المعتمدة. إذا ثبت عطل النطاق أو مسار العودة فأصلح السبب المثبت فقط.',
      ),
      verify: _l(
        'Renew a test client lease and confirm its address, prefix, default gateway and DNS all match its VLAN. Confirm a previously working VLAN still leases normally.',
        'جدّد تأجير عميل تجريبي وتأكد أن عنوانه والبادئة والبوابة وDNS تطابق VLAN الخاصة به، وأن التأجير في شبكة كانت تعمل لم يتأثر.',
      ),
      source:
          'https://www.cisco.com/en/US/docs/ios/12_4t/ip_addr/configuration/guide/htdhcpre.html',
    ),
    WiredFailureCase(
      id: 'wired-case-host-gateway-versus-mask',
      title: _l(
        'A local peer works: diagnose host mask versus default gateway',
        'يعمل الاتصال المحلي: التمييز بين قناع المضيف والبوابة',
      ),
      signals: [
        'wrong gateway or wrong mask',
        'bad subnet mask or default gateway',
        'subnet mask vs default gateway problem',
        'can ping a local pc but not the default gateway',
        'pc pings local devices but not the default gateway',
        'بوابة خاطئة أو قناع خاطئ',
        'أعرف إذا المشكلة من القناع أو البوابة',
        'البينغ يشتغل محليا لكن ما يوصل للبوابة',
      ],
      symptom: _l(
        'One working local ping does not validate all host settings: a wrong mask can still place one nearby peer on-link. A wrong default gateway normally affects off-link destinations.',
        'نجاح Ping محلي واحد لا يثبت صحة كل إعدادات المضيف؛ فقد يبقى نظير قريب ضمن القناع الخاطئ. خطأ البوابة الافتراضية يؤثر عادةً على الوجهات خارج الشبكة.',
      ),
      lookalikes: _l(
        'ARP for a remote destination itself suggests the host thinks it is on-link (check the mask). ARP for the wrong router address suggests a bad configured gateway. Failure to resolve the correct on-link gateway can instead be a VLAN/link or interface fault.',
        'طلب ARP للوجهة البعيدة نفسها يعني أن المضيف يعدّها محلية، فافحص القناع. طلب ARP لعنوان موجّه غير مقصود يرجّح خطأ البوابة المضبوطة. عدم الحصول على MAC للبوابة المحلية الصحيحة قد يشير إلى VLAN أو الوصلة أو الواجهة.',
      ),
      observe: _l(
        'Use `ipconfig /all` on Windows (or read Desktop → IP Configuration in Packet Tracer). Compare the actual IP/prefix/gateway with the intended LAN. After one test to a known off-link IP, inspect `arp -a` or the recorded ARP target in simulation; the absence of a cache entry by itself is inconclusive.',
        'اقرأ `ipconfig /all` في ويندوز أو Desktop ← IP Configuration في Packet Tracer. قارن عنوان IP والبادئة والبوابة بتصميم الشبكة. بعد تجربة عنوان خارجي معروف افحص `arp -a` أو هدف ARP في المحاكاة؛ غياب مدخل من الذاكرة وحده لا يحسم السبب.',
      ),
      example: _l(
        '10.20.1.34/16 ARPs for 10.20.2.30 even though the design uses /24. Its mask is wrong. With the correct /24, a gateway configured as 10.20.1.254 when the intended router is 10.20.1.1 is a different fault.',
        'المضيف 10.20.1.34/16 يطلب ARP مباشرةً لـ10.20.2.30 رغم أن التصميم /24؛ القناع خاطئ. أما إذا كان القناع /24 صحيحاً والبوابة المضبوطة 10.20.1.254 بدلاً من 10.20.1.1 فهذا عطل مختلف.',
      ),
      fix: _l(
        'Correct only the proven mismatch to the documented prefix or gateway. On a DHCP-managed host, inspect the scope or reservation instead of hiding the issue with a manual address.',
        'صحّح فقط ما ثبت خطؤه بحسب البادئة أو البوابة المعتمدة. إذا كانت الإعدادات تأتي عبر DHCP فافحص النطاق أو الحجز بدلاً من إخفاء العطل بعنوان يدوي.',
      ),
      verify: _l(
        'Test a same-VLAN peer, the intended gateway, and one known routed destination by IP. Test DNS separately after IP works.',
        'اختبر نظيراً في VLAN نفسها والبوابة المقصودة ووجهة معروفة في شبكة أخرى حسب عنوان IP، ثم اختبر DNS بشكل منفصل.',
      ),
      source: 'https://www.rfc-editor.org/rfc/rfc1122.html#section-3.3.1',
    ),
    WiredFailureCase(
      id: 'wired-case-static-return-path',
      title: _l(
        'A static route looks right but replies do not come back',
        'يبدو المسار الثابت صحيحاً لكن الرد لا يعود',
      ),
      signals: [
        'static route works one way only',
        'static route forward path works but no reply',
        'static route is installed but replies do not come back',
        'static route wrong next hop or missing return route',
        'packet arrives at the server but the reply never comes back',
        'المسار الثابت يعمل باتجاه واحد',
        'التوجيه الثابت يوصل الطلب لكن الرد لا يرجع',
        'الحزمة تصل للسيرفر لكن الرد لا يرجع',
      ],
      symptom: _l(
        'An installed forward route, or a ping sourced by the router itself, does not prove that a reply can return to the original client’s subnet.',
        'وجود مسار ذهاب أو نجاح Ping من الموجّه لا يثبت أن الرد يستطيع العودة إلى شبكة العميل الأصلي.',
      ),
      lookalikes: _l(
        'If the request never reaches the server, check the selected forward prefix and whether its next hop resolves on the intended interface. If a reply is generated and disappears, check the reverse lookup for the original source IP. If both paths are present, check filtering or endpoint policy before changing any route.',
        'إذا لم يصل الطلب إلى الخادم فافحص بادئة الذهاب المختارة وإمكانية الوصول للقفزة التالية عبر الواجهة المقصودة. إذا خرج الرد ثم اختفى فافحص مسار العودة إلى عنوان المصدر الأصلي. إن وُجد المساران فافحص الفلترة أو إعدادات الطرف قبل تعديل المسارات.',
      ),
      observe: _l(
        'On IOS, read `show ip route <destination-ip>` along the forward path and `show ip route <original-source-ip>` starting at the remote gateway. Read `show ip route <next-hop-ip>` and `show ip arp` for any Ethernet next hop in question. If you have a passive capture or simulator events, confirm whether the far endpoint actually emitted a reply.',
        'على IOS اقرأ `show ip route <destination-ip>` على مسار الذهاب، و`show ip route <original-source-ip>` بدءاً من البوابة البعيدة. افحص `show ip route <next-hop-ip>` و`show ip arp` للقفزة التالية عبر إيثرنت عند الحاجة. إن كانت أحداث المحاكاة أو التقاط الحزم متاحة فتأكد أولاً من خروج الرد من الطرف البعيد.',
      ),
      example: _l(
        'A request from 10.1.10.8 reaches 10.2.20.5 and the server sends a reply, but the remote gateway shows no matching return route to 10.1.10.8. A different fault is a forward route whose next hop resolves to the wrong link before the request reaches the server.',
        'يصل طلب من 10.1.10.8 إلى 10.2.20.5 ويخرج الرد، لكن البوابة البعيدة لا تعرض أي مسار مطابق إلى 10.1.10.8. هذا يختلف عن مسار ذهاب تشير قفزته التالية إلى وصلة خاطئة قبل وصول الطلب.',
      ),
      fix: _l(
        'After checking the intended topology, repair only the confirmed missing prefix or incorrect next hop in the router/simulator. Do not replace a default route as a shortcut. This guide does not apply static route changes to an imported .pkt.',
        'بعد مراجعة التصميم، أصلح في الموجّه أو المحاكي البادئة المفقودة أو القفزة الخاطئة المثبتة فقط. لا تستبدل المسار الافتراضي كحل سريع. هذا الدليل لا يطبّق تعديلات المسارات الثابتة على ملف ‎.pkt مستورد.',
      ),
      verify: _l(
        'Re-read forward and reverse lookups, then test from the original endpoints, not merely the router, and observe both request and reply.',
        'أعد قراءة مساري الذهاب والعودة، ثم اختبر من الطرفين الأصليين لا من الموجّه فقط، وراقب الطلب والرد.',
      ),
      source: 'https://www.rfc-editor.org/rfc/rfc1812.html#section-5.2.4',
    ),
    ..._enterpriseFailureCases,
    ..._operationsFailureCases,
  ]);
}
