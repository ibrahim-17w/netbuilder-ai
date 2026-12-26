import 'network_study_entry.dart';

/// Fictional operational evidence and defensive boundary reasoning.
const List<NetworkStudyEntry> networkStudyBoundary = [
  NetworkStudyEntry(
    id: "boundary-zone-reverse-initiation",
    title: "Does a reply authorize a new reverse connection?",
    titleAr: "هل يسمح الرد ببدء اتصال جديد في الاتجاه المعاكس؟",
    aliases: ["reverse zone initiation", "اتصال عكسي جديد"],
    english:
        "A reply that matches an existing inspected session is different from a server initiating its own session. Check the separately intended initiation direction before changing the reverse policy.",
    arabic:
        "الرد المطابق لجلسة خاضعة للتفتيش لا يعادل إنشاء الخادم جلسة مستقلة. تحقّق من اتجاه بدء الاتصال المطلوب قبل تغيير السياسة المعاكسة.",
    sourceLabel: "Cisco IOS XE 17.x Zone-Based Policy Firewalls",
  ),
  NetworkStudyEntry(
    id: "boundary-zone-pass-return",
    title: "Why does Cisco ZBF pass treat replies differently from inspect?",
    titleAr:
        "لماذا يعامل إجراء pass في Cisco ZBF الردود بشكل مختلف عن inspect؟",
    aliases: ["cisco zbf pass replies", "ردود إجراء pass"],
    english:
        "In Cisco IOS XE ZBF, inspect creates state; pass forwards the matching traffic without creating that state. A reply to passed traffic must satisfy the applicable return policy on its own.",
    arabic:
        "في جدار Cisco IOS XE ينشئ inspect حالة للجلسة، أما pass فيمرّر الحركة المطابقة دون تلك الحالة. لذلك يجب أن يطابق الرد على حركة مرّرها pass سياسة العودة المنطبقة بشكل مستقل.",
    sourceLabel: "Cisco IOS XE 17.x Zone-Based Policy Firewalls",
  ),
  NetworkStudyEntry(
    id: "boundary-zone-control-plane",
    title: "Why does firewall management work when transit is denied?",
    titleAr: "لماذا تعمل إدارة الجدار رغم منع الحركة العابرة؟",
    aliases: ["zbf self zone versus transit", "منطقة الإدارة مقابل العبور"],
    english:
        "On Cisco IOS XE, the self zone represents the router itself. A request terminating on the router is not proof that the policy permits traffic forwarded through it.",
    arabic:
        "في Cisco IOS XE تمثّل منطقة self الموجّه نفسه. نجاح طلب ينتهي عند الموجّه لا يثبت سماح السياسة بالحركة التي يمرّرها إلى طرف آخر.",
    sourceLabel: "Cisco IOS XE 17.x Zone-Based Policy Firewalls",
  ),
  NetworkStudyEntry(
    id: "boundary-zone-absent-pair",
    title: "Does an unlisted cross-zone flow pass on Cisco IOS XE ZBF?",
    titleAr: "هل تمر حركة بين منطقتين دون زوج معرّف في Cisco IOS XE ZBF؟",
    aliases: ["zbf missing zone pair", "غياب زوج المناطق"],
    english:
        "For ordinary transit between different configured zones, Cisco ZBF denies traffic by default without an applicable policy. The self zone has distinct behavior; do not use it to generalize the transit result.",
    arabic:
        "تُمنع الحركة العابرة العادية بين منطقتين مختلفتين في Cisco ZBF عند غياب سياسة منطبقة. لمنطقة self سلوك مختلف، فلا تعمّم نتيجتها على العبور.",
    sourceLabel: "Cisco IOS XE 17.x Zone-Based Policy Firewalls",
  ),
  NetworkStudyEntry(
    id: "boundary-zone-interface-move",
    title: "Why can moving a routed interface alter a zone decision?",
    titleAr: "لماذا قد يغيّر نقل واجهة موجّهة قرار سياسة المناطق؟",
    aliases: ["interface moved firewall zone", "نقل واجهة لمنطقة أخرى"],
    english:
        "The same addresses and service can enter or leave through a different zone after an interface move. Compare the old and new interface-to-zone assignments and expected initiator before changing any permit.",
    arabic:
        "قد تدخل الحركة أو تخرج من منطقة مختلفة بعد نقل الواجهة حتى لو بقيت العناوين والخدمة دون تغيير. قارن إسناد الواجهات إلى المناطق وحدّد الطرف المتوقع أن يبدأ الاتصال قبل تعديل السماح.",
    sourceLabel: "Cisco IOS XE 17.x Zone-Based Policy Firewalls",
  ),
  NetworkStudyEntry(
    id: "boundary-east-west-enforcement",
    title: "Do two VLAN names prove traffic between them is filtered?",
    titleAr: "هل يثبت اختلاف اسمي شبكتَي VLAN تصفية الحركة بينهما؟",
    aliases: ["vlan boundary enforcement", "إثبات التصفية بين شبكات vlan"],
    english:
        "No. Identify the actual routing and enforcement point, then record a narrow expected allow and a separate expected deny. A VLAN label is not evidence of policy enforcement.",
    arabic:
        "لا. حدّد نقطة التوجيه وتطبيق السياسة فعلياً، ثم وثّق سماحاً محدداً ومنعاً متوقعاً مستقلاً. اسم شبكة VLAN ليس دليلاً على تطبيق السياسة.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
  NetworkStudyEntry(
    id: "boundary-same-link-enforcement",
    title: "Why is a firewall log absent for same-segment traffic?",
    titleAr: "لماذا يغيب سجل الجدار عند تبادل الحركة ضمن المقطع نفسه؟",
    aliases: [
      "same segment firewall visibility",
      "رؤية الجدار للحركة في المقطع نفسه",
    ],
    english:
        "Endpoints may exchange traffic directly without reaching that firewall. Mark the boundary unobserved until evidence identifies the actual enforcement point; an empty edge log proves neither allow nor deny.",
    arabic:
        "قد يتبادل الطرفان الحركة مباشرة دون المرور بذلك الجدار. اعتبر الحد غير مرصود حتى يحدد الدليل نقطة تطبيق السياسة؛ فسجل الحافة الفارغ لا يثبت سماحاً ولا منعاً.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
  NetworkStudyEntry(
    id: "boundary-two-stage-policy",
    title: "If the edge allows traffic, why can a host still deny it?",
    titleAr: "لماذا قد يمنع المضيف حركة سمح بها جدار الحافة؟",
    aliases: ["edge allow host firewall deny", "سماح الحافة ومنع المضيف"],
    english:
        "Independent enforcement points can both apply. Link the same intended flow in the edge evidence and the destination firewall evidence rather than assuming one allow means end-to-end access.",
    arabic:
        "قد تُطبّق السياسة في نقطتين مستقلتين. اربط الحركة المقصودة نفسها بأدلة جدار الحافة وجدار المضيف بدلاً من افتراض أن سماحاً واحداً يعني الوصول من الطرف إلى الطرف.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
  NetworkStudyEntry(
    id: "boundary-overlap-private-context",
    title: "How do I compare identical private addresses from two sites?",
    titleAr: "كيف أقارن عنوانين خاصين متطابقين في موقعين؟",
    aliases: [
      "overlapping private addresses evidence",
      "عناوين خاصة متطابقة في موقعين",
    ],
    english:
        "Keep site, routing context, ingress zone and address tuple together. Two records showing the same address may describe different endpoints; never join them on the address alone.",
    arabic:
        "احتفظ بالموقع وسياق التوجيه ومنطقة الدخول ومجموعة العناوين والمنافذ معاً. قد يصف سجلان بالعنوان نفسه طرفين مختلفين؛ لا تربطهما اعتماداً على العنوان فقط.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
  NetworkStudyEntry(
    id: "boundary-asymmetric-state-owner",
    title: "How do I read a synthetic missing-session drop on a return path?",
    titleAr: "كيف أفسّر منعاً بسبب غياب الجلسة في مسار العودة؟",
    aliases: ["asymmetric return missing session", "رد بلا حالة جلسة"],
    english:
        "Compare the observer that saw initiation with the observer that saw return traffic. Different paths or missing state ownership can explain the evidence; it does not justify allowing all return packets.",
    arabic:
        "قارن جهاز الرصد الذي شاهد بدء الاتصال بالجهاز الذي شاهد الرد. قد يفسّر اختلاف المسار أو غياب ملكية الحالة الدليل، لكنه لا يبرر السماح بكل حزم العودة.",
    sourceLabel: "Cisco IOS XE 17.x Zone-Based Policy Firewalls",
  ),
  NetworkStudyEntry(
    id: "boundary-udp-session-context",
    title: "Does stateful UDP inspection mean UDP has a handshake?",
    titleAr: "هل يعني تتبّع حالة UDP أن له مصافحة؟",
    aliases: ["udp inspection without handshake", "حالة udp دون مصافحة"],
    english:
        "No. A device can keep temporary flow state from observed datagrams; the transport still has no handshake. A reply seen after the applicable idle state expires may be evaluated without that state.",
    arabic:
        "لا. قد يحتفظ الجهاز بحالة مؤقتة للتدفق استناداً إلى الرزم المرصودة، لكن بروتوكول النقل لا يملك مصافحة. قد يُقيَّم الرد المتأخر دون تلك الحالة بعد انتهاء مهلة الخمول.",
    sourceLabel: "Cisco IOS XE 17.x Zone-Based Policy Firewalls",
  ),
  NetworkStudyEntry(
    id: "boundary-tcp-approved-port-proof",
    title:
        "Why does an allowed ping not verify the permitted business application?",
    titleAr: "لماذا لا يثبت نجاح ping سماح تطبيق العمل؟",
    aliases: [
      "allowed icmp not application evidence",
      "نجاح icmp لا يثبت سماح التطبيق",
    ],
    english:
        "ICMP confirms only the communication reflected in that observation. The required application may use a different protocol, destination address or policy. Keep its result unassessed until matching evidence exists.",
    arabic:
        "يثبت ICMP فقط التواصل الذي تظهره تلك الملاحظة. قد يستخدم التطبيق المطلوب بروتوكولاً أو عنوان وجهة أو سياسة مختلفة. اترك نتيجته غير مقيّمة حتى يوجد دليل مطابق.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
  NetworkStudyEntry(
    id: "boundary-service-app-policy",
    title:
        "What does a port match prove when policy also checks the application?",
    titleAr: "ماذا يثبت تطابق المنفذ عندما تتحقق السياسة من التطبيق أيضاً؟",
    aliases: ["port match versus application rule", "مطابقة المنفذ والتطبيق"],
    english:
        "A port match alone does not establish an application match. For a policy using both conditions, compare the logged application and service and distinguish an unknown classification from a confirmed mismatch.",
    arabic:
        "مطابقة المنفذ وحدها لا تثبت مطابقة التطبيق. في سياسة تستخدم الشرطين، قارن التطبيق والخدمة المسجّلين وميّز بين تصنيف غير معروف وعدم تطابق مؤكد.",
    sourceLabel: "Palo Alto Networks: Security Policy Rules",
  ),
  NetworkStudyEntry(
    id: "boundary-device-boundary-migration",
    title: "How can a policy migration retain least privilege?",
    titleAr: "كيف نحافظ على أقل صلاحية عند نقل سياسة؟",
    aliases: ["least privilege firewall migration", "نقل السياسة بأقل امتياز"],
    english:
        "Translate the approved initiator, destination, service and observer, not just the rule names. Compare synthetic examples for both required allows and prohibited near-neighbors before treating the policies as equivalent.",
    arabic:
        "انقل الطرف المصرّح له بالبدء والوجهة والخدمة ونقطة الرصد، لا أسماء القواعد فقط. قارن أمثلة اصطناعية للسماح المطلوب والحالات الممنوعة المشابهة قبل اعتبار السياستين متكافئتين.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
  NetworkStudyEntry(
    id: "boundary-nat-not-authorization",
    title: "Why can a matching NAT rule still end in a deny?",
    titleAr: "لماذا قد تنتهي حركة طابقت قاعدة NAT بالمنع؟",
    aliases: ["nat rule matched security denied", "ترجمة nat ثم منع"],
    english:
        "Address translation and authorization are separate decisions. In PAN-OS, a matching NAT rule does not grant access; the security policy must independently allow the applicable session.",
    arabic:
        "ترجمة العناوين والتصريح قراران منفصلان. في PAN-OS لا تمنح مطابقة قاعدة NAT حق الوصول؛ يجب أن تسمح سياسة الأمان أيضاً بالجلسة المنطبقة.",
    sourceLabel: "Palo Alto Networks: NAT Policy Rules",
  ),
  NetworkStudyEntry(
    id: "boundary-pan-pre-post",
    title:
        "Which address and zone does PAN-OS security policy use for destination NAT?",
    titleAr:
        "ما العنوان والمنطقة اللذان تستخدمهما سياسة PAN-OS مع ترجمة الوجهة؟",
    aliases: [
      "pan-os original address translated zone",
      "عنوان أصلي ومنطقة مترجمة",
    ],
    english:
        "PAN-OS security policy uses original packet addresses but the destination zone reached after destination translation and its route lookup. This specific ordering must not be assumed on another platform.",
    arabic:
        "تستخدم سياسة الأمان في PAN-OS عناوين الحزمة الأصلية، لكن منطقة الوجهة تنتج عن التوجيه إلى العنوان بعد الترجمة. لا تفترض أن هذا الترتيب ينطبق على منصة أخرى.",
    sourceLabel: "Palo Alto Networks: NAT Policy Rules",
  ),
  NetworkStudyEntry(
    id: "boundary-nat-shadow",
    title: "What does an earlier translation match explain in a policy review?",
    titleAr: "ماذا تفسّر مطابقة قاعدة ترجمة سابقة عند مراجعة السياسة؟",
    aliases: ["pan nat first-match shadow", "حجب قاعدة nat بقاعدة سابقة"],
    english:
        "PAN-OS applies the first matching NAT rule. Compare which rule the intended flow actually matched and why; do not treat an unused later rule as effective or broaden it to compensate.",
    arabic:
        "يطبّق PAN-OS أول قاعدة NAT مطابقة. حدد القاعدة التي طابقتها الحركة وسبب ذلك؛ لا تعتبر قاعدة لاحقة لم تُستخدم فعّالة ولا توسّعها للتعويض.",
    sourceLabel: "Palo Alto Networks: NAT Policy Rules",
  ),
  NetworkStudyEntry(
    id: "boundary-nat-reflection-outside",
    title:
        "Why might a published service work externally but not via its public name internally?",
    titleAr:
        "لماذا قد تعمل خدمة منشورة من الخارج ولا تعمل عبر اسمها العام من الداخل؟",
    aliases: [
      "outside works internal public name hairpin",
      "الاسم العام لا يعمل من الداخل",
    ],
    english:
        "Compare the internal DNS result and intended path. If it uses a public mapping, internal traffic may need a supported hairpin design; external success does not prove that internal return translation works.",
    arabic:
        "قارن نتيجة DNS الداخلية والمسار المقصود. إذا استخدمت عنواناً عاماً مترجماً، فقد تحتاج الحركة الداخلية إلى تصميم انعطاف NAT مدعوم؛ ونجاح الخارج لا يثبت صحة ترجمة الرد الداخلي.",
    sourceLabel: "RFC 4787 §6; RFC 5382 §7.2",
  ),
  NetworkStudyEntry(
    id: "boundary-reflection-return",
    title:
        "In a reflected flow, why may the client reject a direct server reply?",
    titleAr: "لماذا قد يرفض العميل رداً مباشراً من الخادم في تدفق منعكس؟",
    aliases: ["hairpin direct reply tuple", "رد مباشر في انعطاف nat"],
    english:
        "A direct reply can arrive from the private tuple rather than the mapped peer the client contacted. Compare the return tuple and observer in the intended design; do not weaken access controls to hide a mismatch.",
    arabic:
        "قد يصل الرد المباشر من عنوان ومنفذ الخادم الخاصّين لا من الطرف المترجم الذي خاطبه العميل. قارن معلومات الرد ونقطة رصده وفق التصميم المقصود، ولا تُضعف ضوابط الوصول لإخفاء عدم التطابق.",
    sourceLabel: "RFC 4787 §6; RFC 5382 §7.2",
  ),
  NetworkStudyEntry(
    id: "boundary-reflection-split-dns",
    title: "What is the difference between internal DNS and NAT reflection?",
    titleAr: "ما الفرق بين DNS داخلي وانعطاف NAT؟",
    aliases: ["split dns versus nat reflection", "dns داخلي مقابل انعطاف nat"],
    english:
        "An internal DNS view can resolve the approved name directly to an internal address. Reflection keeps the public mapping in the path. The access controls must remain correct with either design.",
    arabic:
        "يمكن لمنظور DNS الداخلي حلّ الاسم المعتمد إلى عنوان داخلي مباشرة. أما الانعطاف فيبقي الترجمة العامة ضمن المسار. يجب أن تبقى ضوابط الوصول صحيحة في التصميمين.",
    sourceLabel: "RFC 4787 §6; RFC 5382 §7.2",
  ),
  NetworkStudyEntry(
    id: "boundary-nat-tuple-correlation",
    title: "Which NAT log fields help compare the same flow on both sides?",
    titleAr: "ما حقول سجل NAT التي تساعد في مقارنة التدفق على الجانبين؟",
    aliases: [
      "original and translated tuple log",
      "عنوان ومنفذ قبل وبعد الترجمة",
    ],
    english:
        "Carry original and translated addresses and ports, protocol, direction, observer and event time together. Match only the appropriate tuple for each side; a public address alone can represent many sessions.",
    arabic:
        "احتفظ بالعناوين والمنافذ الأصلية والمترجمة والبروتوكول والاتجاه ونقطة الرصد ووقت الحدث معاً. طابق المجموعة الملائمة لكل جانب؛ فقد يمثّل عنوان عام واحد جلسات كثيرة.",
    sourceLabel: "Palo Alto Networks: Traffic Log Fields / Log Types",
  ),
  NetworkStudyEntry(
    id: "boundary-no-nat-no-allow",
    title: "Does a NAT exemption create a firewall exception?",
    titleAr: "هل ينشئ الاستثناء من NAT سماحاً في الجدار؟",
    aliases: [
      "nat exemption separate authorization",
      "استثناء من الترجمة لا من السياسة",
    ],
    english:
        "No. A no-translation decision preserves the applicable addresses; the security decision is still separate. Confirm the intended least-privilege rule for the unchanged flow.",
    arabic:
        "لا. يحافظ قرار عدم الترجمة على العناوين المعنية، لكن قرار الأمان يبقى منفصلاً. تحقّق من قاعدة أقل صلاحية المقصودة للحركة دون ترجمة.",
    sourceLabel: "Palo Alto Networks: NAT Policy Rules",
  ),
  NetworkStudyEntry(
    id: "boundary-v6-parity",
    title: "Does the IPv4 boundary result count as IPv6 evidence?",
    titleAr: "هل تُعد نتيجة الحد على IPv4 دليلاً على IPv6؟",
    aliases: ["ipv4 ipv6 segmentation parity", "تكافؤ عزل ipv4 و ipv6"],
    english:
        "No. Record the address family, route and observer independently. IPv6 may use an independently defined rule and a different path, so an IPv4 result alone leaves IPv6 unassessed.",
    arabic:
        "لا. وثّق عائلة العناوين والمسار ونقطة الرصد بشكل مستقل. قد تستخدم IPv6 قاعدة مستقلة ومساراً مختلفاً؛ لذلك تظل نتيجتها غير مقيّمة بدليل IPv4 وحده.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
  NetworkStudyEntry(
    id: "boundary-nat-address-not-route",
    title:
        "Why is a configured destination mapping not proof of server reachability?",
    titleAr: "لماذا لا يثبت ضبط ترجمة الوجهة قابلية الوصول إلى الخادم؟",
    aliases: ["destination nat route missing", "ترجمة الوجهة دون مسار"],
    english:
        "A translation can identify a target while routing or policy still prevents delivery. Review translation, route to the target, matched authorization, and return evidence as separate pieces.",
    arabic:
        "قد تحدّد الترجمة الخادم المقصود بينما يمنع التوجيه أو السياسة وصول الحركة إليه. راجع الترجمة ومسار الهدف وقرار التصريح ودليل العودة كعناصر مستقلة.",
    sourceLabel: "Palo Alto Networks: NAT Policy Rules",
  ),
  NetworkStudyEntry(
    id: "boundary-log-generation-receipt",
    title: "Which log time should be used to reconstruct event order?",
    titleAr: "أي توقيت في السجل يُستخدم لإعادة ترتيب الأحداث؟",
    aliases: [
      "firewall generated versus received log time",
      "وقت توليد السجل مقابل استلامه",
    ],
    english:
        "Use generated event time where available after normalizing timezone and checking clock alignment. Receipt time can reflect buffering or transport delay; keep uncertainty if clocks do not align.",
    arabic:
        "استخدم وقت توليد الحدث إن توفر بعد توحيد المنطقة الزمنية والتحقق من اتساق الساعات. قد يشمل وقت الاستلام تأخير النقل أو التخزين المؤقت؛ واذكر عدم اليقين إذا لم تتوافق الساعات.",
    sourceLabel: "Palo Alto Networks: Traffic Log Fields / Log Types",
  ),
  NetworkStudyEntry(
    id: "boundary-log-start-end",
    title: "Do session start and end records count as two connections?",
    titleAr: "هل يُحسب سجلا بداية الجلسة ونهايتها اتصالين؟",
    aliases: ["session start end duplicate count", "سجلا بداية ونهاية الجلسة"],
    english:
        "Not automatically. Correlate records using reporting device, virtual context, session identifier and bounded time. They may describe two phases of the same session.",
    arabic:
        "ليس تلقائياً. اربط السجلين بجهاز الرصد والسياق الافتراضي ومعرّف الجلسة وفترة زمنية محددة. فقد يصفان مرحلتين للجلسة نفسها.",
    sourceLabel: "Palo Alto Networks: Traffic Log Fields / Log Types",
  ),
  NetworkStudyEntry(
    id: "boundary-log-allow-no-success",
    title: "Why does allow with zero reply bytes not prove success?",
    titleAr: "لماذا لا يثبت السماح مع غياب بايتات الرد نجاح الاتصال؟",
    aliases: ["firewall allow zero return bytes", "سماح دون بايتات عودة"],
    english:
        "The observer recorded its policy decision but saw no response bytes. The route, destination service, host policy or return visibility may explain that; matching additional evidence is needed.",
    arabic:
        "سجّلت نقطة الرصد قرار سياستها لكنها لم ترصد بايتات رد. قد يفسر ذلك المسار أو خدمة الوجهة أو سياسة المضيف أو نقص رؤية العودة؛ يلزم دليل إضافي مطابق.",
    sourceLabel: "Palo Alto Networks: Traffic Log Fields / Log Types",
  ),
  NetworkStudyEntry(
    id: "boundary-log-reset-attribution",
    title: "Does a recorded reset prove the firewall blocked the session?",
    titleAr: "هل يثبت تسجيل إعادة ضبط الجلسة أن الجدار منعها؟",
    aliases: [
      "tcp reset end reason firewall deny",
      "إعادة الضبط ليست دليل منع",
    ],
    english:
        "No. On PAN-OS, distinguish action from session end reason and the documented reset direction. An endpoint reset recorded under an allow result is not by itself proof of a firewall denial.",
    arabic:
        "لا. في PAN-OS ميّز بين الإجراء وسبب إنهاء الجلسة واتجاه إعادة الضبط الموثّق. إعادة ضبط من طرف مع قرار سماح لا تثبت وحدها أن الجدار منعها.",
    sourceLabel: "Palo Alto Networks: Traffic Log Fields / Log Types",
  ),
  NetworkStudyEntry(
    id: "boundary-log-silence",
    title: "How should I label a missing traffic log?",
    titleAr: "كيف أوصّف غياب سجل الحركة؟",
    aliases: ["missing firewall log not observed", "غياب السجل غير مرصود"],
    english:
        "Use not observed. Rule-level logging, collection, retention, time range or the actual traffic path may explain silence; it is neither a verified allow nor a verified deny.",
    arabic:
        "استخدم «غير مرصود». قد يفسّر الغياب ضبط التسجيل للقاعدة أو التجميع أو مدة الاحتفاظ أو الفترة أو المسار الفعلي؛ فهو ليس سماحاً ولا منعاً مؤكداً.",
    sourceLabel: "Palo Alto Networks: Traffic Log Fields / Log Types",
  ),
  NetworkStudyEntry(
    id: "boundary-log-policy-revision",
    title: "How do I avoid attributing an old record to a renamed rule?",
    titleAr: "كيف أتجنب إسناد سجل قديم إلى قاعدة تغيّر اسمها؟",
    aliases: ["rule uuid policy revision logs", "معرّف القاعدة وإصدار السياسة"],
    english:
        "Where available, correlate stable rule identifier, device, configuration revision and time. The current display label alone is not sufficient evidence about a historical policy decision.",
    arabic:
        "اربط معرّف القاعدة الثابت والجهاز وإصدار الإعداد والوقت عند توفرها. اسم العرض الحالي وحده لا يكفي لإثبات قرار سياسة تاريخي.",
    sourceLabel: "Palo Alto Networks: Traffic Log Fields / Log Types",
  ),
  NetworkStudyEntry(
    id: "boundary-log-repeats",
    title: "Does one firewall log row always represent one occurrence?",
    titleAr: "هل يمثّل كل صف في سجل الجدار واقعة واحدة دائماً؟",
    aliases: ["firewall repeat count aggregation", "عداد تكرار سجل الجدار"],
    english:
        "No. Some log types aggregate similar events and expose a repeat count. Confirm the field semantics before reporting totals; neither row count nor packet count is automatically a session count.",
    arabic:
        "لا. تجمع بعض أنواع السجل الأحداث المتشابهة وتعرض عدّاداً للتكرار. تحقّق من معنى الحقل قبل إعطاء الإجمالي؛ لا يساوي عدد الصفوف أو الحزم عدد الجلسات تلقائياً.",
    sourceLabel: "Palo Alto Networks: Traffic Log Fields / Log Types",
  ),
  NetworkStudyEntry(
    id: "boundary-log-observer-vsys",
    title: "Why can two firewalls show different zones for one flow?",
    titleAr: "لماذا قد يعرض جداران منطقتين مختلفتين للتدفق نفسه؟",
    aliases: [
      "different zone names log correlation",
      "اختلاف أسماء المناطق بين السجلات",
    ],
    english:
        "Zones are local to the observing device or virtual firewall. Compare interfaces, role, normalized time and tuple rather than expecting identical zone labels at every observation point.",
    arabic:
        "المناطق محلية لجهاز الرصد أو الجدار الافتراضي. قارن الواجهات والدور والوقت الموحّد ومجموعة العناوين والمنافذ، بدلاً من انتظار تطابق أسماء المناطق في كل نقطة.",
    sourceLabel: "Palo Alto Networks: Traffic Log Fields / Log Types",
  ),
  NetworkStudyEntry(
    id: "boundary-expected-deny-control",
    title: "How do I document a guest-to-admin deny as useful evidence?",
    titleAr: "كيف أوثّق منع الضيوف من الإدارة باعتباره دليلاً مفيداً؟",
    aliases: [
      "guest admin expected deny evidence",
      "إثبات المنع بين الضيوف والإدارة",
    ],
    english:
        "Record source role, destination role, service, direction and observed policy decision. Pair that expected deny with a separate required allowed flow; a timeout without a matching decision is not proof.",
    arabic:
        "وثّق دور المصدر والوجهة والخدمة والاتجاه وقرار السياسة المرصود. أرفق المنع المتوقع بتدفق مسموح مطلوب مستقل؛ انتهاء المهلة دون قرار مطابق لا يثبت المنع.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
  NetworkStudyEntry(
    id: "boundary-service-dependency-direction",
    title: "Which side initiates when an app depends on a database?",
    titleAr: "أي طرف يبدأ الاتصال حين يعتمد تطبيق على قاعدة بيانات؟",
    aliases: [
      "app database dependency direction",
      "اتجاه اتصال التطبيق بقاعدة البيانات",
    ],
    english:
        "Describe the approved app-to-database initiation and expected stateful replies separately. A database sending replies does not demonstrate a business requirement for database-initiated connections to the app.",
    arabic:
        "صِف بدء الاتصال المصرّح به من التطبيق إلى قاعدة البيانات والردود المتوقعة على حدة. إرسال قاعدة البيانات الردود لا يثبت حاجة إلى أن تبدأ هي اتصالات نحو التطبيق.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
  NetworkStudyEntry(
    id: "boundary-dns-segment-pair",
    title:
        "How do I describe resolver access without allowing all DNS destinations?",
    titleAr: "كيف أوثّق الوصول إلى محللات DNS دون السماح بكل الوجهات؟",
    aliases: ["approved resolver segmentation", "عزل الوصول إلى محلل dns"],
    english:
        "Write the actual dependency: approved client role to designated resolvers, by required transport and address family. Treat access to other resolver destinations as a separate expected result.",
    arabic:
        "وثّق الاعتماد الفعلي: دور العميل المصرّح إلى المحللات المحددة وبروتوكول النقل وعائلة العناوين المطلوبة. تعامل مع الوصول إلى وجهات تحليل أخرى كنتيجة مستقلة متوقعة.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
  NetworkStudyEntry(
    id: "boundary-admin-plane-distinction",
    title:
        "Why does a healthy service not prove its admin interface is isolated?",
    titleAr: "لماذا لا يثبت عمل الخدمة أن واجهة إدارتها معزولة؟",
    aliases: [
      "service health admin isolation",
      "سلامة الخدمة لا تثبت عزل الإدارة",
    ],
    english:
        "Service traffic and administrative traffic have different intended users and destinations. Validate the administrative rule separately with an authorized management role and an expected deny from a non-management role.",
    arabic:
        "لحركة الخدمة وحركة الإدارة مستخدمون ووجهات مقصودة مختلفة. قيّم قاعدة الإدارة بصورة مستقلة: سماح لدور الإدارة المصرّح ومنع متوقع لدور غير إداري.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
  NetworkStudyEntry(
    id: "boundary-monitoring-flow-owner",
    title: "Why record who starts telemetry or monitoring traffic?",
    titleAr: "لماذا ندوّن الطرف الذي يبدأ حركة المراقبة؟",
    aliases: ["push pull monitoring segmentation", "اتجاه المراقبة دفع أم سحب"],
    english:
        "A collector polling an agent and an agent pushing to a collector are different dependencies. Label the actual initiator and intended endpoint instead of granting initiation in both directions.",
    arabic:
        "الجامع الذي يستعلم دورياً والوكيل الذي يرسل القياسات إلى الجامع حالتان مختلفتان. حدّد المبادر الفعلي والوجهة المقصودة بدلاً من منح بدء الاتصال في الاتجاهين.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
  NetworkStudyEntry(
    id: "boundary-segment-backup-dependency",
    title: "What makes a backup-network exception auditable?",
    titleAr: "ما الذي يجعل استثناء شبكة النسخ الاحتياطي قابلاً للمراجعة؟",
    aliases: [
      "backup traffic segmentation exception",
      "استثناء حركة النسخ الاحتياطي",
    ],
    english:
        "Specify authorized roles, direction, approved backup service, owner and review date. Document its purpose and a prohibited near-neighbor so reviewers can distinguish the requirement from broad access.",
    arabic:
        "حدّد الأدوار المصرّح لها والاتجاه وخدمة النسخ المعتمدة والمسؤول وتاريخ المراجعة. وثّق الغرض وحالة ممنوعة مشابهة لكي يميّز المراجع بين الحاجة والسماح الواسع.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
  NetworkStudyEntry(
    id: "boundary-segment-expiry",
    title: "What should happen to a temporary segment exception after expiry?",
    titleAr: "ماذا ينبغي أن يحدث لاستثناء مؤقت بين المقاطع بعد انتهائه؟",
    aliases: ["expired segmentation exception", "انتهاء صلاحية استثناء العزل"],
    english:
        "Mark it no longer approved unless renewed by the owner. Validate that ordinary flows still meet the intended policy and that the expired path returns to its expected deny state.",
    arabic:
        "اعتبره غير معتمد ما لم يجدده المسؤول. تحقّق من استمرار الحركة العادية وفق السياسة المطلوبة ومن عودة المسار المنتهي إلى حالة المنع المتوقعة.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
  NetworkStudyEntry(
    id: "boundary-default-deny-unknown",
    title: "Is an undocumented dependency an approved permit?",
    titleAr: "هل يُعد اعتماد غير موثق سماحاً معتمداً؟",
    aliases: [
      "undocumented dependency firewall review",
      "اعتماد غير موثق في مراجعة الجدار",
    ],
    english:
        "No. Record the unresolved dependency and owner. Observe narrowly scoped approved evidence first; do not turn an unknown flow into a standing broad exception.",
    arabic:
        "لا. سجّل الاعتماد غير المحسوم والمسؤول عنه. ابدأ بأدلة معتمدة ومحددة النطاق؛ لا تحوّل تدفقاً مجهولاً إلى استثناء دائم واسع.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
  NetworkStudyEntry(
    id: "boundary-route-versus-policy",
    title: "How can I distinguish wrong routing from a matching firewall deny?",
    titleAr: "كيف أميّز بين خطأ التوجيه ومنع مطابق في الجدار؟",
    aliases: [
      "routing issue versus firewall deny",
      "توجيه خاطئ أم منع من الجدار",
    ],
    english:
        "A matching deny is positive evidence at a specific enforcement point; a route defect is evidence about forwarding. An observed path mismatch with no matching log should stay unassessed for the firewall decision.",
    arabic:
        "المنع المطابق دليل إيجابي من نقطة تطبيق محددة، وخلل المسار دليل يخص التوجيه. إذا ظهر اختلاف مسار دون سجل مطابق، أبقِ قرار الجدار غير مقيّم.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
  NetworkStudyEntry(
    id: "boundary-last-available-proof",
    title:
        "How do I present partial segment evidence without claiming end-to-end access?",
    titleAr: "كيف أعرض أدلة جزئية دون ادعاء وصول كامل بين الطرفين؟",
    aliases: [
      "partial boundary evidence last observed",
      "آخر نقطة رصد وأدلة جزئية",
    ],
    english:
        "Name the last confirmed observer, decision and direction, then list the unobserved portions. Report what happened at that observer rather than inferring downstream delivery or denial.",
    arabic:
        "اذكر آخر نقطة رصد مؤكدة وقرارها واتجاه الحركة، ثم اذكر الأجزاء غير المرصودة. أبلغ عما حدث عند تلك النقطة بدلاً من استنتاج الوصول أو المنع بعدها.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
  NetworkStudyEntry(
    id: "boundary-enforcement-two-sites",
    title:
        "How should a two-site segmentation worksheet represent different deployments?",
    titleAr: "كيف تُمثّل ورقة توثيق العزل اختلاف موقعين؟",
    aliases: ["site-specific segmentation coverage", "تغطية العزل لكل موقع"],
    english:
        "Keep expected policy intent shared where appropriate, but record enforcement points and evidence separately by site. A passing result at one site does not satisfy the other site's verification.",
    arabic:
        "شارك هدف السياسة حيث يلزم، لكن وثّق نقاط التطبيق والأدلة لكل موقع على حدة. نجاح موقع لا يحقق التحقق المطلوب للموقع الآخر.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
  NetworkStudyEntry(
    id: "boundary-policy-and-diagram-drift",
    title:
        "What if the diagram says isolated but the evidence shows a different path?",
    titleAr: "ماذا لو أظهر المخطط عزلاً لكن الدليل يشير إلى مسار مختلف؟",
    aliases: [
      "segmentation diagram evidence drift",
      "اختلاف مخطط العزل عن الأدلة",
    ],
    english:
        "Record a drift finding tied to both revisions and the observed path. Do not silently overwrite either the intended design or the observation; have the owner reconcile them.",
    arabic:
        "سجّل اختلافاً مرتبطاً بإصدارَي التصميم والدليل والمسار المرصود. لا تستبدل التصميم المقصود أو الملاحظة بصمت؛ اطلب من المسؤول تسوية الاختلاف.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
  NetworkStudyEntry(
    id: "boundary-three-outcome-matrix",
    title: "How should a boundary matrix grade incomplete synthetic evidence?",
    titleAr: "كيف تقيّم مصفوفة الحدود أدلة اصطناعية غير مكتملة؟",
    aliases: ["allow deny not observed matrix", "مصفوفة سماح ومنع وغير مرصود"],
    english:
        "Keep expected decision separate from observed allow, observed deny or not observed. Mark a mismatch only when sufficient matching evidence supports an actual conflicting decision.",
    arabic:
        "افصل القرار المتوقع عن السماح المرصود والمنع المرصود وغير المرصود. سجّل عدم تطابق فقط عندما يدعم دليل مطابق كافٍ قراراً فعلياً مخالفاً.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
  NetworkStudyEntry(
    id: "boundary-least-priv-target-change",
    title: "How should a firewall review handle an application moving servers?",
    titleAr: "كيف تراجع السياسة حين ينتقل تطبيق إلى خادم آخر؟",
    aliases: [
      "application server migration firewall review",
      "ترحيل خادم التطبيق ومراجعة الجدار",
    ],
    english:
        "Tie the policy to the approved service ownership and old versus new destination. Validate the new narrow path and separately review whether the old allowance should be retired.",
    arabic:
        "اربط السياسة بملكية الخدمة المعتمدة والوجهتين القديمة والجديدة. تحقّق من المسار الجديد المحدد وراجع بشكل منفصل ما إذا كان يجب إلغاء السماح القديم.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
  NetworkStudyEntry(
    id: "boundary-log-minimum-share",
    title: "What should a small shared firewall evidence sample retain?",
    titleAr: "ماذا يجب الاحتفاظ به في عينة صغيرة مشتركة من أدلة الجدار؟",
    aliases: [
      "minimum sanitized firewall evidence",
      "الحد الأدنى من سجلات منقحة",
    ],
    english:
        "Keep sanitized roles, relative time, intended direction, rule outcome and a local correlation label. Replace identifiers consistently and omit payloads, authenticators and unnecessary private addresses.",
    arabic:
        "احتفظ بأدوار منقحة ووقت نسبي واتجاه مقصود ونتيجة القاعدة ورمز ربط محلي. استبدل المعرّفات بصورة متسقة واحذف المحتوى وبيانات المصادقة والعناوين الخاصة غير اللازمة.",
    sourceLabel: "Palo Alto Networks: Traffic Log Fields / Log Types",
  ),
  NetworkStudyEntry(
    id: "boundary-logs-collector-gap",
    title: "What does local logging but no central record establish?",
    titleAr: "ماذا يثبت وجود سجل محلي مع غيابه مركزياً؟",
    aliases: [
      "local firewall log missing collector",
      "سجل محلي غائب في الجامع",
    ],
    english:
        "It establishes an observation at the device, not loss at a known step. Treat forwarding, ingestion, filtering and retention as separate possibilities; avoid treating central silence as policy success or failure.",
    arabic:
        "يثبت الملاحظة على الجهاز ولا يحدّد موضع الفقد. تعامل مع الإرسال والاستقبال والتصفية والاحتفاظ كاحتمالات منفصلة؛ وغياب السجل المركزي ليس نجاحاً أو فشلاً للسياسة.",
    sourceLabel: "Palo Alto Networks: Traffic Log Fields / Log Types",
  ),
  NetworkStudyEntry(
    id: "boundary-end-reason-aged-out",
    title: "What can an aged-out log actually establish?",
    titleAr: "ماذا يثبت سجل انتهاء مهلة الجلسة فعلياً؟",
    aliases: ["aged-out session log meaning", "معنى انتهاء مهلة الجلسة"],
    english:
        "A PAN-OS aged-out reason describes the session ending on timeout. It does not identify why expected application traffic stopped. Compare elapsed time and observed directions without inventing a root cause.",
    arabic:
        "يشير سبب aged-out في PAN-OS إلى أن الجلسة انتهت بمهلة. لا يحدّد سبب توقف حركة التطبيق المتوقعة. قارن المدة والاتجاهات المرصودة دون افتراض سبب جذري.",
    sourceLabel: "Palo Alto Networks: Traffic Log Fields / Log Types",
  ),
  NetworkStudyEntry(
    id: "boundary-infra-role-separation",
    title: "Why separate infrastructure services from ordinary server access?",
    titleAr: "لماذا نفصل خدمات البنية التحتية عن الوصول العادي للخوادم؟",
    aliases: [
      "infrastructure service boundary least privilege",
      "حدود خدمات البنية التحتية",
    ],
    english:
        "A client may need a specific shared service without requiring access to all servers or services in that segment. Express the exact dependency, then verify an adjacent unrelated service remains denied.",
    arabic:
        "قد يحتاج العميل إلى خدمة مشتركة محددة دون الحاجة إلى كل الخوادم أو الخدمات ضمن المقطع. حدّد الاعتماد بدقة ثم تحقّق من استمرار منع خدمة مجاورة غير مرتبطة.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
  NetworkStudyEntry(
    id: "boundary-present-versus-historical",
    title: "Can yesterday's passed checks validate today's firewall revision?",
    titleAr: "هل تثبت فحوص الأمس الناجحة صحة إصدار الجدار اليوم؟",
    aliases: [
      "stale firewall segmentation evidence",
      "دليل عزل قديم بعد تعديل السياسة",
    ],
    english:
        "They remain historical evidence. Bind results to policy revision, site and observation time; after a relevant change, mark affected checks stale until matching new evidence exists.",
    arabic:
        "تبقى أدلة تاريخية. اربط النتائج بإصدار السياسة والموقع ووقت الرصد؛ بعد أي تغيير ذي صلة اعتبر الفحوص المتأثرة قديمة حتى تتوفر أدلة جديدة مطابقة.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
  NetworkStudyEntry(
    id: "boundary-planned-rollback-proof",
    title:
        "What should rollback verification show after a failed policy change?",
    titleAr: "ماذا يجب أن يثبته التحقق بعد التراجع عن تغيير سياسة فاشل؟",
    aliases: [
      "firewall policy rollback verification",
      "التحقق من تراجع سياسة الجدار",
    ],
    english:
        "Confirm the intended prior revision is active, then compare both a required allowed case and a prohibited case with new observations. A restored label alone is not outcome evidence.",
    arabic:
        "تأكّد من تفعيل الإصدار السابق المقصود، ثم قارن حالة سماح مطلوبة وحالة منع بأدلة جديدة. عودة اسم الإصدار وحدها ليست دليلاً على النتيجة.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
  NetworkStudyEntry(
    id: "boundary-multi-zone-no-equivalence",
    title:
        "Does having identical names for zones at two sites make their policies equivalent?",
    titleAr: "هل تجعل أسماء المناطق المتطابقة سياسة موقعين متكافئة؟",
    aliases: [
      "same zone name policy equivalence",
      "تطابق أسماء المناطق لا يثبت تكافؤ السياسة",
    ],
    english:
        "No. Compare assigned interfaces, service groups, initiator direction, default decisions and evidence separately. A common naming convention helps reading but does not prove identical effective behavior.",
    arabic:
        "لا. قارن الواجهات المسندة ومجموعات الخدمات واتجاه البدء والقرارات الافتراضية والأدلة بصورة مستقلة. يفيد توحيد الأسماء في القراءة لكنه لا يثبت تطابق السلوك.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
  NetworkStudyEntry(
    id: "boundary-dependency-review-unknown",
    title:
        "What should an application owner provide to improve a vague firewall request?",
    titleAr: "ماذا يقدّم مسؤول التطبيق لتوضيح طلب جدار مبهم؟",
    aliases: [
      "firewall request minimum details",
      "المعلومات الدنيا لطلب سماح الجدار",
    ],
    english:
        "Ask for the business purpose, initiating role, destination role, service, environment and expected duration. Record any unknowns explicitly before an exception is proposed.",
    arabic:
        "اطلب الغرض العملي ودور المبادر ودور الوجهة والخدمة والبيئة والمدة المتوقعة. وثّق أي معلومات مجهولة صراحة قبل اقتراح الاستثناء.",
    sourceLabel:
        "CISA The Journey to Zero Trust: Microsegmentation Guidance, Part One / NIST SP 800-41 Rev. 1",
  ),
];
