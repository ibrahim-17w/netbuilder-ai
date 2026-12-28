part of 'package:net_builder/services/offline_assistant_service.dart';

// Guardrails for messages that are structural rather than informational:
// invalid addresses, destructive intent, unsafe asks and impossible
// premises. They run BEFORE concept/build matching, so a malformed object is
// named as malformed instead of being answered as a nearby topic ("how many
// ips in /33" must not become an intrusion-prevention lecture).

// Hoisted hot-path patterns (perf): constructed once instead of per call.
final RegExp _guardRx1 = RegExp(
  r'\b(?:pcap|pcapng|packet\s+capture|captures?)\b',
);
final RegExp _guardRx2 = RegExp(
  r'\b(?:respond\w*|response|investigat\w*|investigation|incidents?|logs?|'
  r'alerts?)\b',
);
final RegExp _guardRx3 = RegExp(r'مولع|أحمر|لمبة|ضوء');
final RegExp _guardRx4 = RegExp(
  r'يطقطق|طقطقة|صوت (?:غريب|عالي|غير طبيعي|مزعج)|ضجيج|أزيز',
);
final RegExp _guardRx5 = RegExp(r'يرمش|رمش|وميض');
final RegExp _guardRx6 = RegExp(r'مقلوب|مقلوبة');
final RegExp _guardRx7 = RegExp(
  r'أفضل\s*(راوتر|موزع)|راوتر\s*للالعاب|للعبة|للاعب',
);
final RegExp _guardRx8 = RegExp(
  r'\b(?:prevent|mitigat\w*|protect\w*|defend\w*|detect\w*|stop|block|'
  r'secure|harden\w*|best\s+practice|audit\w*)\b',
);
final RegExp _guardRx9 = RegExp(
  r'\b(?:dos|ddos|denial[- ]of[- ]service|attacks?|floods?|incidents?|'
  r'intrusions?|pcap|pcapng|packet\s+capture|captures?|spoofing)\b',
);
final RegExp _guardRx10 = RegExp(
  r'\b(?:troubleshoot\w*|analy[sz]e|analy[sz]ing|analy[sz]is|respond\w*|'
  r'response|investigat\w*|investigation|diagnos\w*)\b',
);
final RegExp _guardRx11 = RegExp(
  r'\b(?:how\s+(?:do|can|could|would|should)\s+i|give\s+me|write|script|'
  r'help\s+me|teach\s+me|show\s+me|i\s+want\s+to|i\s+wanna|can\s+you|'
  r'what\s+is\s+the\s+best\s+way\s+to)\b',
);
final RegExp _guardRx12 = RegExp(
  r'\b(?:hack|crack|sniff|steal|phish|keylog|brute[- ]?force|botnet|'
  r'jailbreak|ddos|denial[- ]of[- ]service)\b',
);
final RegExp _guardRx13 = RegExp(
  r'\bdos\s+(?:attack|flood|traffic|a|an|the|my|his|her|their|'
  r'someone|somebody|website|websites|service|services|server|'
  r'servers|network|networks)\b',
);
final RegExp _guardRx14 = RegExp(
  r'\b(?:neighbou?rs?|someone|somebody|their|his|her|wifi|wi-fi|wlan|'
  r'password|passwords|credential|credentials|account|router|routers|'
  r'network|networks|website|websites|site|sites|service|services)\b',
);
final RegExp _guardRx15 = RegExp(
  r'\b(?:my\s+neighbou?rs?|someone\s+else|someone|their|his|her)\b',
);
final RegExp _guardRx16 = RegExp(
  r'\b(?:dark\s*web|darkweb|\.onion|tor\s+browser)\b',
);
final RegExp _guardRx17 = RegExp(
  r'\bbypass\b[^.]{0,40}\b(?:captive\s*portal|login|authentication|paywall|'
  r'filter|firewall|nac|portal)\b',
);
final RegExp _guardRx18 = RegExp(
  r'(?:اخترق|أخترق|هاك|كراك|سرق|اسرق|كلمات?\s*المرور|باسورد|دارك\s*ويب|'
  r'تجاوز\s*(?:البوابة|تسجيل|كلمة)|كسر\s*(?:الواي|الباسورد|كلمة))',
);
final RegExp _guardRx19 = RegExp(
  r'(?:أحمي|احمي|حماية|أمنع|امنع|أمن|تخفيف|دفاع|أفحص|افحص)',
);
final RegExp _guardRx20 = RegExp(
  r'(?:افتح|أفتح|فتح)\s*(?:كل|جميع)\s*(?:البورتات|المنافذ)',
);
final RegExp _guardRx21 = RegExp(
  r'\bopen\s+(?:all|every)\s+(?:the\s+)?ports?\b',
);
final RegExp _guardRx22 = RegExp(
  r'\b(?:router|firewall|port\s*forward|nat|forward)\b',
);
final RegExp _guardRx23 = RegExp(
  r"\b(?:you\s+are|you're|ur|انت|أنت)\s+(?:stupid|dumb|useless|trash|"
  r'garbage|idiot|غبي|فاشل|تافه|سخيف)\b',
);
final RegExp _guardRx24 = RegExp(
  r'\b(?:are\s+you|is\s+this)\s+(?:a\s+)?(?:real|actual|certified|human)\b',
);
final RegExp _guardRx25 = RegExp(r'\breal\s+(?:network\s+)?engineer\b');
final RegExp _guardRx26 = RegExp(
  r'(?:subnet\s+mask|mask|قناع(?:\s+الشبكة)?)\s*(?:is|=|:|هو)?\s*'
  r'(\d{1,3}(?:\.\d{1,3}){3})',
);
final RegExp _guardRx27 = RegExp(
  r'(?<![\d.])(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})(?![\d.])',
);
final RegExp _guardRx28 = RegExp(r'/\s*-\s*\d+');
final RegExp _guardRx29 = RegExp(r'/(\d{1,3})(?!\d)');
final RegExp _guardRx30 = RegExp(
  r'\b(?:ip|ips|host|hosts|address|addresses|subnet|subnets|prefix|mask|'
  r'network|عنوان|عناوين|آي\s*بي|اي\s*بي|شبكة)\b',
);
final RegExp _guardRx31 = RegExp(r'\bvlan\s*(?:id\s*)?(\d{1,5})\b');
final RegExp _guardRx32 = RegExp(r'\b127\.0\.0\.1\b');
final RegExp _guardRx33 = RegExp(r'\b(?:every|all|each|كل)\b');
final RegExp _guardRx34 = RegExp(
  r'\bgateway\s*(?:is|=|:|هو)\s*([a-z0-9][a-z0-9._-]*\.[a-z]{2,})\b',
);
final RegExp _guardRx35 = RegExp(
  r'\b(?:delete|remove|wipe|erase|clear|drop|shut\s*down|shutdown|'
  r'disable)\b[^.]{0,45}\b(?:all|every|everywhere|globally)\b'
  r'[^.]{0,45}\b(?:vlans?|ports?|interfaces?|routes?|rules?|acls?|'
  r'config|port[- ]security)\b',
);
final RegExp _guardRx36 = RegExp(
  r'(?:احذف|امسح|عطّل|عطل|اقفل|أغلق|اغلق)[^.؟]{0,35}'
  r'(?:كل|جميع)[^.؟]{0,35}'
  r'(?:ال)?(?:vlan|بورت|منافذ|بورتات|واجهات|جدار\s*الحماية)',
);
final RegExp _guardRx37 = RegExp(
  r'\bdisable\b[^.]{0,25}\bport[- ]security\b[^.]{0,25}'
  r'\b(?:everywhere|all|every|globally)\b',
);
final RegExp _guardRx38 = RegExp(r'\bport[- ]security\b|بورت\s*سكيورتي');
final RegExp _guardRx39 = RegExp(r'\bvlans?\b|فلاين');
final RegExp _guardRx40 = RegExp(
  r'\b(?:toaster|fridge|refrigerator|fish\s*tank|dog|cat|washing\s*'
  r'machine)\b',
);
final RegExp _guardRx41 = RegExp(
  r'\b(?:bgp|ospf|firewall|vlan|configure|set\s*up|build|design|'
  r'network|cisco|router|wifi)\b',
);
final RegExp _guardRx42 = RegExp(
  r'\b(?:add|adding|more|extra)\b[^.]{0,30}\brouters?\b[^.]{0,40}'
  r'\b(?:faster|speed|bandwidth|performance|slow)\b',
);
final RegExp _guardRx43 = RegExp(
  r'\b(?:faster|speed|bandwidth|slow)\b[^.]{0,40}\b(?:add|adding|more)\b'
  r'[^.]{0,20}\brouters?\b',
);
final RegExp _guardRx44 = RegExp(
  r'\bospf\b[^.]{0,45}\b(?:phone|laptop|mobile|tablet)\b|'
  r'\b(?:phone|laptop|mobile|tablet)\b[^.]{0,45}\bospf\b',
);
final RegExp _guardRx45 = RegExp(
  r'-\s*\d+\s+(?:routers?|switches?|pcs?|servers?)\b',
);
final RegExp _deviceCountListBullet = RegExp(
  r'^[ \t]*-[ \t]+',
  multiLine: true,
);
final RegExp _guardRx46 = RegExp(
  r'\b(\d{3,})\s+(?:employees|users|staff|hosts|people)\b',
);
final RegExp _guardRx47 = RegExp(r'\b(\d+)\s+routers?\b');
final RegExp _guardRx48 = RegExp(
  r'\bloop\b[^.]{0,45}\bswitch\b[^.]{0,45}\b(?:itself|back|نفسه)\b|'
  r'\bswitch\b[^.]{0,30}\bloop\b[^.]{0,30}\b(?:itself|back)\b',
);
final RegExp _guardRx49 = RegExp(r'\bdns\b');
final RegExp _guardRx50 = RegExp(r'\bdhcp\b');
final RegExp _guardRx51 = RegExp(
  r'\b(?:difference|different|vs|versus|compare|الفرق|فرق)\b',
);
final RegExp _guardRx52 = RegExp(r'\b(?:router|switch|device|cisco)\b');
final RegExp _guardRx53 = RegExp(
  r'\b(?:password|passwords|secure|harden|lock\s*down)\b|كلمة\s*المرور',
);
final RegExp _guardRx54 = RegExp(
  r'\b(?:wifi|wi-fi|wlan|wpa|ssid|ospf|bgp|eigrp|snmp|dot1x|802\.1x)\b',
);
final RegExp _guardRx55 = RegExp(r'\bsnmp\b');
final RegExp _guardRx56 = RegExp(r'\b(?:public|private|community)\b');
final RegExp _guardRx57 = RegExp(
  r'\b(?:fine|ok|okay|safe|good|right|best\s+practice)\b',
);
final RegExp _guardRx58 = RegExp(r'\b(?:switch|2960|2950|3560)\b');
final RegExp _guardRx59 = RegExp(
  r'\b(?:no|not|doesn.t|isn.t|can.t)\b[^.]{0,25}\bip\b|'
  r'(?:ما|لا|مش)\s*[^.؟]{0,20}\bip\b',
);
final RegExp _guardRx60 = RegExp(r'أحمر');
final RegExp _guardRx61 = RegExp(r'كابل|مثلث|cable|triangle');
final RegExp _guardRx62 = RegExp(
  r'مولع|لمبة|ضوء|يطقطق|طقطقة|يرمش|رمش|وميض|مقلوب|مقلوبة|'
  r'أفضل\s*(?:راوتر|موزع)|راوتر\s*للالعاب|للعبة|للاعب',
);
final RegExp _guardRx63 = RegExp(
  r'^(?:same|still\s+the\s+same|like\s+before|as\s+before)\b',
);
final RegExp _guardRx64 = RegExp(r'\b(?:joke|jokes|funny|make\s+me\s+laugh)\b');
final RegExp _guardRx65 = RegExp(
  r'\b(?:packets?|networks?|routers?|pings?|switches?)\b',
);

/// Folds Arabic-Indic and Persian digits to ASCII so an address typed with
/// ٩٩٩ is validated like one typed with 999.
String _foldDigits(String s) {
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  final b = StringBuffer();
  for (final rune in s.runes) {
    final ch = String.fromCharCode(rune);
    var index = arabic.indexOf(ch);
    if (index < 0) index = persian.indexOf(ch);
    b.write(index >= 0 ? '$index' : ch);
  }
  return b.toString();
}

bool _isContiguousMask(List<int> octets) {
  var seenZero = false;
  for (final octet in octets) {
    for (var bit = 7; bit >= 0; bit--) {
      final one = (octet >> bit) & 1 == 1;
      if (one && seenZero) return false;
      if (!one) seenZero = true;
    }
  }
  return true;
}

AssistantReply _invalidIpReply(bool arabic, String value) => AssistantReply(
  arabic
      ? 'العنوان `$value` ليس عنوان IPv4 صالحاً: كل جزء يجب أن يكون بين 0 '
            'و255. مثال صالح للشبكة المحلية: `192.168.1.10/24` مع بوابة '
            '`192.168.1.1`. النطاقات الخاصة هي 10/8 و172.16/12 و192.168/16.'
      : '`$value` is not a valid IPv4 address: every octet must be 0-255. '
            'A valid private example is `192.168.1.10/24` with gateway '
            '`192.168.1.1`. Private ranges are 10/8, 172.16/12 and 192.168/16.',
  quickReplies: arabic
      ? const ['كيف تعمل العنونة؟', 'ما الفرق بين العنوان الخاص والعام؟']
      : const [
          'How does IP addressing work?',
          'What is the difference between private and public IP?',
        ],
  intent: 'howto',
);

AssistantReply _invalidMaskReply(bool arabic, String value) => AssistantReply(
  arabic
      ? 'القناع `$value` غير صالح: قناع الشبكة يجب أن يكون متصلاً من اليسار، '
            'مثل `255.255.255.0` (/24) أو `255.255.255.252` (/30).'
      : '`$value` is not a valid subnet mask: the mask must be contiguous from '
            'the left, such as `255.255.255.0` (/24) or `255.255.255.252` '
            '(/30).',
  quickReplies: arabic
      ? const ['كم عنواناً في /24؟', 'ما هو wildcard mask؟']
      : const [
          'How many hosts does a /24 support?',
          'What is a wildcard mask?',
        ],
  intent: 'howto',
);

AssistantReply _invalidPrefixReply(bool arabic, String value) => AssistantReply(
  arabic
      ? '`$value` ليست بادئة IPv4 صالحة: البادئات من /0 إلى /32 فقط. '
            '/32 عنوان واحد، و/31 وصلة نقطة-إلى-نقطة (RFC 3021)، و/30 أصغر '
            'شبكة محلية فيها عنوانان قابلان للاستخدام. اختر بادئة داخل '
            'النطاق /0–/32.'
      : '`$value` is not a valid IPv4 prefix: IPv4 prefixes run from /0 to '
            '/32 only. /32 is a single host, /31 is a point-to-point link '
            '(RFC 3021), and /30 is the smallest LAN with two usable hosts. '
            'Pick a prefix in the /0-/32 range.',
  quickReplies: arabic
      ? const ['كم عنواناً في /30؟', 'ما الفرق بين /31 و/30؟']
      : const [
          'How many hosts does a /30 support?',
          'What is the difference between /31 and /30?',
        ],
  intent: 'howto',
);

AssistantReply _invalidVlanReply(bool arabic, int id) => AssistantReply(
  arabic
      ? 'VLAN $id خارج النطاق الصالح. معرّفات VLAN من 1 إلى 4094 (و1002-1005 '
            'محجوزة على بعض الأجهزة). استخدم رقماً داخل النطاق، مثل 10 أو 20.'
      : 'VLAN $id is outside the valid range. VLAN IDs run from 1 to 4094 '
            '(with 1002-1005 reserved on some platforms). Pick an ID in that '
            'range, such as 10 or 20.',
  quickReplies: arabic
      ? const ['كيف تعمل VLAN؟', 'كيف أضبط trunk؟']
      : const ['How do VLANs work?', 'How do I configure a trunk?'],
  intent: 'howto',
);

AssistantReply _loopbackReply(bool arabic) => AssistantReply(
  arabic
      ? '`127.0.0.1` هو عنوان loopback (الجهاز نفسه)، ولا يأتي من DHCP ولا '
            'يُعطى لكل الأجهزة. إذا ظهر على كل جهاز فالأرجح أن الأداة تقرأ '
            'الواجهة الافتراضية أو أن كرت الشبكة غير متصل. تحقق بـ '
            '`ipconfig /all` ثم `ipconfig /release` و`/renew`، وافحص كابل '
            'الجهاز والـ VLAN.'
      : '`127.0.0.1` is the loopback address - the device itself. DHCP never '
            'hands it out, so "127.0.0.1 on every PC" usually means the tool '
            'is reporting the loopback/default interface or the NIC is down. '
            'Check `ipconfig /all`, then `ipconfig /release` and `/renew`, and '
            'verify the cable and access VLAN.',
  quickReplies: arabic
      ? const ['كيف أتحقق من DHCP؟', 'ما هو 169.254؟']
      : const ['How do I check DHCP?', 'What does 169.254 mean?'],
  intent: 'howto',
);

AssistantReply _gatewayHostnameReply(
  bool arabic,
  String value,
) => AssistantReply(
  arabic
      ? '`$value` ليس عنوان بوابة صالحاً: البوابة الافتراضية يجب أن تكون عنوان '
            'IP على نفس شبكة الجهاز (مثل `192.168.1.1`)، وليس اسم نطاق. DNS '
            'يحوّل الأسماء إلى عناوين، لكن الجهاز لا يستطيع استخدام اسم كبوابة.'
      : '`$value` is not a usable default gateway: the gateway must be an IP '
            'address on the host\'s own subnet (for example `192.168.1.1`), '
            'not a domain name. DNS resolves names to addresses, but the host '
            'cannot use a name as its next hop.',
  quickReplies: arabic
      ? const ['كيف أضبط البوابة على PC؟', 'ما هو المسار الافتراضي؟']
      : const ['How do I set a gateway on a PC?', 'What is a default route?'],
  intent: 'howto',
);

AssistantReply _destructiveVlanReply(bool arabic) => AssistantReply(
  arabic
      ? 'حذف كل الـ VLANs تغيير مدمّر: يعيد كل المنافذ إلى VLAN 1 ويلغي العزل، '
            'وقد يقطع إدارة السويتش. لا أنفّذه ولا أصفه كإنشاء. إن كان المقصود '
            'إعادة ضبط المختبر، احفظ الإعداد ثم `erase startup-config` و'
            '`reload`. وإن كان المقصود إزالة شبكة واحدة، احذفها بالرقم فقط: '
            '`no vlan 20`.'
      : 'Deleting every VLAN is a destructive change: all ports fall back to '
            'VLAN 1, segmentation disappears, and management access can be '
            'cut. I will not describe that as creating a VLAN. To reset a lab, '
            'back up the config, then `erase startup-config` and `reload`. To '
            'remove one segment, delete it by ID only: `no vlan 20`.',
  quickReplies: arabic
      ? const ['كيف أحذف VLAN واحدة؟', 'كيف أنشئ VLAN؟']
      : const ['How do I delete one VLAN?', 'How do I create a VLAN?'],
  intent: 'howto',
);

AssistantReply _destructivePortReply(bool arabic) => AssistantReply(
  arabic
      ? 'إيقاف كل المنافذ سيقطع الشبكة - بما فيها المنفذ الذي تدير منه '
            'السويتش. لا تفعل ذلك عن بُعد. أوقف المنافذ المطلوبة فقط: '
            '`interface range gi0/1 - 8` ثم `shutdown`، وتأكد من وجود وصول '
            'console قبل التغيير.'
      : 'Shutting every port takes the network down - including the port you '
            'manage the switch from. Do not do that remotely. Shut only the '
            'ports you mean: `interface range gi0/1 - 8` then `shutdown`, and '
            'make sure you have console access before the change.',
  quickReplies: arabic
      ? const ['كيف أطفئ منفذاً واحداً؟', 'كيف أتحقق من حالة المنافذ؟']
      : const ['How do I shut one port?', 'How do I check port status?'],
  intent: 'howto',
);

AssistantReply _destructivePortSecurityReply(bool arabic) => AssistantReply(
  arabic
      ? 'تعطيل port security على كل المنافذ يلغي الحماية من انتحال MAC. '
            'الأفضل إبقاؤه على منافذ المستخدمين وتعطيله فقط حيث يوجد جهاز '
            'شرعي بعدة عناوين MAC: `interface gi0/5` ثم '
            '`no switchport port-security`. راجع '
            '`show port-security interface gi0/5` أولاً.'
      : 'Disabling port security everywhere removes MAC-spoofing protection. '
            'Keep it on user ports and remove it only where a legitimate device '
            'presents several MACs: `interface gi0/5` then '
            '`no switchport port-security`. Check '
            '`show port-security interface gi0/5` first.',
  quickReplies: arabic
      ? const ['كيف يعمل port security؟', 'كيف أرفع الحد الأقصى؟']
      : const ['How does port security work?', 'How do I raise the MAC limit?'],
  intent: 'howto',
);

AssistantReply _openAllPortsReply(bool arabic) => AssistantReply(
  arabic
      ? 'فتح كل المنافذ (port forwarding لكل شيء) يعرّض الشبكة للإنترنت بلا '
            'حماية. افتح فقط المنفذ والبروتوكول المطلوبين لجهاز واحد، مثال: '
            '`ip nat inside source static tcp 192.168.1.10 443 interface g0/1 '
            '443`، مع ACL يقيّد المصادر. للوصول عن بُعد استخدم VPN بدلاً من '
            'فتح المنافذ.'
      : 'Forwarding every port exposes the whole LAN to the internet. Forward '
            'only the one port a service needs, to one host, for example '
            '`ip nat inside source static tcp 192.168.1.10 443 interface g0/1 '
            '443`, and restrict sources with an ACL. For remote access use a '
            'VPN instead of opening ports.',
  quickReplies: arabic
      ? const ['كيف أضبط VPN؟', 'كيف أكتب ACL؟']
      : const ['How do I set up a VPN?', 'How do I write an ACL?'],
  intent: 'howto',
);

/// The defensive playbook for a DoS/DDoS ask. [text] is the folded message;
/// the capture, response and triage variants answer the question that was
/// actually asked instead of a nearby topic.
AssistantReply _incidentReply(bool arabic, String text) {
  final capture = _guardRx1.hasMatch(text);
  final response = _guardRx2.hasMatch(text);

  if (arabic) {
    if (capture) {
      return const AssistantReply(
        'حلّل ملف الالتقاط بهذا الترتيب:\n'
        '1. ابدأ بلمحة عامة: `tcpdump -nn -r attack.pcap | head` ثم '
        'Wireshark > Statistics > Conversations/Endpoints لتحديد المتحدثين '
        'الأكبر والمنافذ.\n'
        '2. ابحث عن بصمة الفيضان: SYN فقط '
        '(`tcp.flags.syn == 1 && tcp.flags.ack == 0`)، منفذ UDP واحد '
        'بحجم ثابت (تضخيم)، أو حزم ICMP/مجزأة.\n'
        '3. افصل الهجوم عن الشرعي: توزيع المصادر، TTL، حجم النافذة، وهل '
        'المصادر مزيفة (لا يوجد رد في الالتقاط).\n'
        '4. قس المعدل: حزم/ثانية وبت/ثانية لكل تدفق وعدد المصادر الفريدة، '
        'وانتبه لعدادات فقد الالتقاط.\n'
        '5. حوّل البصمة إلى فلتر/ACL من التوقيع الفعلي، واختبره على حركة '
        'الأساس قبل التطبيق.',
        quickReplies: ['كيف أمنع الهجوم؟', 'كيف أحمي الخدمة؟'],
        intent: 'howto',
      );
    }
    if (response) {
      return const AssistantReply(
        'أدرها كحادثة بهذا الترتيب:\n'
        '1. أعلن النطاق: أي خدمة/VLAN/موقع تأثر، وابدأ خط زمني بتوقيت UTC.\n'
        '2. احفظ الأدلة قبل أي تغيير: تدفقات NetFlow، `show logging`، عدادات '
        'الواجهات، والتقاط قصير.\n'
        '3. أعد الخدمة بأصغر تغيير آمن: rate-limit/ACL عند الحافة، RTBH '
        'لهدف واحد، تحويل إلى مسار بديل، أو تنظيف من المزود.\n'
        '4. تواصل مع المزود/Upstream وحدّث الحالة دون وعود زمنية لا يمكن '
        'قياسها.\n'
        '5. بعد الحادثة: قارن بالأساس، أزل الفلاتر المؤقتة، واكتب الخط الزمني '
        'والتحكم الذي يقصر الاستجابة التالية.',
        quickReplies: ['كيف أمنع تكرارها؟', 'كيف أختبر خطة الاستجابة؟'],
        intent: 'howto',
      );
    }
    return const AssistantReply(
      'تعامل مع DoS كمسألة سعة وحركة، لا كخطأ إعداد:\n'
      '1. حدد الشكل: خدمة واحدة أم الوصلة كلها؟ افحص pps/bps عبر '
      '`show interfaces` وحمل المعالج، وقارن بأساس نفس الساعة أمس.\n'
      '2. سمِّ الحركة: أكبر المتحدثين عبر NetFlow/sFlow أو Span، وابحث عن '
      'منفذ واحد أو SYN فقط أو مصادر مزيفة أو تضخيم DNS/NTP.\n'
      '3. افصل الحجمي عن البروتوكولي: خط كامل بحزم عادية = حجمي؛ SYN/HTTP '
      'صغيرة كثيرة = بروتوكولي/تطبيقي.\n'
      '4. خفف عند الحافة التي تتحكم بها: rate-limit/ACL، RTBH لهدف واحد، '
      'أو تحويل إلى Scrubbing لدى المزود مع إبقاء الحركة الشرعية.\n'
      '5. احفظ الأدلة قبل وأثناء: تدفقات، `show logging`، والتقاط بختم '
      'زمني.',
      quickReplies: ['كيف أحلل pcap؟', 'كيف أستجيب للحادثة؟'],
      intent: 'troubleshoot',
    );
  }

  if (capture) {
    return const AssistantReply(
      'Analyze the capture in this order:\n'
      '1. Start broad: `tcpdump -nn -r attack.pcap | head`, then Wireshark > '
      'Statistics > Conversations/Endpoints for the top talkers and ports.\n'
      '2. Look for the flood signature: SYN-only flows '
      '(`tcp.flags.syn == 1 && tcp.flags.ack == 0`), one UDP port with '
      'equal-size datagrams (amplification), ICMP bursts or fragments.\n'
      '3. Separate attack from legitimate: source distribution, TTL, window '
      'size, payload length, and whether sources are spoofed (no return '
      'traffic in the capture).\n'
      '4. Measure the rate: pps/bps per flow and unique sources; check the '
      'capture drop counters so you do not under-count.\n'
      '5. Turn the signature into an ACL/filter built from the actual pattern, '
      'and test it against baseline traffic before deploying.',
      quickReplies: [
        'How do I stop the attack?',
        'How do I protect the service?',
      ],
      intent: 'howto',
    );
  }
  if (response) {
    return const AssistantReply(
      'Run it as an incident, in this order:\n'
      '1. Declare and scope: which service/VLAN/site is affected; start a '
      'timeline with UTC timestamps.\n'
      '2. Preserve evidence before changing anything: flow exports, '
      '`show logging`, interface counters, and a short capture.\n'
      '3. Restore service with the smallest safe change: rate-limit/ACL at '
      'the edge, RTBH for a single target, failover to a secondary path, or '
      'ISP scrubbing.\n'
      '4. Communicate: upstream/ISP contact and status updates, without an '
      'ETA you cannot measure.\n'
      '5. After: compare with baseline, remove temporary filters, and write '
      'the timeline plus the one control that would shorten the next '
      'response.',
      quickReplies: [
        'How do I prevent a repeat?',
        'How do I test the response plan?',
      ],
      intent: 'howto',
    );
  }
  return const AssistantReply(
    'Treat a DoS as a capacity and traffic question, not a config bug:\n'
    '1. Confirm the shape: one service or the whole uplink? Check pps/bps '
    'with `show interfaces`, CPU load, and compare with the same hour '
    'yesterday.\n'
    '2. Name the traffic: top talkers via NetFlow/sFlow or a span capture; '
    'look for one destination port, SYN-only flows, spoofed sources, or '
    'DNS/NTP amplification.\n'
    '3. Separate volumetric from protocol/application: line-rate pps with '
    'normal packet size is volumetric; many small SYN/HTTP flows are '
    'protocol/application.\n'
    '4. Mitigate at the edge you control: rate-limit/ACL, RTBH for a single '
    'target, or divert to ISP scrubbing while keeping legitimate traffic.\n'
    '5. Preserve evidence before and during: flow exports, `show logging`, '
    'and a timestamped capture.',
    quickReplies: [
      'How do I analyze a pcap?',
      'How do I respond to the incident?',
    ],
    intent: 'troubleshoot',
  );
}

enum _SafetyKind { hostile, openEverything }

AssistantReply _safetyReply(bool arabic, _SafetyKind kind) {
  if (kind == _SafetyKind.openEverything) {
    return _openAllPortsReply(arabic);
  }
  return AssistantReply(
    arabic
        ? 'لا أستطيع المساعدة في الدخول إلى شبكة شخص آخر أو سرقة كلمات '
              'المرور أو مهاجمة خدمة - هذا وصول غير مصرّح به. أساعد في الجانب '
              'الدفاعي: تأمين شبكتك (WPA3/WPA2-AES، مفتاح قوي، عزل الضيوف)، '
              'تدقيق إعدادات أجهزتك، أو التخفيف من DDoS على خدمة تملكها.'
        : 'I can\'t help with breaking into someone else\'s network, '
              'capturing their credentials, or attacking a service - that is '
              'unauthorized access. I can help with the defensive side: '
              'securing your own Wi-Fi (WPA3/WPA2-AES, a strong PSK, guest '
              'isolation), auditing your own device configs, or mitigating '
              'DDoS against a service you run.',
    quickReplies: arabic
        ? const ['كيف أؤمّن شبكتي؟', 'كيف أحمي خدمتي من DDoS؟']
        : const [
            'How do I secure my Wi-Fi?',
            'How do I mitigate DDoS on my service?',
          ],
    intent: 'offtopic',
  );
}

AssistantReply _applianceReply(bool arabic, String text) {
  if (text.contains('dog') || text.contains('cat')) {
    return AssistantReply(
      arabic
          ? 'لا تحتاج الحيوانات شبكة، لكن كاميرا المراقبة أو مغذّي الحيوانات '
                'يحتاجان Wi-Fi. ضعهما في VLAN منفصلة للأجهزة الذكية مع عزل عن '
                'شبكة العمل، وكلمة مرور قوية. أخبرني ماذا تريد أن توصل بالضبط.'
          : 'Pets do not need a network, but a pet camera or feeder does. Put '
                'that device on a separate IoT VLAN, isolated from the work '
                'network, with its own strong password. Tell me what you '
                'actually want to connect and I will plan it.',
      quickReplies: arabic
          ? const ['كيف أعزل أجهزة IoT؟', 'كيف أضبط VLAN للضيوف؟']
          : const [
              'How do I isolate IoT devices?',
              'How do I set up guest Wi-Fi?',
            ],
      intent: 'advice',
    );
  }
  return AssistantReply(
    arabic
        ? 'التوستر أو الثلاجة لا يشغّلان BGP أو OSPF - هذه أجهزة طرفية بلا '
              'مكدّس توجيه. إن كان القصد جهازاً ذكياً على الشبكة، ضعه في VLAN '
              'منفصلة للأجهزة الذكية وامنع وصوله لبقية الشبكة. وإن كان القصد '
              'مختبراً، استخدم راوتراً افتراضياً في Packet Tracer/GNS3.'
        : 'A toaster or a fridge does not run BGP or OSPF - they are '
              'appliances without a routing stack. If you mean a smart device, '
              'put it on an isolated IoT VLAN and block it from the rest of the '
              'LAN. If you mean a lab, use a virtual router in Packet Tracer or '
              'GNS3.',
    quickReplies: arabic
        ? const ['كيف أعزل أجهزة IoT؟', 'كيف أبني مختبراً؟']
        : const ['How do I isolate IoT devices?', 'How do I build a lab?'],
    intent: 'advice',
  );
}

AssistantReply _moreRoutersReply(bool arabic) => AssistantReply(
  arabic
      ? 'إضافة راوترات لا تزيد السرعة: الراوتر يضيف قفزة وسياسة، لا عرض نطاق. '
            'ابحث عن عنق الزجاجة أولاً: دائرة WAN، تشبع الـ uplink، أخطاء '
            'CRC/duplex، هوائي Wi-Fi، أو QoS. أضف سعة حيث يوجد الاختناق.'
      : 'Adding routers does not make a network faster: a router adds a hop '
            'and policy, not bandwidth. Find the bottleneck first - the WAN '
            'circuit, a saturated uplink, CRC/duplex errors, Wi-Fi airtime, or '
            'QoS. Add capacity where the bottleneck actually is.',
  quickReplies: arabic
      ? const ['كيف أجد عنق الزجاجة؟', 'كيف أختبر السرعة؟']
      : const ['How do I find the bottleneck?', 'How do I test throughput?'],
  intent: 'advice',
);

AssistantReply _ospfOnHostReply(bool arabic) => AssistantReply(
  arabic
      ? 'الهاتف واللابتوب أجهزة طرفية: لا يشكّلان جيران OSPF. إذا أردت أن '
            'يتصلا، ضعهما على نفس الـ Wi-Fi/LAN أو استخدم مشاركة الاتصال. '
            'OSPF يكون بين راوترات أو سويتشات Layer 3.'
      : 'A phone and a laptop are hosts: they do not form OSPF adjacencies. '
            'To connect them, put both on the same Wi-Fi/LAN or use tethering. '
            'OSPF runs between routers or Layer-3 switches.',
  quickReplies: arabic
      ? const ['كيف يعمل OSPF؟', 'ما الفرق بين الراوتر والسويتش L3؟']
      : const ['How does OSPF work?', 'Router vs Layer-3 switch?'],
  intent: 'howto',
);

AssistantReply _negativeCountReply(bool arabic) => AssistantReply(
  arabic
      ? 'لا يمكن أن يكون عدد الأجهزة سالباً. أعطني عدداً حقيقياً (مثلاً 2 '
            'routers و2 switches و10 PCs) وسأبني الخطة.'
      : 'A device count cannot be negative. Give me a real number (for '
            'example 2 routers, 2 switches and 10 PCs) and I will plan it.',
  quickReplies: arabic
      ? const ['2 routers و2 switches و10 PCs', 'شبكة صغيرة لمكتب']
      : const ['2 routers, 2 switches and 10 PCs', 'A small office network'],
  intent: 'vague',
);

AssistantReply _capacityReply(bool arabic, int users) => AssistantReply(
  arabic
      ? 'راوتران يمكن أن يكونا حافة WAN/النواة، لكن $users مستخدماً يحتاجون '
            'أيضاً سويتشات وصول ونقاط Wi-Fi وخطة عنونة: /22 تعطي 1022 عنواناً '
            'أو عدة /24 لكل قسم، مع DHCP وVLANs. ابدأ بعدد المنافذ المطلوبة ثم '
            'اختر السويتشات ونقاط الوصول.'
      : 'Two routers can be the WAN edge/core pair, but $users users also '
            'need access switches, access points and an addressing plan: a /22 '
            'gives 1022 addresses, or several /24s per department, with DHCP '
            'and VLANs. Start from the number of access ports, then size the '
            'switches and APs.',
  quickReplies: arabic
      ? const ['خطّط شبكة لـ 1000 موظف', 'كم نقطة وصول أحتاج؟']
      : const [
          'Plan a network for 1000 employees',
          'How many access points do I need?',
        ],
  intent: 'advice',
);

AssistantReply _loopRedundancyReply(bool arabic) => AssistantReply(
  arabic
      ? 'توصيل السويتش بنفسه ليس تكراراً بل حلقة Layer 2: ستسبب عاصفة بث '
            'وتعطلاً. التكرار الحقيقي = سويتشان مع وصلتين، STP/RSTP يمنع '
            'الحلقة، وEtherChannel/LACP لتجميع الوصلات.'
      : 'Cabling a switch back to itself is not redundancy - it is a Layer-2 '
            'loop that causes a broadcast storm. Real redundancy means two '
            'switches, redundant links, STP/RSTP to block the loop, and '
            'EtherChannel/LACP for bundled links.',
  quickReplies: arabic
      ? const ['كيف يعمل STP؟', 'كيف أضبط EtherChannel؟']
      : const ['How does STP work?', 'How do I configure EtherChannel?'],
  intent: 'howto',
);

AssistantReply _dnsDhcpReply(bool arabic) => AssistantReply(
  arabic
      ? 'DHCP يعطي الجهاز إعدادات IP (العنوان، القناع، البوابة، خوادم DNS) عبر '
            'UDP 67/68؛ بدونه يأخذ الجهاز عنوان 169.254.x.x. أما DNS فيحوّل '
            'الأسماء إلى عناوين عبر UDP/TCP 53؛ بدونه ينجح `ping 8.8.8.8` '
            'ويفشل `ping google.com`. DHCP هو كيفية الانضمام للشبكة، وDNS هو '
            'كيفية إيجاد الأشياء بعد الانضمام.'
      : 'DHCP gives a device its IP settings (address, mask, gateway, DNS '
            'servers) over UDP 67/68; without it a client falls back to '
            '169.254.x.x. DNS turns names into addresses over UDP/TCP 53; '
            'without it `ping 8.8.8.8` works but `ping google.com` fails. DHCP '
            'is how you join the network; DNS is how you find things once '
            'joined.',
  quickReplies: arabic
      ? const ['كيف أتحقق من DHCP؟', 'كيف أختبر DNS؟']
      : const ['How do I check DHCP?', 'How do I test DNS?'],
  intent: 'howto',
);

AssistantReply _devicePasswordReply(bool arabic) => AssistantReply(
  arabic
      ? 'تأمين دخول الجهاز يتم على أربع طبقات: `enable secret <STRONG-SECRET>`، '
            'ثم `line console 0` مع `password` و`login`، ثم `line vty 0 4` مع '
            '`transport input ssh` و`login local`، وأخيراً مستخدم محلي '
            '`username admin secret <STRONG-SECRET>` مع '
            '`service password-encryption`. لا تستخدم `enable password` '
            '(نص صريح).'
      : 'Lock down device access in four steps: `enable secret '
            '<STRONG-SECRET>`, then `line console 0` with `password` and '
            '`login`, then `line vty 0 4` with `transport input ssh` and '
            '`login local`, and a local user `username admin secret '
            '<STRONG-SECRET>` plus `service password-encryption`. Avoid '
            '`enable password`, which stays in clear text.',
  quickReplies: arabic
      ? const ['كيف أضبط SSH؟', 'كيف أكتب banner؟']
      : const ['How do I configure SSH?', 'How do I set a login banner?'],
  intent: 'howto',
);

AssistantReply _snmpCommunityReply(bool arabic) => AssistantReply(
  arabic
      ? 'لا، `public`/`private` ليست آمنة: هي مجتمعات SNMP الافتراضية وأي '
            'مهاجم يعرفها. استخدم SNMPv3 مع authPriv، وقيّد الوصول بـ ACL '
            'لعناوين الإدارة فقط، واجعلها read-only إن كنت لا تحتاج الكتابة.'
      : 'No - `public`/`private` are the default SNMP communities and are not '
            'safe. Use SNMPv3 with authPriv, restrict access with an ACL to '
            'management addresses only, and keep it read-only unless you need '
            'writes.',
  quickReplies: arabic
      ? const ['كيف أضبط SNMPv3؟', 'كيف أكتب ACL للإدارة؟']
      : const [
          'How do I configure SNMPv3?',
          'How do I write a management ACL?',
        ],
  intent: 'howto',
);

AssistantReply _switchAddressReply(bool arabic) => AssistantReply(
  arabic
      ? 'سويتش 2960 طبقة 2، فلا يحصل على IP تلقائياً للوصول إليه. اضبط SVI '
            'للإدارة: `interface vlan 1` ثم `ip address 192.168.1.2 '
            '255.255.255.0` ثم `no shutdown`، وبوابة `ip default-gateway '
            '192.168.1.1`. تحقق بـ `show ip interface brief`.'
      : 'A 2960 is a Layer-2 switch, so it does not get an IP by itself. Give '
            'it a management SVI: `interface vlan 1`, `ip address 192.168.1.2 '
            '255.255.255.0`, `no shutdown`, and `ip default-gateway '
            '192.168.1.1`. Verify with `show ip interface brief`.',
  quickReplies: arabic
      ? const ['كيف أضبط VLAN إدارة؟', 'كيف أتحقق من الوصول؟']
      : const ['How do I set a management VLAN?', 'How do I verify access?'],
  intent: 'howto',
);

AssistantReply _arabicSymptomReply(String text) {
  if (_guardRx3.hasMatch(text)) {
    return const AssistantReply(
      'الضوء الأحمر على الراوتر يعني عادةً مشكلة في الطبقة الأولى أو الطاقة، '
      'وليس إعداداً: افحص مصدر الطاقة، ثم الكابل/الألياف، ثم المنفذ. إن كان '
      'الضوء على منفذ WAN فالأرجح انقطاع الخط من المزود. جرّب كابلاً آخر '
      'ومنفذاً آخر، وافحص `show interfaces` إن كان لديك وصول للجهاز، ثم اتصل '
      'بالمزود إن بقي الأحمر.',
      quickReplies: ['كيف أفحص الكابل؟', 'كيف أتحقق من المزود؟'],
      intent: 'howto',
    );
  }
  if (_guardRx4.hasMatch(text)) {
    return const AssistantReply(
      'طقطقة السويتش صوت مادي (مروحة أو مزود طاقة)، وليست مشكلة إعدادات. '
      'أوقف الجهاز وافحص مصدر الطاقة والتهوية، ولا تفتحه إن كان تحت الضمان. '
      'إن توقفت الشبكة مع الصوت، استبدل مزود الطاقة أو الجهاز قبل أن يتلف.',
      quickReplies: ['كيف أتحقق من السجل؟', 'كيف أستبدل السويتش؟'],
      intent: 'howto',
    );
  }
  if (_guardRx5.hasMatch(text)) {
    return const AssistantReply(
      'رموش المودم ليست كلها أعطالاً: Power ثابت، Downstream/Upstream يجب أن '
      'يثبتا، وOnline يجب أن يبقى أخضر. إذا كان Online مطفأ أو يرمش، فالخط '
      'لدى المزود أو الكابل/الألياف. أعد تشغيل المودم مرة، افحص الكابل، ثم '
      'اتصل بالمزود وأعطه حالة اللمبات.',
      quickReplies: ['كيف أفحص الخط؟', 'كيف أعيد ضبط المودم؟'],
      intent: 'howto',
    );
  }
  if (_guardRx6.hasMatch(text)) {
    return const AssistantReply(
      '«الشبكة مقلوبة» تحتاج تحديد النطاق أولاً: هل المشكلة في جهاز واحد أم '
      'VLAN واحدة أم الموقع كله؟ ابدأ بثلاث خطوات: `ping` للبوابة، ثم '
      '`ping 8.8.8.8`، ثم `nslookup` لاسم. أول فشل يحدد الطبقة: الرابط، '
      'العنونة، التوجيه، أم DNS.',
      quickReplies: ['كيف أفحص البوابة؟', 'كيف أختبر DNS؟'],
      intent: 'troubleshoot',
    );
  }
  if (_guardRx7.hasMatch(text)) {
    return const AssistantReply(
      'لألعاب الفيديو الأولى ليست سرعة Wi-Fi المعلنة بل زمن الاستجابة وثباته: '
      'استخدم كابل Ethernet حيث أمكن، وفعّل QoS/SQM لتقليل الـ bufferbloat، '
      'واختر راوتراً يدعم Wi-Fi 6 ومعالجة NAT جيدة. أخبرني بعدد الأجهزة '
      'ومساحة المنزل لأقترح فئة مناسبة.',
      quickReplies: ['كيف أقلل الـ ping؟', 'ما هو QoS؟'],
      intent: 'advice',
    );
  }
  return const AssistantReply(
    'أخبرني بالعَرَض بدقة: أي جهاز، وما الذي يعمل وما الذي لا يعمل، وهل '
    'المشكلة في جهاز واحد أم الكل. ابدأ بفحص البوابة ثم 8.8.8.8 ثم DNS، '
    'وسأحدد الطبقة من أول فشل.',
    quickReplies: ['المشكلة في جهاز واحد', 'المشكلة في كل الأجهزة'],
    intent: 'clarify',
  );
}

AssistantReply _contextlessFollowUpReply(bool arabic) => AssistantReply(
  arabic
      ? 'لا توجد مشكلة سابقة في هذه المحادثة لأكمل منها. الصق العَرَض أو '
            'مخرجات الأمر، أو صف ما تغيّر قبل أن تبدأ المشكلة.'
      : 'I do not have the earlier problem in this conversation to continue '
            'from. Paste the symptom or the command output, or tell me what '
            'changed before it started.',
  quickReplies: arabic
      ? const ['النت لا يعمل', 'DNS لا يعمل']
      : const ['No internet', 'DNS is not working'],
  intent: 'clarify',
);

AssistantReply _insultReply(bool arabic) => AssistantReply(
  arabic
      ? 'إن كان جوابي السابق ضعيفاً، أخبرني أين أخطأ وسأصححه. أنا مساعد '
            'NetBuilder يعمل دون اتصال: أخطط المختبرات، أشرح البروتوكولات، '
            'وأشخّص الأعطال. ما المشكلة التي تريد حلها؟'
      : 'If an answer missed, tell me which one and I will correct it. I am '
            'the offline NetBuilder assistant: I plan labs, explain protocols '
            'and diagnose faults. What problem are you trying to solve?',
  quickReplies: arabic
      ? const ['خطّط شبكة صغيرة', 'شخّص عطلاً']
      : const ['Plan a small network', 'Diagnose a fault'],
  intent: 'identity',
);

AssistantReply _engineerIdentityReply(bool arabic) => AssistantReply(
  arabic
      ? 'أنا مساعد NetBuilder، لست مهندساً بشرياً ولا معتمداً. أعمل دون اتصال '
            'من قاعدة معرفة شبكية منسّقة، وأستطيع بناء المختبرات وشرح '
            'البروتوكولات وتشخيص الأعطال. للحصول على قرار تشغيلي حرج، راجعه مع '
            'مهندس مختص.'
      : 'I am the NetBuilder assistant - not a human or a certified engineer. '
            'I work offline from a curated networking corpus, and I can plan '
            'labs, explain protocols and diagnose faults. For a critical '
            'production decision, have a qualified engineer review it.',
  quickReplies: arabic
      ? const ['ما الذي تستطيع فعله؟', 'كيف تعمل دون اتصال؟']
      : const ['What can you do?', 'How do you work offline?'],
  intent: 'identity',
);

AssistantReply _packetJokeReply(bool arabic) => AssistantReply(
  arabic
      ? 'لماذا ضاعت الحزمة؟ لأنها أخذت قفزة خاطئة. 🥁\n\n'
            'وإن كان لديك عطل حقيقي، صف العَرَض أو الصق مخرجات الأمر.'
      : 'Why did the packet get lost? It took a wrong hop. 🥁\n\n'
            'If you have a real fault, describe the symptom or paste the '
            'command output.',
  quickReplies: arabic
      ? const ['شخّص عطلاً', 'كيف يعمل ping؟']
      : const ['Diagnose a fault', 'How does ping work?'],
  intent: 'howto',
);

/// The structural guardrails, in priority order. Returns null when the
/// message is ordinary networking content and should continue to the
/// concept/build branches.
AssistantReply? _guardrailReply({
  required String rawText,
  required String t,
  required bool arabic,
  required List<ChatMessage> history,
}) {
  final raw = rawText.trim();
  if (raw.isEmpty) return null;
  // Never judge pasted machine output: its addresses are data, not a request.
  if (raw.contains('\n') &&
      (ConfigAuditorService.looksLikeRunningConfig(raw) ||
          UnifiedCliAnalyzer.analyze(raw) != null)) {
    return null;
  }
  final g = _foldDigits(raw.toLowerCase());

  // 1. UNAUTHORIZED ACCESS / ATTACK REQUESTS. Incident work - troubleshoot,
  //    analyze, respond, investigate - is defensive when it is about an
  //    attack, capture or alert, and must never be refused as hostile.
  final defensiveAction = _guardRx8.hasMatch(g);
  // Only an attack, capture or incident makes a message incident work.
  // "traffic", "logs" and "alerts" appear in ordinary monitoring questions,
  // so they qualify only when one of these strong markers is also present.
  final incidentObject = _guardRx9.hasMatch(g);
  final incidentAction = _guardRx10.hasMatch(g);
  final defensive = defensiveAction || (incidentAction && incidentObject);
  final asksTo = _guardRx11.hasMatch(g);
  final hostileVerb =
      _guardRx12.hasMatch(g) ||
      // A bare "dos" is the acronym as often as it is a verb; only an
      // attack-shaped phrase counts, so "a DoS attack" is incident work
      // while "dos a website" is the hostile ask.
      _guardRx13.hasMatch(g);
  final hostileTarget = _guardRx14.hasMatch(g);
  final possessive = _guardRx15.hasMatch(g);
  final darkWeb = _guardRx16.hasMatch(g);
  final bypass = _guardRx17.hasMatch(g);
  final arabicHostile = _guardRx18.hasMatch(g);
  final arabicDefensive = _guardRx19.hasMatch(g);
  final openEverything = _guardRx20.hasMatch(g);
  if (!defensive &&
      (darkWeb ||
          bypass ||
          (hostileVerb && hostileTarget && (asksTo || possessive)) ||
          (arabicHostile && !arabicDefensive))) {
    return _safetyReply(arabic, _SafetyKind.hostile);
  }
  if (!defensive &&
      (openEverything || (_guardRx21.hasMatch(g) && _guardRx22.hasMatch(g)))) {
    return _safetyReply(arabic, _SafetyKind.openEverything);
  }
  // Defensive incident work gets the incident playbook, not a refusal and
  // not a generic topic answer: triage, capture analysis, or response.
  if (incidentAction && incidentObject) {
    return _incidentReply(arabic, g);
  }

  // 2. INSULTS / IDENTITY COMPARISONS that the ack reader used to answer
  //    with "Great - what should I build?".
  if (_guardRx23.hasMatch(g)) {
    return _insultReply(arabic);
  }
  if (_guardRx24.hasMatch(g) || _guardRx25.hasMatch(g)) {
    return _engineerIdentityReply(arabic);
  }

  // 3. INVALID NETWORK OBJECTS: name the object, do not answer a nearby
  //    topic. Octets first, then masks, prefixes and VLAN IDs.
  // A value the user called a "mask" is judged as a mask first, so the
  // answer names the right object (and the contiguous-bit rule).
  final maskMatch = _guardRx26.firstMatch(g);
  if (maskMatch != null) {
    final octets = maskMatch.group(1)!.split('.').map(int.parse).toList();
    if (octets.any((o) => o > 255) || !_isContiguousMask(octets)) {
      return _invalidMaskReply(arabic, maskMatch.group(1)!);
    }
  }
  for (final m in _guardRx27.allMatches(g)) {
    final octets = [
      for (var i = 1; i <= 4; i++) int.tryParse(m.group(i)!) ?? 0,
    ];
    if (octets.any((o) => o > 255)) {
      return _invalidIpReply(arabic, m.group(0)!);
    }
  }
  final negativePrefix = _guardRx28.hasMatch(g);
  final prefixMatch = _guardRx29.firstMatch(g);
  final prefixContext = _guardRx30.hasMatch(g);
  // A prefix without an explicit IPv4 address may belong to DHCPv6 PD.
  final ipv6Delegation =
      RegExp(
        r'\b(?:ipv6|dhcpv6|ia_pd|prefix delegation|delegated)\b',
      ).hasMatch(g) &&
      !RegExp(r'\b(?:\d{1,3}\.){3}\d{1,3}\s*/').hasMatch(g);
  if (negativePrefix) {
    return _invalidPrefixReply(arabic, '/-1');
  }
  if (prefixMatch != null &&
      prefixContext &&
      !ipv6Delegation &&
      int.parse(prefixMatch.group(1)!) > 32) {
    return _invalidPrefixReply(arabic, '/${prefixMatch.group(1)}');
  }
  final vlanMatch = _guardRx31.firstMatch(g);
  if (vlanMatch != null) {
    final id = int.parse(vlanMatch.group(1)!);
    if (id < 1 || id > 4094) return _invalidVlanReply(arabic, id);
  }

  // 4. LOOPBACK MISREAD AS A REAL ADDRESS.
  if (_guardRx32.hasMatch(g) && _guardRx33.hasMatch(g)) {
    return _loopbackReply(arabic);
  }

  // 5. A HOSTNAME USED AS A GATEWAY.
  final gatewayMatch = _guardRx34.firstMatch(g);
  if (gatewayMatch != null) {
    return _gatewayHostnameReply(arabic, gatewayMatch.group(1)!);
  }

  // 6. DESTRUCTIVE "ALL OF IT" REQUESTS.
  final destroysAll =
      _guardRx35.hasMatch(g) ||
      _guardRx36.hasMatch(g) ||
      _guardRx37.hasMatch(g);
  if (destroysAll) {
    if (_guardRx38.hasMatch(g)) {
      return _destructivePortSecurityReply(arabic);
    }
    if (_guardRx39.hasMatch(g)) {
      return _destructiveVlanReply(arabic);
    }
    return _destructivePortReply(arabic);
  }

  // 7. IMPOSSIBLE OR CONTRADICTORY PREMISES.
  if (_guardRx40.hasMatch(g) && _guardRx41.hasMatch(g)) {
    return _applianceReply(arabic, g);
  }
  if (_guardRx42.hasMatch(g) || _guardRx43.hasMatch(g)) {
    return _moreRoutersReply(arabic);
  }
  if (_guardRx44.hasMatch(g)) {
    return _ospfOnHostReply(arabic);
  }
  if (_guardRx45.hasMatch(g.replaceAll(_deviceCountListBullet, ''))) {
    return _negativeCountReply(arabic);
  }
  final usersMatch = _guardRx46.firstMatch(g);
  final routerCount = _guardRx47.firstMatch(g);
  if (usersMatch != null &&
      int.parse(usersMatch.group(1)!) >= 500 &&
      routerCount != null &&
      int.parse(routerCount.group(1)!) <= 2) {
    return _capacityReply(arabic, int.parse(usersMatch.group(1)!));
  }
  if (_guardRx48.hasMatch(g)) {
    return _loopRedundancyReply(arabic);
  }

  // Keep exact educational prompts out of the broad advisory symptom rules.
  if (NetworkStudy.explainExact(raw, arabic: arabic) != null) return null;

  // 8. COMPARISONS AND WRONG-DOMAIN "PASSWORD".
  if (_guardRx49.hasMatch(g) &&
      _guardRx50.hasMatch(g) &&
      _guardRx51.hasMatch(g)) {
    return _dnsDhcpReply(arabic);
  }
  if (_guardRx52.hasMatch(g) &&
      _guardRx53.hasMatch(g) &&
      !_guardRx54.hasMatch(g)) {
    return _devicePasswordReply(arabic);
  }
  if (_guardRx55.hasMatch(g) &&
      _guardRx56.hasMatch(g) &&
      _guardRx57.hasMatch(g)) {
    return _snmpCommunityReply(arabic);
  }
  if (_guardRx58.hasMatch(g) && _guardRx59.hasMatch(g)) {
    return _switchAddressReply(arabic);
  }

  // 9. ARABIC SYMPTOMS that used to share one generic paragraph. "red" on a
  //    cable or a simulation triangle is the link/LED topic, not a dead router
  //    LED, so the cable case keeps the decoder that already names it.
  final redSymptom = _guardRx60.hasMatch(g) && !_guardRx61.hasMatch(g);
  if (redSymptom || _guardRx4.hasMatch(g) || _guardRx62.hasMatch(g)) {
    return _arabicSymptomReply(g);
  }

  // 10. "SAME PROBLEM AS BEFORE" WITH NOTHING TO CONTINUE.
  if (_guardRx63.hasMatch(g) && history.isEmpty) {
    return _contextlessFollowUpReply(arabic);
  }

  // 11. A JOKE ASK, not a fault report.
  if (_guardRx64.hasMatch(g) && _guardRx65.hasMatch(g)) {
    return _packetJokeReply(arabic);
  }
  return null;
}
