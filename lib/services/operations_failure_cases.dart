part of 'wired_failure_knowledge.dart';

final _operationsFailureCases = <WiredFailureCase>[
  WiredFailureCase(
    id: 'wired-case-dns-different-response-codes',
    title: _l(
      'DNS resolvers disagree: NXDOMAIN versus SERVFAIL',
      'اختلاف ردود محللات DNS: بين NXDOMAIN وSERVFAIL',
    ),
    signals: [
      'one resolver returns nxdomain and another servfail',
      'dns gives nxdomain on one resolver and servfail on another',
      'محلل dns يعطي nxdomain والآخر يعطي servfail',
    ],
    symptom: _l(
      'The two responses are not equivalent. NXDOMAIN says the name does not exist in that DNS view; SERVFAIL says the responding server could not complete resolution.',
      'الردان مختلفان. يعني NXDOMAIN أن الاسم غير موجود من منظور ذلك المحلل؛ ويعني SERVFAIL أن الخادم لم يتمكن من إتمام عملية الحل.',
    ),
    lookalikes: _l(
      'NOERROR with no record of the requested type is NODATA, not NXDOMAIN. No response is a timeout, not a returned SERVFAIL.',
      'الرد NOERROR دون سجل من النوع المطلوب هو NODATA وليس NXDOMAIN. أما عدم الرد فهو انتهاء مهلة، وليس SERVFAIL.',
    ),
    observe: _l(
      'Where dig is available, run `dig @<resolver-ip> <fqdn>. A` against each permitted resolver with exactly the same fully qualified name and type. Compare the status, authority SOA if present, and whether the client is supposed to use an internal DNS view.',
      'إذا كانت أداة dig متاحة، شغّل `dig @<resolver-ip> <fqdn>. A` مع كل محلل مسموح، مستخدماً الاسم الكامل ونوع السجل نفسيهما. قارن حالة الرد وسجل SOA إن وجد، وتحقق إن كان العميل يفترض أن يستخدم منظور DNS داخلياً.',
    ),
    example: _l(
      'For the same A query, an office resolver returns NXDOMAIN while a lab resolver returns SERVFAIL. The second result does not confirm the name is missing. If the proper internal resolver returns an A record, verify which resolver the client should be using.',
      'في استعلام A نفسه، يعيد محلل المكتب NXDOMAIN ويعيد محلل المختبر SERVFAIL. الرد الثاني لا يؤكد غياب الاسم. إذا أعاد المحلل الداخلي الصحيح سجل A، فتحقق من المحلل الذي ينبغي أن يستخدمه العميل.',
    ),
    fix: _l(
      'Change the client resolver only if it is using the wrong DNS view. Otherwise check the expected zone and the failing resolver’s own logs. Do not change both resolvers based on the response codes alone.',
      'غيّر محلل العميل فقط إذا ثبت أنه يستخدم منظور DNS خاطئاً. وإلا فتحقق من المنطقة المطلوبة وسجلات المحلل المتعطل. لا تغيّر إعدادات المحللين بناءً على رموز الرد وحدها.',
    ),
    verify: _l(
      'Repeat the same query from the affected client using the intended resolver and confirm the expected record or negative response.',
      'أعد الاستعلام نفسه من العميل المتأثر عبر المحلل الصحيح وتحقق من السجل المتوقع أو الرد السلبي المتوقع.',
    ),
    source: 'https://www.rfc-editor.org/rfc/rfc9499.html',
  ),
  WiredFailureCase(
    id: 'wired-case-lacp-link-not-bundled',
    title: _l(
      'An LACP member has link but is not bundled',
      'وصلة عضو LACP تعمل فيزيائياً لكنها خارج الحزمة',
    ),
    signals: [
      'lacp member is up but not bundled',
      'lacp member link is up but not bundled',
      'etherchannel member is suspended despite link up',
      'عضو lacp يعمل لكن ليس ضمن الحزمة',
    ],
    symptom: _l(
      'Carrier only confirms a physical link. It does not confirm that the port is forwarding as part of the port-channel.',
      'قيام الوصلة يؤكد الاتصال الفيزيائي فقط، ولا يثبت أن المنفذ يمرر البيانات ضمن Port-Channel.',
    ),
    lookalikes: _l(
      'No LACP partner may point to passive/passive, a peer using another mode, or incorrect cabling. A known partner with an unbundled member can indicate a member consistency issue. A suspended member does not by itself mean the whole channel is down.',
      'غياب شريك LACP قد يشير إلى ضبط الطرفين على Passive أو نمط مختلف لدى الطرف الآخر أو توصيل خاطئ. وجود شريك مع عضو خارج الحزمة قد يشير إلى عدم اتساق إعداداته. تعليق عضو واحد لا يعني وحده تعطل القناة كلها.',
    ),
    observe: _l(
      'On both IOS XE peers, compare `show etherchannel summary` with `show lacp neighbor` where supported. Record the specific member flag, partner and port-channel, then compare the intended member settings without changing anything.',
      'على طرفي IOS XE، قارن `show etherchannel summary` مع `show lacp neighbor` إن توفر. سجّل حالة العضو المحدد والشريك والقناة ثم قارن إعدادات الأعضاء دون تعديل.',
    ),
    example: _l(
      'If one member is marked P and another is marked s in the same summary, the first is bundled while the second is suspended. Link LEDs alone cannot tell you why the second member is suspended.',
      'إذا ظهر عضو بالحالة P وآخر بالحالة s في الملخص نفسه، فالأول ضمن الحزمة والثاني معلق. أضواء الوصلة وحدها لا تكشف سبب تعليق العضو الثاني.',
    ),
    fix: _l(
      'If both intended peers are passive and neither initiates LACP, coordinate making one active. If there is a member mismatch, align that member with the approved channel design instead. Do not force static aggregation as a shortcut.',
      'إذا ثبت أن الطرفين Passive ولا يبدأ أي منهما LACP، نسّق تحويل أحدهما إلى Active. وإذا ثبت وجود اختلاف في إعدادات عضو، فصحح إعداداته وفق تصميم القناة المعتمد. لا تفرض التجميع الثابت كحل مختصر.',
    ),
    verify: _l(
      'Verify the intended members are bundled and the expected traffic still crosses the channel. Check both peers, not just the local link.',
      'تحقق من انضمام الأعضاء المطلوبين ومن استمرار مرور الحركة المتوقعة عبر القناة. افحص الطرفين لا الوصلة المحلية فقط.',
    ),
    source:
        'https://www.cisco.com/c/en/us/td/docs/routers/ios-xe/application-services/application-services/m_ce-multichass-lacp.html',
  ),
  WiredFailureCase(
    id: 'wired-case-tcp-refused-versus-timeout',
    title: _l(
      'TCP connection refused is different from a connection timeout',
      'رفض اتصال TCP ليس مثل انتهاء مهلة الاتصال',
    ),
    signals: [
      'tcp connection refused from one client but times out from another',
      'tcp is refused from one client and times out from another',
      'اتصال tcp مرفوض من عميل وتنتهي مهلته من عميل آخر',
    ],
    requiredSignalGroups: [
      ['tcp'],
      ['connection refused', 'الاتصال مرفوض'],
      ['times out', 'timeout', 'تنتهي المهلة'],
      ['another client', 'second client', 'عميل آخر'],
    ],
    symptom: _l(
      'Two clients can fail for different reasons. A reset during the SYN exchange can cause an immediate refusal; a timeout means the client did not complete the exchange before its deadline.',
      'قد يفشل عميلان لأسباب مختلفة. قد يؤدي رد RST أثناء تبادل SYN إلى رفض فوري؛ وتعني المهلة أن العميل لم يستكمل التبادل في الوقت المحدد.',
    ),
    lookalikes: _l(
      'A reset does not prove that the server itself sent it. A timeout alone does not distinguish loss, a silent policy drop, a reverse-path problem, or a server that never replied.',
      'رد RST لا يثبت أن الخادم نفسه أرسله. والمهلة وحدها لا تميز بين فقد الحزم أو إسقاطها بصمت بسبب السياسة أو مشكلة في مسار العودة أو عدم رد الخادم.',
    ),
    observe: _l(
      'Compare the exact destination IP and TCP port from both authorized clients. In a capture of that known connection, match SYN, SYN-ACK and RST to the same flow and compare what the client sees with what arrives at the server. On the Linux server, `ss -ltn` shows which local addresses and ports have TCP listeners.',
      'قارن عنوان الوجهة ومنفذ TCP نفسيهما من العميلين المصرح لهما. في التقاط لهذا الاتصال المعروف، اربط SYN وSYN-ACK وRST بالتدفق نفسه وقارن ما يراه العميل بما يصل إلى الخادم. على خادم Linux يعرض `ss -ltn` العناوين والمنافذ المحلية التي تستمع لاتصالات TCP.',
    ),
    example: _l(
      'A server-side capture sees a SYN and the server returns RST for one client, while no SYN reaches that server from the second client. Check the listener and local policy for the first; trace permitted forwarding for the second.',
      'يصل SYN من العميل الأول ويرد الخادم بـ RST، بينما لا يصل SYN من العميل الثاني. افحص الاستماع والسياسة المحلية للأول، وتتبع تمرير الاتصال المسموح للثاني.',
    ),
    fix: _l(
      'Restore the intended listener or correct the specific approved policy or path only after locating the failure. Do not open unrelated ports based on a timeout.',
      'أعد المستمع المطلوب أو صحح السياسة المعتمدة أو المسار المحدد بعد تحديد موضع الفشل. لا تفتح منافذ أخرى لمجرد انتهاء المهلة.',
    ),
    verify: _l(
      'Repeat the same authorized connection from each client and confirm both the TCP handshake and the expected application response.',
      'أعد الاتصال المصرح به نفسه من كل عميل وتحقق من مصافحة TCP ورد التطبيق المتوقع.',
    ),
    source: 'https://www.rfc-editor.org/rfc/rfc9293.html',
  ),
  WiredFailureCase(
    id: 'wired-case-arp-resolves-icmp-fails',
    title: _l(
      'The gateway resolves in ARP but does not reply to ping',
      'تظهر البوابة في ARP لكنها لا ترد على Ping',
    ),
    signals: [
      'arp resolves the gateway but ping fails',
      'arp resolves but the gateway does not reply to ping',
      'يظهر عنوان البوابة في arp لكنها لا ترد على ping',
    ],
    symptom: _l(
      'An ARP mapping gives an IPv4-to-link-layer association. It does not establish that the gateway responds to ICMP Echo or can forward off-subnet traffic.',
      'يعطي ARP اقتراناً بين عنوان IPv4 وعنوان طبقة الربط، لكنه لا يثبت أن البوابة ترد على ICMP Echo أو تمرر البيانات خارج الشبكة الفرعية.',
    ),
    lookalikes: _l(
      'An old or static entry need not reflect a fresh ARP reply. A fresh reply with the expected MAC is useful local evidence; missing Echo replies can still reflect local policy, loss, or a return-path problem.',
      'قد لا يعكس الإدخال القديم أو الثابت رد ARP حديثاً. الرد الحديث بعنوان MAC المتوقع دليل محلي مفيد؛ وغياب Echo Reply قد يرجع إلى السياسة المحلية أو الفقد أو مشكلة في مسار العودة.',
    ),
    observe: _l(
      'Use `arp -a` on Windows or `ip neigh show` on Linux and check the gateway entry on the affected interface. In an authorized capture compare the ARP reply MAC with the expected gateway MAC, then check whether the Echo Request reaches the gateway and whether an Echo Reply returns.',
      'استخدم `arp -a` على Windows أو `ip neigh show` على Linux وافحص إدخال البوابة على الواجهة المتأثرة. في التقاط مصرح به قارن MAC في رد ARP بعنوان البوابة المتوقع، ثم افحص وصول Echo Request وعودة Echo Reply.',
    ),
    example: _l(
      'The expected gateway answers ARP and sees the Echo Request. A known permitted off-subnet service still works. That points to an Echo-specific problem, not proof that gateway forwarding is down.',
      'ترد البوابة المتوقعة على ARP وتستقبل Echo Request، وتعمل خدمة مسموحة خارج الشبكة الفرعية. يشير ذلك إلى مشكلة خاصة بـ Echo ولا يثبت توقف التمرير عبر البوابة.',
    ),
    fix: _l(
      'Validate the gateway identity and review the intended ICMP policy. If forwarding works and ping is intentionally restricted, do not change the gateway or policy just to make ping succeed.',
      'تحقق من هوية البوابة وراجع سياسة ICMP المطلوبة. إذا كان التمرير يعمل وPing مقيداً عمداً، فلا تغيّر البوابة أو السياسة لمجرد إنجاح Ping.',
    ),
    verify: _l(
      'Confirm the expected local mapping and test a known permitted service separately from ICMP Echo.',
      'تحقق من الاقتران المحلي المتوقع واختبر خدمة معروفة ومسموحة بصورة منفصلة عن ICMP Echo.',
    ),
    source: 'https://www.rfc-editor.org/rfc/rfc826.html',
  ),
];
