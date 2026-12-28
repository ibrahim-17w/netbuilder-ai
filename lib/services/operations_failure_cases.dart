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
];
