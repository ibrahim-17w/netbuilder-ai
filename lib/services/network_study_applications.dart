import 'network_study_entry.dart';

/// Read-only application operations and practical offline evidence.
const networkStudyApplications = <NetworkStudyEntry>[
  NetworkStudyEntry(
    id: "apps-ntp-reach",
    title: "NTP reach and selection are different",
    titleAr: "وصول NTP لا يعني اختيار المصدر",
    aliases: [
      "ntp reach and selection are different",
      "وصول NTP لا يعني اختيار المصدر",
      "ntp reach but no selected peer",
      "وصول NTP بلا مصدر مختار",
    ],
    english:
        "A peer can answer requests without being the clock selected by the client. Compare the reach history with the selected peer, synchronization state and offset; a populated reach column alone does not certify time synchronization.",
    arabic:
        "قد يستجيب نظير NTP دون أن يختاره العميل مصدراً للسّاعة. قارن سجل الوصول بالنظير المختار وحالة المزامنة والإزاحة؛ وجود قيمة وصول وحدها لا يثبت دقة التوقيت.",
    sourceLabel: "IETF RFC 5905 and RFC 8633 — NTP and Best Practices",
  ),
  NetworkStudyEntry(
    id: "apps-ntp-offset",
    title: "Interpret NTP offset, delay and dispersion",
    titleAr: "تفسير إزاحة NTP والتأخير والتشتت",
    aliases: [
      "interpret ntp offset, delay and dispersion",
      "تفسير إزاحة NTP والتأخير والتشتت",
      "NTP offset delay dispersion",
      "إزاحة وتأخير وتشتت NTP",
    ],
    english:
        "Offset is the estimated clock difference, delay concerns the exchange path, and dispersion contributes to uncertainty. Record all three and the selected reference before trusting a small displayed offset.",
    arabic:
        "الإزاحة تقدّر فرق الساعتين، والتأخير يتعلق بمسار التبادل، والتشتت يساهم في عدم اليقين. سجّل القيم الثلاث والمصدر المختار قبل الاعتماد على إزاحة معروضة صغيرة.",
    sourceLabel: "IETF RFC 5905 and RFC 8633 — NTP and Best Practices",
  ),
  NetworkStudyEntry(
    id: "apps-ntp-lower",
    title: "Lower stratum is not always a better clock",
    titleAr: "طبقة NTP الأقل لا تعني دائماً توقيتاً أدق",
    aliases: [
      "lower stratum is not always a better clock",
      "طبقة NTP الأقل لا تعني دائماً توقيتاً أدق",
      "lower stratum not accuracy",
      "طبقة NTP والدقة",
    ],
    english:
        "Stratum indicates logical distance from a reference, not guaranteed error. Compare offset history, path quality and selection state before preferring a lower-stratum peer over a more stable nearby source.",
    arabic:
        "تدل الطبقة على البعد المنطقي من المرجع، لا مقدار الخطأ المضمون. قارن تاريخ الإزاحة وجودة المسار وحالة الاختيار قبل تفضيل مصدر أقل طبقة على مصدر قريب أكثر استقراراً.",
    sourceLabel: "IETF RFC 5905 and RFC 8633 — NTP and Best Practices",
  ),
  NetworkStudyEntry(
    id: "apps-ntp-root-distance",
    title: "Use root distance in log-correlation estimates",
    titleAr: "استخدم المسافة الجذرية عند ربط سجلات الأحداث",
    aliases: [
      "use root distance in log-correlation estimates",
      "استخدم المسافة الجذرية عند ربط سجلات الأحداث",
      "NTP root distance log correlation",
      "مسافة جذر NTP وربط السجلات",
    ],
    english:
        "A time estimate has an uncertainty budget influenced by delay and accumulated error. For two hosts, avoid claiming event ordering when their timestamp difference is smaller than their combined uncertainty and sampling resolution.",
    arabic:
        "لتقدير الوقت هامش عدم يقين يتأثر بالتأخير والخطأ المتراكم. لا تجزم بترتيب حدثين على جهازين عندما يكون فرق الطابعين أصغر من مجموع الهوامش ودقة التسجيل.",
    sourceLabel: "IETF RFC 5905 and RFC 8633 — NTP and Best Practices",
  ),
  NetworkStudyEntry(
    id: "apps-ntp-independent",
    title: "Several NTP names can share one failure domain",
    titleAr: "قد تشترك أسماء NTP مختلفة في أصل عطل واحد",
    aliases: [
      "several ntp names can share one failure domain",
      "قد تشترك أسماء NTP مختلفة في أصل عطل واحد",
      "NTP independent references failure domain",
      "استقلال مصادر توقيت NTP",
    ],
    english:
        "Review upstream sources, routing, DNS and power dependencies, not the server count alone. Two names behind the same reference or edge can fail together; describe the expected behavior after one real independent source disappears.",
    arabic:
        "راجع المراجع العليا والتوجيه وDNS والتغذية، لا عدد الأسماء وحده. قد يفشل اسمان يعتمدان على المرجع أو الحافة نفسها معاً؛ وصف سلوك التوقيت عند فقد مصدر مستقل فعلاً.",
    sourceLabel: "IETF RFC 5905 and RFC 8633 — NTP and Best Practices",
  ),
  NetworkStudyEntry(
    id: "apps-ntp-startup",
    title: "A newly booted clock needs a warm-up window",
    titleAr: "الساعة بعد الإقلاع تحتاج مهلة للاستقرار",
    aliases: [
      "a newly booted clock needs a warm-up window",
      "الساعة بعد الإقلاع تحتاج مهلة للاستقرار",
      "NTP boot drift warmup",
      "استقرار NTP بعد بدء التشغيل",
    ],
    english:
        "Treat fresh boot and steady operation as separate checks. Collect the first synchronization time, selected peer and offset history; decide when the dependent application considers time reliable rather than testing only the first reply.",
    arabic:
        "اختبر الإقلاع الجديد والتشغيل المستقر على حدة. سجّل وقت أول مزامنة والمصدر المختار وتاريخ الإزاحة، وحدّد متى يعتمد التطبيق الوقت بدلاً من فحص أول رد فقط.",
    sourceLabel: "IETF RFC 5905 and RFC 8633 — NTP and Best Practices",
  ),
  NetworkStudyEntry(
    id: "apps-ntp-holdover",
    title: "Holdover is not continued synchronization",
    titleAr: "الاستمرار بالساعة المحلية ليس استمراراً للمزامنة",
    aliases: [
      "holdover is not continued synchronization",
      "الاستمرار بالساعة المحلية ليس استمراراً للمزامنة",
      "NTP holdover source loss",
      "استمرار ساعة NTP بعد فقد المصدر",
    ],
    english:
        "During source loss, the local clock may keep an estimate based on its previous discipline. Track time since last good sample and growing uncertainty, not just whether the displayed clock is ticking.",
    arabic:
        "بعد فقد المصدر قد تستمر الساعة المحلية بتقديرها السابق. راقب المدة منذ آخر عينة صالحة وتزايد هامش الخطأ، لا مجرد استمرار عرض الوقت.",
    sourceLabel: "IETF RFC 5905 and RFC 8633 — NTP and Best Practices",
  ),
  NetworkStudyEntry(
    id: "apps-ntp-clock-vs-display",
    title: "Separate UTC synchronization from time-zone display",
    titleAr: "افصل مزامنة UTC عن عرض المنطقة الزمنية",
    aliases: [
      "separate utc synchronization from time-zone display",
      "افصل مزامنة UTC عن عرض المنطقة الزمنية",
      "NTP timezone display mismatch",
      "فرق المنطقة الزمنية ومزامنة NTP",
    ],
    english:
        "If two synchronized systems display times an hour apart, compare UTC timestamps and explicit offsets before adjusting NTP. The local time-zone conversion and the underlying UTC clock are different configuration layers.",
    arabic:
        "إذا عرض جهازان متزامنان وقتين بينهما ساعة فقارن طوابع UTC والإزاحات الصريحة قبل تعديل NTP. تحويل المنطقة الزمنية والساعة المرجعية طبقتا إعداد مختلفتان.",
    sourceLabel: "IETF RFC 3339 and RFC 5905 — Timestamps and NTP",
  ),
  NetworkStudyEntry(
    id: "apps-ntp-poll",
    title: "A slow NTP sample update can be intentional",
    titleAr: "قد يكون بطء تحديث عينات NTP مقصوداً",
    aliases: [
      "a slow ntp sample update can be intentional",
      "قد يكون بطء تحديث عينات NTP مقصوداً",
      "NTP polling interval trend",
      "فاصل استطلاع NTP",
    ],
    english:
        "Stable clients may poll less often than newly started ones. Record poll period and the age of the last sample before calling a quiet graph faulty. Confirm synchronization and uncertainty with enough samples to represent that period.",
    arabic:
        "قد يستطلع العميل المستقر على فترات أطول من عميل بدأ للتو. سجّل فترة الاستطلاع وعمر آخر عينة قبل اعتبار سكون الرسم خللاً. تحقّق من المزامنة وهامش الخطأ بعينات تكفي لتمثيل الفترة.",
    sourceLabel: "IETF RFC 5905 and RFC 8633 — NTP and Best Practices",
  ),
  NetworkStudyEntry(
    id: "apps-ntp-asymmetry",
    title: "NTP round trip does not reveal the two one-way delays",
    titleAr: "زمن ذهاب وعودة NTP لا يكشف تأخير كل اتجاه",
    aliases: [
      "ntp round trip does not reveal the two one-way delays",
      "زمن ذهاب وعودة NTP لا يكشف تأخير كل اتجاه",
      "NTP asymmetric path offset bias",
      "تأثير عدم تماثل المسار على إزاحة NTP",
    ],
    english:
        "Unequal forward and return delays can bias the offset estimate. A stable round trip is not proof of equal directions; compare stability against another approved reference before tightening acceptance tolerances.",
    arabic:
        "يمكن أن يؤثر اختلاف تأخير الذهاب والعودة في تقدير الإزاحة. ثبات الزمن الكلي لا يثبت تساوي الاتجاهين؛ قارن الاستقرار بمرجع معتمد آخر قبل تضييق حدود القبول.",
    sourceLabel: "IETF RFC 5905 and RFC 8633 — NTP and Best Practices",
  ),
  NetworkStudyEntry(
    id: "apps-mail-acceptance",
    title: "Accepted by SMTP is not opened by a user",
    titleAr: "قبول SMTP لا يعني أن المستخدم فتح الرسالة",
    aliases: [
      "accepted by smtp is not opened by a user",
      "قبول SMTP لا يعني أن المستخدم فتح الرسالة",
      "SMTP accepted not user inbox read",
      "قبول SMTP لا يعني قراءة البريد",
    ],
    english:
        "A successful final reply shows the receiving SMTP server accepted responsibility at that hop. It does not show that the recipient read the message or that a later mailbox policy surfaced it. Specify which hop proved acceptance.",
    arabic:
        "يثبت الرد النهائي الناجح أن خادم SMTP المتلقي قبل مسؤولية الرسالة عند تلك المرحلة. لا يثبت قراءتها أو ظهورها لاحقاً في الصندوق. حدّد مرحلة التسليم التي ثبت عندها القبول.",
    sourceLabel: "IETF RFC 5321 — SMTP",
  ),
  NetworkStudyEntry(
    id: "apps-mail-defer",
    title: "Distinguish transient defer from permanent rejection",
    titleAr: "ميّز تأجيل التسليم عن الرفض الدائم",
    aliases: [
      "distinguish transient defer from permanent rejection",
      "ميّز تأجيل التسليم عن الرفض الدائم",
      "SMTP 4xx vs 5xx queue",
      "تأجيل SMTP 4xx ورفض 5xx",
    ],
    english:
        "Use the reply class and the specific enhanced status, if present, to distinguish queued retry from a permanent failure. Report the stage and recipient involved. Avoid repeated manual resubmissions that duplicate queued copies.",
    arabic:
        "استخدم فئة الرد والحالة التفصيلية إن ظهرت للتمييز بين الانتظار لإعادة المحاولة والفشل الدائم. سجّل المرحلة والمستلم المعني. تجنب إعادة إرسال نسخ يدوياً وهي ما زالت في الطابور.",
    sourceLabel: "IETF RFC 5321 — SMTP",
  ),
  NetworkStudyEntry(
    id: "apps-mail-multi-recipient",
    title: "A message can have mixed recipient outcomes",
    titleAr: "قد تختلف نتيجة الرسالة لكل مستلم",
    aliases: [
      "a message can have mixed recipient outcomes",
      "قد تختلف نتيجة الرسالة لكل مستلم",
      "SMTP partial recipients accepted",
      "قبول بعض المستلمين في SMTP",
    ],
    english:
        "When one submission has multiple recipients, some may be accepted and others rejected before the body transfer. Keep per-recipient disposition in the receipt rather than reporting a single message-wide yes or no.",
    arabic:
        "عند الإرسال إلى عدة مستلمين قد يُقبل بعضهم ويُرفض آخرون قبل نقل المحتوى. احتفظ بنتيجة كل مستلم في سجل التسليم بدلاً من حكم واحد على الرسالة كلها.",
    sourceLabel: "IETF RFC 5321 — SMTP",
  ),
  NetworkStudyEntry(
    id: "apps-mail-envelope",
    title: "Envelope recipients are not message headers",
    titleAr: "مستلمو ظرف البريد ليسوا حقول الترويسة",
    aliases: [
      "envelope recipients are not message headers",
      "مستلمو ظرف البريد ليسوا حقول الترويسة",
      "SMTP envelope RCPT versus To",
      "ظرف SMTP وحقل To",
    ],
    english:
        "Routing decisions follow the transport envelope, while displayed headers are part of the message content. In a fictional relay exercise, compare the documented envelope steps with sanitized delivery metadata; do not infer final recipients from the visible To field alone.",
    arabic:
        "يتبع قرار التوجيه ظرف النقل، أما الترويسات المعروضة فهي جزء من المحتوى. قارن في تمرين خيالي خطوات الظرف ببيانات تسليم منقحة؛ لا تستنتج المستلمين النهائيين من حقل To وحده.",
    sourceLabel: "IETF RFC 5321 — SMTP",
  ),
  NetworkStudyEntry(
    id: "apps-mail-null-sender",
    title: "No reply address in a delivery-status envelope",
    titleAr: "عدم وجود عنوان رد في ظرف إشعار التسليم",
    aliases: [
      "no reply address in a delivery-status envelope",
      "عدم وجود عنوان رد في ظرف إشعار التسليم",
      "SMTP null reverse path DSN",
      "المسار العكسي الفارغ لإشعار التسليم",
    ],
    english:
        "A delivery-status message can legitimately have an empty reverse path to prevent recursive nondelivery reports. Distinguish this protocol convention from a missing visible sender field. Escalate unexpected volume through local mail administration.",
    arabic:
        "قد يحمل إشعار حالة التسليم مساراً عكسياً فارغاً بصورة مشروعة لتجنب إشعارات الفشل المتكررة. ميّز ذلك عن غياب حقل المرسل المرئي. أبلغ إدارة البريد إذا كان حجم هذه الإشعارات غير متوقع.",
    sourceLabel: "IETF RFC 5321 — SMTP",
  ),
  NetworkStudyEntry(
    id: "apps-mail-split-stages",
    title: "Separate message submission from relay and mailbox access",
    titleAr: "افصل إيداع البريد وترحيله والوصول إلى الصندوق",
    aliases: [
      "separate message submission from relay and mailbox access",
      "افصل إيداع البريد وترحيله والوصول إلى الصندوق",
      "SMTP submission relay IMAP workflow",
      "مسار إرسال البريد وترحيله وقراءته",
    ],
    english:
        "Check the user's submission service, the relay handoff and the mailbox synchronization independently. An IMAP login can work while submission fails. Use a synthetic message and stage-specific logs, not a real inbox message.",
    arabic:
        "افحص خدمة الإيداع والترحيل ومزامنة صندوق البريد مستقلة. قد ينجح تسجيل IMAP بينما يفشل الإرسال. استخدم رسالة اختبار اصطناعية وسجلاً لكل مرحلة بدلاً من رسالة حقيقية.",
    sourceLabel:
        "IETF RFC 6409, RFC 5321 and RFC 9051 — Submission, SMTP and IMAP",
  ),
  NetworkStudyEntry(
    id: "apps-mail-bounce-transit",
    title: "Read delivery-status notifications by hop and recipient",
    titleAr: "قراءة إشعار التسليم بحسب المرحلة والمستلم",
    aliases: [
      "read delivery-status notifications by hop and recipient",
      "قراءة إشعار التسليم بحسب المرحلة والمستلم",
      "DSN action status per recipient",
      "إجراء وحالة كل مستلم في DSN",
    ],
    english:
        "A delivery status notification can identify a particular recipient, action and status. Treat it as evidence from the reporting system and match its time and identifier to the lab log. It is not a full record of upstream hops.",
    arabic:
        "قد يحدّد إشعار التسليم مستلماً بعينه والإجراء والحالة. اعتبره دليلاً من نظام الإبلاغ وطابق وقته ومعرّفه مع سجل المختبر؛ فهو ليس سجلاً كاملاً للمراحل السابقة.",
    sourceLabel: "IETF RFC 3463 and RFC 3464 — Mail Delivery Status",
  ),
  NetworkStudyEntry(
    id: "apps-mail-queue-age",
    title: "Queue age matters more than a single queue count",
    titleAr: "عمر الطابور أهم من رقم إجمالي واحد",
    aliases: [
      "queue age matters more than a single queue count",
      "عمر الطابور أهم من رقم إجمالي واحد",
      "SMTP queue age oldest retries",
      "عمر طابور SMTP وأقدم محاولة",
    ],
    english:
        "Capture oldest deferral, retry pace and the affected destination class. A steady total can hide old messages that never progress, while a short rise can be a harmless burst. Inspect synthetic IDs without copying bodies to evidence.",
    arabic:
        "سجّل زمن أقدم تأجيل وإيقاع المحاولات وفئة الوجهات المتأثرة. قد يخفي رقم ثابت رسائل عالقة، وقد تكون الزيادة القصيرة مجرد دفعة. افحص معرفات اصطناعية بلا نسخ المحتوى.",
    sourceLabel: "IETF RFC 5321 — SMTP",
  ),
  NetworkStudyEntry(
    id: "apps-mail-routing-handoff",
    title: "Distinguish relay acceptance from final delivery",
    titleAr: "تمييز قبول المرحّل عن التسليم النهائي",
    aliases: [
      "distinguish relay acceptance from final delivery",
      "تمييز قبول المرحّل عن التسليم النهائي",
      "SMTP relay handoff versus mailbox placement",
      "تسليم عبر المرحّل ووضع الرسالة في الصندوق",
    ],
    english:
        "Make a chronological record of submission, relay acceptance and final mailbox action if those records exist. If the last observable record is a relay reply, mark later delivery as unverified rather than inferring it from silence.",
    arabic:
        "سجّل إيداع الرسالة ثم قبول المرحّل ثم الإجراء النهائي في الصندوق إن وُجد سجل له. إذا توقفت الأدلة عند رد المرحّل فصنّف التسليم اللاحق كغير متحقق منه بدلاً من استنتاجه من الصمت.",
    sourceLabel: "IETF RFC 3463 and RFC 3464 — Mail Delivery Status",
  ),
  NetworkStudyEntry(
    id: "apps-imap-uid",
    title: "IMAP UID and sequence number are not interchangeable",
    titleAr: "معرّف IMAP الثابت ليس رقم الترتيب",
    aliases: [
      "imap uid and sequence number are not interchangeable",
      "معرّف IMAP الثابت ليس رقم الترتيب",
      "IMAP UID versus message sequence",
      "الفرق بين UID ورقم الرسالة في IMAP",
    ],
    english:
        "Sequence numbers can shift when messages are removed. For a persistent local association, identify a message by its UID within the mailbox and the mailbox's UIDVALIDITY, not by its current sequence position alone.",
    arabic:
        "قد تتغير أرقام الترتيب عند إزالة الرسائل. للربط المحلي المستمر استخدم UID داخل صندوق البريد مع قيمة UIDVALIDITY للصندوق، لا ترتيب الرسالة الحالي فقط.",
    sourceLabel: "IETF RFC 9051 — IMAP4rev2",
  ),
  NetworkStudyEntry(
    id: "apps-imap-uidvalidity",
    title: "A mailbox UIDVALIDITY change invalidates cached identities",
    titleAr: "تغيّر UIDVALIDITY يبطل هويات الصندوق المخزّنة",
    aliases: [
      "a mailbox uidvalidity change invalidates cached identities",
      "تغيّر UIDVALIDITY يبطل هويات الصندوق المخزّنة",
      "IMAP UIDVALIDITY changed local cache",
      "تغير UIDVALIDITY وذاكرة IMAP",
    ],
    english:
        "On a UIDVALIDITY change, cached UIDs no longer establish the same message identities. Rebuild the local association from the current mailbox instead of attaching an old seen flag or deletion decision to the new snapshot.",
    arabic:
        "عند تغيّر UIDVALIDITY لا تعود قيم UID المخزنة دليلاً على هوية الرسائل نفسها. أعد ربطها بالصندوق الحالي بدلاً من إسناد علامة قراءة أو حذف قديمة إلى المجموعة الجديدة.",
    sourceLabel: "IETF RFC 9051 — IMAP4rev2",
  ),
  NetworkStudyEntry(
    id: "apps-imap-flags",
    title: "Separate seen, deleted and removed mailbox state",
    titleAr: "افصل حالة القراءة والحذف والإزالة النهائية",
    aliases: [
      "separate seen, deleted and removed mailbox state",
      "افصل حالة القراءة والحذف والإزالة النهائية",
      "IMAP deleted flag versus expunge",
      "علامة حذف IMAP والإزالة النهائية",
    ],
    english:
        "A deletion flag and final removal are distinct states in IMAP. When reviewing a virtual mailbox, record server flags and whether the message still exists before concluding that a disappearance is a network failure.",
    arabic:
        "علامة الحذف والإزالة الفعلية حالتان مختلفتان في IMAP. عند فحص صندوق افتراضي سجّل أعلام الخادم وبقاء الرسالة قبل تفسير اختفائها كعطل شبكة.",
    sourceLabel: "IETF RFC 9051 — IMAP4rev2",
  ),
  NetworkStudyEntry(
    id: "apps-imap-unseen-delay",
    title: "New mail may arrive before the IMAP view updates",
    titleAr: "قد تصل الرسالة قبل تحديث عرض IMAP",
    aliases: [
      "new mail may arrive before the imap view updates",
      "قد تصل الرسالة قبل تحديث عرض IMAP",
      "IMAP inbox refresh new message delay",
      "تأخر ظهور الوارد في IMAP",
    ],
    english:
        "Compare the final delivery time with the client refresh or notification event and its selected mailbox. A delay limited to one client may reflect stale folders or synchronization behavior rather than delayed SMTP delivery.",
    arabic:
        "قارن وقت التسليم النهائي مع حدث تحديث أو إشعار العميل والصندوق الذي يعرضه. التأخر في عميل واحد قد يدل على مجلد قديم أو سلوك مزامنة، لا على تأخر تسليم SMTP.",
    sourceLabel: "IETF RFC 9051 — IMAP4rev2",
  ),
  NetworkStudyEntry(
    id: "apps-mqtt-retain",
    title: "A retained MQTT value is not a new measurement",
    titleAr: "قيمة MQTT المحتفظ بها ليست قياساً جديداً",
    aliases: [
      "a retained mqtt value is not a new measurement",
      "قيمة MQTT المحتفظ بها ليست قياساً جديداً",
      "MQTT retained stale sensor reading",
      "قراءة حسّاس MQTT محتفظ بها وقديمة",
    ],
    english:
        "A newly subscribed client may immediately receive a retained publication. Interpret it as the latest retained state for that topic, not as proof that the sensor just produced it. Use the measurement's own age or sequence metadata.",
    arabic:
        "قد يستلم المشترك الجديد فوراً نشرة محتفظاً بها. افهمها كآخر حالة محفوظة للموضوع، لا دليلاً على أن الحسّاس قاسها الآن. استخدم توقيت القياس أو رقمه التسلسلي.",
    sourceLabel: "OASIS MQTT Version 5.0 Standard",
  ),
  NetworkStudyEntry(
    id: "apps-mqtt-qos-product",
    title: "MQTT delivery guarantee is not a business transaction",
    titleAr: "ضمان تسليم MQTT لا يعادل ضمان معاملة التطبيق",
    aliases: [
      "mqtt delivery guarantee is not a business transaction",
      "ضمان تسليم MQTT لا يعادل ضمان معاملة التطبيق",
      "MQTT qos application exactly once",
      "ضمان MQTT مقابل تنفيذ الإجراء مرة واحدة",
    ],
    english:
        "Distinguish delivery on the protocol link from a downstream database write, actuator state or other application effect. Use a stable synthetic event ID in the lab when verifying deduplication across reconnects.",
    arabic:
        "ميّز تسليم النشرة على وصلة البروتوكول عن كتابة قاعدة البيانات أو حالة المشغّل أو أثر التطبيق. استخدم معرف حدث اصطناعياً ثابتاً في المختبر للتحقق من منع التكرار عند إعادة الاتصال.",
    sourceLabel: "OASIS MQTT Version 5.0 Standard",
  ),
  NetworkStudyEntry(
    id: "apps-mqtt-qos-down",
    title: "Publisher QoS may not match subscriber delivery QoS",
    titleAr: "جودة نشر MQTT قد تختلف عن التسليم للمشترك",
    aliases: [
      "publisher qos may not match subscriber delivery qos",
      "جودة نشر MQTT قد تختلف عن التسليم للمشترك",
      "MQTT subscribed QoS granted",
      "جودة خدمة اشتراك MQTT الممنوحة",
    ],
    english:
        "Check both the PUBLISH QoS and what was granted for the subscription. The publication arriving at the subscriber can have a different QoS than the publisher used. Document each leg separately.",
    arabic:
        "افحص جودة خدمة PUBLISH وما مُنح للاشتراك. قد تصل النشرة إلى المشترك بجودة خدمة مختلفة عن التي استخدمها الناشر. وثّق كل مرحلة بشكل مستقل.",
    sourceLabel: "OASIS MQTT Version 5.0 Standard",
  ),
  NetworkStudyEntry(
    id: "apps-mqtt-session-resume",
    title: "Distinguish MQTT connection and logical session",
    titleAr: "ميّز اتصال MQTT عن الجلسة المنطقية",
    aliases: [
      "distinguish mqtt connection and logical session",
      "ميّز اتصال MQTT عن الجلسة المنطقية",
      "MQTT session expiry clean start",
      "انتهاء جلسة MQTT والبدء النظيف",
    ],
    english:
        "When reconnecting, compare the requested Clean Start, session expiry and Session Present in the result. Receiving no queued data does not show expiry by itself; check whether the prior session survived and eligible data existed.",
    arabic:
        "عند إعادة الاتصال قارن طلب البدء النظيف ومدة انتهاء الجلسة وإشارة Session Present في النتيجة. غياب البيانات المنتظرة لا يثبت انتهاءها وحده؛ افحص استمرار الجلسة ووجود بيانات مؤهلة أصلاً.",
    sourceLabel: "OASIS MQTT Version 5.0 Standard",
  ),
  NetworkStudyEntry(
    id: "apps-mqtt-time-budget",
    title: "Distinguish MQTT session and message expiry",
    titleAr: "افصل انتهاء جلسة MQTT عن انتهاء النشرة",
    aliases: [
      "distinguish mqtt session and message expiry",
      "افصل انتهاء جلسة MQTT عن انتهاء النشرة",
      "MQTT message versus session expiry",
      "مهلة النشرة والجلسة في MQTT",
    ],
    english:
        "An unexpired session does not preserve every message forever. For intermittent sensor links, design separate tolerances for subscriptions to resume and for individual readings to remain useful, then verify them in the lab.",
    arabic:
        "الجلسة التي لم تنته لا تحفظ كل نشرة إلى الأبد. في الوصلات المتقطعة حدّد مهلة مستقلة لاستعادة الاشتراكات وأخرى لبقاء القراءات مفيدة، ثم تحقق منها في المختبر.",
    sourceLabel: "OASIS MQTT Version 5.0 Standard",
  ),
  NetworkStudyEntry(
    id: "apps-mqtt-shared",
    title: "Shared subscription divides work across a group",
    titleAr: "الاشتراك المشترك يوزّع العمل بين أعضاء المجموعة",
    aliases: [
      "shared subscription divides work across a group",
      "الاشتراك المشترك يوزّع العمل بين أعضاء المجموعة",
      "MQTT shared subscription load sharing",
      "توزيع MQTT بين المشتركين",
    ],
    english:
        "Separate a fan-out subscriber from a member of a shared subscription group. Not every group member should be expected to see every event; compare the group-wide receipt set with the ordinary subscriber baseline.",
    arabic:
        "ميّز بين المشترك العادي وعضو مجموعة اشتراك مشترك. لا يُتوقع أن يتلقى كل عضو كل حدث؛ قارن مجموع الإيصالات لدى المجموعة بخط الأساس لدى المشترك العادي.",
    sourceLabel: "OASIS MQTT Version 5.0 Standard",
  ),
  NetworkStudyEntry(
    id: "apps-mqtt-will",
    title: "Last Will is not a direct power sensor",
    titleAr: "رسالة Last Will ليست حساس تغذية",
    aliases: [
      "last will is not a direct power sensor",
      "رسالة Last Will ليست حساس تغذية",
      "MQTT last will status uncertainty",
      "عدم يقين حالة MQTT Last Will",
    ],
    english:
        "A Will indicates a broker-side connection event under the configured rules. Network loss, timeouts and reconnection timing affect what observers see. Treat it as availability evidence, not certain proof of a physical power failure.",
    arabic:
        "تشير رسالة Will إلى حدث اتصال رصده الوسيط وفق الإعدادات. يؤثر فقد الشبكة وانتهاء المهلة وتوقيت إعادة الاتصال على النتيجة. اعتبرها دليلاً على التوافر لا إثباتاً قاطعاً لانقطاع الكهرباء.",
    sourceLabel: "OASIS MQTT Version 5.0 Standard",
  ),
  NetworkStudyEntry(
    id: "apps-mqtt-keepalive",
    title: "Tune MQTT liveness to the device sleeping pattern",
    titleAr: "مواءمة فحص اتصال MQTT مع نوم الجهاز",
    aliases: [
      "tune mqtt liveness to the device sleeping pattern",
      "مواءمة فحص اتصال MQTT مع نوم الجهاز",
      "MQTT keep alive sleeping client",
      "مهلة MQTT لعميل يدخل وضع النوم",
    ],
    english:
        "Record how often the device sleeps, how long it intentionally disconnects and the broker's negotiated behavior. Very frequent liveness traffic may cost battery; very slow detection can leave stale status. Evaluate on an approved device profile instead of assuming one universal value.",
    arabic:
        "سجّل تواتر نوم الجهاز ومدة انقطاعه المقصود والسلوك المتفاوض مع الوسيط. قد تستنزف رسائل التحقق المتكررة البطارية، وقد يؤخر الكشف البطيء تحديث الحالة. استخدم ملف جهاز معتمداً بدلاً من قيمة واحدة للجميع.",
    sourceLabel: "OASIS MQTT Version 5.0 Standard",
  ),
  NetworkStudyEntry(
    id: "apps-mqtt-topic-coverage",
    title: "Verify topic routing against sanitized samples",
    titleAr: "التحقق من توجيه مواضيع MQTT بعينات منقّحة",
    aliases: [
      "verify topic routing against sanitized samples",
      "التحقق من توجيه مواضيع MQTT بعينات منقّحة",
      "MQTT topic filter sample matrix",
      "مصفوفة مطابقة مواضيع MQTT",
    ],
    english:
        "List several intended topic strings and the approved subscriber filter, including at least one nonmatch. Compare exact delivery in a fictional broker lab. A subscriber receiving one alert does not establish full topic coverage.",
    arabic:
        "ضع قائمة بأسماء الموضوعات المقصودة ومرشح المشترك المعتمد مع مثال لا يطابقه. قارن النتائج الفعلية في وسيط مختبري خيالي. استلام تنبيه واحد لا يثبت تغطية جميع الموضوعات.",
    sourceLabel: "OASIS MQTT Version 5.0 Standard",
  ),
  NetworkStudyEntry(
    id: "apps-mqtt-lag",
    title: "Separate broker arrival from downstream sensor backlog",
    titleAr: "افصل وصول البيانات إلى وسيط MQTT عن تراكم المعالجة",
    aliases: [
      "separate broker arrival from downstream sensor backlog",
      "افصل وصول البيانات إلى وسيط MQTT عن تراكم المعالجة",
      "MQTT subscriber lag broker versus ingestion",
      "تأخر مشترك MQTT عن استقبال الوسيط",
    ],
    english:
        "Compare production, broker receipt and consumer acceptance times using one synthetic event identity. If broker receipt is prompt but the consumer lags, measure its queue independently. Preserve timestamps, not actual sensor payloads, in the report.",
    arabic:
        "قارن أوقات إنشاء الحدث ووصوله إلى الوسيط وقبوله لدى المستهلك بمعرف اصطناعي واحد. إذا كان الوصول للوسيط سريعاً والمستهلك متأخراً فقس طابوره منفصلاً. احفظ الطوابع الزمنية دون بيانات الحساس الحقيقية.",
    sourceLabel: "OASIS MQTT Version 5.0 Standard",
  ),
  NetworkStudyEntry(
    id: "apps-coap-con-ack",
    title: "A CoAP ACK is not always the final response",
    titleAr: "إقرار CoAP ليس دائماً الاستجابة النهائية",
    aliases: [
      "a coap ack is not always the final response",
      "إقرار CoAP ليس دائماً الاستجابة النهائية",
      "CoAP empty ACK separate response",
      "إقرار CoAP فارغ واستجابة منفصلة",
    ],
    english:
        "A confirmable request can receive an empty ACK followed by a separate response later. Keep the acknowledgement and the successful resource result separate in your evidence; the first one alone does not prove application success.",
    arabic:
        "قد يتلقى طلب قابل للتأكيد إقراراً فارغاً ثم استجابة منفصلة لاحقاً. افصل بين الإقرار ونجاح نتيجة المورد في الأدلة؛ الأول وحده لا يثبت نجاح التطبيق.",
    sourceLabel: "IETF RFC 7252 — CoAP",
  ),
  NetworkStudyEntry(
    id: "apps-coap-token",
    title: "CoAP token matches requests and responses, not duplicates",
    titleAr: "رمز CoAP يربط الطلب بالاستجابة لا يكتشف التكرار",
    aliases: [
      "coap token matches requests and responses, not duplicates",
      "رمز CoAP يربط الطلب بالاستجابة لا يكتشف التكرار",
      "CoAP token message ID difference",
      "فرق رمز ومعرّف رسالة CoAP",
    ],
    english:
        "Use the token to associate related request and response messages, and the Message ID in the message-layer role, including duplicate handling. For concurrent synthetic requests, do not match a response just because it follows another one on the timeline.",
    arabic:
        "استخدم الرمز لربط الطلب والاستجابة، ومعرف الرسالة في طبقة الرسائل بما فيها معالجة التكرار. مع الطلبات الاصطناعية المتزامنة لا تربط استجابة بطلب لمجرد أنها تلته زمنياً.",
    sourceLabel: "IETF RFC 7252 — CoAP",
  ),
  NetworkStudyEntry(
    id: "apps-coap-observe",
    title: "CoAP Observe is a state observation, not every sensor event",
    titleAr: "مراقبة CoAP لحالة المورد لا تضمن كل حدث",
    aliases: [
      "coap observe is a state observation, not every sensor event",
      "مراقبة CoAP لحالة المورد لا تضمن كل حدث",
      "CoAP observe skipped readings",
      "مراقبة CoAP وقراءات غير ظاهرة",
    ],
    english:
        "Evaluate Observe against fresh resource state and expected freshness, not a promise of receiving every intermediate change. When a sleepy client reconnects, check the current value and whether the observation relationship was renewed.",
    arabic:
        "قيّم Observe وفق حداثة حالة المورد، لا على وعد باستلام كل تغيير وسيط. عند عودة العميل من وضع النوم افحص القيمة الحالية وتجديد علاقة المراقبة.",
    sourceLabel: "IETF RFC 7641 — CoAP Observe",
  ),
  NetworkStudyEntry(
    id: "apps-coap-block",
    title: "Inspect completion of a whole CoAP resource transfer",
    titleAr: "التحقق من اكتمال نقل مورد CoAP مقسّم",
    aliases: [
      "inspect completion of a whole coap resource transfer",
      "التحقق من اكتمال نقل مورد CoAP مقسّم",
      "CoAP blockwise transfer completeness",
      "اكتمال نقل CoAP بالكتل",
    ],
    english:
        "For a blockwise transfer, record block ordering, the final-block indicator and the complete assembled payload length. Receiving the first block proves the endpoint responded; it does not establish that the resource finished transferring.",
    arabic:
        "في النقل بالكتل سجّل ترتيبها وعلامة آخر كتلة والطول بعد التجميع. استلام أول كتلة يثبت الرد من الطرف لكنه لا يثبت اكتمال نقل المورد.",
    sourceLabel: "IETF RFC 7959 — CoAP Block-Wise Transfer",
  ),
  NetworkStudyEntry(
    id: "apps-coap-discover",
    title: "Check resource discovery separately from device reach",
    titleAr: "افحص اكتشاف موارد CoAP منفصلاً عن الوصول للجهاز",
    aliases: [
      "check resource discovery separately from device reach",
      "افحص اكتشاف موارد CoAP منفصلاً عن الوصول للجهاز",
      "CoAP core link-format discovery",
      "اكتشاف موارد CoAP بصيغة الروابط",
    ],
    english:
        "A responding constrained node is not proof that the expected resource is advertised or its representation is usable. In an offline fixture compare the advertised resource link, required content format and expected application result.",
    arabic:
        "رد عقدة محدودة الموارد لا يثبت إعلان المورد المطلوب أو قابلية استخدام تمثيله. قارن في عينة محلية رابط المورد وصيغة المحتوى المطلوبة ونتيجة التطبيق المتوقعة.",
    sourceLabel: "IETF RFC 6690 and RFC 7252 — CoRE Link Format and CoAP",
  ),
  NetworkStudyEntry(
    id: "apps-coap-maxage",
    title: "A CoAP representation can be reachable but stale",
    titleAr: "قد يكون تمثيل CoAP متاحاً لكنه قديم",
    aliases: [
      "a coap representation can be reachable but stale",
      "قد يكون تمثيل CoAP متاحاً لكنه قديم",
      "CoAP max age and stale data",
      "مهلة حداثة بيانات CoAP",
    ],
    english:
        "Compare the response freshness metadata and time of the original observation before treating a cached value as current. Reachability and freshness are different acceptance criteria for a monitoring panel.",
    arabic:
        "قارن بيانات حداثة الرد ووقت الرصد الأصلي قبل اعتبار القيمة المخزّنة حديثة. الوصول وحداثة المحتوى معياران مختلفان في لوحة المراقبة.",
    sourceLabel: "IETF RFC 7252 — CoAP",
  ),
  NetworkStudyEntry(
    id: "apps-coap-con-choice",
    title: "Select confirmable telemetry by application need",
    titleAr: "اختيار التأكيد في CoAP وفق حاجة التطبيق",
    aliases: [
      "select confirmable telemetry by application need",
      "اختيار التأكيد في CoAP وفق حاجة التطبيق",
      "CoAP confirmable monitoring overhead",
      "كلفة رسائل CoAP القابلة للتأكيد",
    ],
    english:
        "For a replaceable frequent status sample, compare loss tolerance and power cost with confirmable delivery. For a critical observation, verify what application behavior must be confirmed beyond message receipt. Use a measured lab trace, not blanket rules.",
    arabic:
        "في عينات الحالة المتكررة التي يعوض بعضها بعضاً قارن تحمل الفقد وكلفة الطاقة عند استخدام التأكيد. في المراقبة المهمة حدّد سلوك التطبيق المطلوب تأكيده بعد استلام الرسالة. استخدم تتبعاً مختبرياً لا قاعدة مطلقة.",
    sourceLabel: "IETF RFC 7252 — CoAP",
  ),
  NetworkStudyEntry(
    id: "apps-service-instance",
    title: "Device name and DNS-SD instance name are different",
    titleAr: "اسم الجهاز ليس اسم مثيل خدمة DNS-SD",
    aliases: [
      "device name and dns-sd instance name are different",
      "اسم الجهاز ليس اسم مثيل خدمة DNS-SD",
      "DNS-SD instance versus host",
      "اسم مثيل DNS-SD ونطاق الجهاز",
    ],
    english:
        "A user-visible instance name identifies one advertised service; its SRV record identifies the target host and port. Browse by service type, then resolve the chosen instance. Do not use the displayed label as though it were the target hostname.",
    arabic:
        "يعرف الاسم المعروض مثيلاً معلناً للخدمة، ويحدد سجل SRV المضيف والمنفذ. تصفح حسب نوع الخدمة ثم حلّل المثيل المختار. لا تعامل الاسم المعروض كأنه اسم المضيف الهدف.",
    sourceLabel: "IETF RFC 6763 — DNS-Based Service Discovery",
  ),
  NetworkStudyEntry(
    id: "apps-service-chain",
    title: "Read PTR, SRV and TXT as one discovery chain",
    titleAr: "قراءة PTR وSRV وTXT كسلسلة اكتشاف واحدة",
    aliases: [
      "read ptr, srv and txt as one discovery chain",
      "قراءة PTR وSRV وTXT كسلسلة اكتشاف واحدة",
      "DNS-SD PTR SRV TXT sequence",
      "سلسلة سجلات اكتشاف DNS-SD",
    ],
    english:
        "The browse step yields service instances, then SRV/TXT provide the selected instance's location and attributes. Address resolution is another step. If one record is missing, show that incomplete stage rather than treating discovery as simply up or down.",
    arabic:
        "يعطي التصفح مثيلات الخدمات ثم يقدّم SRV وTXT موقع المثيل وخصائصه. تحليل عنوان المضيف خطوة أخرى. عند نقص سجل بيّن المرحلة الناقصة بدلاً من اعتبار الاكتشاف ناجحاً أو فاشلاً بالكامل.",
    sourceLabel: "IETF RFC 6763 — DNS-Based Service Discovery",
  ),
  NetworkStudyEntry(
    id: "apps-service-cache",
    title: "A stale instance can remain after device removal",
    titleAr: "قد يبقى مثيل قديم بعد إزالة الجهاز",
    aliases: [
      "a stale instance can remain after device removal",
      "قد يبقى مثيل قديم بعد إزالة الجهاز",
      "mDNS service disappearance TTL cache",
      "بقاء خدمة mDNS في الذاكرة المؤقتة",
    ],
    english:
        "If a lab browser still shows a departed service, compare the discovery cache, TTL, and any observed withdrawal with direct reachability. A cached record can outlast the device briefly; do not claim the host remains online based on the list.",
    arabic:
        "إذا استمر عرض خدمة أزيلت فقارن ذاكرة الاكتشاف والمهلة وإشعار السحب إن ظهر مع الوصول المباشر. قد يبقى السجل بعد مغادرة الجهاز لمدة قصيرة؛ لا تعتبره متصلاً من القائمة وحدها.",
    sourceLabel: "IETF RFC 6762 and RFC 6763 — mDNS and DNS-SD",
  ),
  NetworkStudyEntry(
    id: "apps-service-link-visibility",
    title: "Same-link discovery must be checked separately",
    titleAr: "تحقّق منفصلاً من الاكتشاف على الوصلة نفسها",
    aliases: [
      "same-link discovery must be checked separately",
      "تحقّق منفصلاً من الاكتشاف على الوصلة نفسها",
      "mDNS client and service not same link",
      "اكتشاف mDNS على نفس الوصلة",
    ],
    english:
        "Compare a client on the service's own link with a client in another authorized domain. If only the second lacks a browse result, inspect the declared discovery scope before changing application settings. Link-local multicast is not ordinary routed discovery.",
    arabic:
        "قارن عميلاً على وصلة الخدمة بآخر ضمن نطاق مصرح مختلف. إذا غابت نتيجة الاكتشاف عند الثاني فقط فافحص حدود الاكتشاف قبل تغيير إعداد التطبيق. البث الجماعي المحلي ليس اكتشافاً موجهاً عادياً.",
    sourceLabel: "IETF RFC 6762 and RFC 6763 — mDNS and DNS-SD",
  ),
  NetworkStudyEntry(
    id: "apps-service-proxy-zone",
    title: "Validate the scope of a discovery proxy",
    titleAr: "التحقق من نطاق وكيل اكتشاف الخدمات",
    aliases: [
      "validate the scope of a discovery proxy",
      "التحقق من نطاق وكيل اكتشاف الخدمات",
      "DNS-SD discovery proxy zone",
      "نطاق وكيل اكتشاف DNS-SD",
    ],
    english:
        "Document which approved links feed the proxy and which authorized clients may browse the advertised domain. Check one known included service and one intentionally excluded service in the model. Proxy success does not confirm access to the advertised job endpoint.",
    arabic:
        "وثّق الوصلات المعتمدة التي تغذّي الوكيل والعملاء المخوّلين بتصفح النطاق المعلن. افحص خدمة مشمولة وأخرى مستبعدة قصداً في النموذج. نجاح الوكيل لا يثبت الوصول إلى طرف تنفيذ الخدمة.",
    sourceLabel: "IETF RFC 8766 — Discovery Proxy",
  ),
  NetworkStudyEntry(
    id: "apps-service-version-policy",
    title: "Classify discovered services by intended visibility",
    titleAr: "تصنيف خدمات الاكتشاف حسب نطاق الظهور المقصود",
    aliases: [
      "classify discovered services by intended visibility",
      "تصنيف خدمات الاكتشاف حسب نطاق الظهور المقصود",
      "DNS-SD enterprise discovery visibility matrix",
      "مصفوفة ظهور خدمات الاكتشاف",
    ],
    english:
        "Use a small matrix of service type, eligible client area and intended endpoint access. Mark where browsing is allowed but application access is intentionally separate. Avoid making all guest and internal devices visible merely to make one shared print service work.",
    arabic:
        "أنشئ مصفوفة صغيرة لنوع الخدمة ومنطقة العملاء المخولين والوصول المقصود إلى الطرف. ميّز أماكن السماح بالتصفح وفصل الوصول للتطبيق. لا تجعل كل أجهزة الضيوف والداخل مرئية لتشغيل طابعة مشتركة واحدة.",
    sourceLabel: "IETF RFC 8766 — Discovery Proxy",
  ),
  NetworkStudyEntry(
    id: "apps-service-private-label",
    title: "Avoid exposing personal names in discovery labels",
    titleAr: "تجنّب كشف الأسماء الشخصية في تسميات الاكتشاف",
    aliases: [
      "avoid exposing personal names in discovery labels",
      "تجنّب كشف الأسماء الشخصية في تسميات الاكتشاف",
      "DNS-SD discovery label privacy",
      "خصوصية تسميات اكتشاف الخدمات",
    ],
    english:
        "Use neutral room or asset identifiers in shared discovery exercises. Broadcast-visible instance labels can reveal personal or organizational context. Store only sanitized properties in incident evidence instead of publishing full discovery dumps.",
    arabic:
        "استخدم معرفات محايدة للغرف أو الأصول في تمارين الاكتشاف المشتركة. قد تكشف تسميات المثيلات المعروضة سياقاً شخصياً أو تنظيمياً. احفظ الخصائص المنقحة فقط بدلاً من نشر مخرجات الاكتشاف الكاملة.",
    sourceLabel: "IETF RFC 8882 — DNS-SD Privacy Requirements",
  ),
  NetworkStudyEntry(
    id: "apps-ipp-job-progress",
    title: "IPP accepted job does not mean printed page",
    titleAr: "قبول مهمة IPP لا يعني خروج الصفحة",
    aliases: [
      "ipp accepted job does not mean printed page",
      "قبول مهمة IPP لا يعني خروج الصفحة",
      "IPP accepted pending processing completed",
      "قبول IPP وانتظار ومعالجة واكتمال",
    ],
    english:
        "Separate queue submission, job-state progression and actual output. Record printer-state reasons, job reasons and the final result of a harmless page; an accepted queue ID is not proof that the paper was emitted.",
    arabic:
        "افصل إيداع المهمة وتطور حالتها والإخراج الفعلي. سجّل أسباب حالة الطابعة والمهمة ونتيجة صفحة اختبار غير حساسة. معرف الطابور المقبول لا يثبت خروج الورقة.",
    sourceLabel: "IETF RFC 8011 — Internet Printing Protocol",
  ),
  NetworkStudyEntry(
    id: "apps-ipp-capabilities",
    title: "Verify printer capabilities before accepting a job design",
    titleAr: "تحقّق من إمكانات الطابعة قبل اعتماد إعداد المهمة",
    aliases: [
      "verify printer capabilities before accepting a job design",
      "تحقّق من إمكانات الطابعة قبل اعتماد إعداد المهمة",
      "IPP printer attributes duplex media",
      "خصائص IPP للطباعة على الوجهين والورق",
    ],
    english:
        "Compare advertised media, document format and sides with the request. A printer can be reachable but unable to perform the requested combination. Use a harmless minimal test job only in the authorized exercise.",
    arabic:
        "قارن مقاس الورق وصيغة المستند وعدد الأوجه المعلن بما يطلبه العميل. قد يمكن الوصول للطابعة لكن لا تدعم هذه المجموعة. استخدم مهمة اختبار بسيطة في التمرين المصرح به فقط.",
    sourceLabel: "IETF RFC 8011 — Internet Printing Protocol",
  ),
  NetworkStudyEntry(
    id: "apps-ipp-policy-held",
    title: "A held job may indicate policy, not network loss",
    titleAr: "انتظار مهمة الطباعة قد يكون سياسة لا فقداً للشبكة",
    aliases: [
      "a held job may indicate policy, not network loss",
      "انتظار مهمة الطباعة قد يكون سياسة لا فقداً للشبكة",
      "IPP held job versus connectivity",
      "مهمة IPP معلّقة مقابل الاتصال",
    ],
    english:
        "Look for the queue's hold or processing reason before classifying a stalled job as a network issue. A release workflow, missing input or device condition can stop printing after a successful submission.",
    arabic:
        "افحص سبب التعليق أو المعالجة في الطابور قبل تصنيف توقف المهمة كخلل شبكة. قد تمنع آلية تحرير المهمة أو نقص مدخل أو حالة الجهاز الطباعة بعد إيداع ناجح.",
    sourceLabel: "IETF RFC 8011 — Internet Printing Protocol",
  ),
  NetworkStudyEntry(
    id: "apps-ipp-queue-route",
    title: "A print server and a direct printer are distinct paths",
    titleAr: "مسار خادم الطباعة غير المسار المباشر للطابعة",
    aliases: [
      "a print server and a direct printer are distinct paths",
      "مسار خادم الطباعة غير المسار المباشر للطابعة",
      "IPP print server direct printer endpoint",
      "خادم طباعة IPP وطرف الطابعة المباشر",
    ],
    english:
        "Write down whether clients submit to a queue server or the printer itself. The server-to-printer leg can fail while every desktop can still reach the queue. Inspect each declared leg independently in the lab diagram.",
    arabic:
        "سجّل هل يرسل العملاء إلى خادم طابور أم إلى الطابعة نفسها. قد يتعطل المسار من الخادم للطابعة ويبقى الطابور متاحاً لكل الحواسيب. افحص المسارين المصرح بهما كلّاً على حدة.",
    sourceLabel: "IETF RFC 8011 — Internet Printing Protocol",
  ),
  NetworkStudyEntry(
    id: "apps-ipp-job-identity",
    title: "Correlate print jobs without exposing document titles",
    titleAr: "ربط مهام الطباعة دون كشف أسماء المستندات",
    aliases: [
      "correlate print jobs without exposing document titles",
      "ربط مهام الطباعة دون كشف أسماء المستندات",
      "IPP job identifier without document name",
      "معرّف مهمة IPP دون اسم المستند",
    ],
    english:
        "Use the lab job identifier, approved queue and timestamps to correlate progress. Document titles can be confidential and are unnecessary for measuring timing and rejection stage. Do not include user print histories in an example report.",
    arabic:
        "استخدم معرّف المهمة المختبرية والطابور المعتمد والطوابع الزمنية للربط. قد تكون أسماء المستندات سرية وليست لازمة لقياس التوقيت أو موضع الرفض. لا تضمّن سجلات طباعة المستخدمين في تقرير تجريبي.",
    sourceLabel: "IETF RFC 8011 — Internet Printing Protocol",
  ),
  NetworkStudyEntry(
    id: "apps-ipp-job-retry",
    title: "Do not resubmit an uncertain print job blindly",
    titleAr: "لا تُعد إرسال مهمة طباعة حالتها مجهولة بلا تحقق",
    aliases: [
      "do not resubmit an uncertain print job blindly",
      "لا تُعد إرسال مهمة طباعة حالتها مجهولة بلا تحقق",
      "IPP uncertain print duplicate pages",
      "حالة مهمة IPP مجهولة وصفحات مكررة",
    ],
    english:
        "When submission status is uncertain, first inspect the intended queue for a matching synthetic job ID or timestamp. A second submission can generate duplicate output even if the first acknowledgement was lost.",
    arabic:
        "إذا لم تتضح حالة الإيداع فافحص أولاً الطابور المقصود بحثاً عن معرّف مهمة اصطناعية أو توقيت مطابق. قد ينتج الإرسال الثاني صفحات مكررة حتى لو ضاع إقرار الإرسال الأول.",
    sourceLabel: "IETF RFC 8011 — Internet Printing Protocol",
  ),
  NetworkStudyEntry(
    id: "apps-voice-reg-call",
    title: "Voice registration does not prove a completed call",
    titleAr: "تسجيل الهاتف لا يثبت اكتمال المكالمة",
    aliases: [
      "voice registration does not prove a completed call",
      "تسجيل الهاتف لا يثبت اكتمال المكالمة",
      "SIP register versus invite acceptance",
      "فرق تسجيل SIP وقبول المكالمة",
    ],
    english:
        "Separate endpoint registration, call signaling and media delivery. A device can remain registered while a particular call fails before ringing or while audio fails later. Record each completed stage in a fictional call.",
    arabic:
        "افصل تسجيل الهاتف وإشارات المكالمة وتسليم الصوت. قد يبقى الهاتف مسجلاً وتفشل مكالمة قبل الرنين أو يفشل الصوت لاحقاً. سجّل المراحل التي اكتملت في مكالمة خيالية.",
    sourceLabel: "IETF RFC 3261 — SIP",
  ),
  NetworkStudyEntry(
    id: "apps-voice-one-way",
    title: "One-way audio needs two evidence rows",
    titleAr: "الصوت أحادي الاتجاه يحتاج سطرَي أدلة",
    aliases: [
      "one-way audio needs two evidence rows",
      "الصوت أحادي الاتجاه يحتاج سطرَي أدلة",
      "RTP one way audio directions",
      "اتجاهان للصوت أحادي المسار RTP",
    ],
    english:
        "For a controlled call, separately record expected and observed media flow A-to-B and B-to-A. Successful signaling and packets in one direction do not prove the reverse path. Keep each observation tied to its measurement point.",
    arabic:
        "في مكالمة مضبوطة سجّل حركة الوسائط المتوقعة والمرصودة من A إلى B ثم من B إلى A. نجاح الإشارات ومرور حزم في اتجاه لا يثبت المسار العكسي. اربط كل ملاحظة بنقطة القياس.",
    sourceLabel: "IETF RFC 3261 and RFC 3550 — SIP and RTP/RTCP",
  ),
  NetworkStudyEntry(
    id: "apps-voice-sdp-answer",
    title: "Verify the selected voice media parameters",
    titleAr: "تحقّق من معلمات وسائط الصوت المختارة",
    aliases: [
      "verify the selected voice media parameters",
      "تحقّق من معلمات وسائط الصوت المختارة",
      "SIP SDP offer answer audio acceptance",
      "عرض SDP وقبوله للصوت",
    ],
    english:
        "Compare offered and accepted media types and formats rather than assuming every offered codec was selected. A negotiated format is still separate from actual receiver delivery and playout quality.",
    arabic:
        "قارن أنواع الوسائط وصيغها المعروضة والمقبولة بدلاً من افتراض اختيار كل ترميز مقترح. الصيغة المتفاوض عليها تختلف عن التسليم الفعلي للمستقبل وجودة تشغيله.",
    sourceLabel: "IETF RFC 3264 — SDP Offer/Answer",
  ),
  NetworkStudyEntry(
    id: "apps-voice-early-media",
    title: "Ringing and early media are separate observations",
    titleAr: "الرنين والوسائط المبكرة ملاحظتان منفصلتان",
    aliases: [
      "ringing and early media are separate observations",
      "الرنين والوسائط المبكرة ملاحظتان منفصلتان",
      "SIP ringing early media distinction",
      "الفرق بين الرنين والوسائط المبكرة SIP",
    ],
    english:
        "A signaling indication that the far end is alerting is not proof that the caller receives remote audio before answer. In a harmless test use separate checks for alerting, early audio and connected-call audio.",
    arabic:
        "إشارة أن الطرف الآخر ينبه المستخدم لا تثبت وصول صوت بعيد إلى المتصل قبل الإجابة. في اختبار غير حساس افصل التحقق من التنبيه والصوت المبكر وصوت المكالمة بعد الاتصال.",
    sourceLabel: "IETF RFC 3960 — Early Media and Ringing",
  ),
  NetworkStudyEntry(
    id: "apps-voice-rtcp-review",
    title: "Interpret RTCP receiver reports at the receiving point",
    titleAr: "تفسير تقارير RTCP في نقطة الاستقبال",
    aliases: [
      "interpret rtcp receiver reports at the receiving point",
      "تفسير تقارير RTCP في نقطة الاستقبال",
      "RTCP receiver report loss jitter context",
      "سياق تقرير RTCP للفقد والتذبذب",
    ],
    english:
        "Receiver reports describe a particular stream and observation interval. For troubleshooting, record which receiver produced a report, the measurement interval and time units. Do not compare cumulative loss directly with a short-interval fraction.",
    arabic:
        "تصف تقارير المستقبل تياراً محدداً وفترة رصد محددة. سجّل هوية المستقبل والفترة والوحدات. لا تقارن الفقد التراكمي مباشرةً بنسبة فقد لفترة قصيرة.",
    sourceLabel: "IETF RFC 3261 and RFC 3550 — SIP and RTP/RTCP",
  ),
  NetworkStudyEntry(
    id: "apps-voice-hold-resume",
    title: "A held call and a lost media path can look alike",
    titleAr: "قد تتشابه المكالمة المعلّقة مع تعطل مسار الوسائط",
    aliases: [
      "a held call and a lost media path can look alike",
      "قد تتشابه المكالمة المعلّقة مع تعطل مسار الوسائط",
      "SIP SDP hold resume silence",
      "تعليق مكالمة واستئنافها في SDP",
    ],
    english:
        "Correlate the intended hold or resume signaling with the media directions before diagnosing silent audio. A change in negotiated direction can be expected during hold, but failed resume requires separate evidence after the new negotiation.",
    arabic:
        "اربط إشارات التعليق والاستئناف المقصودة باتجاهات الوسائط قبل تشخيص الصمت. قد يتغير الاتجاه المتفاوض عليه بشكل متوقع أثناء التعليق، لكن فشل الاستئناف يحتاج دليلاً بعد التفاوض الجديد.",
    sourceLabel: "IETF RFC 3264 — SDP Offer/Answer",
  ),
  NetworkStudyEntry(
    id: "apps-voice-transfer",
    title: "Test call transfer as a new acceptance case",
    titleAr: "اختبار تحويل المكالمة كحالة قبول جديدة",
    aliases: [
      "test call transfer as a new acceptance case",
      "اختبار تحويل المكالمة كحالة قبول جديدة",
      "SIP call transfer follow original dialog",
      "متابعة المكالمة الأصلية أثناء التحويل",
    ],
    english:
        "Use synthetic caller labels and record original-call completion, transfer signaling and final media at the new endpoint separately. A successful initial call does not test the control or media path exposed by transfer.",
    arabic:
        "استخدم أسماء متصلين اصطناعية وسجّل نجاح المكالمة الأصلية وإشارة التحويل والوسائط النهائية على الطرف الجديد منفصلة. نجاح الاتصال الأول لا يختبر مسارات التحكم أو الوسائط التي يتطلبها التحويل.",
    sourceLabel: "IETF RFC 3515 and RFC 3261 — REFER and SIP",
  ),
  NetworkStudyEntry(
    id: "apps-voice-packet-time",
    title: "Explain packetization effects on call capacity",
    titleAr: "شرح أثر مدة حزمة الصوت على السعة",
    aliases: [
      "explain packetization effects on call capacity",
      "شرح أثر مدة حزمة الصوت على السعة",
      "RTP packetization overhead call capacity",
      "حجم حزمة RTP وحمل المكالمات",
    ],
    english:
        "For the same codec payload rate, shorter packetization sends more packets per second and adds more headers. Compare application delay and overhead together rather than equating codec payload rate with the full network load.",
    arabic:
        "عند معدل بيانات الترميز نفسه تنتج الحزم الأقصر عدداً أكبر في الثانية وتضيف ترويسات أكثر. قارن تأخير التطبيق والحمل الإضافي معاً، ولا تعتبر معدل الترميز هو الحمل الكامل على الشبكة.",
    sourceLabel: "IETF RFC 3261 and RFC 3550 — SIP and RTP/RTCP",
  ),
  NetworkStudyEntry(
    id: "apps-app-proof-stages",
    title: "Record what each application stage actually proved",
    titleAr: "سجّل ما أثبتته كل مرحلة من التطبيق",
    aliases: [
      "record what each application stage actually proved",
      "سجّل ما أثبتته كل مرحلة من التطبيق",
      "non HTTP application evidence stages",
      "أدلة مراحل التطبيق غير HTTP",
    ],
    english:
        "Write separate fields for naming, service access, accepted request and useful result, then mark absent evidence as unknown. A reachable server does not prove a completed mail, print or voice operation. Use harmless synthetic transactions in the authorized lab.",
    arabic:
        "اكتب حقولاً منفصلة للتسمية والوصول إلى الخدمة وقبول الطلب والنتيجة المفيدة، واجعل الدليل الغائب مجهولاً. الوصول للخادم لا يثبت نجاح البريد أو الطباعة أو المكالمة. استخدم معاملات اصطناعية غير ضارة في المختبر المصرح به.",
    sourceLabel:
        "IETF RFC 6409, RFC 5321 and RFC 9051 — Submission, SMTP and IMAP",
  ),
  NetworkStudyEntry(
    id: "apps-app-success-id",
    title: "Use one synthetic correlation identifier per transaction",
    titleAr: "استخدم معرف ربط اصطناعياً لكل معاملة",
    aliases: [
      "use one synthetic correlation identifier per transaction",
      "استخدم معرف ربط اصطناعياً لكل معاملة",
      "synthetic transaction correlation app diagnosis",
      "معرف معاملة اصطناعي لتشخيص التطبيقات",
    ],
    english:
        "Carry an approved test identifier through the stages that expose it, with a shared clock and an absolute time. Avoid matching by customer content or by proximity in time alone if multiple messages are in flight.",
    arabic:
        "تابع معرف اختبار معتمداً عبر المراحل التي تعرضه، مع ساعة مرجعية ووقت مطلق. لا تستخدم محتوى العملاء للربط ولا تكتفِ بتقارب التوقيت عند وجود عمليات متزامنة.",
    sourceLabel: "IETF RFC 3463 and RFC 3464 — Mail Delivery Status",
  ),
  NetworkStudyEntry(
    id: "apps-app-dependency-ownership",
    title: "Put dependencies and evidence points on one handoff table",
    titleAr: "جمع الاعتمادات ونقاط الأدلة في جدول تسليم",
    aliases: [
      "put dependencies and evidence points on one handoff table",
      "جمع الاعتمادات ونقاط الأدلة في جدول تسليم",
      "non HTTP application dependency ownership matrix",
      "مصفوفة اعتمادات التطبيقات غير HTTP",
    ],
    english:
        "For each application stage, list the expected dependency, accountable team, measurement point and last verified timestamp. A healthy dependency checklist cannot replace the application's own success test. Label assumptions as assumptions.",
    arabic:
        "لكل مرحلة تطبيق اذكر الاعتماد المتوقع والفريق المسؤول ونقطة القياس وآخر وقت تحقق. صحة الاعتمادات لا تغني عن اختبار نجاح التطبيق نفسه. صَف الافتراضات بوضوح.",
    sourceLabel:
        "IETF RFC 6409, RFC 5321 and RFC 9051 — Submission, SMTP and IMAP",
  ),
  NetworkStudyEntry(
    id: "apps-app-known-negative",
    title: "Keep a safe expected-failure case in lab acceptance",
    titleAr: "أضف حالة فشل متوقّع آمنة لاعتماد المختبر",
    aliases: [
      "keep a safe expected-failure case in lab acceptance",
      "أضف حالة فشل متوقّع آمنة لاعتماد المختبر",
      "application negative control isolated practice",
      "ضابط سلبي آمن لاختبار التطبيق",
    ],
    english:
        "A fictional working queue or broker is more useful when paired with one known invalid request in the offline fixture. Check that the report distinguishes rejection from equipment outage. Never infer coverage of untested cases from one successful run.",
    arabic:
        "تزداد قيمة الطابور أو الوسيط التجريبي عند إقرانه بطلب معروف الخلل ضمن العينة المحلية. تأكد أن التقرير يميّز الرفض عن تعطل الجهاز. لا تعمّم نجاح تشغيل واحد على حالات لم تُختبر.",
    sourceLabel: "IETF RFC 8011 — Internet Printing Protocol",
  ),
  NetworkStudyEntry(
    id: "apps-app-rtt-vs-completion",
    title: "Clock matched does not mean app latency matched",
    titleAr: "تزامن الساعة لا يعني تماثل زمن تنفيذ التطبيق",
    aliases: [
      "clock matched does not mean app latency matched",
      "تزامن الساعة لا يعني تماثل زمن تنفيذ التطبيق",
      "application processing turnaround timestamps",
      "زمن معالجة التطبيق والطوابع الزمنية",
    ],
    english:
        "Name the start and finish of a measurement explicitly: first request byte, successful acceptance, or useful completion. Compare only identical intervals and record clock precision. Different stages can yield different plausible times for the same transaction.",
    arabic:
        "حدّد بداية القياس ونهايته: أول بيانات الطلب أو القبول الناجح أو اكتمال النتيجة المفيدة. قارن الفترات المتكافئة فقط وسجّل دقة الساعة. قد تعطي مراحل مختلفة أزمنة صحيحة مختلفة للمعاملة نفسها.",
    sourceLabel: "IETF RFC 5905 and RFC 8633 — NTP and Best Practices",
  ),
  NetworkStudyEntry(
    id: "apps-app-change-baseline",
    title: "Check one non-HTTP service variable per comparison",
    titleAr: "تغيير متغير خدمة واحد في كل مقارنة",
    aliases: [
      "check one non-http service variable per comparison",
      "تغيير متغير خدمة واحد في كل مقارنة",
      "safe application dependency A B offline",
      "مقارنة اعتمادات التطبيقات دون اتصال",
    ],
    english:
        "Maintain a known-good synthetic baseline, change one modeled dependency, and compare the same transaction and outcome fields. When several dependencies changed together, label causality uncertain rather than attributing failure to the last change seen.",
    arabic:
        "احتفظ بخط أساس اصطناعي عامل وغيّر اعتماداً واحداً في النموذج وقارن المعاملة وحقول النتيجة ذاتها. إذا تغيرت اعتمادات عدة معاً فاذكر أن السبب غير محسوم بدلاً من لوم آخر تعديل ظهر.",
    sourceLabel: "IETF RFC 3261 — SIP",
  ),
];
