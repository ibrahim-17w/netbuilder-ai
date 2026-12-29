part of 'wired_failure_knowledge.dart';

final _operationsFailureCases = <WiredFailureCase>[
  WiredFailureCase(
    id: 'wired-case-linux-up-without-carrier',
    preferBeforeConcept: true,
    title: _l(
      'Linux interface is enabled without carrier',
      'واجهة لينكس مفعّلة دون حامل للوصلة',
    ),
    signals: [
      'linux interface is up but no carrier',
      'linux ip link shows up and no-carrier',
      'واجهة لينكس مفعلة لكن لا يوجد حامل',
    ],
    symptom: _l(
      'The UP flag says the interface is enabled administratively. NO-CARRIER says it does not report lower-layer carrier; these observations can coexist.',
      'تعني علامة UP أن الواجهة مفعّلة إدارياً. وتعني NO-CARRIER أن الطبقة الأدنى لا تبلغ عن حامل للوصلة، ويمكن أن تجتمعا.',
    ),
    lookalikes: _l(
      'UNKNOWN on a virtual interface is not the same as NO-CARRIER on Ethernet. An address still listed on a device does not prove that device can transmit.',
      'حالة UNKNOWN على واجهة افتراضية ليست مثل NO-CARRIER على إيثرنت. بقاء عنوان معروض على جهاز لا يثبت أنه يستطيع الإرسال.',
    ),
    observe: _l(
      'Read `ip -s link show dev <iface>` for the exact interface. Verify the peer switch port, cable or lower-layer interface, and check whether that link is intended to be active.',
      'افحص `ip -s link show dev <iface>` للواجهة نفسها. تحقق من منفذ المبدّل المقابل أو الكابل أو واجهة الطبقة الأدنى، وتأكد أن الوصلة يفترض أن تكون فعالة.',
    ),
    example: _l(
      'A device can display <NO-CARRIER,UP> and state DOWN while a different VPN interface remains usable.',
      'قد تظهر على واجهة العلامتان <NO-CARRIER,UP> وحالة DOWN بينما تبقى واجهة VPN أخرى قابلة للاستخدام.',
    ),
    fix: _l(
      'Correct the verified local or peer link issue on the intended interface. Do not change DHCP just because carrier is absent.',
      'صحح مشكلة الوصلة المحلية أو المقابلة المؤكدة على الواجهة المطلوبة. لا تغيّر DHCP لمجرد غياب الحامل.',
    ),
    verify: _l(
      'Verify the expected carrier and state, then test the original route or application using that interface.',
      'تحقق من حالة الوصلة والحامل المتوقعين ثم اختبر المسار أو التطبيق الأصلي عبر تلك الواجهة.',
    ),
    source: 'https://www.kernel.org/doc/html/latest/networking/operstates.html',
  ),
  WiredFailureCase(
    id: 'wired-case-ipconfig-apipa-on-another-adapter',
    preferBeforeConcept: true,
    title: _l(
      'An APIPA address appears on a different Windows adapter',
      'يظهر عنوان APIPA على محوّل ويندوز آخر',
    ),
    signals: [
      'ipconfig shows apipa on wifi but ethernet works',
      'ipconfig shows apipa on one adapter and a valid ip on another',
      'يظهر apipa على محول آخر في ipconfig',
    ],
    symptom: _l(
      'An APIPA-range address belongs to one adapter. It does not show that DHCP failed on every adapter or that the affected application uses it.',
      'ينتمي عنوان APIPA إلى محوّل واحد. لا يعني ذلك أن DHCP فشل على جميع المحوّلات أو أن التطبيق المتأثر يستخدمه.',
    ),
    lookalikes: _l(
      'A secondary, disconnected, or intentionally isolated adapter can differ from the interface carrying the current traffic.',
      'قد يختلف المحوّل الثانوي أو غير المتصل أو المعزول عمداً عن الواجهة التي تمرّ عليها الحركة الحالية.',
    ),
    observe: _l(
      'Use `ipconfig /all` to match the adapter, address, gateway, and DHCP setting. Use `route print -4` to check the route for the failing flow.',
      'استخدم `ipconfig /all` لمطابقة المحوّل والعنوان والبوابة وإعداد DHCP. واستخدم `route print -4` للتحقق من مسار الاتصال الفاشل.',
    ),
    example: _l(
      'Wi-Fi showing 169.254.8.9 does not explain a failed Ethernet connection with a different source address.',
      'ظهور 169.254.8.9 على واي فاي لا يفسر فشل اتصال إيثرنت بعنوان مصدر مختلف.',
    ),
    fix: _l(
      'Correct DHCP only on the intended affected adapter after verifying it is meant to obtain a lease.',
      'أصلح DHCP على المحوّل المقصود والمتأثر فقط بعد التأكد أنه يفترض أن يحصل على إيجار.',
    ),
    verify: _l(
      'Test the original flow from the intended adapter, and confirm its lease and route independently.',
      'اختبر الاتصال الأصلي من المحوّل المقصود وتحقق من إيجاره ومساره بشكل مستقل.',
    ),
    source: 'https://www.rfc-editor.org/rfc/rfc3927.html',
  ),
  WiredFailureCase(
    id: 'wired-case-ipconfig-ipv6-gateway-before-ipv4',
    preferBeforeConcept: true,
    title: _l(
      'Windows lists an IPv6 gateway before an IPv4 gateway',
      'يعرض ويندوز بوابة IPv6 قبل بوابة IPv4',
    ),
    signals: [
      'ipconfig shows ipv6 gateway before ipv4 gateway',
      'ipconfig lists a link-local gateway then an ipv4 address',
      'يعرض ipconfig بوابة ipv6 قبل بوابة ipv4',
    ],
    symptom: _l(
      'An adapter can list a gateway for each address family. An IPv6 link-local gateway is normal and must not be mistaken for an IPv4 gateway or an empty field.',
      'قد يعرض المحوّل بوابة لكل عائلة. وجود بوابة IPv6 محلية للوصلة أمر طبيعي ولا يجب اعتبارها بوابة IPv4 أو حقلاً فارغاً.',
    ),
    lookalikes: _l(
      'A wrapped gateway line can be missed in a screenshot. A missing address in the excerpt does not show that a default route is absent from Windows.',
      'قد لا يظهر سطر بوابة ملتف في الصورة. غياب العنوان من المقتطف لا يثبت غياب مسار افتراضي من ويندوز.',
    ),
    observe: _l(
      'Read the entire adapter block with `ipconfig /all`, including indented gateway lines. Compare `route print -4` and `route print -6` to see the corresponding routes.',
      'اقرأ قسم المحوّل كاملاً باستخدام `ipconfig /all` بما في ذلك أسطر البوابة المسنّنة. قارن `route print -4` و`route print -6` لرؤية مسارات كل عائلة.',
    ),
    example: _l(
      'fe80::1%6 and 192.0.2.1 on the next line can be the IPv6 and IPv4 gateways of the same adapter.',
      'قد يكون fe80::1%6 و192.0.2.1 في السطر التالي بوابتي IPv6 وIPv4 للمحوّل نفسه.',
    ),
    fix: _l(
      'Change only the family or adapter whose route is confirmed wrong. Do not remove a link-local IPv6 gateway merely because it is listed first.',
      'عدّل العائلة أو المحوّل الذي تأكد خلل مساره فقط. لا تحذف بوابة IPv6 محلية لمجرد ظهورها أولاً.',
    ),
    verify: _l(
      'Verify both default routes and repeat the original connection using the relevant address family.',
      'تحقق من المسارين الافتراضيين وكرر الاتصال الأصلي باستخدام عائلة العناوين المقصودة.',
    ),
    source:
        'https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/ipconfig',
  ),
  WiredFailureCase(
    id: 'wired-case-mac-learned-toward-uplink',
    preferBeforeConcept: true,
    title: _l(
      'A MAC learned on an uplink is not necessarily directly connected',
      'عنوان MAC على وصلة صاعدة لا يحدد منفذ الجهاز النهائي',
    ),
    signals: [
      'mac address learned on an uplink not the access port',
      'mac learned on the uplink but where is the device',
      'عنوان mac متعلم على الوصلة الصاعدة وليس منفذ الوصول',
    ],
    symptom: _l(
      'A dynamic entry points toward the direction frames arrived. If that direction is an uplink, the endpoint may be behind another switch.',
      'يشير الإدخال الديناميكي إلى الاتجاه الذي جاءت منه الإطارات. إذا كان الاتجاه وصلة صاعدة فقد يكون الجهاز خلف مبدّل آخر.',
    ),
    lookalikes: _l(
      'A static or system entry does not prove the host sent a frame. A MAC can also appear legitimately in separate VLANs.',
      'الإدخال الثابت أو الخاص بالنظام لا يثبت أن الجهاز أرسل إطاراً. وقد يظهر عنوان MAC نفسه بصورة مشروعة في VLAN مختلفة.',
    ),
    observe: _l(
      'Use `show mac address-table vlan <vlan>`. If the entry points to an uplink, identify the peer with `show lldp neighbors detail` or the wiring diagram and repeat the lookup in that VLAN.',
      'استخدم `show mac address-table vlan <vlan>`. إذا أشار الإدخال إلى وصلة صاعدة فحدّد الجار عبر `show lldp neighbors detail` أو المخطط وكرر البحث في VLAN نفسها.',
    ),
    example: _l(
      'SW1 learns an address on Po1 toward SW2, which sees it on Gi0/8 in the same VLAN. Inspect Gi0/8 on SW2 instead of treating Po1 as the host port.',
      'يتعلم SW1 العنوان على Po1 باتجاه SW2، ويراه SW2 على Gi0/8 في VLAN نفسها. افحص Gi0/8 على SW2 بدلاً من اعتبار Po1 منفذ الجهاز.',
    ),
    fix: _l(
      'Verify the access port and the reported traffic problem before changing the uplink.',
      'تحقق من منفذ الوصول ومن مشكلة الحركة المذكورة قبل تعديل الوصلة الصاعدة.',
    ),
    verify: _l(
      'Repeat the lookup in the intended VLAN and test the actual endpoint.',
      'كرر البحث في VLAN المقصودة واختبر الجهاز الفعلي.',
    ),
    source:
        'https://www.cisco.com/c/en/us/td/docs/switches/lan/catalyst2960x/software/15_2_5_e/command_reference/b_1525e_consolidated_2960x_cr/b_1525e_consolidated_2960x_cr_chapter_01011.pdf#page=104',
  ),
  WiredFailureCase(
    id: 'wired-case-arp-same-ip-different-adapters',
    preferBeforeConcept: true,
    title: _l(
      'Same IP appears with different MAC addresses on different adapters',
      'العنوان نفسه يظهر بعنواني MAC مختلفين على محولين مختلفين',
    ),
    signals: [
      'same ip shows different mac addresses on two adapters',
      'same arp ip different mac on separate adapters',
      'العنوان نفسه يظهر بعنواني mac مختلفين على محولين مختلفين',
    ],
    symptom: _l(
      'Compare the address entries on the same adapter and in the same routing context. Separate interfaces and VRFs can legitimately have overlapping IP addresses.',
      'قارن الإدخالات على المحوّل نفسه وضمن سياق التوجيه نفسه. قد تتداخل العناوين بصورة مشروعة بين واجهات أو VRF مختلفة.',
    ),
    lookalikes: _l(
      'Two mappings within one scope warrant a fresh capture, but a gateway failover or changed interface can also change the observed MAC.',
      'يستدعي اختلاف الربط داخل النطاق نفسه لقطة جديدة، لكن تبديل البوابة أو تغيير الواجهة قد يغيّر عنوان MAC الملاحظ أيضاً.',
    ),
    observe: _l(
      'Use `arp -a` and read the Interface heading on Windows; on Linux use `ip -4 neigh show dev <iface>`. On a router include the relevant VRF. Compare captures with the same source, timestamp context, and intended segment.',
      'استخدم `arp -a` واقرأ عنوان Interface في ويندوز، أو `ip -4 neigh show dev <iface>` في لينكس. على الموجّه حدّد VRF الصحيح. قارن لقطات للمصدر والوقت والشبكة المقصودة نفسها.',
    ),
    example: _l(
      '192.0.2.1 under two different adapters is not evidence that two devices claim that address on one segment.',
      'ظهور 192.0.2.1 تحت محوّلين مختلفين لا يثبت أن جهازين يستخدمان العنوان نفسه على الوصلة نفسها.',
    ),
    fix: _l(
      'Only change the address configuration after confirming a genuine conflict in the same layer-2 segment.',
      'لا تعدل إعدادات العناوين إلا بعد تأكيد تعارض حقيقي ضمن مقطع طبقة الوصلة نفسه.',
    ),
    verify: _l(
      'Verify the neighbor entry again in the intended interface context and test the original flow.',
      'تحقق من إدخال الجار مجدداً ضمن سياق الواجهة المطلوبة واختبر الاتصال الأصلي.',
    ),
    source:
        'https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/arp',
  ),
  WiredFailureCase(
    id: 'wired-case-arp-offlink-destination-incomplete',
    preferBeforeConcept: true,
    title: _l(
      'An off-link destination is being resolved directly by ARP',
      'يحاول الجهاز اكتشاف عنوان وجهة بعيدة مباشرة عبر ARP',
    ),
    signals: [
      'arp for a remote destination is incomplete instead of the gateway',
      'arp tries the remote address instead of the gateway',
      'يحاول arp اكتشاف عنوان الوجهة البعيدة بدلا من البوابة',
    ],
    symptom: _l(
      'For a destination reached through a next hop, Ethernet address resolution normally targets that next hop, not the remote destination itself.',
      'بالنسبة إلى وجهة تُوصل عبر قفزة تالية، يستهدف اكتشاف عنوان إيثرنت القفزة التالية عادةً، لا الوجهة البعيدة نفسها.',
    ),
    lookalikes: _l(
      'An overly broad prefix, an explicit on-link route, or an intentional Proxy ARP design can make a remote-looking address appear on-link.',
      'قد تجعل بادئة واسعة أكثر من اللازم أو مسار مباشر صريح أو تصميم Proxy ARP مقصود عنواناً يبدو بعيداً وكأنه على الوصلة نفسها.',
    ),
    observe: _l(
      'Read the route selected for the exact destination with `ip route get <destination>` or inspect the equivalent routing table. Compare the intended prefix and next hop with the actual ARP question.',
      'اقرأ المسار المختار للوجهة نفسها باستخدام `ip route get <destination>` أو افحص جدول التوجيه المكافئ. قارن البادئة والقفزة التالية المقصودتين بسؤال ARP الفعلي.',
    ),
    example: _l(
      'If 10.20.1.34/16 ARPs for 10.20.2.30 but both subnets are intended to be /24, confirm the host prefix before changing the gateway.',
      'إذا حاول 10.20.1.34/16 اكتشاف 10.20.2.30 عبر ARP بينما التصميم يستخدم /24 لكلتا الشبكتين، تحقق من بادئة الجهاز قبل تغيير البوابة.',
    ),
    fix: _l(
      'Correct the confirmed prefix or route only. Do not add a static ARP entry to hide an incorrect routing decision.',
      'صحح البادئة أو المسار المؤكد خلله فقط. لا تضف إدخال ARP ثابتاً لإخفاء قرار توجيه خاطئ.',
    ),
    verify: _l(
      'Verify address resolution now targets the intended next hop and repeat the original connectivity test.',
      'تحقق من أن اكتشاف العنوان يستهدف القفزة التالية المقصودة ثم أعد اختبار الاتصال الأصلي.',
    ),
    source: 'https://www.rfc-editor.org/rfc/rfc826.html',
  ),
  WiredFailureCase(
    id: 'wired-case-stp-root-differs-by-vlan',
    title: _l(
      'Spanning tree shows different root bridges for two VLANs',
      'تظهر شجرة الامتداد جسراً جذرياً مختلفاً لكل من شبكتين افتراضيتين',
    ),
    signals: [
      'stp root differs between vlan 10 and vlan 20',
      'stp root differs between vlan and vlan',
      'stp root bridge differs between vlans',
      'الجسر الجذري مختلف بين vlans في stp',
    ],
    symptom: _l(
      'Per-VLAN spanning tree can elect a different root for each VLAN. In MST, compare instance membership first because multiple VLANs may share one tree.',
      'يمكن لشجرة الامتداد لكل VLAN اختيار جذر مختلف لكل شبكة. وفي MST افحص توزيع الشبكات على المثيلات أولاً لأن عدة شبكات قد تشترك في شجرة واحدة.',
    ),
    lookalikes: _l(
      'Different roots can be intentional for load distribution. A partial capture or outputs from different switches and times can also lead to a misleading comparison.',
      'قد يكون اختلاف الجذور مقصوداً لتوزيع الحمل. وقد تؤدي لقطة ناقصة أو مخرجات من أجهزة وأوقات مختلفة إلى مقارنة مضللة.',
    ),
    observe: _l(
      'On the same switch run `show spanning-tree vlan 10` and the corresponding command for VLAN 20. Compare the Root ID and Bridge ID in each section, and verify which ports forward for each VLAN.',
      'على المبدّل نفسه شغّل `show spanning-tree vlan 10` والأمر المقابل للشبكة 20. قارن Root ID وBridge ID داخل كل قسم وتحقق من المنافذ التي تمرّر الحركة لكل شبكة.',
    ),
    example: _l(
      'SW1 can be root for VLAN 10 while it follows SW2 for VLAN 20. A local root marker for VLAN 10 does not carry over to VLAN 20.',
      'قد يكون SW1 جذراً للشبكة 10 ويتبع SW2 في الشبكة 20. إشارة الجذر المحلي في الشبكة 10 لا تنطبق على الشبكة 20.',
    ),
    fix: _l(
      'Confirm the intended root placement and forwarding paths before changing bridge priorities.',
      'تحقق من توزيع الجذور ومسارات التمرير المقصودة قبل تغيير أولويات الجسور.',
    ),
    verify: _l(
      'Verify the expected root and actual forwarding path for each affected VLAN or MST instance after correction.',
      'تحقق من الجذر المتوقع ومسار التمرير الفعلي لكل VLAN أو مثيل MST متأثر بعد التصحيح.',
    ),
    source:
        'https://www.cisco.com/c/en/us/td/docs/routers/ios-xe/lan-wan/lan-wan/m_lsw-span-tree-prot.html',
  ),
  WiredFailureCase(
    id: 'wired-case-discovery-unexpected-remote-port',
    title: _l(
      'Discovery shows an unexpected remote port',
      'يظهر الاكتشاف منفذاً بعيداً غير متوقع',
    ),
    signals: [
      'lldp local port shows the wrong remote port',
      'cdp shows an unexpected remote port',
      'يعرض lldp منفذا بعيدا غير متوقع',
    ],
    symptom: _l(
      'The local interface is where the advertisement was heard. The advertised port ID belongs to the peer, and the peer may use a different port naming convention.',
      'الواجهة المحلية هي التي استلمت الإعلان. أما معرّف المنفذ المعلن فيخص الجار، وقد يستخدم الجار طريقة مختلفة لتسمية المنافذ.',
    ),
    lookalikes: _l(
      'A stale neighbor entry, a renamed switch, or an unexpected patch can all make the record look wrong. A name alone is not proof of which cable was moved.',
      'قد يجعل إدخال قديم أو تغيير اسم المبدّل أو توصيلة غير متوقعة السجل يبدو خاطئاً. الاسم وحده لا يثبت أي كابل تم نقله.',
    ),
    observe: _l(
      'Use `show lldp neighbors detail` on both ends, compare chassis ID and local/remote ports, then verify against the intended wiring. For access or trunk behavior inspect the actual switchport separately.',
      'استخدم `show lldp neighbors detail` على الطرفين وقارن معرّف الجهاز والمنفذين المحلي والبعيد ثم طابقهما مع مخطط التوصيل. افحص إعداد المنفذ نفسه للتأكد من وضع الوصول أو الربط.',
    ),
    example: _l(
      'Local Gi0/1 can legitimately connect to remote Ethernet1/5. The numbers do not have to match.',
      'يمكن أن يتصل المنفذ المحلي Gi0/1 بالمنفذ البعيد Ethernet1/5 بصورة صحيحة. لا يلزم تطابق الرقمين.',
    ),
    fix: _l(
      'Update documentation if the verified wiring is intentional. Coordinate a physical or configuration change only if the difference is confirmed and unintended.',
      'حدّث التوثيق إن كانت التوصيلة المؤكدة مقصودة. نسّق أي تغيير مادي أو في الإعدادات فقط بعد تأكيد أن الاختلاف غير مقصود.',
    ),
    verify: _l(
      'Repeat the detail checks on both devices and verify the expected VLAN or routed traffic independently.',
      'أعد عرض التفاصيل على الجهازين وتحقق بشكل مستقل من حركة VLAN أو الحركة الموجّهة المتوقعة.',
    ),
    source:
        'https://www.cisco.com/c/en/us/support/docs/network-management/discovery-protocol-cdp/43485-cdponios43485.html',
  ),
  WiredFailureCase(
    id: 'wired-case-discovery-missing-link-up',
    title: _l(
      'Discovery neighbor missing while the link stays up',
      'جار الاكتشاف غير ظاهر رغم أن الوصلة تعمل',
    ),
    signals: [
      'cdp neighbor missing but port is up',
      'cdp neighbor is missing but port is up',
      'lldp neighbor missing but link is up',
      'جار lldp غير ظاهر رغم أن الوصلة تعمل',
    ],
    symptom: _l(
      'CDP and LLDP list received discovery advertisements. An active link can carry traffic without advertising either protocol.',
      'تعرض CDP وLLDP إعلانات الاكتشاف المستلمة. وقد تمرر الوصلة العاملة الحركة دون إرسال أي من البروتوكولين.',
    ),
    lookalikes: _l(
      'A peer may not support the protocol, discovery may be disabled on either side, or an old entry may remain until its hold timer expires.',
      'قد لا يدعم الطرف الآخر البروتوكول، أو يكون الاكتشاف معطلاً على أحد الطرفين، أو يبقى إدخال قديم حتى تنتهي مهلته.',
    ),
    observe: _l(
      'Compare `show interfaces <port>` on both ends with `show cdp interface <port>` or the LLDP interface status. If it is a switch link, verify the expected VLAN and traffic separately.',
      'قارن `show interfaces <port>` على الطرفين مع `show cdp interface <port>` أو حالة LLDP على الواجهة. إذا كانت وصلة مبدّل فتحقق من VLAN والحركة المتوقعتين بشكل منفصل.',
    ),
    example: _l(
      'A non-Cisco peer may advertise LLDP and not appear in the CDP table even when the connection is fine.',
      'قد يعلن جهاز من شركة أخرى عبر LLDP ولا يظهر في جدول CDP رغم سلامة الاتصال.',
    ),
    fix: _l(
      'If discovery is intentionally disabled, leave it disabled. Correct a confirmed interface, VLAN, or discovery configuration issue only if the intended design requires it.',
      'إذا كان الاكتشاف معطلاً عمداً فاتركه كما هو. صحح خللاً مؤكداً في الواجهة أو VLAN أو إعداد الاكتشاف فقط إذا تطلب التصميم المقصود ذلك.',
    ),
    verify: _l(
      'Confirm the correct interface and actual traffic behavior. A discovery entry is not proof of IP reachability.',
      'تحقق من الواجهة الصحيحة وسلوك الحركة الفعلي. ظهور جار في جدول الاكتشاف لا يثبت إمكانية الوصول عبر IP.',
    ),
    source:
        'https://www.cisco.com/c/en/us/support/docs/network-management/discovery-protocol-cdp/43485-cdponios43485.html',
  ),
  WiredFailureCase(
    id: 'wired-case-ping-error-counted-as-received',
    title: _l(
      'Ping counts a received packet but the source is an ICMP error',
      'يعرض ping حزمة مستلمة لكنها رسالة خطأ ICMP',
    ),
    signals: [
      'ping received one but destination host unreachable',
      'ping 0 percent loss but destination unreachable',
      'ping shows received but replies are destination unreachable',
      'يعرض ping حزمة مستلمة لكن الوجهة غير قابلة للوصول',
    ],
    symptom: _l(
      'Read the reply text and address, not only the received count. A router or the local host can send an ICMP error without the target answering an echo.',
      'اقرأ نص الرد وعنوانه لا عدد الحزم المستلمة وحده. قد يرسل الموجّه أو الجهاز المحلي خطأ ICMP دون أي رد صدى من الوجهة.',
    ),
    lookalikes: _l(
      'An echo reply from the target, a destination-unreachable message, and a timeout are different observations. None alone verifies an application port.',
      'ردّ الصدى من الوجهة، ورسالة تعذّر الوصول، وانتهاء المهلة ملاحظات مختلفة. ولا تثبت أي منها بمفردها عمل منفذ تطبيق.',
    ),
    observe: _l(
      'Compare the intended destination with the source and type of each reply in the pasted `ping` output. Use the exact address family and interface, then inspect the failing route or neighbor from the device that sent the error when you have access.',
      'قارن عنوان الوجهة المطلوبة بمصدر ونوع كل رد في مخرجات `ping`. استخدم عائلة العناوين والواجهة نفسيهما، ثم افحص المسار أو الجار المتعذر لدى الجهاز الذي أرسل الخطأ إذا أمكن الوصول إليه.',
    ),
    example: _l(
      'When a ping to 2001:db8::3 receives a Destination Unreachable from fe80::1, it records an error from the router, not an echo reply from 2001:db8::3.',
      'إذا وردت رسالة تعذّر الوصول من fe80::1 عند اختبار 2001:db8::3 فهي خطأ من الموجّه وليست رد صدى من 2001:db8::3.',
    ),
    fix: _l(
      'Verify the source, address family, and routing or link condition before changing configuration.',
      'تحقق من المصدر وعائلة العناوين وحالة التوجيه أو الوصلة قبل تعديل الإعدادات.',
    ),
    verify: _l(
      'Repeat the same test and verify actual echo replies from the requested address; test the application separately.',
      'أعد الاختبار نفسه وتحقق من ردود الصدى الفعلية من العنوان المطلوب، ثم اختبر التطبيق بشكل منفصل.',
    ),
    source: 'https://www.rfc-editor.org/rfc/rfc4443.html#section-3.1',
  ),

  WiredFailureCase(
    id: 'wired-case-dual-stack-only-one-family-fails',
    title: _l(
      'A dual-stack destination works over only one address family',
      'تعمل وجهة ثنائية المكدس عبر عائلة عناوين واحدة فقط',
    ),
    signals: [
      'ipv4 ping works but ipv6 ping fails to the same hostname',
      'same hostname works on ipv4 but fails on ipv6',
      'اسم المضيف نفسه يعمل على ipv4 ويفشل على ipv6',
    ],
    symptom: _l(
      'A name can resolve to different IPv4 and IPv6 destinations. Successful probes over one family do not verify the other family’s path.',
      'قد يحل الاسم إلى وجهات مختلفة لعائلتي IPv4 وIPv6. نجاح المسابر عبر عائلة واحدة لا يثبت سلامة مسار العائلة الأخرى.',
    ),
    lookalikes: _l(
      'The client may use a cached result or fall back to the other family. IPv6 echo loss is also different from an IPv6 application connection failure.',
      'قد يستخدم العميل نتيجة مخزّنة أو ينتقل تلقائياً إلى العائلة الأخرى. كما أن فقد ردود صدى IPv6 يختلف عن فشل اتصال التطبيق عبر IPv6.',
    ),
    observe: _l(
      'Compare A and AAAA answers for the same name. Test `ping -4 <host>` and `ping -6 <host>` separately and record the actual addresses. Then check the route, source address, and application port in the failing family.',
      'قارن نتيجتي A وAAAA للاسم نفسه. شغّل `ping -4 <host>` و`ping -6 <host>` منفصلين وسجل العناوين الفعلية. ثم افحص المسار وعنوان المصدر ومنفذ التطبيق في العائلة التي تفشل.',
    ),
    example: _l(
      'The A result may serve HTTPS correctly while the AAAA result points to a different listener or network.',
      'قد تعمل خدمة HTTPS على نتيجة A بينما تشير نتيجة AAAA إلى مستمع أو شبكة مختلفة.',
    ),
    fix: _l(
      'Correct the verified error in the failing address family. Do not remove a working address record based on one ping.',
      'صحح الخلل المؤكد في العائلة التي تفشل. لا تحذف سجل عنوان يعمل بناءً على اختبار ping واحد.',
    ),
    verify: _l(
      'Verify the service over IPv4 and IPv6 independently from the failing client.',
      'تحقق من الخدمة عبر IPv4 وIPv6 بشكل مستقل من العميل المتأثر.',
    ),
    source: 'https://www.rfc-editor.org/rfc/rfc8305.html',
  ),
  WiredFailureCase(
    id: 'wired-case-trace-reaches-app-fails',
    title: _l(
      'Traceroute reaches the destination but the application fails',
      'يصل التتبّع إلى الوجهة لكن التطبيق يفشل',
    ),
    signals: [
      'traceroute reaches the destination but https fails',
      'traceroute reaches target but the application times out',
      'التتبع يصل الى الوجهة لكن التطبيق يفشل',
    ],
    symptom: _l(
      'A successful trace confirms replies to those probes. It does not prove that the application port works or that application traffic uses the same path.',
      'يؤكد التتبّع الناجح وصول ردود لهذه المسابر، لكنه لا يثبت عمل منفذ التطبيق ولا أن اتصالات التطبيق تسلك المسار نفسه.',
    ),
    lookalikes: _l(
      'A silent intermediate hop can still forward traffic. An explicit rejection is different from silence, and neither identifies the complete failure without the test context.',
      'قد تمرّر قفزة وسيطة صامتة الحركة. والرفض الصريح مختلف عن غياب الرد، لكن لا يكفي أي منهما لتحديد العطل كاملاً دون سياق الاختبار.',
    ),
    observe: _l(
      'Compare the application’s exact hostname, resolved address family, destination port, and source with the trace. Test the actual service from the failing client; on Windows use `Test-NetConnection <host> -Port <port>` for a TCP reachability check.',
      'قارن اسم المضيف وعائلة العنوان ومنفذ الوجهة والمصدر في التطبيق بما اختبره التتبّع. اختبر الخدمة من العميل المتأثر؛ في ويندوز يمكنك استخدام `Test-NetConnection <host> -Port <port>` لفحص الوصول عبر TCP.',
    ),
    example: _l(
      'An IPv4 trace reaching a server does not explain why an HTTPS client choosing its IPv6 address times out.',
      'وصول تتبّع IPv4 إلى الخادم لا يفسر انتهاء مهلة عميل HTTPS إذا كان يختار عنوان IPv6 الخاص به.',
    ),
    fix: _l(
      'Correct the verified service, policy, address family, or forwarding issue. Do not change routing only because a trace hop is silent.',
      'صحح الخلل المؤكد في الخدمة أو السياسة أو عائلة العناوين أو التمرير. لا تغيّر التوجيه لمجرد صمت إحدى قفزات التتبّع.',
    ),
    verify: _l(
      'Verify the original application request from the same client; report port reachability and application success separately.',
      'تحقق من طلب التطبيق الأصلي من العميل نفسه، وميّز بين قابلية الوصول إلى المنفذ ونجاح التطبيق.',
    ),
    source:
        'https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/tracert',
  ),
  WiredFailureCase(
    id: 'wired-case-linux-mark-policy-route',
    title: _l(
      'Linux policy selects a route by packet mark',
      'سياسة لينكس تختار المسار حسب علامة الحزمة',
    ),
    signals: [
      'linux route get without mark differs from the marked application',
      'linux fwmark policy route lookup differs',
      'أمر route get دون علامة يعطي مسارا مختلفا في لينكس',
    ],
    symptom: _l(
      'A lookup without a packet mark cannot reproduce a flow whose matching rule requires a mark.',
      'عملية البحث دون علامة حزمة لا تعيد إنتاج نتيجة اتصال تشترط قاعدته وجود علامة.',
    ),
    lookalikes: _l(
      'The application may also use a different source address or network namespace. Finding a matching rule does not guarantee its table has a usable route.',
      'قد يستخدم التطبيق عنوان مصدر أو مساحة شبكة مختلفة أيضاً. مطابقة قاعدة لا تضمن أن جدولها يحتوي على مسار صالح.',
    ),
    observe: _l(
      'Read `ip rule show` for the rule priority and mark mask. If the application’s mark is known, compare `ip route get <destination> from <source> mark <fwmark>` with the same lookup without that mark in the same namespace.',
      'افحص `ip rule show` لمعرفة الأولوية وقناع العلامة. إذا كانت علامة التطبيق معروفة فقارن `ip route get <destination> from <source> mark <fwmark>` مع البحث نفسه دون علامة وفي مساحة الشبكة نفسها.',
    ),
    example: _l(
      'A rule matching mark 0x20/0xff looks at the low eight bits; use the real value seen for the flow rather than guessing from the rule alone.',
      'القاعدة التي تطابق 0x20/0xff تفحص البتات الثمانية الدنيا. استخدم قيمة العلامة الفعلية للاتصال بدلاً من تخمينها من القاعدة وحدها.',
    ),
    fix: _l(
      'Confirm the intended routing policy and the actual mark assignment before editing a rule or route.',
      'تحقق من سياسة التوجيه المقصودة ومن إسناد العلامة الفعلي قبل تعديل قاعدة أو مسار.',
    ),
    verify: _l(
      'Run the same scoped lookup again and then verify the application’s actual connection.',
      'أعد عملية البحث بالسياق نفسه ثم اختبر اتصال التطبيق الفعلي.',
    ),
    source: 'https://man7.org/linux/man-pages/man8/ip-rule.8.html',
  ),
  WiredFailureCase(
    id: 'wired-case-linux-source-policy-route',
    title: _l(
      'Linux chooses a different route for different source addresses',
      'لينكس يختار مساراً مختلفاً حسب عنوان المصدر',
    ),
    signals: [
      'linux chooses a different route depending on the source address',
      'linux route differs by source address',
      'linux route lookup changes with the source address',
      'لينكس يختار مسارا مختلفا حسب عنوان المصدر',
    ],
    symptom: _l(
      'Linux policy rules can select a different routing table for the same destination depending on the source or another selector. A default shown in the main table is not necessarily the default for the failing connection.',
      'قد تختار قواعد السياسة في لينكس جدول توجيه مختلفاً للوجهة نفسها حسب عنوان المصدر أو معيار آخر. ظهور مسار افتراضي في الجدول الرئيسي لا يعني أنه مسار الاتصال الفاشل.',
    ),
    lookalikes: _l(
      'A different route is not always an error. Source routing policy or the application’s network namespace may make the difference intentional.',
      'اختلاف المسار ليس خطأ دائماً. قد تكون سياسة توجيه المصدر أو مساحة الشبكة الخاصة بالتطبيق سبباً مقصوداً للاختلاف.',
    ),
    observe: _l(
      'Read `ip rule show` and run `ip route get <destination> from <source>` for the actual source in the correct network namespace. When comparing IPv6, use the `ip -6` form.',
      'اعرض `ip rule show` ونفّذ `ip route get <destination> from <source>` بعنوان المصدر الفعلي داخل مساحة الشبكة الصحيحة. استخدم صيغة `ip -6` عند فحص IPv6.',
    ),
    example: _l(
      'Traffic from 192.0.2.8 may use table 100, while traffic from another local address to the same destination uses the main table.',
      'قد تستخدم الحركة من 192.0.2.8 الجدول 100، بينما تستخدم الحركة من عنوان محلي مختلف إلى الوجهة نفسها الجدول الرئيسي.',
    ),
    fix: _l(
      'If the selected route is wrong, correct the intended policy or its table rather than adding an unrelated default to the main table.',
      'إذا كان المسار المختار خاطئاً فصحح السياسة المقصودة أو جدولها بدلاً من إضافة مسار افتراضي غير مرتبط في الجدول الرئيسي.',
    ),
    verify: _l(
      'Repeat the lookup for the same destination and source, then test the actual application. The lookup does not prove successful packet delivery.',
      'أعد البحث للوجهة والمصدر نفسيهما ثم اختبر التطبيق الفعلي. نجاح البحث عن المسار لا يثبت وصول الحزم.',
    ),
    source: 'https://man7.org/linux/man-pages/man8/ip-rule.8.html',
  ),
  WiredFailureCase(
    id: 'wired-case-ipv6-neighbor-stale',
    preferBeforeConcept: true,
    title: _l(
      'An IPv6 neighbor is STALE but traffic works',
      'جار IPv6 في حالة STALE والحركة تعمل',
    ),
    signals: [
      'ipv6 neighbor stale but traffic works',
      'ipv6 neighbor is stale but ping works',
      'ipv6 neighbor cache stale normal',
      'جار ipv6 في حالة stale والحركة تعمل',
    ],
    symptom: _l(
      'STALE is a cached link-layer mapping without recent reachability confirmation. It does not by itself mean a failed neighbor.',
      'تعني STALE وجود ربط مخزّن لعنوان طبقة الوصلة دون تأكيد حديث لإمكانية الوصول. ولا تعني وحدها فشل الجار.',
    ),
    lookalikes: _l(
      'INCOMPLETE means address resolution has not completed. Linux FAILED records a failed attempt. Neither state by itself identifies the cause.',
      'تعني INCOMPLETE أن اكتشاف عنوان الجار لم يكتمل. وتسجل FAILED في لينكس محاولة فاشلة. لا تكفي أي من الحالتين وحدها لتحديد السبب.',
    ),
    observe: _l(
      'Use `ip -6 neigh show dev <iface>` on Linux or `show ipv6 neighbors` on IOS. Compare the same address on the same interface before and after normal traffic.',
      'استخدم `ip -6 neigh show dev <iface>` على لينكس أو `show ipv6 neighbors` على IOS. قارن العنوان نفسه على الواجهة نفسها قبل مرور الحركة العادية وبعدها.',
    ),
    example: _l(
      'The same link-local address can appear on two interfaces and refer to different neighbors.',
      'قد يظهر العنوان المحلي للوصلة نفسه على واجهتين ويشير إلى جارين مختلفين.',
    ),
    fix: _l(
      'If traffic works, leave normal cache aging alone. Do not flush the table just because a row says STALE.',
      'إذا كانت الحركة تعمل فاترك التقادم الطبيعي للذاكرة المؤقتة. لا تمسح الجدول لمجرد ظهور STALE.',
    ),
    verify: _l(
      'Repeat the application test and verify the relevant interface and next hop.',
      'أعد اختبار التطبيق وتحقق من الواجهة والقفزة التالية المعنيتين.',
    ),
    source: 'https://www.rfc-editor.org/rfc/rfc4861.html#section-7.3.2',
  ),
  WiredFailureCase(
    id: 'wired-case-ipv6-nd-incomplete',
    preferBeforeConcept: true,
    title: _l(
      'An IPv6 neighbor stays INCOMPLETE',
      'يبقى جار IPv6 في حالة INCOMPLETE',
    ),
    signals: [
      'ipv6 neighbor stays incomplete',
      'ipv6 neighbor discovery stays incomplete',
      'ndp stays incomplete for the next hop',
      'جار ipv6 يبقى في حالة incomplete',
    ],
    symptom: _l(
      'A persistent INCOMPLETE state means link-layer address resolution is not finishing for that neighbor on that interface.',
      'تعني حالة INCOMPLETE المستمرة أن اكتشاف عنوان طبقة الوصلة لا يكتمل لهذا الجار على هذه الواجهة.',
    ),
    lookalikes: _l(
      'A brief INCOMPLETE state can appear during initial resolution. A neighbor that resolves normally while an application fails needs a separate route or service check.',
      'قد تظهر حالة INCOMPLETE لفترة وجيزة عند بدء الاكتشاف. إذا اكتمل الاكتشاف وفشل التطبيق فافحص المسار أو الخدمة بشكل منفصل.',
    ),
    observe: _l(
      'Check `show ipv6 neighbors` and `show ipv6 interface <iface>` on IOS, or `ip -6 addr show dev <iface>` on Linux. Confirm the exact link and whether a Neighbor Solicitation gets the matching Neighbor Advertisement.',
      'افحص `show ipv6 neighbors` و`show ipv6 interface <iface>` على IOS أو `ip -6 addr show dev <iface>` على لينكس. تحقق من الوصلة المعنية وهل تحصل رسالة Neighbor Solicitation على رد Neighbor Advertisement الموافق.',
    ),
    example: _l(
      'A solicitation seen on the sending interface but not on the peer supports checking the VLAN or link path before blaming routing.',
      'إذا ظهرت رسالة الطلب على واجهة الإرسال ولم تصل للطرف الآخر فافحص VLAN أو مسار الوصلة قبل لوم التوجيه.',
    ),
    fix: _l(
      'Correct only a confirmed addressing, VLAN, link, or local filtering issue. Do not assume the default route caused same-link address resolution to fail.',
      'صحح فقط المشكلة المؤكدة في العنونة أو VLAN أو الوصلة أو التصفية المحلية. لا تفترض أن المسار الافتراضي تسبب في فشل الاكتشاف على الوصلة نفسها.',
    ),
    verify: _l(
      'Verify the expected link-layer mapping appears on the correct interface and repeat the original traffic test.',
      'تحقق من ظهور ربط طبقة الوصلة المتوقع على الواجهة الصحيحة وأعد اختبار الحركة الأصلي.',
    ),
    source: 'https://www.rfc-editor.org/rfc/rfc4861.html#section-7.2.2',
  ),
  WiredFailureCase(
    id: 'wired-case-no-default-specific-routes-work',
    title: _l(
      'No default route, but some remote networks still work',
      'لا يوجد مسار افتراضي لكن بعض الشبكات البعيدة تعمل',
    ),
    signals: [
      'no default route but specific routes still work',
      'no gateway of last resort but remote subnets work',
      'لا يوجد مسار افتراضي لكن بعض الشبكات البعيدة تعمل',
    ],
    symptom: _l(
      'A missing default route only removes the catch-all choice. A destination can still match a connected, static, or learned route with a more specific prefix.',
      'غياب المسار الافتراضي يعني غياب خيار عام فقط. قد تتطابق الوجهة مع مسار متصل أو ثابت أو متعلّم ذي بادئة أكثر تحديداً.',
    ),
    lookalikes: _l(
      'An existing route with an unresolved next hop, a missing return route, or a lookup in the wrong VRF can also cause failure.',
      'قد يحدث الفشل أيضاً عند وجود مسار بقفزة تالية غير محلولة، أو غياب مسار العودة، أو البحث ضمن VRF غير صحيح.',
    ),
    observe: _l(
      'Compare `show ip route <destination>` for a working and failing address. If the source is in a VRF, use `show ip route vrf <name> <destination>` in that exact table, then check the next hop and return path.',
      'قارن `show ip route <destination>` لعنوان يعمل وآخر يفشل. إذا كان المصدر ضمن VRF فاستخدم `show ip route vrf <name> <destination>` في الجدول الصحيح، ثم افحص القفزة التالية ومسار العودة.',
    ),
    example: _l(
      '192.0.2.10 can use a learned 192.0.2.0/24 route even if an unlisted destination has no route at all.',
      'يمكن للعنوان 192.0.2.10 استخدام المسار المتعلّم 192.0.2.0/24 حتى إذا لم يوجد أي مسار لوجهة غير مدرجة.',
    ),
    fix: _l(
      'Restore the intended route and return path. Add a default only if the routing design calls for a catch-all in that table.',
      'استعد المسار المطلوب ومسار العودة. لا تضف مساراً افتراضياً إلا إذا كان تصميم التوجيه يتطلب خياراً عاماً في ذلك الجدول.',
    ),
    verify: _l(
      'Repeat the lookup for the exact destination and verify the intended next hop and end-to-end traffic.',
      'كرر البحث عن الوجهة المحددة، وتحقق من القفزة التالية المقصودة ومن مرور الحركة بين الطرفين.',
    ),
    source: 'https://www.rfc-editor.org/rfc/rfc1812.html#section-5.2.4.3',
  ),
  WiredFailureCase(
    id: 'wired-case-nat-translation-but-no-reply',
    title: _l(
      'A NAT mapping exists but replies never arrive',
      'توجد ترجمة NAT لكن الردود لا تصل',
    ),
    signals: [
      'nat translation exists but no reply',
      'nat mapping exists but replies never arrive',
      'nat table has an entry but the connection times out',
      'ترجمة nat موجودة لكن الردود لا تصل',
    ],
    symptom: _l(
      'An entry in the translation table is not proof that packets for this connection passed in both directions. Static mappings can exist with no user traffic.',
      'ظهور ترجمة في الجدول لا يثبت أن حزم هذا الاتصال مرت في الاتجاهين. قد توجد ترجمة ثابتة دون أي حركة من المستخدم.',
    ),
    lookalikes: _l(
      'An entry for another port or protocol is not evidence for the failed flow. A large cumulative misses counter does not by itself diagnose a full pool.',
      'وجود ترجمة لمنفذ أو بروتوكول آخر لا يثبت شيئاً عن الاتصال الفاشل. ارتفاع عداد misses التراكمي لا يثبت نفاد عناوين المجمّع.',
    ),
    observe: _l(
      'While reproducing one allowed flow, compare `show ip nat translations` and `show ip nat statistics` before and after the attempt. Match the protocol, addresses, and ports; verify the relevant routes and whether the destination replies.',
      'أثناء اختبار اتصال مسموح واحد، قارن `show ip nat translations` و`show ip nat statistics` قبل المحاولة وبعدها. طابق البروتوكول والعناوين والمنافذ وتحقق من المسارات المعنية ومن رد الوجهة.',
    ),
    example: _l(
      'A static mapping can appear for a server that is not listening. Confirm the service is reachable on the inside before changing translation rules.',
      'يمكن أن تظهر ترجمة ثابتة لخادم لا يستمع على المنفذ المطلوب. تحقق من توفر الخدمة من الجهة الداخلية قبل تعديل قواعد الترجمة.',
    ),
    fix: _l(
      'Fix only the confirmed routing, service, policy, or translation issue. Do not clear all mappings to test a single connection.',
      'أصلح فقط الخلل المؤكد في التوجيه أو الخدمة أو السياسة أو الترجمة. لا تمسح كل الترجمات لاختبار اتصال واحد.',
    ),
    verify: _l(
      'Repeat the same connection and verify request and response paths using the expected translation.',
      'أعد اختبار الاتصال نفسه وتحقق من مسار الطلب والرد باستخدام الترجمة المتوقعة.',
    ),
    source:
        'https://www.cisco.com/en/US/docs/ios-xml/ios/ipaddr_nat/configuration/15-0s/iadnat-monmain.html',
  ),
  WiredFailureCase(
    id: 'wired-case-ospf-two-way-different-roles',
    title: _l(
      'OSPF 2-WAY is not always a failed adjacency',
      'حالة 2-WAY في OSPF لا تعني دائماً فشل الجيرة',
    ),
    signals: [
      'ospf stays 2-way between two drothers',
      'ospf 2way drother normal',
      'ospf 2-way on a point-to-point link',
      'هل حالة 2-way في ospf طبيعية',
    ],
    symptom: _l(
      '2-WAY shows bidirectional hellos. Whether these peers should form a full adjacency depends on the network type and their roles.',
      'تعني 2-WAY أن رسائل Hello تمر في الاتجاهين. ويتوقف وجوب قيام جيرة كاملة على نوع الشبكة ودور كل طرف.',
    ),
    lookalikes: _l(
      'On a broadcast segment, two DROTHER routers can remain in 2-WAY with each other. A pair involving the DR or BDR, or a point-to-point pair, is expected to form an adjacency.',
      'على شبكة بث، قد يبقى موجهان من نوع DROTHER في حالة 2-WAY فيما بينهما. أما الزوج الذي يضم DR أو BDR، أو الزوج على وصلة نقطة إلى نقطة، فمن المتوقع أن يشكل جيرة كاملة.',
    ),
    observe: _l(
      'On both routers, compare `show ip ospf interface <iface>` with `show ip ospf neighbor` for the same link. The neighbor’s role in the summary is not the local router’s role.',
      'على الموجّهين، قارن `show ip ospf interface <iface>` مع `show ip ospf neighbor` للوصلة نفسها. دور الجار في الملخص ليس دور الموجّه المحلي.',
    ),
    example: _l(
      'Two DROTHER routers can each be FULL with the DR while staying 2-WAY with one another.',
      'يمكن أن يكون موجهان من نوع DROTHER في حالة FULL مع DR وفي حالة 2-WAY فيما بينهما.',
    ),
    fix: _l(
      'If 2-WAY is expected for that pair, leave it alone. If a full adjacency is expected, verify roles and configured network type on both ends before changing either.',
      'إذا كانت 2-WAY متوقعة لهذا الزوج فلا تعدل شيئاً. وإذا كانت الجيرة الكاملة متوقعة فتحقق من الأدوار ونوع الشبكة المهيأ على الطرفين قبل تعديل أي منهما.',
    ),
    verify: _l(
      'Confirm the required adjacencies are FULL and verify that the expected routes are learned.',
      'تأكد من أن علاقات الجيرة المطلوبة في حالة FULL، وتحقق من تعلّم المسارات المتوقعة.',
    ),
    source: 'https://www.rfc-editor.org/rfc/rfc2328.html#section-10.4',
  ),
  WiredFailureCase(
    id: 'wired-case-bgp-established-zero-prefixes',
    title: _l(
      'BGP is established but shows zero prefixes',
      'جلسة BGP قائمة لكن لا تستقبل أي بادئات',
    ),
    signals: [
      'BGP is established but receives zero prefixes',
      'BGP established with 0 prefixes',
      'جلسة bgp قائمة لكن لا تستقبل أي بادئات',
    ],
    symptom: _l(
      'A numeric 0 in State/PfxRcd means the BGP session is Established for the displayed summary, not that it failed to connect.',
      'الرقم 0 في State/PfxRcd يعني أن الجلسة قائمة في الملخص المعروض، وليس أنها فشلت في الاتصال.',
    ),
    lookalikes: _l(
      'Zero may be expected, or the peer may not advertise the route in this address family, or inbound policy may reject it. A received prefix can also be absent from the forwarding table for a separate reason.',
      'قد يكون الصفر متوقعاً، أو قد لا يعلن الطرف الآخر المسار في هذه العائلة، أو قد ترفضه سياسة الاستيراد. وقد لا يظهر مسار مستلم في جدول التمرير لسبب آخر.',
    ),
    observe: _l(
      'Check `show bgp ipv6 unicast summary` for IPv6 unicast, or the matching summary for the actual family and VRF. Check the sender’s advertised-routes and the receiver’s import policy for the same peer and prefix.',
      'افحص `show bgp ipv6 unicast summary` لمسارات IPv6 أحادية الإرسال، أو الملخص المناسب للعائلة وVRF الفعليين. قارن إعلانات المرسل بسياسة الاستيراد عند المستقبِل لنفس الجار والبادئة.',
    ),
    example: _l(
      'An established IPv6 peer with zero prefixes does not prove its IPv4 session is down.',
      'وجود جار IPv6 بجلسة قائمة وصفر بادئات لا يثبت تعطل جلسة IPv4.',
    ),
    fix: _l(
      'If the prefix should be present, correct only the confirmed family, advertisement, or import-policy issue. Do not restart a working session as a first test.',
      'إذا كان يجب أن تظهر البادئة، صحح فقط الخلل المؤكد في العائلة أو الإعلان أو سياسة الاستيراد. لا تعد تشغيل الجلسة القائمة كاختبار أول.',
    ),
    verify: _l(
      'Verify that the exact prefix is received and separately check that the intended route is usable in the correct routing table.',
      'تحقق من استلام البادئة المحددة، ثم افحص بشكل منفصل إمكانية استخدام المسار في جدول التوجيه الصحيح.',
    ),
    source:
        'https://www.cisco.com/c/en/us/td/docs/ios-xml/ios/ipv6/command/ipv6-cr-book/ipv6-s1.html',
  ),
  WiredFailureCase(
    id: 'wired-case-bgp-maximum-prefix-shutdown',
    title: _l(
      'BGP stopped after hitting a prefix limit',
      'جار BGP توقف بسبب حد البادئات',
    ),
    signals: [
      'bgp idle pfxct',
      'bgp idle pfxrcd',
      'bgp neighbor hit maximum-prefix',
      'جار bgp توقف بسبب حد البادئات',
    ],
    symptom: _l(
      'A prefix-limit state points to the configured maximum-prefix check, not by itself a broken TCP path.',
      'تشير حالة حد البادئات إلى فحص الحد الأقصى المهيأ، ولا تثبت بحد ذاتها فشل مسار TCP.',
    ),
    lookalikes: _l(
      'Idle (Admin) means administrative shutdown. Ordinary Idle without a qualifier does not prove either an administrative shutdown or a prefix-limit event.',
      'تعني Idle (Admin) إيقافاً إدارياً. أما Idle وحدها فلا تثبت إيقافاً إدارياً أو بلوغ حد البادئات.',
    ),
    observe: _l(
      'Use `show ip bgp neighbors <peer>` for IPv4 unicast, or the matching address-family and VRF command. Compare the peer’s expected routes, the configured maximum-prefix, and any matching log entry.',
      'استخدم `show ip bgp neighbors <peer>` لمسارات IPv4 أحادية الإرسال، أو الأمر المطابق لعائلة العناوين وVRF. قارن المسارات المتوقعة للجار بحد maximum-prefix ورسالة السجل المطابقة.',
    ),
    example: _l(
      'When a peer is expected to send one default route but sends many more, verify what it is advertising before assuming the limit is too low.',
      'إذا كان من المتوقع أن يعلن الجار مساراً افتراضياً واحداً وأعلن أكثر، تحقق من إعلاناته قبل افتراض أن الحد منخفض.',
    ),
    fix: _l(
      'Correct an unintended advertisement first. Change the limit only if the approved route count warrants it, and coordinate recovery according to the platform’s documented behavior.',
      'صحح الإعلان غير المقصود أولاً. لا تعدل الحد إلا إذا كان عدد المسارات المعتمد يتطلب ذلك، ونسق الاستعادة حسب سلوك المنصة الموثق.',
    ),
    verify: _l(
      'Confirm the session is Established in the intended address family, receives the approved prefixes, and no longer reports a prefix-limit event.',
      'تأكد أن الجلسة قائمة في العائلة المقصودة وتستلم البادئات المعتمدة ولا تعيد تسجيل تجاوز الحد.',
    ),
    source:
        'https://www.cisco.com/c/en/us/td/docs/ios-xml/ios/ipv6/command/ipv6-cr-book/ipv6-s1.html',
  ),
  WiredFailureCase(
    id: 'wired-case-route-global-not-client-vrf',
    title: _l(
      'A route exists globally but the client uses a different routing table',
      'المسار موجود في جدول التوجيه العام لكن العميل في VRF مختلفة',
    ),
    signals: [
      'route is in the global table but missing in the vrf',
      'global ping works but ping from the vrf fails',
      'المسار موجود في الجدول العام لكنه غير موجود في vrf',
    ],
    requiredSignalGroups: [
      ['vrf'],
      ['global routing table', 'global table', 'جدول التوجيه العام'],
      ['route is missing', 'missing route', 'no route', 'المسار غير موجود'],
    ],
    symptom: _l(
      'A global-table lookup or ping does not exercise the route table that forwards traffic for a client interface in a VRF.',
      'البحث في الجدول العام أو نجاح Ping منه لا يختبر جدول التوجيه الذي يستخدمه منفذ العميل داخل VRF.',
    ),
    lookalikes: _l(
      'A missing usable route in the client VRF is different from a route in that VRF with unresolved next hop or a missing return route. Compare the exact destination, not just whether a default route appears somewhere.',
      'غياب مسار قابل للاستخدام داخل VRF العميل يختلف عن وجوده فيها مع تعذّر حل القفزة التالية أو غياب مسار العودة. قارن الوجهة نفسها، لا مجرد ظهور مسار افتراضي في أحد الجداول.',
    ),
    observe: _l(
      'On IOS XE, use `show ip vrf interfaces` to identify the client-facing interface context. Compare `show ip route <destination>` with `show ip route vrf <name> <destination>` for exactly the same IP. If the VRF has a route, check next-hop resolution and the return path in the intended context.',
      'على IOS XE استخدم `show ip vrf interfaces` لتحديد سياق واجهة العميل. قارن `show ip route <destination>` مع `show ip route vrf <name> <destination>` للعنوان نفسه. إذا وجد مسار في VRF، افحص القفزة التالية ومسار العودة ضمن السياق المقصود.',
    ),
    example: _l(
      'The global table has a route for 198.51.100.10, but the GUEST VRF has no match or usable default. A successful global ping is not evidence that GUEST can reach that destination.',
      'يوجد مسار عام إلى 198.51.100.10، لكن VRF المسماة GUEST لا تحتوي مساراً مطابقاً ولا افتراضياً قابلاً للاستخدام. نجاح Ping من الجدول العام لا يعني أن GUEST يمكنها الوصول إلى الوجهة.',
    ),
    fix: _l(
      'Confirm whether the destination is meant to be reachable in that VRF. If it is, restore only the approved route and return path. Do not leak routes or move interfaces between tables just to make a global ping succeed.',
      'تأكد أولاً أن الوجهة مسموحة من هذه الـ VRF. إذا كانت كذلك، أعد فقط المسار المعتمد ومسار العودة. لا تسرّب المسارات ولا تنقل الواجهات بين الجداول لمجرد إنجاح Ping.',
    ),
    verify: _l(
      'Repeat the lookup in the client VRF and test from a representative client. Where available, use `ping vrf <name> <destination>` as a separate router-side check.',
      'أعد البحث في VRF العميل واختبر من جهاز عميل مناسب. إن كان الأمر متاحاً، استخدم `ping vrf <name> <destination>` للتحقق بشكل منفصل من الراوتر.',
    ),
    source:
        'https://www.cisco.com/c/en/us/td/docs/routers/ios/config/17-x/ip-routing/b-ip-routing/m_ir-vrf-tunnels.html',
  ),
  WiredFailureCase(
    id: 'wired-case-mac-flap-loop-or-move',
    title: _l(
      'The same MAC keeps moving between switch ports in one VLAN',
      'عنوان MAC نفسه ينتقل باستمرار بين منافذ ضمن VLAN واحدة',
    ),
    signals: [
      'same mac keeps flapping between two ports in the same vlan',
      'same mac keeps moving between two ports in the same vlan',
      'عنوان mac نفسه يتنقل باستمرار بين منفذين في نفس vlan',
    ],
    requiredSignalGroups: [
      ['mac'],
      ['keeps flapping', 'keeps moving', 'flaps repeatedly', 'يتنقل باستمرار'],
      ['same vlan', 'one vlan', 'نفس vlan'],
      ['two ports', 'between ports', 'بين منفذين'],
    ],
    symptom: _l(
      'Repeated learning of a source MAC on different ports in one VLAN is worth investigating. One move after a known failover or client move does not prove a loop.',
      'تكرار تعلّم عنوان MAC على منافذ مختلفة في VLAN واحدة يستدعي الفحص. انتقال واحد بعد تبديل معروف للمسار أو انتقال العميل لا يثبت وجود حلقة.',
    ),
    lookalikes: _l(
      'A rapid sequence with rising broadcast counters may indicate a loop. Steady moves between two endpoints can also indicate duplicate use of the address; a brief move synchronized with an approved failover can be expected.',
      'قد يشير التبدل السريع مع ارتفاع عدادات البث إلى حلقة. وقد يشير التبدل بين جهازين إلى استخدام العنوان نفسه. أما التبدل القصير المتزامن مع انتقال احتياطي معتمد فقد يكون متوقعاً.',
    ),
    observe: _l(
      'Record timestamp, MAC, VLAN and both ports from repeated log entries. On supported Catalyst switches, read `show mac address-table address <mac> vlan <vlan>` and `show spanning-tree vlan <vlan>`. Check whether both ports lead back to the same downstream segment, or whether two distinct endpoints are sourcing that MAC.',
      'سجّل الوقت وعنوان MAC والـ VLAN والمنفذين من رسائل السجل المتكررة. على Catalyst المدعوم اقرأ `show mac address-table address <mac> vlan <vlan>` و`show spanning-tree vlan <vlan>`. تحقّق هل يصل المنفذان إلى القطاع نفسه أم يرسل جهازان مختلفان بعنوان MAC نفسه.',
    ),
    example: _l(
      'A lab switch sees the same VLAN 30 MAC alternate every second between two links to one downstream switch. That points to checking redundancy and STP on those links first, not to assuming every MAC move indicates a loop.',
      'يرى سويتش مختبري عنوان MAC واحداً في VLAN 30 يتبدل كل ثانية بين رابطين لسويتش أدنى واحد. يبدأ الفحص من التكرار وSTP على الرابطين، وليس من اعتبار كل انتقال للعنوان حلقة.',
    ),
    fix: _l(
      'Correct a confirmed cabling, aggregation or STP fault according to the approved topology. For a verified duplicate MAC, fix the duplicate source. Do not disable the logged ports until you know their role and impact.',
      'أصلح خلل التوصيل أو التجميع أو STP بعد تأكيده وفق المخطط المعتمد. إذا تأكد تكرار MAC فأصلح مصدر التكرار. لا تعطل المنافذ المذكورة قبل معرفة دورها وتأثيرها.',
    ),
    verify: _l(
      'Observe the same MAC and VLAN during comparable traffic. Confirm the unauthorized moves stop and the intended redundant path still behaves as designed.',
      'راقب عنوان MAC والـ VLAN نفسيهما أثناء مرور حركة مماثلة. تأكد من توقف التنقل غير المتوقع ومن استمرار المسار الاحتياطي المقصود بالعمل كما صُمم.',
    ),
    source:
        'https://www.cisco.com/c/en/us/support/docs/ip/syslog/221140-troubleshoot-mac-address-flap-notificati.html',
  ),

  WiredFailureCase(
    id: 'wired-case-dhcp-lease-wrong-options',
    title: _l(
      'The client gets a DHCP lease but learns the wrong settings',
      'يحصل العميل على عنوان DHCP لكن بإعدادات خاطئة',
    ),
    signals: [
      'dhcp gives an ip but the gateway is wrong',
      'dhcp gives an ip but dns is wrong',
      'يحصل على عنوان dhcp لكن البوابة خاطئة',
      'يحصل على عنوان dhcp لكن خادم dns خاطئ',
    ],
    requiredSignalGroups: [
      ['dhcp', 'dchp'],
      [
        'gets a lease',
        'got a lease',
        'got an ip',
        'obtained an ip',
        'receives a lease',
        'حصل على عنوان',
        'أخد ip',
      ],
      [
        'wrong gateway',
        'gateway is wrong',
        'wrong dns server',
        'dns server is wrong',
        'بوابة خاطئة',
        'خادم dns خاطئ',
        'gateway غلط',
      ],
    ],
    symptom: _l(
      'Getting an IPv4 address does not prove the default router or DNS settings are correct. Compare what the client learned with the approved settings for its subnet.',
      'الحصول على عنوان IPv4 لا يثبت صحة إعدادات البوابة أو DNS. قارن الإعدادات التي تلقاها العميل بما هو معتمد لشبكته الفرعية.',
    ),
    lookalikes: _l(
      'A correct on-link gateway and working access to a known remote IP but failed name lookups point toward DNS, not pool exhaustion. A wrong gateway can break off-subnet access even when the client can resolve a name.',
      'إذا كانت البوابة صحيحة ويمكن الوصول إلى عنوان بعيد معروف لكن يفشل حل الأسماء، فافحص DNS بدل افتراض نفاد العناوين. قد تمنع بوابة خاطئة الوصول خارج الشبكة حتى لو نجح حل الأسماء.',
    ),
    observe: _l(
      'Read `ipconfig /all` on Windows. Compare the DHCP server, subnet mask, router option 3 and DNS option 6 with the expected scope. If the current lease differs from that scope, compare the DHCPACK for this client in an authorized capture, including its server identifier.',
      'اقرأ `ipconfig /all` على Windows. قارن خادم DHCP وقناع الشبكة وخيار البوابة option 3 وخيار DNS المسمى option 6 بإعدادات النطاق المتوقع. عند وجود اختلاف، قارن رسالة DHCPACK الخاصة بالعميل ومعرّف خادمها في التقاط مأذون.',
    ),
    example: _l(
      'A lab PC leases 192.0.2.40/24 and can reach a known remote IP, but was given 192.0.2.53 as DNS instead of the documented .54 resolver. That isolates the next check to the DNS setting, not the number of free leases.',
      'يحصل حاسوب في مختبر على 192.0.2.40/24 ويصل إلى عنوان بعيد معروف، لكنه يتلقى 192.0.2.53 لإعداد DNS بدلاً من الخادم الموثق الذي ينتهي بـ .54. هنا يبدأ الفحص من إعداد DNS لا من عدد العناوين المتاحة.',
    ),
    fix: _l(
      'Correct only the confirmed option on the intended scope. If the ACK was correct but the client configuration differs, inspect a client override, an older lease, or another active adapter before changing the server.',
      'صحّح فقط الخيار الذي ثبت خطؤه في النطاق المقصود. إذا كانت رسالة ACK صحيحة وإعدادات الجهاز مختلفة، فافحص الإعداد اليدوي أو مدة صلاحية الإيجار القديم أو وجود واجهة نشطة أخرى قبل تغيير الخادم.',
    ),
    verify: _l(
      'Renew a test client under your control, then verify its gateway, a known remote IP and a DNS lookup separately.',
      'جدّد إيجار جهاز اختبار تملكه، ثم تحقّق بشكل مستقل من البوابة والوصول إلى عنوان بعيد معروف وحل اسم DNS.',
    ),
    source: 'https://datatracker.ietf.org/doc/html/rfc2132#section-3.5',
  ),
  WiredFailureCase(
    id: 'wired-case-link-errors-duplex-or-medium',
    title: _l(
      'An Ethernet link stays up while errors keep rising',
      'يبقى اتصال Ethernet قائماً بينما تزداد الأخطاء',
    ),
    signals: [
      'link is up but crc errors keep increasing',
      'port stays up but late collisions keep increasing',
      'الرابط يعمل لكن أخطاء crc تزداد',
      'المنفذ يعمل لكن late collisions تزداد',
    ],
    requiredSignalGroups: [
      [
        'link is up',
        'link stays up',
        'port stays up',
        'interface is up',
        'port is up',
        'still has link',
        'الرابط يعمل',
        'اللينك شغال',
      ],
      ['crc', 'fcs', 'late collisions'],
      [
        'increasing',
        'rising',
        'climbing',
        'keeps going up',
        'تزداد',
        'عم تزيد',
      ],
    ],
    symptom: _l(
      'A link can maintain carrier while dropping frames. A counter rising during the problem is more useful than a large number accumulated before it.',
      'قد يبقى الرابط متصلاً رغم فقد الإطارات. ارتفاع العداد أثناء المشكلة أهم من قيمة كبيرة تراكمت قبل حدوثها.',
    ),
    lookalikes: _l(
      'Rising CRC or FCS errors alone do not prove a duplex mismatch; suspect the cable, optics or interface too. Late collisions on one end plus different operating duplex on the two verified peers supports a mismatch.',
      'ارتفاع CRC أو FCS وحده لا يثبت اختلاف وضع الازدواجية؛ افحص الكابل أو الوحدة الضوئية أو الواجهة أيضاً. ارتفاع late collisions في طرف مع اختلاف وضع الازدواجية الفعلي في الطرفين يدعم فرضية عدم التطابق.',
    ),
    observe: _l(
      'On both endpoints, read `show interfaces <interface>` or the equivalent status. Confirm they are connected peers, compare operating speed and duplex, then read CRC/FCS and late collisions twice over a short interval without clearing the counters.',
      'اقرأ `show interfaces <interface>` أو الأمر المكافئ على الطرفين. تأكد أنهما متصلان مباشرة، وقارن السرعة ووضع الازدواجية الفعليين، ثم اقرأ عدادات CRC/FCS وlate collisions مرتين خلال فترة قصيرة دون تصفيرها.',
    ),
    example: _l(
      'One peer reports half duplex and increasing late collisions while the opposite peer reports full duplex. That supports a duplex mismatch. If both are full duplex and only CRC climbs, that evidence does not support the same conclusion.',
      'إذا أظهر طرف وضع half duplex مع زيادة late collisions وأظهر الطرف المقابل وضع full duplex، فهذا يدعم عدم التطابق. أما إذا كان الطرفان full duplex وارتفع CRC فقط، فلا تكفي النتيجة للوصول إلى الاستنتاج نفسه.',
    ),
    fix: _l(
      'Coordinate compatible link settings on both ends only if mismatch is confirmed. Otherwise isolate the suspected cable, optic or port using a known-good substitute and an approved maintenance window.',
      'نسّق إعدادات متوافقة على الطرفين فقط بعد تأكيد عدم التطابق. وإلا فاعزل الكابل أو الوحدة الضوئية أو المنفذ المشتبه به باستخدام بديل سليم وفي وقت صيانة معتمد.',
    ),
    verify: _l(
      'Compare fresh counter deltas on both ends under comparable traffic, and confirm the original symptom no longer occurs.',
      'قارن تغير العدادات على الطرفين تحت حمل مماثل، وتأكد من اختفاء المشكلة الأصلية.',
    ),
    source:
        'https://www.cisco.com/c/en/us/support/docs/switches/catalyst-6500-series-switches/12027-53.html',
  ),

  WiredFailureCase(
    id: 'wired-case-dns-different-response-codes',
    preferBeforeConcept: true,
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
      'If one member is marked P and another is marked s in the same summary, the first is bundled while the second is suspended. Link LEDs alone cannot tell you why the second member is suspended. A member marked H is hot standby, not suspended. If the bundle shows M, check its minimum-links requirement separately.',
      'إذا ظهر عضو بالحالة P وآخر بالحالة s في الملخص نفسه، فالأول ضمن الحزمة والثاني معلق. أضواء الوصلة وحدها لا تكشف سبب تعليق العضو الثاني. العضو بعلامة H في وضع الاستعداد وليس معلّقاً. وإذا ظهرت العلامة M على الحزمة، فتحقق من الحد الأدنى للوصلات المطلوبة بشكل منفصل.',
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
    preferBeforeConcept: true,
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
    preferBeforeConcept: true,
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
  WiredFailureCase(
    id: 'wired-case-dns-negative-cache-after-add',
    preferBeforeConcept: true,
    title: _l(
      'An authoritative DNS answer is positive but a resolver still returns NXDOMAIN',
      'خادم DNS الموثوق يعيد السجل لكن المحلل ما زال يعيد NXDOMAIN',
    ),
    signals: [
      'authoritative dns has the record but the resolver still returns nxdomain',
      'added the dns record but the resolver still returns nxdomain',
      'خادم dns الموثوق يعيد السجل لكن المحلل ما زال يعيد nxdomain',
    ],
    symptom: _l(
      'A recursive resolver can temporarily reuse a previously cached negative response after a record is published. Different DNS views and inconsistent authoritative replies can look the same.',
      'قد يستخدم المحلل التكراري رداً سلبياً مخزناً مؤقتاً بعد نشر السجل. وقد يبدو اختلاف منظور DNS أو عدم اتساق الخوادم الموثوقة مماثلاً.',
    ),
    lookalikes: _l(
      'If the intended authoritative servers disagree, investigate zone publication first. If all relevant authoritative servers agree, the affected resolver returns a negative response with a decreasing SOA TTL, and the DNS view matches, that supports a cached negative response.',
      'إذا اختلفت الخوادم الموثوقة المطلوبة، فافحص نشر المنطقة أولاً. وإذا اتفقت كلها وأعاد المحلل رداً سلبياً مع TTL متناقص لسجل SOA ومن المنظور نفسه، فهذا يدعم فرضية التخزين السلبي المؤقت.',
    ),
    observe: _l(
      'Query the same exact name and type from the affected client’s resolver and, where authorized, use `dig @<authoritative-ip> <fqdn>. A +norecurse` at each relevant authority. Confirm the AA flag on the authoritative response; on the negative reply compare the SOA and its remaining TTL.',
      'استعلم عن الاسم والنوع نفسيهما من محلل العميل المتأثر، وعند توفر التفويض شغّل `dig @<authoritative-ip> <fqdn>. A +norecurse` لدى كل خادم موثوق ذي صلة. تحقق من علامة AA في الرد الموثوق وقارن سجل SOA وTTL المتبقي في الرد السلبي.',
    ),
    example: _l(
      'Both authorities return the intended A record. The affected resolver returns NXDOMAIN with a matching SOA and its TTL falls from 120 to 90 seconds over 30 seconds. That supports a cached response, not a missing record at those authorities.',
      'يعيد الخادمان الموثوقان سجل A المطلوب. يعيد المحلل NXDOMAIN مع SOA متطابق وينخفض TTL من 120 إلى 90 ثانية خلال 30 ثانية. هذا يدعم أن الرد مخزّن ولا يعني أن السجل مفقود لدى الخادمين.',
    ),
    fix: _l(
      'If the cache explanation is confirmed, allow the relevant entry to expire or have the authorized operator handle that entry. If authoritative answers differ, fix publication for the intended view instead. Avoid changing unrelated records or globally flushing shared caches.',
      'إذا ثبت أن السبب هو التخزين المؤقت، فانتظر انتهاء مدة الإدخال المعني أو دع المسؤول المخول يعالجه. إذا اختلفت الردود الموثوقة، فأصلح النشر للمنظور المطلوب. تجنب تغيير سجلات غير مرتبطة أو مسح ذاكرة مشتركة بالكامل.',
    ),
    verify: _l(
      'Repeat the exact query from the affected client after expiry and confirm the intended answer. If the old response returns, recheck DNS view, authority consistency and resolver policy.',
      'أعد الاستعلام نفسه من العميل المتأثر بعد انتهاء المدة وتحقق من الرد المقصود. إذا عاد الرد القديم، فأعد فحص المنظور واتساق الخوادم وسياسة المحلل.',
    ),
    source: 'https://www.rfc-editor.org/rfc/rfc2308.html#section-5',
  ),
  WiredFailureCase(
    id: 'wired-case-wifi-peers-isolation',
    preferBeforeConcept: true,
    title: _l(
      'Wi-Fi clients reach the gateway but not each other',
      'أجهزة Wi-Fi تصل إلى البوابة ولا تصل إلى بعضها',
    ),
    signals: [
      'wifi clients reach the gateway but not each other',
      'wifi clients can reach the gateway but not each other',
      'wi-fi clients can reach the gateway but not each other',
      'wi-fi clients reach the gateway but not each other',
      'أجهزة wifi تصل إلى البوابة ولا تصل إلى بعضها',
    ],
    symptom: _l(
      'Gateway access is not proof that peer traffic is permitted. A shared Wi-Fi name does not prove the clients received the same VLAN or policy.',
      'الوصول إلى البوابة لا يثبت السماح بالتواصل بين الأجهزة. واسم شبكة Wi-Fi المشترك لا يثبت أن الأجهزة في VLAN واحدة أو تحت السياسة نفسها.',
    ),
    lookalikes: _l(
      'WLAN peer-to-peer isolation may be intentional. Different VLANs or client roles can require routing and a separate policy. If one protocol fails while a permitted service works, check host filtering rather than assuming WLAN isolation.',
      'قد يكون عزل الأجهزة ضمن WLAN مقصوداً. وقد يتطلب اختلاف VLAN أو دور العميل توجيهاً وسياسة مستقلة. إذا فشل بروتوكول واحد وعملت خدمة مسموحة، فافحص تصفية المضيف بدلاً من افتراض عزل WLAN.',
    ),
    observe: _l(
      'In the controller or simulator, compare the effective VLAN, client role, AP association and peer-to-peer policy for both clients. On each host verify its prefix and test a known permitted peer service, not just ICMP. Scope the checks to the affected WLAN.',
      'قارن VLAN الفعلية ودور العميل ونقطة الوصول وسياسة التواصل المباشر لكلا العميلين في وحدة التحكم أو المحاكي. تحقق من البادئة على كل مضيف واختبر خدمة مسموحة معروفة لا ICMP فقط. احصر الفحص في WLAN المتأثرة.',
    ),
    example: _l(
      'Two clients on the same guest WLAN and effective VLAN both reach the gateway. The controller shows a drop peer-to-peer policy for that WLAN. The policy explains blocked direct communication rather than a failed WAN link.',
      'يصل عميلان إلى البوابة عبر WLAN الضيوف وVLAN الفعلية نفسها. تظهر سياسة إسقاط الحركة المباشرة في وحدة التحكم لهذه الشبكة. تفسر السياسة منع التواصل المباشر وليس تعطل وصلة الإنترنت.',
    ),
    fix: _l(
      'Leave intended guest isolation in place. If approved peer access is required, use its designated managed WLAN or have the administrator correct the specific policy that differs from the approved design.',
      'اترك عزل الضيوف المقصود مفعلاً. إذا لزم تواصل مصرح به، استخدم WLAN المُدارة المخصصة له أو دع المسؤول يصحح السياسة المحددة المخالفة للتصميم المعتمد.',
    ),
    verify: _l(
      'Verify the intended managed-client service and confirm guest-to-guest traffic is still blocked where required.',
      'تحقق من عمل الخدمة المطلوبة للأجهزة المُدارة ومن بقاء تواصل الضيوف محظوراً حيث يلزم.',
    ),
    source:
        'https://www.cisco.com/c/en/us/td/docs/wireless/controller/9800/17-3/config-guide/b_wl_17_3_cg/peer-to-peer-client-support.html',
  ),
];
