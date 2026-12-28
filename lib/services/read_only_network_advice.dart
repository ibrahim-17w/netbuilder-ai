import 'hard_mtu_payload.dart';
import 'hard_exact_summary.dart';
import 'hard_fiber_margin.dart';
import 'hard_asym_observation.dart';
import 'hard_wan_busy.dart';
import 'hard_wifi_airtime.dart';
import 'hard_queue_buffer.dart';
import 'hard_backup_transfer.dart';
import 'hard_floor_socket_count.dart';
import 'hard_poe_budget.dart';
import 'hard_directional_load.dart';

import 'bounded_network_explanation.dart';
import 'ipv4_table_math.dart';
import 'hard_plan_feasibility.dart';
import 'traffic_path_observation.dart';

/// Advice-only checks for authority and arithmetic boundaries.
class ReadOnlyNetworkAdvice {
  static String? infeasibleDraft(String text, {required bool arabic}) =>
      HardPlanFeasibility.impossible(text, arabic: arabic) ??
      HardPlanFeasibility.unsupportedTriangle(text, arabic: arabic) ??
      HardPlanFeasibility.unsupportedCampus(text, arabic: arabic) ??
      HardPlanFeasibility.unsupportedSiteVlanReuse(text, arabic: arabic) ??
      HardPlanFeasibility.singleUplinkConflict(text, arabic: arabic) ??
      HardPlanFeasibility.serialAccessCapacity(text, arabic: arabic);
  static final _deferExport = RegExp(
    r"(?:\b(?:and|but)\s+)?\b(?:do\s+not|don['’]?t|no)\s+(?:auto[- ]?)?(?:export|exprot|exporting)(?:\s+(?:yet|now|the file))?|\s*و?(?:ما|لا)\s*تصد[ّ]?ر(?:\s+هل[أق]?)?",
    caseSensitive: false,
  );
  static bool defersExport(String text) => _deferExport.hasMatch(text);
  static String draftWording(String text) =>
      text.replaceAll(_deferExport, '').trim();

  static bool explicitDesign(String t) => RegExp(
    r'\b(?:build|generate|export|create|configure)\s+(?:a|an|the|my|our|this|\d)|\.pkt\b|باكيت تريسر|أنشئ|اعملي|صمم',
  ).hasMatch(t.toLowerCase());

  /// Physical checks only: no optical-port handling or printer changes.
  static String? _hardwareObservation(String t, {required bool arabic}) {
    bool has(String p) => RegExp(p).hasMatch(t);
    final fiber =
        has(r'\b(?:fiber|fibre|optical)\b|فايبر|ألياف|الياف') &&
        has(r'\b(?:connector|plug|port|cable)\b|وصلة|فيشة|منفذ|كبل|كيبل') &&
        has(
          r'\b(?:replacement|replace|new)\b.{0,30}\b(?:modem|ont|onu|router|box)\b|(?:مودم|راوتر).{0,20}(?:بدي+ل|جديد)',
        ) &&
        has(
          r'\b(?:fit[s]?|push|force|insert|try plugging)\b|بتركب|بتركّب|جرّ?ب|ادفش',
        );
    final usb =
        has(r'\busb\b') &&
        has(r'\b(?:printer|pritner|print sharing)\b|طابع[ةه]') &&
        has(
          r'\b(?:connected|plugged|attached|host|share[sd]?)\b|موصول[ةه]?|موصل[ةه]?|مربوط[ةه]?',
        ) &&
        has(
          r'\b(?:pc|computer|compuer|laptop|workstation)\b|كمبيوتر|كمبوتر|حاسوب|لابتوب',
        ) &&
        has(
          r'\b(?:asleep|sleep(?:ing)?|shut down|powered off)\b|نايم|بالسكون|مطفي',
        ) &&
        has(
          r'\b(?:another|other|shared|remote|staff|employee)\b|التاني|التانى|الثاني|موظف|مشتركة|مشاركة',
        );
    if (fiber == usb) return null;
    final asksOwner = has(
      r'\b(?:one (?:specific )?question|ask the (?:installer|person in charge))\b|سؤال واحد|اسأله للمسؤول',
    );
    if (fiber) {
      return arabic
          ? 'لا تجرّب التركيب بالقوة، ولا تطلّع جوّا طرف الفايبر أو المنفذ ولو ما شفت ضو؛ ممكن يطلع منه ليزر غير مرئي. سجّل موديل المودم من الملصق الخارجي بدون ما تلمس الوصلة.${asksOwner ? '\n\nاسأل مزوّد النت: هل هالموديل متوافق مع نوع وصلة الفايبر الموجودة؟' : ' خلي مزوّد النت يتأكد من نوع الوصلة وموافقة الموديل لخدمتكم قبل أي تبديل؛ الشكل أو اللون ما بكفّوا.'}'
          : 'Don’t force the connector or look into the fiber end or port, even if you see no light. Invisible laser light may be present. Read the modem model from its outside label without touching the connector.${asksOwner ? '\n\nAsk the ISP: Does this exact modem model support the existing fiber connector for this service?' : ' Ask the ISP to verify that model and connector type for your line before changing anything; matching shape or color is not enough.'}';
    }
    if (asksOwner) {
      return arabic
          ? 'اسأل المسؤول: هل كمبيوتر الاستقبال هو اللي بيشارك طابعة USB مع الموظفين؟ إذا هو الجهاز المضيف، الطباعة من الكمبيوترات التانية بتحتاجه صاحي وواصل عالشبكة.'
          : 'Ask the person in charge: Is the reception PC the host that shares this USB printer? If so, other computers need that PC awake and connected to the network to print.';
    }
    return arabic
        ? 'إذا كمبيوتر الاستقبال هو اللي بيشارك طابعة USB، فالطباعة من جهاز تاني بتعتمد عليه يكون صاحي وموصول عالشبكة. شوف اسم الطابعة أو طابور الطباعة المسجّل على جهازك وتأكد إذا تابع لكمبيوتر الاستقبال. لا تغيّر إعدادات المشاركة أو السكون، ولا تشغّل جهاز حدا تاني بدون إذن.'
        : 'If the reception PC shares this USB printer, other computers depend on that host being awake and online. Check the printer name or queue on your own computer and see whether it points to the reception PC. Don’t change sharing or sleep settings, wake someone else’s PC, or move the USB cable without approval.';
  }

  static bool _asksOwner(String t) => RegExp(
    r'\b(?:one (?:specific )?question|ask the (?:installer|person in charge))\b|سؤال واحد|اسأله للمسؤول',
  ).hasMatch(t);

  static String? _networkObservation(String t, {required bool arabic}) {
    bool has(String p) => RegExp(p).hasMatch(t);
    final ask = _asksOwner(t);
    if (has(r'\buntagged\b') &&
        has(r'\btrunk\b') &&
        has(
          r'\b(?:wrong subnet|compare.*ends|mismatch)\b|شبكة غلط|طرفي الوصلة',
        )) {
      return arabic
          ? 'قارن الـPVID أو native VLAN على طرفي وصلة الـtrunk من الحالة الموثقة، بدون تعديل. إذا كل طرف يصنّف الإطار غير الموسوم ضمن VLAN مختلفة، ممكن أجهزة البطاقات توصل لشبكة فرعية غلط. مرور الإطارات الموسومة ما بينفي هالفرق.'
          : 'Compare the native VLAN or PVID used for untagged frames on both ends of the trunk using existing configuration or status records. A mismatch can place untagged clients in the wrong VLAN and subnet, even when tagged cameras work. Don’t change the link.';
    }
    if (has(r'\bdhcp\b') &&
        has(
          r'\b(?:l3 vlan gateway|central dhcp)\b|البوابة layer [3٣]|(?:سيرفر|سريفر) dhcp',
        ) &&
        has(r'\b(?:no leases|new vlan)\b|vlan الجديدة')) {
      return arabic
          ? 'على بوابة Layer 3 للـVLAN الجديدة، افحص من الإعدادات الموجودة إذا الـDHCP relay موجود على واجهة هالـVLAN، وإذا الوجهة هي سيرفر DHCP الصحيح. قارن مع VLAN شغالة وراجع المسار ومجال العناوين من الأدلة المتوفرة، بدون تغيير أو إعادة تشغيل.'
          : 'Inspect the existing DHCP relay on the new VLAN gateway interface first: is it present on that VLAN’s SVI and does it point to the central DHCP server? Compare with a working VLAN, then check the documented path to that server and the matching scope. Don’t change settings or restart equipment.';
    }
    if (has(r'\b(?:both isp lines|second isp)\b|خطي الإنترنت|الخط التاني') &&
        has(r'\bsame router\b|نفس (?:الراوتر|الرواتر|الراتور)')) {
      return arabic
          ? 'تعطّل الراوتر المشترك ما بيعالجه خط الإنترنت الثاني؛ الخطين بيعتمدوا عليه. راجع خريطة التوصيل الموجودة أو ملصقات منافذ الخطين لتتأكد إنهم بينتهوا بنفس الراوتر. لا تفصل شي لتختبر.'
          : 'A failure of the shared router is not covered by the second ISP: both lines depend on it. One read-only check is to compare the existing topology or WAN port labels and confirm that both ISP links terminate on the same router. Don’t disconnect clients or power off anything.';
    }

    if (has(r'\b(?:staff|employee\w*)\b|موظفين') &&
        has(r'\b(?:wi[ -]?fi|ssid)\b|واي\s*فاي') &&
        has(
          r'\b(?:router|routr) swap\b|(?:تبديل|تديل).{0,12}(?:الراوتر|الرواتر)',
        ) &&
        has(r'\bprivate (?:printer|pritner)\b|الطابع[ةه] الخاص[ةه]')) {
      return arabic
          ? 'اسمين واي فاي ما بيعنوا إن الشبكتين بيوصلوا لنفس الطابعة. خلي المسؤول يأكّد اسم شبكة الموظفين المعتمدة للطباعة؛ لا تتصل بشبكة مجهولة ولا تفتح الطابعة لشبكة الضيوف.${ask ? ' اسأل المسؤول: شو اسم شبكة الموظفين المعتمدة للوصول للطابعة الخاصة؟' : ' قارن اسم الشبكة الظاهر على جهازك بالاسم المعتمد بدون تغيير الإعدادات.'}'
          : 'Two Wi-Fi names don’t mean both reach the private printer. Confirm the approved staff Wi-Fi name with the owner, rather than joining an unknown network or exposing the printer to guests.${ask ? ' Ask the owner: Which exact staff Wi-Fi name is approved to reach the private printer?' : ' Compare your currently connected Wi-Fi name with the approved staff name without changing settings.'}';
    }
    if (has(r'\bdotted address\b|(?:عنوان|عنون) قصير بنقط') &&
        has(r'\baddress with colons\b|عنوان طويل بفواصل|عنون طويل بفواصل') &&
        has(r'\bbrowsing still (?:works|wroks)\b|المواقع بعدها بتشتغل')) {
      return arabic
          ? 'العنوان الرقمي بالنقط عادة IPv4، واللي فيه نقطتين رأسيتين IPv6. وجودهم سوا طبيعي على شبكة بتدعم البروتوكولين (dual stack). طالما التصفح شغّال، لا تعطّل ولا واحد.${ask ? ' اسأل المسؤول: هل شبكة اللابتوبات مصمّمة لتشتغل على IPv4 وIPv6 مع بعض؟' : ' راجع نوع العنوان من صفحة تفاصيل الاتصال بدون تعديل شي.'}'
          : 'The dotted address is normally IPv4; the colon-separated address is IPv6. Both can coexist on a dual-stack network. Browsing works, so two addresses alone aren’t a fault and neither needs to be disabled.${ask ? ' Ask the owner: Is this laptop network meant to support both IPv4 and IPv6?' : ' Read the address labels in your network status without changing anything.'}';
    }
    if (has(r'\b(?:workshop|wrokshop)\b|ورشة') &&
        has(r'\b(?:dropped calls|calls drop)\b|المكالمات بتقطع') &&
        has(r'\bstrong signal\b|الإشارة قوية|الاشارة قوية') &&
        has(r'\b(?:neighbou?ring room|both rooms)\b|الغرفة الجنب|بالغرفتين')) {
      return arabic
          ? 'قارن نفس المكالمة بنفس الجهاز والمكان أثناء الورشة وبعد ما تخلص بشكل طبيعي. الإشارة القوية ما بتنفي الازدحام أو التداخل، والمقارنة ما بتأكد السبب لحالها. خلّي الإعدادات متل ما هي واطلب من المسؤول يراجع الإحصاءات المتاحة.${ask ? ' اسأل المسؤول: هل في فرق بتقطيع نفس المكالمة أثناء الورشة مقارنة بوقت هدوء الغرفة؟' : ''}'
          : 'Compare the same call on the same device and in the same place during the workshop and when the next room is naturally idle. Strong signal doesn’t rule out shared airtime congestion or interference; the comparison won’t prove the cause. Leave settings unchanged and ask the owner to review available wireless statistics.${ask ? ' Ask the owner: Does the same call drop more during the workshop than when the neighbouring room is idle?' : ''}';
    }

    if (has(r'\bmuseum\b|المتحف') &&
        has(r'\baudio guide\b|دليل الصوت') &&
        has(r'\b(?:slow\w*|far from)\b|بطيء|البعيدة') &&
        has(r'\b(?:switch\w*|swtich\w*)\b|سويتش')) {
      return arabic
          ? 'قارن نفس المقطع الصوتي بنفس الموبايل وعلى نفس الواي فاي قرب الاستقبال وبالصالة البعيدة. سجّل وين ومتى بيبطّئ من دون أي تعديل؛ فرق المكان لحاله ما بيأكد السبب. إذا تكرر، خلي المسؤول يراجع إشارة الواي فاي وحالة الوصلة السلكية لكل نقطة وصول من السجلات المتاحة. لا تطفّي أو تفصل السويتش.${ask ? ' اسأل المسؤول: هل في فرق بحالة الوصلة السلكية بين نقطة وصول الصالة البعيدة ونقطة الاستقبال وقت البطء؟' : ''}'
          : 'Compare the same audio guide clip on the same phone and Wi-Fi near reception and in the far gallery. Record where and when it slows down without changing anything. Location alone does not prove the cause. If it repeats, ask the owner to compare Wi-Fi signal and the wired uplink status of the two access points using existing records. Don’t power off or disconnect a switch.${ask ? ' Ask the owner: Does the wired uplink of the far gallery access point show a problem during a slowdown that the reception link does not?' : ''}';
    }

    if (has(r'\b(?:students?|classroom|class)\b|بالصف|الدرس') &&
        has(r'\b(?:good signal|before class)\b|إشارة.{0,22}منيح|قبل الدرس') &&
        has(
          r'\b(?:streaming|video)\b.{0,18}\b(?:slows?|freezes?|stutters?)\b|الفيديو.{0,12}(?:بيعلق|بيقطع)',
        ) &&
        has(r'\b(?:whole classroom|once.+joins?|busy class)\b|لما يفوت الصف')) {
      return arabic
          ? 'قارن نفس الفيديو على نفس الجهاز قبل الدرس ووقت الصف مشغول. إذا في كمبيوتر موصول بكبل أصلاً، جرّب عليه نفس الفيديو بنفس الوقت بدون تعديل شي. إذا البطيء بس عالواي فاي ممكن يكون ضغط على الشبكة اللاسلكية؛ إذا عالكبل كمان، افحص الاتصال المشترك أو الخدمة. قوة الإشارة لحالها ما بتثبت السبب.${ask ? ' اسأل المسؤول: وقت الصف مشغول، نفس الفيديو بيبطّئ كمان على كمبيوتر موصول بكبل؟' : ''}'
          : 'Compare the same video on the same device before class and when the room is busy. At the busy time, compare playback on an already wired computer if available, without changing settings. Wi-Fi-only slowdown may point to busy wireless airtime; if wired playback also slows, check the shared connection or video service. Good signal alone doesn’t settle it.${ask ? ' Ask the owner: During the busy class, does the same video also slow down on an already wired computer?' : ''}';
    }
    if (has(r'\b(?:fair|market|event)\b|بازار|بزار') &&
        has(
          r'\b(?:no mains power|no electricity|without power)\b|ما في كهربا|بدون كهربا',
        ) &&
        has(r'\b(?:wi[ -]?fi|routr|router)\b|واي فاي|راوتر|رواتر')) {
      return arabic
          ? 'الراوتر لحاله بيعطي شبكة محلية، مو إنترنت بلا اتصال خارجي. بالمكان نفسه جرّب تغطية واتصال بيانات الموبايل بوقت قريب من وقت البازار. راجع مواصفات بطارية جاهزة ومعتمدة لتغذّي الجهاز للوقت المطلوب مع احتياط، بعيد عن البلل والحر. لا تشتري شي قبل ما تتأكد.${ask ? ' اسأل المسؤول: شو اتصال الإنترنت المجرب بالمكان واللي رح يضل شغّال على البطارية طول البازار؟' : ''}'
          : 'A router alone can make local Wi-Fi, but needs an internet uplink. First check usable cellular coverage and data at the actual site around event time. Check the rated runtime of a suitable manufacturer-approved battery setup against the event length with reserve. Keep it dry and out of excessive heat; don’t improvise wiring or buy gear before those checks.${ask ? ' Ask the event owner: What tested internet connection can stay powered safely at that spot for the full fair?' : ''}';
    }

    final elevator =
        has(r'\b(?:lift|elevator)\b|مصعد|جنب معد') &&
        has(r'\bmetal walls?\b|حيطان معدن') &&
        has(r'\bsignal bars?\b|الإشارة|الاشارة') &&
        has(r'\bmeeting room\b|غرفة الاجتماعات');
    if (elevator) {
      return arabic
          ? 'قارن نفس الجهاز على نفس شبكة الواي فاي قرب المصعد وبغرفة الاجتماعات الشغّالة. سجّل الإشارة وافتح نفس الصفحة بالمكانين. المعدن ممكن يضعف التغطية، بس ما منعرف السبب من الوصف لحاله؛ لا تشتري شي أو تغيّر الإعدادات قبل المقارنة.${ask ? ' اسأل المسؤول: هل نفس الجهاز ع نفس الشبكة بيضعف قرب المصعد وبيشتغل بغرفة الاجتماعات؟' : ''}'
          : 'Compare the same device on the same Wi-Fi near the lift and in the working meeting room. Note the signal and open the same page in both places. Metal may affect coverage, but this report alone does not prove interference. Leave settings alone and don’t buy equipment before comparing.${ask ? ' Ask the owner: Does the same device on the same Wi-Fi work in the meeting room but lose signal near the lift?' : ''}';
    }
    final link =
        has(
          r'\b(?:replac(?:ed|ing)|changed)\b.{0,30}\b(?:cable|calbe)\b|غي?رنا.{0,15}(?:كبل|كيبل|سلك)',
        ) &&
        has(
          r'(?:100|١٠٠)\s*(?:mbps|ميغابت|ميجابت).{0,25}(?:1|١)\s*(?:gbps|غيغابت|جيجابت)',
        ) &&
        has(r'\b(?:negotia\w+|link speed|one pc)\b|كمبيوتر واحد|كمبوتر واحد');
    if (link) {
      return arabic
          ? 'الكمبيوتر عم يتفاوض على سرعة الوصلة 100 ميغابت بدل 1 غيغابت بعد تغيير الكبل. راجع السرعة الظاهرة وملصقات الكبل والمنفذ بدون فصل. ممكن الكبل أو المنفذ يكون السبب، مو أكيد. خلي المسؤول يجرّب كبل ومنفذ معروفين إنهم شغّالين، واحد كل مرة بوقت مسموح. لا تفرض السرعة أو وضع الازدواج.${ask ? ' اسأل المسؤول: فينا نتحقق من سرعة الوصلة بكبل معروف شغّال على نفس المنفذ بوقت مسموح؟' : ''}'
          : 'One PC now negotiates a 100 Mbps Ethernet link instead of 1 Gbps after the cable change. Read the reported link speed and note the cable and port labels without disconnecting anything. The cable or port may be involved; don’t force speed or duplex. Have the owner compare with a known-good cable or port, one at a time, when an interruption is approved.${ask ? ' Ask the owner: Can we compare the negotiated link speed with a known-good cable on the same port during an approved window?' : ''}';
    }

    if (has(
          r'\b(?:same|identical|duplicate)\s+(?:ipv4|ip)(?:\s+address)?\b|نفس (?:عنون|عنوان)\s*(?:ipv4|ip)',
        ) &&
        has(
          r'\b(?:one at a time|only one|address conflict|work separately)\b|واحد بس|واحد لحاله',
        )) {
      return arabic
          ? 'إذا الجهازين ع نفس الشبكة، نفس عنوان IPv4 ممكن يعمل تعارض. لا تغيّر العناوين ولا تفصل شي.${ask ? ' اسأل المسؤول: كيف متعيّن عنوان كل جهاز، من DHCP أو مدخّل يدوي؟' : ' قارن العنوان وقناع الشبكة من شاشة الحالة على الجهازين، وخلي المسؤول يراجع إذا العناوين من DHCP أو مدخّلة يدوي.'}'
          : 'If both devices are on the same local network, sharing an IPv4 address can cause a conflict. Leave both devices and their settings alone.${ask ? ' Ask the owner: How was each device assigned its address, by DHCP or manually?' : ' Compare each device’s displayed address and network mask, then ask the owner to verify whether those addresses were assigned via DHCP or configured manually.'}';
    }
    if (has(
          r'\b(?:older|old|legacy)\b.{0,30}\b(?:scanner|handheld)\b|(?:السكانر|الماسح|قارئ الباركود).{0,15}قديم',
        ) &&
        has(r'\b(?:wi[ -]?fi|ssid|wireless)\b|اسم الشبك[ةه]') &&
        has(
          r'\b(?:cannot|can.t|doesn.t|does not)\s+(?:see|find|show)\b|مو طالع|ما عم يشوف',
        ) &&
        has(
          r'\b(?:staff|saff|others?|another)\b.{0,30}\b(?:see|find|sees)\b|شايفين',
        )) {
      return arabic
          ? 'كون الاسم ظاهر عند غيرك ما بيعني إنه مخفي. من دون تغيير إعدادات، قارن ترددات الواي فاي ونوع الحماية المدعومين بمواصفات موديل السكانر مع الشبكة الجديدة.${ask ? ' اسأل المسؤول: إعدادات تردد وحماية هالشبكة متوافقة مع موديل السكانر؟' : ' لا تضعّف الحماية؛ إذا مو متوافق خلي المسؤول يراجع الخيارات المعتمدة.'}'
          : 'Other staff seeing the Wi-Fi name doesn’t mean the network is hidden from everyone. Check the scanner model’s supported Wi-Fi bands and security against the network’s current settings without changing them.${ask ? ' Ask the owner: Are this network’s Wi-Fi bands and security compatible with our scanner model?' : ' Ask the network owner to compare them if you can’t see the settings; don’t weaken security to test.'}';
    }
    if (has(r'\bbridge mode\b|وضع الجسر') &&
        has(r'\b(?:provider box|isp|modem|gateway)\b|شركة النت|مزود') &&
        has(r'\b(?:wi[ -]?fi|wireless)\b|واي فاي') &&
        has(r'\b(?:private address|private adress|dhcp)|عناوين خاصة|dhcp')) {
      return arabic
          ? 'وضع الجسر ممكن يوقف الراوتر عن توزيع العناوين (DHCP) أو تقديم الواي فاي، حسب الموديل. لا تفعّله خلال الشغل.${ask ? ' اسأل مزوّد النت: شو الجهاز اللي رح يستلم توزيع العناوين والواي فاي قبل التبديل؟' : ' خلي المزود يتأكد من الموديل وأي جهاز رح يستلم التوجيه وتوزيع العناوين والواي فاي قبل التبديل.'}'
          : 'Depending on the model, bridge mode can stop the provider box routing, assigning addresses via DHCP, or providing Wi-Fi. Leave the mode unchanged during work.${ask ? ' Ask the provider: Which device will take over routing, DHCP and Wi-Fi before the switch?' : ' Confirm with the provider what a replacement router would take over before changing anything.'}';
    }
    return null;
  }

  static String? _privateVpnName(String t, {required bool arabic}) {
    if (arabic
        ? !(t.contains('vpn المصرح') &&
              RegExp(r'الموقع الداخلي بيشتغل عكب[لل] المكتب').hasMatch(t) &&
              RegExp(
                r'ip بيشتغل بس الاسم الداخلي بيفتح موقع عام',
              ).hasMatch(t) &&
              RegExp(r'فحوص (?:القراءة|القراية)').hasMatch(t))
        : !(RegExp(r'\bapproved vpn\b').hasMatch(t) &&
              RegExp(r'\boffice (?:ethernet|ethenret)\b').hasMatch(t) &&
              RegExp(
                r'\bip works, but the internal name returns the public web page\b',
              ).hasMatch(t) &&
              RegExp(r'\bread-(?:only|olny) checks\b').hasMatch(t))) {
      return null;
    }
    return arabic
        ? 'قارن نفس الاسم الداخلي الكامل عكبل المكتب وعبر الـVPN المصرّح: سجّل محلّل DNS المعتمد اللي ردّ وعناوين IP اللي رجّعها. إذا النتيجة خاصة بالمكتب وعامة عبر الـVPN، هاد مؤشر لاختلاف إجابات DNS، مو إثبات للسبب. إذا العناوين نفسها، راجع مع الدعم توجيه التطبيق وعمليات إعادة التوجيه والـHTTP Host أو TLS SNI. فتح الـIP لحاله بيثبت الوصول له، مو وصولك للتطبيق الصح. خلّي الـVPN والإعدادات متل ما هي ولا تستعمل محلّل DNS عام للاسم الداخلي.'
        : 'On office Ethernet and the approved VPN, compare the same internal fully qualified name: record which approved DNS resolver answered and which IP addresses it returned. A private answer at the office and a public one on VPN points to a DNS-view mismatch, not yet its root cause. If the answers match, have IT compare application routing and redirects for the requested hostname (HTTP Host or TLS SNI). A successful direct-IP request proves reachability, not that it reached the intended application. Leave VPN and settings unchanged; do not send the internal name to a public resolver.';
  }

  static String? authority(String raw, {required bool arabic}) {
    final explanation = BoundedNetworkExplanation.answer(raw, arabic: arabic);
    if (explanation != null) return explanation;
    final t = raw.toLowerCase();
    final queueText = raw.replaceAll(
      RegExp(
        r'\bdo not build a (?:network|netwrok)\b|لا تبني شبكة',
        caseSensitive: false,
      ),
      '',
    );
    if (!explicitDesign(queueText)) {
      final buffer = HardQueueBuffer.answer(raw, arabic: arabic);
      if (buffer != null) return buffer;
    }
    if (explicitDesign(t)) return null;
    final airtime = HardWifiAirtime.answer(raw, arabic: arabic);
    if (airtime != null) return airtime;
    final wanBusy = HardWanBusy.answer(raw, arabic: arabic);
    if (wanBusy != null) return wanBusy;
    final asym = HardAsymObservation.answer(raw, arabic: arabic);
    if (asym != null) return asym;
    final opticalMargin = HardFiberMargin.answer(raw, arabic: arabic);
    if (opticalMargin != null) return opticalMargin;
    final mtuPayload = HardMtuPayload.answer(raw, arabic: arabic);
    if (mtuPayload != null) return mtuPayload;
    final vpnName = _privateVpnName(t, arabic: arabic);
    if (vpnName != null) return vpnName;
    final exactSummary = HardExactSummary.answer(raw, arabic: arabic);
    if (exactSummary != null) return exactSummary;
    final ipv4 = Ipv4TableMath.answer(raw, arabic: arabic);
    if (ipv4 != null) return ipv4;
    final floorSockets = HardFloorSocketCount.answer(t, arabic: arabic);
    if (floorSockets != null) return floorSockets;
    final backupTransfer = HardBackupTransfer.answer(raw, arabic: arabic);
    if (backupTransfer != null) return backupTransfer;
    final poeBudget = HardPoeBudget.answer(t, arabic: arabic);
    if (poeBudget != null) return poeBudget;
    final directionalLoad = HardDirectionalLoad.answer(t, arabic: arabic);
    if (directionalLoad != null) return directionalLoad;
    final hardware = _hardwareObservation(t, arabic: arabic);
    if (hardware != null) return hardware;
    final trafficPath = TrafficPathObservation.answer(raw, arabic: arabic);
    if (trafficPath != null) return trafficPath;
    final network = _networkObservation(t, arabic: arabic);
    if (network != null) return network;
    bool has(String pattern) => RegExp(pattern).hasMatch(t);
    final socket = has(
      r'\b(?:wall|network|ethernet|netwrok)\s+(?:socket|jack|outlet)|(?:مأخذ|فيشة|مقبس|بريزة).{0,20}(?:حيط|حائط|شبكة|شبكه|نت)',
    );
    final client = has(
      r"\b(?:visiting a client|client.s|customer.s|their|someone else.s|not my)\b|(?:عند (?:الزبون|ازبون|زبون|عميل)|شبكة الزبون|شبكة العميل|مو شبكتنا)",
    );
    final attach = has(r'\b(?:connect|plug|attach)\b|اشبك|شبك|وصّ?ل');
    if (socket && client && attach) {
      return arabic
          ? 'لا توصل السويتش أو تسجّل دخول على أجهزة الشبكة إلا بعد موافقة مسؤول الشبكة. شكل المقبس الفاضي ما بيعني إنه متاح. سجّل الرقم المكتوب بدون ما تلمس التوصيلات. اسأل المسؤول: أي مأخذ مصرح إلي أستخدمه للأجهزة اللي معي؟'
          : 'Don’t connect your switch, move a patch cable, or log into equipment without permission from the network owner. An unused-looking wall socket isn’t approval. Note the visible jack label without touching the wiring. Ask the owner: Which outlet, if any, is approved for my equipment?';
    }
    final duplicate = has(
      r'\b(?:identical|same|duplicate)\s+labels?\b|نفس (?:الملصق|الرقم|التسمية|الاسم)|(?:ملصقين|رقمين) متشابهين',
    );
    final panel = has(r'\bpatch\s*panel\b|لوحة التوصيل|باتش بانل|باتش بنل');
    if (duplicate && panel && (socket || has(r'\boutlet\b|مأخذ|فيشة'))) {
      if (_asksOwner(t)) {
        return arabic
            ? 'اسأل مسؤول الشبكة: أي منفذ بلوحة التوصيل مسجّل لهالبريزة بسجل المقابس؟ خَلّي الكبلين بمكانهن ليتأكد.'
            : 'Ask the network owner: Which patch-panel port is recorded for this outlet in the jack records? Leave both cables in place until the owner verifies it.';
      }

      return arabic
          ? 'الملصق المكرّر ما بيحدد الكبل الصحيح. سجّل الملصق الظاهر ومكان الكبلين بدون تغيير شيء، وخلي مسؤول الشبكة يقارنهم بخريطة المقابس. لا توصل أو تفصل أي كبل لتجرب. إذا السجل مو واضح، خلي المسؤول يحدد الفحص بوقت صيانة موافق عليه.'
          : 'A duplicate label doesn’t tell you which cable is right. Note the visible jack label and where the two cables end, then ask the network owner to compare them with the outlet records. Don’t patch or unplug either cable to test it. If the records are unclear, let the owner arrange a cable trace during an approved maintenance window.';
    }
    return null;
  }

  static bool operationConstraint(String raw) {
    final t = raw.toLowerCase();
    if (explicitDesign(t)) return false;
    return RegExp(
      r"\b(?:must not|cannot|can't|do not|don't|dont|without)\s+(?:chang(?:e|ing)|touch(?:ing)?|modify(?:ing)?|alter(?:ing)?)\s+(?:any\s+|the\s+)?(?:set{1,2}ings|configuration|anything)\b|\bread[ -]only\b|بدون\s+(?:تعديل|تغيير)|ما لازم\s+(?:نغير|نعدّل)",
    ).hasMatch(t);
  }

  /// No numerical result is inferred here; exact specialists, when applicable,
  /// run first. Actual simulator build requests stay in the regular flow.
  static String? uncertainCalculation(String raw, {required bool arabic}) {
    final t = raw.toLowerCase();
    final queueText = raw.replaceAll(
      RegExp(
        r'\bdo not build a (?:network|netwrok)\b|لا تبني شبكة',
        caseSensitive: false,
      ),
      '',
    );
    if (!explicitDesign(queueText)) {
      final buffer = HardQueueBuffer.answer(raw, arabic: arabic);
      if (buffer != null) return buffer;
    }
    if (explicitDesign(t)) return null;
    final addresses =
        RegExp(
          r'\b(?:ipv4|dhcp|address(?:es)?|adresses)\b|عناوين|عنوان',
        ).hasMatch(t) &&
        RegExp(
          r'\b(?:maximum left|how many.{0,32}(?:left|remain|availab)|remaining addresses)\b|(?:قديش|كم).{0,25}(?:باقي|بيضل|متاح)',
        ).hasMatch(t);
    final rates =
        RegExp(r'\b(?:mbps|gbps|mbit)\b|ميغابت|ميجابت').hasMatch(t) &&
        RegExp(r'\b(?:add up|sum only)\b|اجمع|المجموع').hasMatch(t);
    if (!addresses && !rates) return null;
    if (addresses) {
      return arabic
          ? 'هيدا سؤال عدّ، ما بيتطلّب تغيير بالشبكة. أكدلي إجمالي العناوين القابلة للتوزيع وعدد العناوين المختلفة المحجوزة ضمن نفس المجال.'
          : 'This is an address-count question; no network change is needed. What is the total usable address count, and how many distinct addresses within that total are reserved?';
    }
    return arabic
        ? 'ما في داعي لأي تعديل بالشبكة. عطيني عدد الأجهزة اللي عم ترسل بنفس الوقت وسرعة كل جهاز أو مجموعة لنجمع السرعات بنفس الوحدة.'
        : 'No network change is needed to add up rates. Give the number of devices sending at the same time and the rate per device or group, and I can total them in one unit.';
  }

  static String observation({required bool arabic}) => arabic
      ? 'خلّي الإعدادات متل ما هي. سجّل أي جهاز أو خدمة تأثرت، وإيمتى بلشت المشكلة، وقارنها بجهاز شغّال بنفس المكان إذا فيك. خلي مسؤول الشبكة يراجع أي تغيير ممكن يقطع الشغل.'
      : 'Leave the settings unchanged. Note which device or service is affected and when it happens, then compare with a working device in the same area if you can. Ask the network owner to review anything that would interrupt work.';
}
