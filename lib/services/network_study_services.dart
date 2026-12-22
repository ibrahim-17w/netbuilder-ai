import 'network_study_entry.dart';

const networkStudyServices = <NetworkStudyEntry>[
  NetworkStudyEntry(
    id: "svc-dns-referral",
    title: "DNS referrals versus final answers",
    titleAr: "إحالة DNS مقابل الجواب النهائي",
    aliases: [
      "dns referral response",
      "iterative dns referral",
      "إحالة استعلام dns",
    ],
    english:
        "A referral points the resolver toward a more specific zone’s name servers. It is not the requested address. A recursive resolver can follow the delegation and return the final answer or an error to its client.",
    arabic:
        "توجّه إحالة DNS المحلّل إلى خوادم أسماء منطقة أكثر تخصيصاً، ولا تحتوي بالضرورة على العنوان المطلوب. يمكن للمحلّل التكراري متابعة التفويض وإرجاع الجواب النهائي أو الخطأ إلى جهاز المستخدم.",
    sourceLabel: "RFC 1034, RFC 9499",
  ),
  NetworkStudyEntry(
    id: "svc-dns-glue",
    title: "DNS glue at a delegation",
    titleAr: "عناوين الربط عند تفويض نطاق",
    aliases: [
      "dns glue record",
      "in bailiwick glue record",
      "تفويض النطاق وسجل glue",
    ],
    english:
        "A glue address accompanies some delegations so the resolver can reach a name server without first needing that same server to resolve its name. It supports the delegation and is separate from authoritative data served by the child zone.",
    arabic:
        "يساعد عنوان الربط على الوصول إلى خادم الأسماء عندما يؤدي حل اسم الخادم إلى الاعتماد على الخادم نفسه. هذا العنوان يخدم التفويض، ويختلف عن بيانات المنطقة الفرعية الموثوقة التي يقدّمها خادمها.",
    sourceLabel: "RFC 9471",
  ),
  NetworkStudyEntry(
    id: "svc-dns-nodata",
    title: "NXDOMAIN versus NODATA",
    titleAr: "الفرق بين NXDOMAIN و NODATA",
    aliases: [
      "nxdomain vs nodata",
      "name exists no requested record",
      "الفرق بين nxdomain و nodata",
    ],
    english:
        "NXDOMAIN means the queried name does not exist. NODATA means the name exists but has no data of the requested type. For example, a name with only A can have a successful empty AAAA response. Treat the two outcomes differently when troubleshooting.",
    arabic:
        "تعني NXDOMAIN أن الاسم المطلوب غير موجود. أما NODATA فتعني أن الاسم موجود لكن بلا سجل من النوع المطلوب. مثلاً قد يملك اسم سجل A ويعيد جواب AAAA فارغاً دون خطأ عدم وجود الاسم.",
    sourceLabel: "RFC 2308, RFC 9499",
  ),
  NetworkStudyEntry(
    id: "svc-dns-negative-ttl",
    title: "DNS negative cache TTL",
    titleAr: "مدة تخزين جواب DNS السلبي",
    aliases: [
      "negative dns ttl",
      "negative cache ttl soa",
      "مدة تخزين جواب dns السلبي",
    ],
    english:
        "A resolver may cache a missing name or record type. An authoritative negative reply commonly derives the cache lifetime from the smaller of the SOA’s TTL and MINIMUM field. A newly added record may remain invisible to some clients until their resolver’s old negative answer expires.",
    arabic:
        "قد يخزن المحلّل نتيجة غياب اسم أو نوع سجل. تستند مدة الجواب السلبي الموثوق إلى الأصغر بين TTL لسجل SOA وحقل MINIMUM فيه. قد لا يرى بعض العملاء سجلاً أضيف حديثاً حتى تنتهي نتيجة الغياب القديمة في محلّلهم.",
    sourceLabel: "RFC 2308 §5, RFC 9520",
  ),
  NetworkStudyEntry(
    id: "svc-dns-serial",
    title: "Changing a DNS zone serial",
    titleAr: "تحديث الرقم التسلسلي لمنطقة DNS",
    aliases: [
      "dns soa serial update",
      "zone serial refresh secondary",
      "الرقم التسلسلي لمنطقة dns",
    ],
    english:
        "A secondary compares the zone serial to decide whether its copy is older. Publishing new records without advancing the serial can leave a secondary serving old data. Serial values wrap; treat them according to DNS serial-number arithmetic rather than ordinary comparison of all integers.",
    arabic:
        "يقارن الخادم الثانوي الرقم التسلسلي للمنطقة ليعرف إن كانت نسخته أقدم. قد يستمر في تقديم بيانات قديمة إذا تغيرت السجلات دون تحديث الرقم. الرقم قابل للالتفاف وله حساب خاص في DNS، فلا تستخدم المقارنة العادية في كل الحالات.",
    sourceLabel: "RFC 1982, RFC 1034",
  ),
  NetworkStudyEntry(
    id: "svc-dns-notify",
    title: "DNS NOTIFY versus zone transfer",
    titleAr: "الفرق بين إشعار DNS ونقل المنطقة",
    aliases: [
      "dns notify vs zone transfer",
      "notify secondary check soa",
      "إشعار dns ونقل المنطقة",
    ],
    english:
        "NOTIFY tells a secondary it should promptly check whether the primary zone changed; it does not carry the new zone. If the secondary sees a newer serial, it can fetch a full or incremental transfer according to its configuration.",
    arabic:
        "يطلب NOTIFY من الخادم الثانوي التحقق سريعاً من تغيير المنطقة الأساسية، لكنه لا ينقل السجلات المحدثة بنفسه. إذا رأى الثانوي رقماً تسلسلياً أحدث فيمكنه طلب نقل كامل أو تزايدي حسب الإعدادات.",
    sourceLabel: "RFC 1996, RFC 5936, RFC 1995",
  ),
  NetworkStudyEntry(
    id: "svc-dns-srv",
    title: "DNS SRV priority and weight",
    titleAr: "أولوية ووزن سجل SRV",
    aliases: [
      "srv priority vs weight",
      "dns srv priority and weight",
      "أولوية ووزن سجل srv",
    ],
    english:
        "In SRV, a lower priority is preferred. Weight distributes selection among records at the same priority; it does not override priority. A client also needs the target hostname and port, and must implement SRV lookup for that service.",
    arabic:
        "في SRV تفضّل الأولوية ذات القيمة الأقل. يوزّع الوزن الاختيار بين سجلات من الأولوية نفسها ولا يتغلب على الأولوية. يحتاج العميل كذلك إلى اسم الوجهة والمنفذ وإلى دعم استعلام SRV للخدمة المعنية.",
    sourceLabel: "RFC 2782",
  ),
  NetworkStudyEntry(
    id: "svc-dns-mx",
    title: "DNS MX preference",
    titleAr: "تفضيل خوادم البريد في سجل MX",
    aliases: ["dns mx preference", "lower mx priority", "أولوية سجل mx للبريد"],
    english:
        "An MX record names a receiving mail exchanger, not the user’s mailbox address. Lower preference values should be tried first. The exchanger name must resolve to an address; adding more priorities does not prove the new server accepts mail for that domain.",
    arabic:
        "يسمّي سجل MX خادم استقبال البريد وليس عنوان صندوق المستخدم. تُجرّب قيمة التفضيل الأقل أولاً، ويجب أن يحل اسم الخادم إلى عنوان. وجود سجل MX إضافي لا يثبت أن الخادم الجديد يقبل البريد للنطاق.",
    sourceLabel: "RFC 5321 §5",
  ),
  NetworkStudyEntry(
    id: "svc-dns-revptr",
    title: "Reverse DNS and PTR records",
    titleAr: "الاستعلام العكسي وسجل PTR",
    aliases: [
      "reverse dns ptr",
      "reverse dns ownership",
      "استعلام dns عكسي باستخدام ptr",
    ],
    english:
        "Reverse DNS uses different zones from forward lookups. Publishing an A or AAAA record does not automatically create a PTR. For a hosted IP, the address-space operator often controls reverse delegation or exposes a provider setting.",
    arabic:
        "يستخدم DNS العكسي مناطق منفصلة عن البحث العادي. لا يؤدي نشر A أو AAAA تلقائياً إلى إنشاء PTR. إذا كان العنوان لدى مزود استضافة، فعادةً يتحكم مشغّل العناوين بالتفويض العكسي أو يوفر له إعداداً.",
    sourceLabel: "RFC 1035, RFC 3596",
  ),
  NetworkStudyEntry(
    id: "svc-dns-wildcard",
    title: "DNS wildcard matching",
    titleAr: "مطابقة السجل العام في DNS",
    aliases: [
      "dns wildcard closest encloser",
      "dns wildcard existing name",
      "مطابقة السجل العام في dns",
    ],
    english:
        "A wildcard can synthesize a response for certain names that do not exist; it does not replace records for an existing name. A name can exist yet lack a requested type, so placing a wildcard alongside it does not fill that type automatically.",
    arabic:
        "يمكن لسجل النجمة توليد جواب لبعض الأسماء غير الموجودة لكنه لا يستبدل سجلات اسم موجود. وإذا كان الاسم موجوداً بلا نوع السجل المطلوب فإن وجود سجل نجمة بجانبه لا يضيف ذلك النوع تلقائياً.",
    sourceLabel: "RFC 4592",
  ),
  NetworkStudyEntry(
    id: "svc-dns-trailing-dot",
    title: "DNS trailing dot and search suffix",
    titleAr: "النقطة النهائية ولاحقة بحث DNS",
    aliases: [
      "dns trailing dot",
      "fully qualified name trailing period",
      "النقطة النهائية في اسم dns",
    ],
    english:
        "A DNS name with a final dot is absolute and starts resolution from the named hierarchy. Local resolvers may append configured search suffixes to relative names, so short names can resolve differently on different networks. Compare absolute forms when diagnosing a discrepancy.",
    arabic:
        "اسم DNS المنتهي بنقطة اسم مطلق. قد تضيف الأجهزة لاحقات البحث المضبوطة إلى الأسماء النسبية، ولذلك قد يعطي الاسم القصير نتائج مختلفة على شبكتين. قارن الصيغة المطلقة عند تفسير الفرق.",
    sourceLabel: "RFC 1034 §3.1, RFC 9499",
  ),
  NetworkStudyEntry(
    id: "svc-dns-views",
    title: "Split-horizon DNS",
    titleAr: "نظام DNS بإجابات داخلية وخارجية",
    aliases: [
      "split horizon dns",
      "internal external dns answer",
      "إجابات dns داخلية وخارجية",
    ],
    english:
        "A split configuration gives different DNS answers depending on which resolver or view the client uses, for example a private address inside and a public address outside. Test with the resolver clients actually use. A difference is expected only if it matches the design.",
    arabic:
        "يمكن لإعداد DNS المقسّم تقديم إجابات مختلفة حسب محلّل العميل أو وجهة العرض، مثل عنوان خاص في الداخل وعام في الخارج. اختبر بالمحلّل المستخدم فعلياً ولا تعد الاختلاف صحيحاً إلا إذا طابق التصميم.",
    sourceLabel: "RFC 9499",
  ),
  NetworkStudyEntry(
    id: "svc-dns-authoritative-copy",
    title: "DNS stale secondary zone",
    titleAr: "نسخة قديمة عند خادم DNS ثانوي",
    aliases: [
      "stale authoritative secondary",
      "secondary serves old zone",
      "خادم dns ثانوي يعرض سجلات قديمة",
    ],
    english:
        "If some authoritative servers return an older zone, first compare their SOA serials. Then verify zone transfer and secondary reachability. Lowering the record TTL can change how long clients cache answers, but does not repair a stale authoritative secondary.",
    arabic:
        "إذا قدم بعض الخوادم الموثوقة بيانات قديمة فقارن أرقام SOA التسلسلية أولاً. ثم تحقق من نقل المنطقة ومن إمكانية الوصول بين الخوادم. خفض TTL يؤثر في تخزين العملاء لكنه لا يصلح خادماً ثانوياً لم يحدّث بياناته.",
    sourceLabel: "RFC 1034, RFC 5936",
  ),
  NetworkStudyEntry(
    id: "svc-dns-transport-choice",
    title: "DNS over HTTPS versus DNS over TLS",
    titleAr: "DNS عبر HTTPS مقابل DNS عبر TLS",
    aliases: [
      "dns over https vs dns over tls",
      "doh vs dot dns",
      "الفرق بين doh و dot في dns",
    ],
    english:
        "DoH carries DNS messages over HTTPS; DoT carries them over a dedicated TLS transport. Both protect traffic on the configured client-to-resolver leg and do not independently prove the authority’s records. Choose the transport based on client support, management and network policy.",
    arabic:
        "ينقل DoH رسائل DNS عبر HTTPS، وينقلها DoT ضمن قناة TLS مخصصة. يحميان الاتصال بين العميل والمحلّل المضبوط، لكنهما لا يثبتان وحدهما صحة سجلات المنطقة. يعتمد الاختيار على دعم الأجهزة وسياسة الإدارة.",
    sourceLabel: "RFC 8484, RFC 7858, RFC 9076",
  ),
  NetworkStudyEntry(
    id: "svc-time-dns",
    title: "Service failure from clock drift",
    titleAr: "فشل خدمة بسبب انحراف ساعة الجهاز",
    aliases: [
      "clock drift service failure",
      "wrong clock certificate valid yet",
      "ساعة خاطئة وفشل اتصال مشفر",
    ],
    english:
        "An incorrect clock can make a legitimate certificate look expired or not yet valid, and can confuse time-based logs across devices. Compare timestamps and restore trusted time synchronization before diagnosing the application. Do not disable certificate checks as a fix.",
    arabic:
        "قد تجعل الساعة الخاطئة شهادة سليمة تبدو منتهية أو غير صالحة بعد، كما تربك مقارنة السجلات. قارن التوقيت وأعد مزامنة الساعة من مصدر موثوق قبل تشخيص التطبيق. لا توقف التحقق من الشهادة لإخفاء المشكلة.",
    sourceLabel: "RFC 5280 §4.1.2.5, RFC 5905",
  ),
];
