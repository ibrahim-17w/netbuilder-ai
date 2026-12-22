import 'network_study_entry.dart';

// Synthetic exercises and operator observations; no live traffic required.
const networkStudyTransport = <NetworkStudyEntry>[
  NetworkStudyEntry(
    id: "transport-bdp-example",
    title: "Window needed on a 100 Mb/s path",
    titleAr: "حجم النافذة لمسار سرعته 100 ميغابت",
    aliases: [
      "calculate tcp window bandwidth delay product",
      "حساب حاصل ضرب عرض النطاق في التأخير",
    ],
    english:
        "100 Mb/s × 0.040 s ÷ 8 is 500,000 bytes. A single flow needs roughly that much data in flight to fill the path, assuming sustained rate and little loss.",
    arabic:
        "المسار بسرعة 100 ميغابت/ث وزمن RTT قدره 40 مللي ثانية يحتاج إلى قرابة 500 ألف بايت قيد النقل لملء المسار بتدفق واحد، بافتراض ثبات المعدل وقلة الفقد.",
    sourceLabel: "RFC 7323",
  ),
  NetworkStudyEntry(
    id: "transport-window-rate",
    title: "Throughput from a 64 KiB window",
    titleAr: "معدل النقل مع نافذة 64 كيبيبايت",
    aliases: [
      "tcp window divided by rtt throughput",
      "حساب معدل النقل بالنافذة وزمن الرحلة",
    ],
    english:
        "With a 64 KiB effective in-flight cap and 80 ms RTT, the rough payload ceiling is 65,536 ÷ 0.08 = 819,200 bytes/s or 6.55 Mb/s, before overhead and retransmissions.",
    arabic:
        "مع سقف 64 كيبيبايت قيد النقل وزمن RTT قدره 80 مللي ثانية، يكون الحد التقريبي 819200 بايت/ث أو 6.55 ميغابت/ث قبل احتساب الترويسات وإعادة الإرسال.",
    sourceLabel: "RFC 7323",
  ),
  NetworkStudyEntry(
    id: "transport-window-scale",
    title: "Scaling the TCP receive window",
    titleAr: "تحجيم نافذة الاستقبال في TCP",
    aliases: ["tcp window scale syn non syn", "عامل تحجيم نافذة الاستقبال"],
    english:
        "Scaling is negotiated in the SYN exchange independently for each direction. The window in a SYN itself is not scaled; with shift 7, a later advertised value of 512 represents 65,536 bytes.",
    arabic:
        "يُتفاوض على عامل التحجيم لكل اتجاه أثناء تبادل SYN. لا تُحجَّم النافذة في رسالة SYN نفسها؛ وإذا كانت الإزاحة 7 فإن القيمة المعلنة 512 بعد المصافحة تمثّل 65536 بايت.",
    sourceLabel: "RFC 7323 §2",
  ),
  NetworkStudyEntry(
    id: "transport-flight-growth",
    title: "How much new TCP data can be sent",
    titleAr: "كمية بيانات TCP الجديدة الممكن إرسالها",
    aliases: [
      "tcp flight size available send calculation",
      "حساب المساحة المتاحة للإرسال في TCP",
    ],
    english:
        "If cwnd is 120 KiB, the advertised receive window is 80 KiB and 60 KiB is in flight, only about 20 KiB of new data fits at that instant. The smaller window bounds the sender.",
    arabic:
        "إذا كانت cwnd تساوي 120 كيبيبايت ونافذة الاستقبال 80 كيبيبايت وكانت 60 كيبيبايت قيد النقل، تتسع النافذة لنحو 20 كيبيبايت جديدة في تلك اللحظة لأن الحد هو الأصغر.",
    sourceLabel: "RFC 5681 §2",
  ),
  NetworkStudyEntry(
    id: "transport-ack-byte",
    title: "Read an ACK as a byte position",
    titleAr: "قراءة ACK على أنه موضع بايت",
    aliases: [
      "tcp next expected sequence ack calculation",
      "حساب البايت المتوقع في إقرار TCP",
    ],
    english:
        "A segment starting at sequence 1000 with 400 payload bytes advances the next expected byte to 1400 if there was no earlier gap. ACK 1400 covers earlier bytes, not the byte numbered 1400.",
    arabic:
        "مقطع يبدأ بالرقم 1000 ويحمل 400 بايت يجعل البايت المتوقع التالي 1400 إذا لم توجد فجوة سابقة. الإقرار 1400 يغطي البايتات السابقة ولا يغطي البايت رقم 1400.",
    sourceLabel: "RFC 9293 §3.4",
  ),
  NetworkStudyEntry(
    id: "transport-syn-fin-space",
    title: "Why SYN and FIN advance sequence by one",
    titleAr: "لماذا يشغل SYN وFIN رقم تسلسل",
    aliases: [
      "tcp syn fin consume sequence number",
      "مساحة التسلسل في SYN وFIN",
    ],
    english:
        "SYN and FIN each consume one position in TCP sequence space, even with no payload. An empty ordinary ACK consumes none. This is why FIN at sequence 800 can be acknowledged as 801.",
    arabic:
        "تشغل كل من SYN وFIN موضعًا واحدًا في تسلسل TCP حتى دون بيانات. أما ACK العادي الخالي من البيانات فلا يشغل موضعًا. لذلك يمكن الإقرار عن FIN ذي الرقم 800 بالرقم 801.",
    sourceLabel: "RFC 9293 §3.4",
  ),
  NetworkStudyEntry(
    id: "transport-sack-example",
    title: "Cumulative ACK with a SACK block",
    titleAr: "إقرار تراكمي مع كتلة SACK",
    aliases: [
      "tcp sack block sequence hole example",
      "مثال فجوة التسلسل مع SACK",
    ],
    english:
        "ACK 1000 with SACK block [1500,2000) means byte 1000 is still the next missing position while bytes 1500 through 1999 were received. The SACK block does not move the cumulative ACK across the gap.",
    arabic:
        "الإقرار 1000 مع كتلة SACK من 1500 إلى 2000 غير شاملة يعني أن الفجوة تبدأ عند 1000 بينما وصلت البايتات 1500 حتى 1999. لا يتجاوز الإقرار التراكمي الفجوة.",
    sourceLabel: "RFC 2018 §§3–4",
  ),
  NetworkStudyEntry(
    id: "transport-delayed-acks",
    title: "Why data packets outnumber ACKs",
    titleAr: "لماذا قد يفوق عدد مقاطع البيانات عدد الإقرارات",
    aliases: [
      "tcp delayed ack packet ack ratio",
      "نسبة الإقرارات المؤجلة في TCP",
    ],
    english:
        "A TCP receiver may acknowledge several segments with one cumulative ACK. A smaller ACK count alone is not evidence of missing reverse traffic; inspect ACK numbers and elapsed times.",
    arabic:
        "قد يقرّ مستقبل TCP عن عدة مقاطع بإقرار تراكمي واحد. قلة رسائل ACK وحدها لا تثبت ضياع حركة العودة؛ افحص أرقام الإقرار والزمن المنقضي.",
    sourceLabel: "RFC 9293 §3.8.6",
  ),
  NetworkStudyEntry(
    id: "transport-reordering-vs-loss",
    title: "Distinguish packet reordering from loss",
    titleAr: "تمييز إعادة ترتيب الحزم من فقدها",
    aliases: [
      "tcp reordering versus packet loss trace",
      "تمييز إعادة ترتيب TCP من الفقد بالتسجيل",
    ],
    english:
        "A gap followed by duplicate ACKs can reflect either loss or reordering. If the earlier sequence arrives late without a sender-side repeat, the trace supports reordering; a trace from one point alone might not settle it.",
    arabic:
        "قد تكون فجوة التسلسل والإقرارات المتكررة نتيجة فقد أو تبدّل ترتيب. إذا وصل المقطع الأسبق متأخرًا بلا تكرار عند المرسل فهذا يدعم إعادة الترتيب، ولا يكفي تسجيل نقطة واحدة دائمًا للحسم.",
    sourceLabel: "RFC 5681 §3.2; RFC 8985",
  ),
  NetworkStudyEntry(
    id: "transport-rto-estimate",
    title: "What goes into the TCP retransmission timer",
    titleAr: "ما الذي يحدد مؤقت إعادة الإرسال في TCP",
    aliases: [
      "tcp rto srtt rtt variation calculator",
      "حساب مهلة إعادة الإرسال وفق RTT",
    ],
    english:
        "An RTO uses smoothed RTT plus a variation allowance, not a single RTT. For SRTT 100 ms and RTTVAR 20 ms, the pre-floor result is 180 ms if timer granularity is smaller than 80 ms; RFC 6298 recommends rounding values below one second up to one second.",
    arabic:
        "تعتمد RTO على RTT المنعّم وهامش التذبذب لا على قياس واحد. إذا كانت القيمتان 100 و20 مللي ثانية ودقة المؤقت أدق من 80 مللي ثانية فالناتج قبل الحد الأدنى 180 مللي ثانية؛ يوصي RFC 6298 برفعه إلى ثانية إن كان أقل منها.",
    sourceLabel: "RFC 6298 §2",
  ),
  NetworkStudyEntry(
    id: "transport-karn",
    title: "Why an ACK after retransmission is an ambiguous RTT sample",
    titleAr: "لماذا يصعب قياس RTT بعد إعادة الإرسال",
    aliases: [
      "karn algorithm retransmitted segment rtt ambiguity",
      "غموض قياس زمن الرحلة بعد إعادة الإرسال",
    ],
    english:
        "Without timestamps that disambiguate the transmission, the sender cannot know whether an ACK covers the first send or its retry. Karn’s rule excludes ambiguous RTT samples rather than training the timer on the wrong delay.",
    arabic:
        "من دون طوابع زمنية تميّز الإرسالين لا يعرف المرسل أيهما سبب الإقرار. تستبعد قاعدة Karn هذه العينات الملتبسة حتى لا يضبط المؤقت وفق تأخير خاطئ.",
    sourceLabel: "RFC 6298 §3",
  ),
  NetworkStudyEntry(
    id: "transport-zero-probe",
    title: "What happens after a zero receive window",
    titleAr: "ما الذي يحدث بعد إعلان نافذة استقبال صفرية",
    aliases: [
      "tcp persist timer zero window probe",
      "مجس نافذة الاستقبال الصفرية",
    ],
    english:
        "A zero receive window suspends ordinary new data. The sender probes to learn when the window reopens because a window-update ACK might be lost; repeated zero-window probes point first to receiver backpressure, not automatically network congestion.",
    arabic:
        "توقف النافذة الصفرية إرسال البيانات الجديدة المعتادة. يرسل الطرف المرسل مجسات لمعرفة متى تُفتح النافذة مجددًا لأن إقرار تحديثها قد يضيع. تكرار المجسات يشير أولًا إلى ضغط جهة الاستقبال وليس بالضرورة ازدحام الشبكة.",
    sourceLabel: "RFC 9293 §3.8.6.1",
  ),
  NetworkStudyEntry(
    id: "transport-closewait-vs",
    title: "CLOSE-WAIT versus FIN-WAIT-2",
    titleAr: "الفرق بين CLOSE-WAIT وFIN-WAIT-2",
    aliases: [
      "close wait fin wait 2 socket states",
      "حالة المقبس بعد الإغلاق الجزئي",
    ],
    english:
        "CLOSE-WAIT means the peer sent FIN but the local application has not closed its side. FIN-WAIT-2 means the local FIN was acknowledged and the local endpoint still waits for the peer’s FIN. Identify which side initiated close before blaming a network device.",
    arabic:
        "تعني CLOSE-WAIT أن الطرف الآخر أرسل FIN لكن التطبيق المحلي لم يغلق جهته. أما FIN-WAIT-2 فتعني الإقرار عن FIN المحلي مع استمرار انتظار FIN من الطرف الآخر. حدّد من بدأ الإغلاق قبل لوم الشبكة.",
    sourceLabel: "RFC 9293 §3.3.2",
  ),
  NetworkStudyEntry(
    id: "transport-tcp-half-close",
    title: "Sending after a peer FIN",
    titleAr: "الإرسال بعد استلام FIN من الطرف الآخر",
    aliases: ["tcp half close read eof still write", "الإغلاق النصفي في TCP"],
    english:
        "FIN ends one direction of the byte stream. A peer can observe end-of-file on reads while still sending in the other direction, until it closes that direction too. This is not equivalent to a reset.",
    arabic:
        "تنهي FIN اتجاهًا واحدًا من مجرى البايتات. يمكن أن يصل التطبيق إلى نهاية القراءة ويواصل الإرسال في الاتجاه الآخر إلى أن يغلقه أيضًا. هذا يختلف عن إعادة الضبط.",
    sourceLabel: "RFC 9293 §3.6.1",
  ),
  NetworkStudyEntry(
    id: "transport-warm-connection",
    title: "Stalled new connections versus warm requests",
    titleAr: "تعطّل الاتصالات الجديدة مقارنة بالطلبات المعاد استخدامها",
    aliases: [
      "new connections slow reused connections normal timing",
      "بطء الاتصالات الجديدة مع سلامة الاتصالات المفتوحة",
    ],
    english:
        "Compare connection-establishment time on fresh requests with response time on already-open connections. If only fresh requests stall, investigate setup and admission separately from application processing; the symptom is not proof of a specific layer fault.",
    arabic:
        "قارن زمن إنشاء الاتصال للطلبات الجديدة بزمن الاستجابة عبر الاتصالات القائمة. إذا تعثّرت الاتصالات الجديدة فقط، فافحص إجراءات الاتصال وقبول الجلسات منفصلة عن معالجة التطبيق؛ العرض وحده لا يثبت سببًا بعينه.",
    sourceLabel: "RFC 9293 §3.5; RFC 9112 §9",
  ),
  NetworkStudyEntry(
    id: "transport-offload-capture",
    title: "Why a host capture shows giant TCP segments",
    titleAr: "لماذا تظهر مقاطع TCP كبيرة جدًا في تسجيل المضيف",
    aliases: [
      "tcp capture tso gro mtu giant packet",
      "تأثير تفريغ التجزئة على تسجيل الحزم",
    ],
    english:
        "A host capture can observe a buffer before transmit segmentation or after receive coalescing. Do not conclude the wire exceeds the MTU from that view alone; compare with an independent on-path capture.",
    arabic:
        "قد يرى التسجيل مخزن البيانات قبل تجزئة الإرسال أو بعد دمج مقاطع الاستقبال. لا تستنتج أن حجم الحزمة على السلك تجاوز MTU من هذه المشاهدة وحدها؛ قارن بتسجيل مستقل على المسار.",
    sourceLabel: "Linux kernel documentation: Segmentation Offloads",
  ),
  NetworkStudyEntry(
    id: "transport-rtp-loss",
    title: "Count RTP gaps without mislabelling reordering",
    titleAr: "عدّ فجوات RTP من دون اعتبار كل تأخر فقدًا",
    aliases: [
      "rtp sequence gap reordered packets",
      "فجوات التسلسل وإعادة ترتيب حزم RTP",
    ],
    english:
        "RTP sequence numbers help detect missing, duplicate and reordered packets. A gap seen immediately may close when a packet arrives late, so distinguish provisional gaps from final late loss at the playout deadline.",
    arabic:
        "تساعد أرقام تسلسل RTP في رصد الحزم المفقودة والمكررة والمتأخرة في الترتيب. قد تُغلق الفجوة إذا وصلت الحزمة لاحقًا؛ ميّز الفجوة المؤقتة عن الفقد بعد موعد التشغيل.",
    sourceLabel: "RFC 3550 §§5.1, 6.4.1",
  ),
  NetworkStudyEntry(
    id: "transport-rtp-clock",
    title: "RTP timestamps are not wall-clock timestamps",
    titleAr: "طوابع RTP ليست أوقاتًا مطلقة",
    aliases: [
      "rtp timestamp vs sequence media clock",
      "فرق ساعة الوسائط عن تسلسل RTP",
    ],
    english:
        "Sequence numbers count packets. RTP timestamps track sampling time in a media clock, so several packets for one video frame may share a timestamp. At 48 kHz, 960 timestamp units represent 20 ms.",
    arabic:
        "تعد أرقام التسلسل الحزم بينما تتبع طوابع RTP زمن أخذ العينات وفق ساعة الوسائط. قد تتشارك حزم إطار فيديو واحد الطابع نفسه. عند 48 كيلوهرتز تعادل 960 وحدة 20 مللي ثانية.",
    sourceLabel: "RFC 3550 §5.1",
  ),
  NetworkStudyEntry(
    id: "transport-jitter-buffer-budget",
    title: "When a jitter buffer makes a call feel slower",
    titleAr: "متى يزيد مخزن التذبذب تأخير المكالمة",
    aliases: [
      "adaptive jitter buffer playout deadline",
      "مهلة تشغيل مخزن تذبذب الصوت",
    ],
    english:
        "A larger buffer tolerates more timing variation but adds playout delay. A packet arriving after its playout deadline can be useless even though the network eventually delivered it. Compare late discard and network loss separately.",
    arabic:
        "يتحمل المخزن الأكبر تذبذبًا أعلى لكنه يزيد تأخير التشغيل. قد تصبح الحزمة عديمة الفائدة إذا وصلت بعد موعد تشغيلها رغم أن الشبكة سلّمتها. قارن الاستبعاد بسبب التأخر بفقد الشبكة منفصلين.",
    sourceLabel: "RFC 7005",
  ),
  NetworkStudyEntry(
    id: "transport-udp-retry-tradeoff",
    title: "Retry or skip a live media packet",
    titleAr: "إعادة إرسال حزمة وسائط مباشرة أو تخطيها",
    aliases: [
      "udp media deadline retransmission worth it",
      "جدوى إعادة إرسال وسائط مباشرة",
    ],
    english:
        "Retry only if feedback and replacement delivery fit before the playback deadline. With 25 ms of playout slack and approximately 70 ms RTT, a feedback-driven retransmission is unlikely to save that frame.",
    arabic:
        "أعد الإرسال فقط إذا أمكن وصول طلب الإعادة والحزمة البديلة قبل موعد التشغيل. ومع مهلة متبقية 25 مللي ثانية وزمن RTT يقارب 70 مللي ثانية فمن غير المرجح أن تنقذ الإعادة ذلك الإطار.",
    sourceLabel: "RFC 4588 §6",
  ),
  NetworkStudyEntry(
    id: "transport-fec-udp",
    title: "Why media forward error correction costs bandwidth",
    titleAr: "لماذا يحتاج التصحيح الاستباقي للوسائط إلى نطاق إضافي",
    aliases: [
      "rtp forward error correction bandwidth tradeoff",
      "مقايضة نطاق التصحيح الاستباقي للوسائط",
    ],
    english:
        "Repair data allows some missing media data to be recovered without waiting for feedback. It consumes extra capacity and may not cover a larger burst than the chosen scheme can repair.",
    arabic:
        "تتيح بيانات الإصلاح استعادة بعض الوسائط المفقودة دون انتظار تغذية راجعة. لكنها تستهلك سعة إضافية وقد تعجز عن إصلاح دفعة فقد أكبر من قدرة المخطط المختار.",
    sourceLabel: "RFC 5109; RFC 8085",
  ),
  NetworkStudyEntry(
    id: "transport-udp-large-messages",
    title: "Why a large UDP datagram can fail while small ones pass",
    titleAr: "لماذا تفشل رزمة UDP كبيرة وتنجح الصغيرة",
    aliases: [
      "large udp datagrams fail small datagrams path mtu",
      "حجم UDP الكبير وMTU المسار",
    ],
    english:
        "Large datagrams risk fragmentation or failure at a path MTU limit. Losing any fragment prevents delivery of the entire original datagram. Prefer conservative sizes or datagram packetization-layer MTU discovery where supported.",
    arabic:
        "تتعرض الرزم الكبيرة للتجزئة أو الفشل عند حد MTU للمسار. ضياع أي جزء يمنع تسليم الرزمة الأصلية كاملة. استخدم أحجامًا محافظة أو اكتشاف MTU على مستوى التحزيم إن توفر.",
    sourceLabel: "RFC 8085 §3.2; RFC 8899",
  ),
  NetworkStudyEntry(
    id: "transport-udp-overhead-rate",
    title: "Wire cost of frequent tiny UDP payloads",
    titleAr: "تكلفة الإرسال لحِمل صغير ومتكرر عبر UDP",
    aliases: [
      "udp ipv4 header overhead packet rate example",
      "حساب ترويسات UDP ومعدل الحزم",
    ],
    english:
        "At 50 datagrams/s with 40 bytes of payload, UDP plus minimal IPv4 headers add 28 bytes each. Payload is 16 kb/s and IPv4-layer traffic is 27.2 kb/s before link-layer overhead.",
    arabic:
        "عند إرسال 50 رزمة/ث يحمل كل منها 40 بايت، تضيف ترويستا UDP وIPv4 الأساسية 28 بايت لكل رزمة. الحِمل الصافي 16 كيلوبت/ث وحركة طبقة IPv4 تساوي 27.2 كيلوبت/ث قبل حمل طبقة الوصلة.",
    sourceLabel: "RFC 768; RFC 791",
  ),
  NetworkStudyEntry(
    id: "transport-udp-controlled-rate",
    title: "Why reliable UDP still needs rate control",
    titleAr: "لماذا يحتاج UDP الموثوق إلى ضبط معدل الإرسال",
    aliases: [
      "udp retries increase congestion pacing",
      "زيادة الازدحام بسبب إعادات UDP",
    ],
    english:
        "Adding ACKs and retries does not make a UDP application congestion-safe. Repeatedly sending faster during loss can worsen overload, so use an appropriate congestion response and pace sending, including retries.",
    arabic:
        "لا تضمن إضافة الإقرارات والإعادات أن يصبح تطبيق UDP آمنًا عند الازدحام. زيادة الإرسال أثناء الفقد قد تفاقم الضغط؛ استخدم استجابة ملائمة للازدحام ونظّم فواصل الإرسال بما فيها الإعادات.",
    sourceLabel: "RFC 8085 §3.1",
  ),
  NetworkStudyEntry(
    id: "transport-h1-drain",
    title: "Read a full HTTP/1.1 body before reusing the connection",
    titleAr: "قراءة جسم HTTP/1.1 كاملًا قبل إعادة استعمال الاتصال",
    aliases: [
      "http 1 keep alive drain response body",
      "قراءة جسم الاستجابة قبل إعادة استعمال الاتصال",
    ],
    english:
        "A client that wants to reuse an HTTP/1.1 connection must read the complete response body or otherwise close it. Leftover bytes must not be treated as a response to the next request.",
    arabic:
        "على العميل قراءة جسم الاستجابة كاملًا إذا أراد إعادة استعمال اتصال HTTP/1.1، وإلا فعليه إغلاقه. لا يجوز تفسير البايتات المتبقية على أنها استجابة الطلب التالي.",
    sourceLabel: "RFC 9112 §9.3",
  ),
  NetworkStudyEntry(
    id: "transport-pipeline-order",
    title: "Why HTTP/1.1 pipelining still waits for earlier responses",
    titleAr: "لماذا ينتظر التسييل في HTTP/1.1 الاستجابات السابقة",
    aliases: [
      "http1 pipelining response ordering head of line",
      "ترتيب استجابات التسييل في HTTP",
    ],
    english:
        "Pipelining can send requests without awaiting each response, but responses on that connection must be delivered in request order. A slow first response therefore delays later ones even if the server could prepare them early.",
    arabic:
        "يسمح التسييل بإرسال عدة طلبات دون انتظار كل استجابة، لكن تُرسل الاستجابات عبر الاتصال بترتيب الطلبات. لذلك تؤخر الاستجابة الأولى البطيئة ما يليها حتى لو كان جاهزًا.",
    sourceLabel: "RFC 9112 §9.3.2",
  ),
  NetworkStudyEntry(
    id: "transport-h2-window-dual",
    title: "HTTP/2 stream window versus connection window",
    titleAr: "نافذة تدفق HTTP/2 مقابل نافذة الاتصال",
    aliases: [
      "http2 stream versus connection flow control window",
      "مقارنة نوافذ التحكم بالجريان في HTTP2",
    ],
    english:
        "A DATA frame consumes both its stream’s credit and the connection’s credit. If one stream stalls, check its own credit; if many stalls start together, investigate connection credit as well. Neither credit is a TCP receive window.",
    arabic:
        "يستهلك إطار DATA رصيد التدفق ورصيد الاتصال معًا. توقف تدفق واحد يستدعي فحص رصيده؛ وعند توقف عدة تدفقات افحص رصيد الاتصال أيضًا. كلاهما منفصل عن نافذة استقبال TCP.",
    sourceLabel: "RFC 9113 §5.2",
  ),
  NetworkStudyEntry(
    id: "transport-h2-stream-cap",
    title: "HTTP/2 can queue despite an open connection",
    titleAr: "لماذا قد تنتظر الطلبات رغم وجود اتصال HTTP/2 مفتوح",
    aliases: [
      "http2 concurrent streams request waits settings",
      "حد التدفقات المتزامنة في HTTP2",
    ],
    english:
        "Peers can limit concurrent streams. With a limit of 40 and 40 counted streams already open, a client may queue a new exchange or open another connection under its policy. Check stream occupancy before assuming loss.",
    arabic:
        "يمكن للطرف المقابل تحديد عدد التدفقات المتزامنة. عند بلوغ حد 40 قد ينتظر طلب جديد أو يفتح العميل اتصالًا آخر وفق سياسته. افحص عدد التدفقات قبل افتراض وجود فقد.",
    sourceLabel: "RFC 9113 §5.1.2",
  ),
  NetworkStudyEntry(
    id: "transport-h2-tcp-hol",
    title: "Why one TCP gap can stall multiple HTTP/2 streams",
    titleAr: "لماذا قد توقف فجوة TCP عدة تدفقات HTTP/2",
    aliases: [
      "http2 tcp transport head of line cross stream",
      "حجب عدة تدفقات HTTP2 عند فجوة TCP",
    ],
    english:
        "HTTP/2 can interleave frames on one connection, but TCP delivers its byte stream in order. Missing transport bytes can prevent later frames from reaching the HTTP layer, even when those frames belong to a different stream.",
    arabic:
        "يتداخل إرسال إطارات HTTP/2 على اتصال واحد، لكن TCP يسلّم البايتات بالترتيب. قد تمنع بايتات مفقودة وصول إطارات لاحقة إلى طبقة HTTP رغم أنها تابعة لتدفق مختلف.",
    sourceLabel: "RFC 9113 §5; RFC 9293 §2.2",
  ),
  NetworkStudyEntry(
    id: "transport-h3-independent",
    title: "Which stalls can HTTP/3 reduce?",
    titleAr: "ما حالات التوقف التي يمكن أن يخففها HTTP/3؟",
    aliases: [
      "http3 independent streams shared congestion limit",
      "استقلال تدفقات HTTP3 والازدحام المشترك",
    ],
    english:
        "HTTP/3 uses QUIC streams so a gap on one stream need not block ordered delivery on another. Streams still share the path and congestion budget, so loss or saturation can affect the connection broadly.",
    arabic:
        "يستخدم HTTP/3 تدفقات QUIC؛ لا يلزم أن توقف فجوة في تدفق تسليم تدفق آخر. لكن التدفقات تشترك في المسار وفي ميزانية الازدحام، وقد يؤثر الفقد أو التشبع في الاتصال عمومًا.",
    sourceLabel: "RFC 9114; RFC 9000; RFC 9002",
  ),
  NetworkStudyEntry(
    id: "transport-h2-goaway",
    title: "HTTP/2 GOAWAY versus a stream reset",
    titleAr: "الفرق بين GOAWAY وإعادة ضبط تدفق HTTP/2",
    aliases: [
      "http2 goaway last stream id vs rst stream",
      "معرّف آخر تدفق في GOAWAY",
    ],
    english:
        "RST_STREAM stops one stream. GOAWAY signals shutdown of the connection and identifies the highest stream ID that might have been processed; streams above it can be retried according to the HTTP/2 rules.",
    arabic:
        "يوقف RST_STREAM تدفقًا واحدًا. أما GOAWAY فيعلن إنهاء الاتصال ويحدد أكبر معرّف تدفق قد تكون جهته عالجته؛ يمكن إعادة التدفقات الأعلى منه وفق قواعد HTTP/2.",
    sourceLabel: "RFC 9113 §§6.4, 6.8",
  ),
  NetworkStudyEntry(
    id: "transport-front-back-protocol",
    title: "Client HTTP/3 does not imply upstream HTTP/3",
    titleAr: "استخدام العميل HTTP/3 لا يعني استخدامه إلى المنبع",
    aliases: [
      "reverse proxy frontend h3 backend http1 protocol",
      "اختلاف HTTP بين واجهة الوكيل والمنبع",
    ],
    english:
        "A reverse proxy can terminate the client’s HTTP/3 connection and make a separate HTTP/1.1 or HTTP/2 connection to the upstream. Diagnose the front and back hops separately; a browser protocol column describes only its own hop.",
    arabic:
        "قد ينهي الوكيل العكسي اتصال HTTP/3 من العميل وينشئ اتصال HTTP/1.1 أو HTTP/2 مستقلًا بالخادم المنبعي. شخّص كل وصلة على حدة؛ يعرض المتصفح بروتوكول وصلته فقط.",
    sourceLabel: "RFC 9110 §3.7; RFC 9114 §3",
  ),
  NetworkStudyEntry(
    id: "transport-http-interim",
    title: "When 100 Continue matters on uploads",
    titleAr: "متى تفيد 100 Continue عند رفع ملف؟",
    aliases: [
      "http expect 100 continue upload handshake",
      "انتظار 100 Continue قبل إرسال ملف",
    ],
    english:
        "A client can send headers with Expect: 100-continue before committing a large body. The server may send a provisional 100 or a final rejection; a client need not wait indefinitely before sending the body.",
    arabic:
        "يمكن للعميل إرسال الترويسات مع Expect: 100-continue قبل رفع جسم كبير. قد يرسل الخادم 100 مؤقتة أو رفضًا نهائيًا، ولا يلزم أن ينتظر العميل بلا نهاية قبل إرسال الجسم.",
    sourceLabel: "RFC 9110 §§10.1.1, 15.2.1",
  ),
  NetworkStudyEntry(
    id: "transport-http-retry",
    title: "When a timed-out HTTP request can be retried",
    titleAr: "متى يُعاد طلب HTTP بعد انتهاء مهلته؟",
    aliases: [
      "retry timed out http request idempotency",
      "إعادة طلب HTTP آمن التكرار بعد المهلة",
    ],
    english:
        "A lost response does not prove the origin failed to apply the request. An idempotent method permits safe automatic retransmission under HTTP’s rules; for a non-idempotent operation use application-defined deduplication or verify the original outcome before retrying.",
    arabic:
        "ضياع الاستجابة لا يعني أن الخادم لم ينفذ الطلب. تسمح قواعد HTTP بالإعادة التلقائية للطريقة المتساوية الأثر؛ أما العمليات غير المتساوية فاعتمد آلية إزالة التكرار في التطبيق أو تحقق من نتيجة المحاولة الأولى.",
    sourceLabel: "RFC 9110 §9.2.2",
  ),
  NetworkStudyEntry(
    id: "transport-http-408vs504",
    title: "Tell request timeout from gateway timeout",
    titleAr: "الفرق بين مهلة الطلب ومهلة البوابة",
    aliases: ["http status 408 versus 504", "مقارنة خطأي HTTP 408 و504"],
    english:
        "408 means the server did not receive a complete request in time. 504 means a gateway or proxy did not get a timely response from an upstream necessary to complete the request. These statuses describe different sides of an exchange.",
    arabic:
        "يعني 408 أن الخادم لم يتلق طلبًا كاملًا في الوقت المحدد. أما 504 فيعني أن البوابة أو الوكيل لم يحصل على استجابة من الخادم المنبعي اللازم لإتمام الطلب. يشير الرمزان إلى جهتين مختلفتين من التبادل.",
    sourceLabel: "RFC 9110 §§15.5.9, 15.6.5",
  ),
  NetworkStudyEntry(
    id: "transport-http-502vs503",
    title: "Tell a bad gateway from service unavailability",
    titleAr: "الفرق بين استجابة منبع غير صالحة وعدم توفر الخدمة",
    aliases: [
      "http status 502 versus 503 upstream",
      "مقارنة خطأي HTTP 502 و503",
    ],
    english:
        "502 indicates a gateway received an invalid upstream response. 503 indicates the responding server is temporarily unable to handle the request, for example due to overload or maintenance. Use hop logs before assigning a root cause.",
    arabic:
        "يدل 502 على استجابة غير صالحة تلقاها الوكيل من المنبع. ويدل 503 على عجز الخادم المُجيب مؤقتًا عن معالجة الطلب، مثل الازدحام أو الصيانة. راجع سجلات كل وصلة قبل تحديد السبب الجذري.",
    sourceLabel: "RFC 9110 §§15.6.3–15.6.4",
  ),
  NetworkStudyEntry(
    id: "transport-retry-after",
    title: "How to read HTTP Retry-After",
    titleAr: "كيفية قراءة ترويسة Retry-After",
    aliases: [
      "retry after header seconds http date",
      "مدة الانتظار في Retry-After",
    ],
    english:
        "Retry-After can express a delay in whole seconds or an HTTP date. A value of 120 means wait 120 seconds, not an absolute timestamp. It indicates when to retry, not whether repeating a non-idempotent operation is safe.",
    arabic:
        "يمكن التعبير في Retry-After عن مدة بالثواني أو تاريخ HTTP. تعني القيمة 120 الانتظار 120 ثانية لا طابعًا زمنيًا مطلقًا. تحدد الترويسة موعد الإعادة لا سلامة تكرار عملية غير متساوية الأثر.",
    sourceLabel: "RFC 9110 §10.2.3",
  ),
  NetworkStudyEntry(
    id: "transport-http-keepalive-vs-probe",
    title: "HTTP persistence versus TCP keepalive probes",
    titleAr: "استمرارية HTTP مقابل مجسات TCP keepalive",
    aliases: [
      "http persistent connection vs tcp keepalive probe",
      "الفرق بين إعادة استعمال HTTP ومجس TCP",
    ],
    english:
        "HTTP persistence reuses a connection for more requests. TCP keepalive is an optional transport mechanism for probing an idle peer; it does not send a request or prove the application is healthy.",
    arabic:
        "تعيد استمرارية HTTP استخدام اتصال لطلبات إضافية. أما TCP keepalive فآلية نقل اختيارية لفحص الطرف الخامل؛ لا ترسل طلب HTTP ولا تثبت سلامة التطبيق.",
    sourceLabel: "RFC 9112 §9.3; RFC 9293 §3.8.4",
  ),
  NetworkStudyEntry(
    id: "transport-http-timing-budget",
    title: "TTFB versus body download time",
    titleAr: "زمن أول بايت مقابل زمن تنزيل الجسم",
    aliases: [
      "ttfb versus slow body download timing",
      "فرق زمن أول بايت عن تنزيل الجسم",
    ],
    english:
        "Measure time from request start to first response byte separately from time from first to last byte. A slow first byte may include setup, queueing or processing, while a slow body can also reflect streaming cadence, loss or limited throughput.",
    arabic:
        "قِس من بدء الطلب إلى أول بايت منفصلًا عن الفترة بين أول بايت وآخره. قد يشمل بطء أول بايت إنشاء الاتصال أو الانتظار أو المعالجة؛ وقد يرجع بطء الجسم إلى وتيرة البث أو الفقد أو انخفاض المعدل.",
    sourceLabel: "W3C Resource Timing Level 2",
  ),
  NetworkStudyEntry(
    id: "transport-http-range",
    title: "When a server ignores an HTTP Range request",
    titleAr: "متى يتجاهل الخادم طلب نطاق HTTP؟",
    aliases: [
      "http range 200 instead of 206 resume",
      "استجابة 200 بدل 206 عند استئناف التنزيل",
    ],
    english:
        "A server may ignore Range and return 200 with the full representation. Treat 206 plus a matching Content-Range as evidence of partial delivery; do not append a full 200 response to a partial file.",
    arabic:
        "قد يتجاهل الخادم Range ويرسل 200 مع التمثيل الكامل. اعتبر 206 مع Content-Range مطابقًا دليلًا على تسليم جزئي، ولا تلحق استجابة 200 كاملة بملف جزئي.",
    sourceLabel: "RFC 9110 §§14, 15.3.7",
  ),
  NetworkStudyEntry(
    id: "transport-http-304",
    title: "Cache revalidation compared with a fresh response",
    titleAr: "إعادة التحقق من الذاكرة المؤقتة مقابل الاستجابة الجديدة",
    aliases: [
      "http 304 cache validator etag no body",
      "إعادة التحقق بمطابقة ETag واستجابة 304",
    ],
    english:
        "A 304 on a conditional GET tells the recipient that its existing representation can be reused, with applicable metadata updates. It does not carry a new representation body. An unconditional 200 contains the normal response content.",
    arabic:
        "تخبر 304 في GET المشروط العميل بإمكان إعادة استخدام التمثيل المحفوظ وتحديث البيانات الوصفية الملائمة. لا تحمل جسم تمثيل جديدًا، بينما تحمل 200 غير المشروطة محتوى الاستجابة المعتاد.",
    sourceLabel: "RFC 9110 §15.4.5; RFC 9111",
  ),
  NetworkStudyEntry(
    id: "transport-cache-vary",
    title: "Why two requests for one URL may need separate cache entries",
    titleAr: "لماذا قد يحتاج عنوان واحد إلى مدخلين في الذاكرة المؤقتة؟",
    aliases: [
      "http vary accept language cache variants",
      "تفرعات التخزين المؤقت حسب اللغة",
    ],
    english:
        "Vary names request fields that affect response selection. A response that varies on Accept-Language should not satisfy a later request with a different preference unless the cache can match according to the field’s semantics.",
    arabic:
        "تحدد Vary حقول الطلب التي تؤثر في اختيار الاستجابة. لا تُستخدم استجابة تعتمد على Accept-Language لطلب ذي تفضيل مختلف إلا إن أمكن مطابقة الحقل وفق قواعده.",
    sourceLabel: "RFC 9111 §4.1",
  ),
  NetworkStudyEntry(
    id: "transport-cache-age",
    title: "Why HTTP Age is not network delay",
    titleAr: "لماذا لا تمثّل Age زمن تأخير الشبكة؟",
    aliases: [
      "http age cache seconds not latency",
      "عمر الاستجابة المخزنة مقابل زمن الشبكة",
    ],
    english:
        "Age estimates how long the response has existed since it was generated or validated at the origin. It is not a round-trip measurement. Compare timing metrics for network delay and cache metadata for freshness.",
    arabic:
        "تقدّر Age الزمن منذ إنشاء الاستجابة أو إعادة التحقق منها عند المنبع، وليست قياسًا لذهاب الحزمة وعودتها. استخدم مؤشرات التوقيت لتأخير الشبكة وبيانات الذاكرة المؤقتة لتقييم حداثة الاستجابة.",
    sourceLabel: "RFC 9111 §5.1",
  ),
  NetworkStudyEntry(
    id: "transport-lb-l4-l7",
    title: "Connection balancing versus request balancing",
    titleAr: "موازنة الاتصالات مقابل موازنة الطلبات",
    aliases: [
      "layer 4 connection balancing versus layer 7 requests",
      "فرق موازنة TCP عن موازنة طلبات HTTP",
    ],
    english:
        "A connection-level balancer generally selects one backend for an entire flow; it cannot spread individual HTTP requests on that established flow. An HTTP-aware proxy can route separate exchanges subject to its policy and upstream pools.",
    arabic:
        "يختار موزع الاتصالات عادة خادمًا خلفيًا واحدًا للتدفق كله ولا يوزع طلبات HTTP داخل الاتصال القائم. يمكن للوكيل الذي يفهم HTTP توجيه الطلبات الفردية وفق سياسته ومجموعات اتصالاته المنبعية.",
    sourceLabel:
        "NGINX docs: ngx_stream_upstream_module; ngx_http_upstream_module",
  ),
  NetworkStudyEntry(
    id: "transport-lb-skew",
    title: "Why equal connection counts need not mean equal load",
    titleAr: "لماذا لا تعني أعداد الاتصالات المتساوية حملًا متساويًا؟",
    aliases: [
      "load balancing equal connections uneven traffic h2",
      "حمل متفاوت مع عدد اتصالات متساو",
    ],
    english:
        "One connection may carry many HTTP/2 streams or long-running requests while another is idle. Compare active requests, bytes and response time per upstream before interpreting connection counts as workload.",
    arabic:
        "قد يحمل اتصال واحد تدفقات HTTP/2 كثيرة أو طلبات طويلة بينما يكون آخر خاملًا. قارن الطلبات النشطة والبايتات وزمن الاستجابة لكل منبع قبل اعتبار عدد الاتصالات مقياسًا للحمل.",
    sourceLabel: "RFC 9113 §5; Envoy docs: Load balancers",
  ),
  NetworkStudyEntry(
    id: "transport-health-active-passive",
    title: "Active health checks versus passive failure detection",
    titleAr: "فحص الصحة النشط مقابل رصد الإخفاق السلبي",
    aliases: [
      "active health check versus passive outlier detection",
      "فحص صحة الخادم النشط والسلبي",
    ],
    english:
        "An active check sends a dedicated probe; passive detection observes errors on real routed requests. Their results can disagree because they exercise different endpoints or because the problem affects only certain traffic.",
    arabic:
        "يرسل الفحص النشط طلب اختبار مستقلًا بينما يرصد الكشف السلبي إخفاق الطلبات الفعلية. قد تختلف النتيجتان إذا اختبرتا نقاطًا مختلفة أو أثّرت المشكلة فقط في أنواع معينة من الطلبات.",
    sourceLabel: "Envoy docs: Health checking and Outlier detection",
  ),
  NetworkStudyEntry(
    id: "transport-health-ready-vs-live",
    title: "Why readiness differs from liveness",
    titleAr: "لماذا يختلف الاستعداد عن الاستمرار في العمل؟",
    aliases: [
      "kubernetes readiness versus liveness failing",
      "فرق فحص الاستعداد والحيوية",
    ],
    english:
        "A failed readiness probe marks a Pod unready for matching Service traffic; it need not restart the container. Liveness failures can trigger a restart after the configured failure threshold. Choose a readiness test that reflects ability to serve.",
    arabic:
        "يجعل فشل فحص الاستعداد Pod غير جاهز لحركة Service المطابقة ولا يستدعي حتمًا إعادة التشغيل. قد يؤدي فشل فحص الحيوية بعد بلوغ حدّه المحدد إلى إعادة تشغيل الحاوية. اجعل فحص الاستعداد ممثلًا لقدرة الخدمة الفعلية.",
    sourceLabel: "Kubernetes docs: Liveness, Readiness and Startup Probes",
  ),
  NetworkStudyEntry(
    id: "transport-proxy-idle-reuse",
    title: "Why the first request after idle can fail",
    titleAr: "لماذا يفشل أول طلب بعد فترة خمول؟",
    aliases: [
      "stale upstream keepalive first request idle failure",
      "فشل إعادة استخدام اتصال منبع خامل",
    ],
    english:
        "An upstream might close idle connections sooner than a proxy expects. Compare actual connection-age-at-failure with both idle limits and test fresh versus reused connections; retrying still depends on request safety.",
    arabic:
        "قد يغلق المنبع الاتصالات الخاملة قبل الموعد الذي يتوقعه الوكيل. قارن مدة خمول الاتصال عند الفشل بمهل الطرفين واختبر مع اتصال جديد ومعاد الاستخدام؛ تظل الإعادة مشروطة بسلامة الطلب.",
    sourceLabel: "NGINX docs: upstream keepalive_timeout; RFC 9112 §9",
  ),
  NetworkStudyEntry(
    id: "transport-proxy-gap-timeout",
    title: "Read inactivity timeout versus whole-response deadline",
    titleAr: "مهلة الخمول بين القراءات مقابل مهلة الاستجابة الكلية",
    aliases: [
      "nginx proxy read timeout between reads overall",
      "مهلة القراءة بين الدفعات مقابل زمن التحميل الكلي",
    ],
    english:
        "NGINX proxy_read_timeout measures the gap between successive upstream reads, not the entire download. A slow stream that sends often enough can last longer; a single long silence can hit the timeout.",
    arabic:
        "تقيس proxy_read_timeout في NGINX الفاصل بين قراءتين متتاليتين من المنبع، لا التنزيل كله. قد يستمر بث بطيء مدة أطول إذا أرسل على فترات قصيرة، بينما يؤدي صمت طويل واحد إلى انتهاء المهلة.",
    sourceLabel: "NGINX docs: ngx_http_proxy_module",
  ),
  NetworkStudyEntry(
    id: "transport-per-try-budget",
    title: "Retry budget versus total request deadline",
    titleAr: "ميزانية المحاولة مقابل المهلة الكلية للطلب",
    aliases: [
      "proxy per try timeout overall request deadline",
      "فرق مهلة كل محاولة عن مهلة الطلب الكلية",
    ],
    english:
        "A 300 ms per-attempt timeout allows retrying an unresponsive upstream within a larger deadline, if policy permits. With a 600 ms total budget, setup and retry delays still count; a proxy cannot promise two full 300 ms attempts.",
    arabic:
        "تتيح مهلة 300 مللي ثانية لكل محاولة الانتقال إلى إعادة ضمن مهلة أطول إذا سمحت السياسة. لكن عند ميزانية كلية 600 مللي ثانية تدخل فيها أزمنة الإعداد والانتظار، فلا يمكن ضمان محاولتين كاملتين.",
    sourceLabel: "Envoy docs: HTTP route timeouts",
  ),
];
