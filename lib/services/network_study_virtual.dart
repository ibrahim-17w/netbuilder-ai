import 'network_study_entry.dart';

/// Bilingual offline cases for virtual and emulated networks.
const networkStudyVirtual = <NetworkStudyEntry>[
  NetworkStudyEntry(
    id: "virtual-linux-localhost-other",
    title: "A container loopback is not its host loopback",
    titleAr: "عنوان الحلقة المحلية للحاوية ليس عنوان المضيف",
    aliases: [
      "container localhost host loopback different namespace",
      "A container loopback is not its host loopback",
      "عنوان الحلقة المحلية للحاوية ليس عنوان المضيف",
    ],
    english:
        "In separate namespaces, 127.0.0.1 reaches only the local namespace. If the host service listens only on its own loopback, an image of the container routing table cannot establish access to that listener; identify both contexts first.",
    arabic:
        "في مساحتي أسماء منفصلتين يصل 127.0.0.1 إلى المساحة المحلية فقط. إذا كانت الخدمة تستمع على الحلقة المحلية للمضيف وحده، فلا يثبت جدول توجيه الحاوية أنها تصل إلى المستمع؛ حدّد سياق الطرفين أولاً.",
    sourceLabel: "Linux network_namespaces(7)",
  ),
  NetworkStudyEntry(
    id: "virtual-linux-pod-localhost",
    title: "Two containers in the same Pod share localhost",
    titleAr: "حاويتان في Pod واحدة تشتركان في الحلقة المحلية",
    aliases: [
      "same pod containers share localhost sidecar",
      "Two containers in the same Pod share localhost",
      "حاويتان في Pod واحدة تشتركان في الحلقة المحلية",
    ],
    english:
        "Containers in one Kubernetes Pod share its network namespace and port space. A sidecar can reach a listener on Pod loopback, but a second process cannot independently bind the same address and port just because it is in a different container.",
    arabic:
        "تشترك حاويات Pod واحدة في مساحة أسماء الشبكة وفي المنافذ. يمكن للحاوية المساندة بلوغ خدمة على الحلقة المحلية، لكن عملية ثانية لا تستطيع حجز العنوان والمنفذ نفسيهما لمجرد وجودها في حاوية مختلفة.",
    sourceLabel: "Kubernetes Pods documentation, Pod networking",
  ),
  NetworkStudyEntry(
    id: "virtual-linux-veth-labels",
    title: "A veth label changes without changing its peer",
    titleAr: "اسم veth يتغيّر دون أن يتغيّر نظيره",
    aliases: [
      "veth peer ifindex different names namespace diagram",
      "A veth label changes without changing its peer",
      "اسم veth يتغيّر دون أن يتغيّر نظيره",
    ],
    english:
        "Name the namespace and both ends of a veth pair in the lab evidence. Local interface names can differ or change; when a supplied snapshot has peer indices, use them in context and do not match pairs based on a similar name alone.",
    arabic:
        "اكتب مساحة الأسماء وطرفي زوج veth في دليل المختبر. قد يختلف اسم الواجهة محلياً أو يتغير؛ إذا تضمنت اللقطة فهارس النظراء فاستخدمها ضمن سياقها ولا تطابق الأزواج اعتماداً على الاسم المتشابه وحده.",
    sourceLabel: "Linux veth(4); ip-link(8)",
  ),
  NetworkStudyEntry(
    id: "virtual-linux-bridge-no-ip",
    title: "A bridge still switches without an IP address",
    titleAr: "الجسر يبدّل الإطارات حتى دون عنوان IP",
    aliases: [
      "linux bridge forwards ethernet no bridge ip address",
      "A bridge still switches without an IP address",
      "الجسر يبدّل الإطارات حتى دون عنوان IP",
    ],
    english:
        "A Linux bridge can forward Ethernet frames with no IP assigned to the bridge device. An IP on the bridge is useful when the host itself must participate at Layer 3; it is not a prerequisite for Layer-2 switching.",
    arabic:
        "يمكن لجسر Linux تمرير إطارات Ethernet دون تعيين عنوان IP للجسر نفسه. يفيد عنوان الجسر إذا كان المضيف سيشارك في الطبقة الثالثة، لكنه ليس شرطاً للتبديل في الطبقة الثانية.",
    sourceLabel: "Linux kernel Ethernet Bridging documentation",
  ),
  NetworkStudyEntry(
    id: "virtual-linux-overlay-same-node",
    title: "Pods work on one host but not across hosts",
    titleAr: "تعمل الـ Pods على مضيف واحد ولا تتواصل بين المضيفين",
    aliases: [
      "same node pod connectivity cross node overlay failure",
      "Pods work on one host but not across hosts",
      "تعمل الـ Pods على مضيف واحد ولا تتواصل بين المضيفين",
    ],
    english:
        "A same-node path may never use the node-to-node tunnel. Compare a same-node success with a cross-node failure, then examine underlay reachability to both tunnel endpoints before changing the logical segment in the model.",
    arabic:
        "قد لا يستعمل المسار داخل العقدة نفق الاتصال بين العقد أصلاً. قارن نجاح الاتصال داخل عقدة بفشله بين عقدتين، ثم افحص إمكان وصول الشبكة الأساسية إلى طرفي النفق قبل تعديل المقطع المنطقي في النموذج.",
    sourceLabel: "RFC 7348, VXLAN framework; Kubernetes networking model",
  ),
  NetworkStudyEntry(
    id: "virtual-linux-outer-inner-capture",
    title: "Outer and inner headers answer different questions",
    titleAr: "الرأسان الخارجي والداخلي يجيبان عن سؤالين مختلفين",
    aliases: [
      "vxlan inner outer addresses diagram observation point",
      "Outer and inner headers answer different questions",
      "الرأسان الخارجي والداخلي يجيبان عن سؤالين مختلفين",
    ],
    english:
        "A capture on the underlay can show the tunnel endpoints as outer addresses while the inner frame contains workload addresses. Identify the capture interface and whether encapsulation is decoded before treating either view as the final destination.",
    arabic:
        "قد تظهر في لقطة الشبكة الأساسية عناوين طرفي النفق في الرأس الخارجي، بينما يحمل الإطار الداخلي عناوين أحمال العمل. حدّد واجهة الالتقاط وما إذا كان التغليف مفكوكاً قبل اعتبار أحد العرضين عنوان الوجهة النهائي.",
    sourceLabel: "RFC 7348, VXLAN frame format",
  ),
  NetworkStudyEntry(
    id: "virtual-linux-overlay-mtu-different",
    title: "An MTU budget has to include the tunnel headers",
    titleAr: "يجب احتساب رؤوس النفق ضمن ميزانية MTU",
    aliases: [
      "overlay mtu effective path underlay tunnel overhead budget",
      "An MTU budget has to include the tunnel headers",
      "يجب احتساب رؤوس النفق ضمن ميزانية MTU",
    ],
    english:
        "An inner packet plus encapsulation must fit the smallest relevant underlay MTU. Calculate using the actual outer IP family and tunnel headers; check large as well as small benign lab packets instead of adopting a universal hard-coded deduction.",
    arabic:
        "يجب أن تتسع أصغر قيمة MTU على مسار الشبكة الأساسية للرزمة الداخلية وتغليفها. احسب وفق عائلة العنوان الخارجي ورؤوس النفق الفعلية، واختبر رزم مختبر عادية كبيرة وصغيرة بدلاً من تطبيق خصم ثابت على كل الحالات.",
    sourceLabel: "RFC 7348, VXLAN; RFC 8201, IPv6 Path MTU Discovery",
  ),
  NetworkStudyEntry(
    id: "virtual-linux-tunnel-segment-map",
    title: "Reachable VTEPs can still disagree on VNI",
    titleAr: "الوصول إلى طرفي النفق لا يضمن تطابق VNI",
    aliases: [
      "vxlan vtep reachable mismatched tenant vni",
      "Reachable VTEPs can still disagree on VNI",
      "الوصول إلى طرفي النفق لا يضمن تطابق VNI",
    ],
    english:
        "Underlay reachability proves only that tunnel endpoints can exchange outer IP traffic. Compare the configured VNI and the local segment-to-VNI binding at both ends before interpreting missing overlay traffic as a transport problem.",
    arabic:
        "الوصول عبر الشبكة الأساسية يثبت فقط قدرة طرفي النفق على تبادل حركة IP الخارجية. قارن VNI وربط المقطع المحلي به على الطرفين قبل تفسير غياب الحركة في الشبكة الافتراضية على أنه عطل نقل.",
    sourceLabel: "RFC 7348, VXLAN segment identification",
  ),
  NetworkStudyEntry(
    id: "virtual-linux-docker-published-port",
    title: "A published port is not the same as a listening process",
    titleAr: "المنفذ المنشور ليس عملية تستمع على ذلك المنفذ",
    aliases: [
      "docker published port mapping container binding mismatch",
      "A published port is not the same as a listening process",
      "المنفذ المنشور ليس عملية تستمع على ذلك المنفذ",
    ],
    english:
        "A port mapping names the host endpoint and the container destination. This is separate from whether the process listens on the destination port and a reachable container address; check both sides in the offline diagram.",
    arabic:
        "يحدّد ربط المنفذ نقطة الوصول على المضيف والوجهة داخل الحاوية. وهو مستقل عن استماع العملية على منفذ الوجهة وعنوان يمكن بلوغه داخل الحاوية؛ راجع الطرفين في المخطط المعزول.",
    sourceLabel: "Docker Engine networking, port publishing and mapping",
  ),
  NetworkStudyEntry(
    id: "virtual-linux-docker-expose",
    title: "EXPOSE is metadata, not a published port",
    titleAr: "تعليمة EXPOSE وصف وليست نشر منفذ",
    aliases: [
      "docker expose instruction does not publish host port",
      "EXPOSE is metadata, not a published port",
      "تعليمة EXPOSE وصف وليست نشر منفذ",
    ],
    english:
        "A Dockerfile EXPOSE line documents an intended container port. It does not by itself create a host listener or forwarding rule; the planned host-to-container mapping needs separate evidence.",
    arabic:
        "يوثّق سطر EXPOSE في Dockerfile منفذاً مقصوداً داخل الحاوية. لا ينشئ وحده مستمعاً على المضيف أو قاعدة تمرير؛ يلزم دليل مستقل على الربط المخطط من المضيف إلى الحاوية.",
    sourceLabel: "Dockerfile reference, EXPOSE; Docker Engine port publishing",
  ),
  NetworkStudyEntry(
    id: "virtual-linux-container-source-nat",
    title:
        "A published mapping and outbound source NAT have different directions",
    titleAr: "ربط المنفذ وNAT الصادر عمليتان باتجاهين مختلفين",
    aliases: [
      "docker bridge outbound masquerade vs inbound port publishing",
      "A published mapping and outbound source NAT have different directions",
      "ربط المنفذ وNAT الصادر عمليتان باتجاهين مختلفين",
    ],
    english:
        "Distinguish source translation for a workload leaving its network from destination translation for an explicitly published listener. Put both address pairs on the plan; neither behavior proves there is an allow rule at an independent firewall.",
    arabic:
        "ميّز ترجمة المصدر عندما يغادر حمل العمل شبكته عن ترجمة الوجهة لمستمع منشور صراحةً. ضع زوجي العناوين في المخطط؛ أي من العمليتين لا يثبت وجود قاعدة سماح في جدار حماية مستقل.",
    sourceLabel:
        "Docker Engine bridge network driver; RFC 3022, Traditional NAT",
  ),
  NetworkStudyEntry(
    id: "virtual-linux-container-restart-ip",
    title: "A replacement container changes address but not the service name",
    titleAr: "قد يتغيّر عنوان الحاوية البديلة مع ثبات اسم الخدمة",
    aliases: [
      "container replacement ip changed clients should use compose service name",
      "A replacement container changes address but not the service name",
      "قد يتغيّر عنوان الحاوية البديلة مع ثبات اسم الخدمة",
    ],
    english:
        "A replaced Compose container can join its network with a different IP but keep the service name. Model consumers using that name and reconnection behavior rather than memorizing the old runtime address.",
    arabic:
        "قد تنضم حاوية Compose البديلة إلى الشبكة بعنوان مختلف مع بقاء اسم الخدمة. مثّل العملاء باستخدام ذلك الاسم وبسلوك إعادة الاتصال بدلاً من حفظ عنوان التشغيل القديم.",
    sourceLabel:
        "Docker Compose networking, updating containers on the network",
  ),
  NetworkStudyEntry(
    id: "virtual-kube-three-address-spaces",
    title: "Node, Pod and Service CIDRs are separate measurements",
    titleAr: "بادئات العقد والـ Pods والخدمات قياسات منفصلة",
    aliases: [
      "kubernetes pod service node cidr overlap address planning",
      "Node, Pod and Service CIDRs are separate measurements",
      "بادئات العقد والـ Pods والخدمات قياسات منفصلة",
    ],
    english:
        "List the node subnet, Pod address blocks, and Service virtual address range separately. Check overlap against connected and private networks before assignment; service capacity does not prove enough assignable Pod IPs in the node network.",
    arabic:
        "اسرد شبكة العقد وبادئات Pod ونطاق عناوين الخدمات الافتراضية على حدة. افحص التداخل مع الشبكات المتصلة والخاصة قبل التخصيص؛ فسعة عناوين الخدمات لا تثبت وجود عناوين كافية للـ Pods في شبكة العقد.",
    sourceLabel:
        "Kubernetes Cluster Networking; Kubernetes Service documentation",
  ),
  NetworkStudyEntry(
    id: "virtual-kube-cni-responsibility",
    title: "A changed CNI need not change the Service abstraction",
    titleAr: "تغيير CNI لا يلزم أن يغيّر مفهوم الخدمة",
    aliases: [
      "kubernetes cni pod connectivity versus service dataplane responsibility",
      "A changed CNI need not change the Service abstraction",
      "تغيير CNI لا يلزم أن يغيّر مفهوم الخدمة",
    ],
    english:
        "Treat Pod attachment and Pod-to-Pod connectivity separately from how a Service reaches endpoints. The installed implementation may combine both functions, so identify the actual dataplane owner rather than assuming every cluster uses kube-proxy.",
    arabic:
        "افصل ربط الـ Pods والاتصال بينها عن كيفية وصول الخدمة إلى نقاطها الطرفية. قد يجمع التنفيذ المثبّت الوظيفتين، لذا حدّد المسؤول عن مسار البيانات الفعلي ولا تفترض أن كل عنقود يستعمل kube-proxy.",
    sourceLabel:
        "Kubernetes Cluster Networking; Kubernetes Virtual IPs and Service Proxies",
  ),
  NetworkStudyEntry(
    id: "virtual-kube-service-port-map",
    title: "A Service listens on one port and workloads on another",
    titleAr: "تستمع الخدمة على منفذ مختلف عن أحمال العمل",
    aliases: [
      "kubernetes service port targetport named port mismatch",
      "A Service listens on one port and workloads on another",
      "تستمع الخدمة على منفذ مختلف عن أحمال العمل",
    ],
    english:
        "A Service port is the client-facing number; targetPort is what the backend receives. With a named target, verify the selected workloads declare the matching port name, and compare the resolved EndpointSlice port with the supplied workload manifest.",
    arabic:
        "منفذ Service هو الرقم الذي يستعمله العميل، أما targetPort فهو ما تستقبله الجهة الخلفية. عند استخدام اسم منفذ تحقق من تعريفه في أحمال العمل المحدّدة وقارن منفذ EndpointSlice المحلول ببيان العمل المرفق.",
    sourceLabel: "Kubernetes Service API; Kubernetes EndpointSlices",
  ),
  NetworkStudyEntry(
    id: "virtual-kube-endpoints-ready",
    title: "A Service name resolves even with no ready backends",
    titleAr: "قد يُحل اسم الخدمة دون وجود جهات خلفية جاهزة",
    aliases: [
      "clusterip dns resolves endpointslice no ready backend",
      "A Service name resolves even with no ready backends",
      "قد يُحل اسم الخدمة دون وجود جهات خلفية جاهزة",
    ],
    english:
        "For a normal ClusterIP Service, DNS can still identify the Service while the backend set is empty or not ready. Check selector match and EndpointSlice readiness separately before treating resolution as an application health signal.",
    arabic:
        "قد يعرّف DNS خدمة ClusterIP العادية رغم أن مجموعة الجهات الخلفية فارغة أو غير جاهزة. تحقق من تطابق المحدد وجاهزية EndpointSlice على حدة قبل اعتبار حل الاسم إشارة لصحة التطبيق.",
    sourceLabel:
        "Kubernetes DNS for Services and Pods; Kubernetes EndpointSlices",
  ),
  NetworkStudyEntry(
    id: "virtual-kube-headless-client-choice",
    title: "A headless Service sends clients a set of Pod addresses",
    titleAr: "الخدمة دون IP افتراضي تُرجع للعميل عناوين الـ Pods",
    aliases: [
      "headless service dns returns pod addresses client responsibility",
      "A headless Service sends clients a set of Pod addresses",
      "الخدمة دون IP افتراضي تُرجع للعميل عناوين الـ Pods",
    ],
    english:
        "A headless Service does not supply the usual Service virtual-IP proxy. In a typical selector-based headless deployment, client DNS sees endpoint addresses; check whether the application handles retries and changes in that set itself.",
    arabic:
        "لا تقدم الخدمة Headless وكيل عنوان الخدمة الافتراضي المعتاد. في نشر نموذجي يعتمد على محدد، يرى العميل عناوين نقاط النهاية عبر DNS؛ تحقق من قدرة التطبيق نفسه على إعادة المحاولة والتعامل مع تغيّر المجموعة.",
    sourceLabel: "Kubernetes Service, headless Services",
  ),
  NetworkStudyEntry(
    id: "virtual-kube-external-name-http-host",
    title: "DNS aliasing does not rewrite the application host name",
    titleAr: "الاسم المستعار في DNS لا يعيد كتابة اسم المضيف للتطبيق",
    aliases: [
      "kubernetes externalname service alias http host mismatch",
      "DNS aliasing does not rewrite the application host name",
      "الاسم المستعار في DNS لا يعيد كتابة اسم المضيف للتطبيق",
    ],
    english:
        "ExternalName maps a name to a DNS CNAME, not a traffic proxy. The application can still send the original hostname, so compare the client's requested name to the external server's virtual host expectations in supplied records.",
    arabic:
        "تربط ExternalName اسماً بسجل CNAME ولا تعمل كوسيط للحركة. قد يرسل التطبيق اسم المضيف الأصلي رغم ذلك، لذا قارن الاسم الذي يطلبه العميل بما يتوقعه المضيف الافتراضي للخادم الخارجي في السجلات المعطاة.",
    sourceLabel: "Kubernetes Service, ExternalName type",
  ),
  NetworkStudyEntry(
    id: "virtual-kube-short-name-namespace",
    title: "A short service name silently resolves in the current namespace",
    titleAr: "الاسم القصير للخدمة يُحلّ في مساحة الأسماء الحالية",
    aliases: [
      "kubernetes short dns name service wrong namespace offline",
      "A short service name silently resolves in the current namespace",
      "الاسم القصير للخدمة يُحلّ في مساحة الأسماء الحالية",
    ],
    english:
        "A short Service name is searched in the local namespace first. When comparing two supplied workloads from different namespaces, explicitly name the destination namespace or use the full cluster DNS name instead of assuming identical results.",
    arabic:
        "يُبحث عن اسم Service القصير في مساحة الأسماء المحلية أولاً. عند مقارنة حملين من مساحتين مختلفتين، اذكر مساحة الوجهة صراحةً أو استعمل اسم DNS الكامل للعنقود بدلاً من افتراض تطابق النتيجتين.",
    sourceLabel: "Kubernetes DNS for Services and Pods",
  ),
  NetworkStudyEntry(
    id: "virtual-kube-dns-search-ndots",
    title: "A seemingly complete external name may cause search lookups",
    titleAr: "اسم خارجي يبدو كاملاً قد يطلق استعلامات بحث إضافية",
    aliases: [
      "kubernetes dns ndots search suffix absolute name trailing dot",
      "A seemingly complete external name may cause search lookups",
      "اسم خارجي يبدو كاملاً قد يطلق استعلامات بحث إضافية",
    ],
    english:
        "Review the supplied resolver search list and ndots value when one name has surprising lookup delays. A trailing dot explicitly denotes an absolute DNS name in an appropriate diagnostic example; this is a resolver-order observation, not a recommendation to change cluster defaults.",
    arabic:
        "راجع قائمة بحث المحلّل وقيمة ndots المرفقتين عندما يتأخر حل اسم بشكل غير متوقع. تشير النقطة الختامية إلى اسم DNS مطلق في مثال التشخيص المناسب؛ هذا تفسير لترتيب المحلّل وليس توصية بتغيير إعدادات العنقود الافتراضية.",
    sourceLabel: "Kubernetes DNS for Services and Pods; Linux resolv.conf(5)",
  ),
  NetworkStudyEntry(
    id: "virtual-kube-local-traffic-no-backend",
    title: "A Local traffic policy requires a useful local endpoint",
    titleAr: "سياسة Local تحتاج نقطة نهاية محلية صالحة",
    aliases: [
      "kubernetes internal traffic policy local node no local endpoints",
      "A Local traffic policy requires a useful local endpoint",
      "سياسة Local تحتاج نقطة نهاية محلية صالحة",
    ],
    english:
        "For ClusterIP traffic with internalTrafficPolicy set to Local, a node with no eligible local endpoint can behave as if the Service has no endpoints there. Compare supplied endpoint locations and policy before treating the healthy remote replicas as reachable from that node.",
    arabic:
        "لحركة ClusterIP مع ضبط internalTrafficPolicy على Local، قد تتصرف عقدة بلا نقطة نهاية محلية مؤهلة كأن الخدمة بلا نقاط نهاية لديها. قارن مواقع النقاط والسياسة المرفقتين قبل اعتبار النسخ البعيدة السليمة قابلة للوصول من تلك العقدة.",
    sourceLabel: "Kubernetes Service Internal Traffic Policy",
  ),
  NetworkStudyEntry(
    id: "virtual-kube-ipv6-entrypoint-v4-endpoint",
    title: "Cluster dual stack is not proof of a dual-stack Service",
    titleAr: "عمل العنقود بعائلتي عنوان لا يثبت عمل الخدمة بالعائلتين",
    aliases: [
      "kubernetes dual stack cluster service endpoint slices family mismatch",
      "Cluster dual stack is not proof of a dual-stack Service",
      "عمل العنقود بعائلتي عنوان لا يثبت عمل الخدمة بالعائلتين",
    ],
    english:
        "Inspect the Service address-family policy and assigned virtual IPs, then inspect EndpointSlice address types independently. A dual-stack node is not evidence that this particular Service has eligible backends for both families.",
    arabic:
        "افحص سياسة عائلة العناوين للخدمة والعناوين الافتراضية المخصّصة، ثم افحص أنواع عناوين EndpointSlice بصورة مستقلة. عقدة تعمل بالعائلتين لا تثبت وجود جهات خلفية مؤهلة بالعائلتين لهذه الخدمة.",
    sourceLabel: "Kubernetes IPv4/IPv6 dual-stack; Kubernetes EndpointSlices",
  ),
  NetworkStudyEntry(
    id: "virtual-kube-policy-additive",
    title: "A second NetworkPolicy can broaden the allowed set",
    titleAr: "سياسة NetworkPolicy ثانية قد توسّع مجموعة السماح",
    aliases: [
      "kubernetes additive network policy policies allow union not precedence",
      "A second NetworkPolicy can broaden the allowed set",
      "سياسة NetworkPolicy ثانية قد توسّع مجموعة السماح",
    ],
    english:
        "Kubernetes NetworkPolicies are additive for a selected Pod and direction. In an offline review combine the allowed sets and evaluate source egress and destination ingress separately; do not assume the newest policy overrides the old one.",
    arabic:
        "سياسات Kubernetes NetworkPolicy تراكمية للحاوية المحددة ولكل اتجاه. في مراجعة معزولة اجمع مجموعات السماح وقيّم الخروج من المصدر والدخول إلى الوجهة منفصلين؛ لا تفترض أن أحدث سياسة تلغي السابقة.",
    sourceLabel:
        "Kubernetes Network Policies, behavior of to and from selectors",
  ),
  NetworkStudyEntry(
    id: "virtual-kube-policy-support",
    title: "An accepted NetworkPolicy object may have no enforcement",
    titleAr: "قبول كائن NetworkPolicy لا يثبت تطبيقه",
    aliases: [
      "kubernetes networkpolicy accepted api unsupported cni enforcement",
      "An accepted NetworkPolicy object may have no enforcement",
      "قبول كائن NetworkPolicy لا يثبت تطبيقه",
    ],
    english:
        "A stored policy object is not proof that the installed network plugin implements NetworkPolicy. In a supplied lab compare the documented plugin capabilities and positive/negative policy expectations before claiming the model isolates those Pods.",
    arabic:
        "وجود كائن سياسة محفوظ لا يثبت أن إضافة الشبكة المثبّتة تطبق NetworkPolicy. في المختبر المرفق قارن قدرات الإضافة الموثقة وتوقعات المرور المسموح والمرفوض قبل القول إن النموذج يعزل تلك الحاويات.",
    sourceLabel: "Kubernetes Network Policies, prerequisites",
  ),
  NetworkStudyEntry(
    id: "virtual-cloud-alb-two-connections",
    title: "A load balancer has a client leg and a target leg",
    titleAr: "لموازن الحمل اتصال مع العميل واتصال آخر مع الجهة الخلفية",
    aliases: [
      "application load balancer two legs separate route permissions",
      "A load balancer has a client leg and a target leg",
      "لموازن الحمل اتصال مع العميل واتصال آخر مع الجهة الخلفية",
    ],
    english:
        "In an offline ALB sketch draw the client-to-listener connection separately from the balancer-to-target connection. Internet-facing listeners do not require targets to have public addresses; the target leg still needs its own eligible backend and allowed path.",
    arabic:
        "في مخطط ALB معزول ارسم اتصال العميل بالمستمع منفصلاً عن اتصال الموازن بالجهة الخلفية. لا يلزم أن تحمل الجهات الخلفية عناوين عامة لمستمع متاح عبر الإنترنت، لكن مسارها يحتاج جهة مؤهلة واتصالاً مسموحاً.",
    sourceLabel:
        "AWS Elastic Load Balancing, Application Load Balancers and target groups",
  ),
  NetworkStudyEntry(
    id: "virtual-cloud-alb-free-ips",
    title: "A valid ALB subnet size can still lack free addresses",
    titleAr: "قد تنفد العناوين في شبكة ALB سليمة الحجم",
    aliases: [
      "aws alb /27 eight free addresses per az subnet exhausted",
      "A valid ALB subnet size can still lack free addresses",
      "قد تنفد العناوين في شبكة ALB سليمة الحجم",
    ],
    english:
        "For AWS ALB, the guide calls for at least a /27 and eight free addresses in each selected zone subnet. Count currently available addresses separately from prefix size; an occupied /27 does not automatically meet the free-address recommendation.",
    arabic:
        "توصي وثائق AWS ALB ببادئة /27 على الأقل وثمانية عناوين حرة في الشبكة الفرعية المختارة بكل منطقة توافر. احسب العناوين المتاحة منفصلة عن حجم البادئة؛ إشغال /27 قد يمنعها من تحقيق توصية السعة الحرة.",
    sourceLabel:
        "AWS Elastic Load Balancing, Application Load Balancer subnets",
  ),
  NetworkStudyEntry(
    id: "virtual-cloud-cross-zone-target-load",
    title: "Balanced zone entry can still overload a small target group",
    titleAr: "توزيع الدخول على المناطق قد يحمّل مجموعة جهات صغيرة فوق طاقتها",
    aliases: [
      "load balancer cross zone disabled unequal targets per zone",
      "Balanced zone entry can still overload a small target group",
      "توزيع الدخول على المناطق قد يحمّل مجموعة جهات صغيرة فوق طاقتها",
    ],
    english:
        "If each zone receives a similar share but one zone has fewer eligible targets and cross-zone distribution is disabled, each target there handles more traffic. Compare listener entries, target counts and cross-zone policy before expecting equal per-target load.",
    arabic:
        "إذا استقبلت المناطق حصصاً متشابهة وكانت إحداها تضم جهات مؤهلة أقل والتوزيع بين المناطق معطلاً، تتحمّل كل جهة فيها عبئاً أكبر. قارن نقاط الدخول وأعداد الجهات وسياسة التوزيع قبل توقّع حمل متساو لكل جهة.",
    sourceLabel:
        "AWS Elastic Load Balancing User Guide, cross-zone load balancing example",
  ),
  NetworkStudyEntry(
    id: "virtual-cloud-alb-health-check-different",
    title: "A healthy probe need not mean the application works",
    titleAr: "نجاح فحص الصحة لا يعني دائماً أن التطبيق يعمل",
    aliases: [
      "alb health check succeeds different application path target port",
      "A healthy probe need not mean the application works",
      "نجاح فحص الصحة لا يعني دائماً أن التطبيق يعمل",
    ],
    english:
        "A target can pass a configured path/port check while the main application path fails. Note the actual probe path, protocol and expected success codes, then record a separate offline test case for the listener rule and the real target resource.",
    arabic:
        "قد تجتاز الجهة الخلفية فحص المسار والمنفذ المحددين بينما يفشل مسار التطبيق الأساسي. دوّن مسار الفحص والبروتوكول ورموز النجاح المتوقعة، وسجّل اختباراً معزولاً منفصلاً لقاعدة المستمع ولمورد التطبيق الفعلي.",
    sourceLabel:
        "AWS Elastic Load Balancing, health checks for Application Load Balancer target groups",
  ),
  NetworkStudyEntry(
    id: "virtual-cloud-nat-other-zone",
    title: "Two private subnet defaults can share one egress dependency",
    titleAr: "قد يشترك مساران افتراضيان لشبكتين خاصتين في نقطة خروج واحدة",
    aliases: [
      "aws zonal nat gateway single shared availability zone failure",
      "Two private subnet defaults can share one egress dependency",
      "قد يشترك مساران افتراضيان لشبكتين خاصتين في نقطة خروج واحدة",
    ],
    english:
        "When multiple subnets use the same zonal NAT gateway, an outage affecting its zone can remove egress for other zones too. In the plan, identify the gateway scope and each subnet's actual default route target; do not infer one NAT gateway per zone from subnet names.",
    arabic:
        "إذا استخدمت عدة شبكات فرعية بوابة NAT نطاقية واحدة فقد يقطع تعطل منطقتها الخروج عن مناطق أخرى أيضاً. حدّد نطاق البوابة والوجهة الفعلية للمسار الافتراضي لكل شبكة؛ لا تفترض وجود بوابة لكل منطقة بناءً على الأسماء.",
    sourceLabel: "AWS Amazon VPC User Guide, NAT gateway basics and resiliency",
  ),
  NetworkStudyEntry(
    id: "virtual-cloud-sg-vs-route",
    title: "An allow rule is not a route table entry",
    titleAr: "قاعدة السماح ليست إدخالاً في جدول التوجيه",
    aliases: [
      "aws security group allows but missing route diagram",
      "An allow rule is not a route table entry",
      "قاعدة السماح ليست إدخالاً في جدول التوجيه",
    ],
    english:
        "A security group allows or denies traffic according to its rules and state; a route table determines the selected destination path. Compare both along each leg of the planned path instead of assuming either one repairs the other.",
    arabic:
        "تسمح مجموعة الأمان بالحركة أو تمنعها وفق القواعد والحالة، بينما يحدد جدول التوجيه المسار إلى الوجهة. قارن الاثنين على كل جزء من المسار المخطط ولا تفترض أن أحدهما يعوّض الآخر.",
    sourceLabel:
        "AWS Amazon VPC User Guide, infrastructure security and routing",
  ),
  NetworkStudyEntry(
    id: "virtual-cloud-nacl-return",
    title: "A stateless subnet rule needs a separate return allowance",
    titleAr: "قاعدة subnet عديمة الحالة تحتاج سماحاً منفصلاً للعودة",
    aliases: [
      "aws network acl ephemeral return stateless not security group",
      "A stateless subnet rule needs a separate return allowance",
      "قاعدة subnet عديمة الحالة تحتاج سماحاً منفصلاً للعودة",
    ],
    english:
        "A stateless subnet ACL evaluates the reply independently of the request. In a supplied trace record the original and reply ports and both subnet boundaries; distinguish an omitted return rule from a missing route or a stateful security-group issue.",
    arabic:
        "تفحص قائمة تحكم الشبكة الفرعية عديمة الحالة الرد مستقلاً عن الطلب. في الأثر المرفق دوّن منافذ الطلب والرد وحدّي الشبكتين، وميّز قاعدة العودة الغائبة عن مسار مفقود أو مشكلة في مجموعة أمان ذات حالة.",
    sourceLabel: "AWS Amazon VPC User Guide, network ACLs and security groups",
  ),
  NetworkStudyEntry(
    id: "virtual-cloud-private-dns-shared",
    title: "An interface endpoint resolves differently in a shared network",
    titleAr: "قد تُحل نقطة نهاية واجهية بصورة مختلفة في شبكة مشتركة",
    aliases: [
      "privatelink private dns only in associated vpc shared endpoints",
      "An interface endpoint resolves differently in a shared network",
      "قد تُحل نقطة نهاية واجهية بصورة مختلفة في شبكة مشتركة",
    ],
    english:
        "Routing to endpoint interfaces and resolving the intended private name are separate. A connected client may get public DNS answers unless the relevant private hosted zone or resolver path is available from that client; compare supplied answers from both sides.",
    arabic:
        "التوجيه إلى واجهات نقطة النهاية وحل الاسم الخاص المطلوب عمليتان منفصلتان. قد يتلقى العميل المتصل إجابات DNS عامة إن لم تتوفر له المنطقة الخاصة أو مسار الحل المناسب؛ قارن الإجابتين المرفقتين من الجانبين.",
    sourceLabel:
        "AWS PrivateLink interface endpoints; Amazon Route 53 private hosted zone considerations",
  ),
  NetworkStudyEntry(
    id: "virtual-cloud-gateway-vs-interface-endpoint",
    title: "Gateway and interface endpoints leave different evidence",
    titleAr: "لنقطتي النهاية البوابية والواجهية أدلة مختلفة",
    aliases: [
      "aws s3 gateway endpoint prefix list route vs interface dns private eni",
      "Gateway and interface endpoints leave different evidence",
      "لنقطتي النهاية البوابية والواجهية أدلة مختلفة",
    ],
    english:
        "A gateway endpoint such as a supported S3 endpoint adds a service prefix-list route to associated tables. An interface endpoint uses private network interfaces and often private DNS; compare the actual endpoint type before looking for its evidence.",
    arabic:
        "تضيف نقطة نهاية بوابية مدعومة مثل S3 مسار قائمة بادئات الخدمة إلى الجداول المرتبطة. تستخدم النقطة الواجهية واجهات شبكة خاصة وغالباً DNS خاصاً؛ حدّد النوع الفعلي قبل البحث عن دليله.",
    sourceLabel:
        "AWS Amazon VPC User Guide, gateway endpoints and interface endpoints",
  ),
  NetworkStudyEntry(
    id: "virtual-cloud-endpoint-three-checks",
    title: "A private connection does not grant resource permissions",
    titleAr: "الاتصال الخاص لا يمنح صلاحيات الموارد بحد ذاته",
    aliases: [
      "aws private endpoint network endpoint identity policy three independent checks",
      "A private connection does not grant resource permissions",
      "الاتصال الخاص لا يمنح صلاحيات الموارد بحد ذاته",
    ],
    english:
        "Separate network reachability to the private endpoint, endpoint-level permissions where supported, and the service's identity/resource authorization. A successful connection to the endpoint can coexist with a service authorization denial.",
    arabic:
        "افصل إمكانية وصول الشبكة إلى نقطة النهاية الخاصة، وصلاحيات نقطة النهاية حيث تدعمها الخدمة، وتفويض الهوية أو المورد لدى الخدمة. قد ينجح الاتصال بنقطة النهاية بينما ترفض الخدمة الإذن.",
    sourceLabel:
        "AWS PrivateLink, endpoint policies and interface endpoint connectivity",
  ),
  NetworkStudyEntry(
    id: "virtual-cloud-peering-not-hub",
    title: "Two peering links do not form a transit hub",
    titleAr: "وصلا peering لا يشكّلان مركز عبور",
    aliases: [
      "aws vpc peering non transitive A B C route diagram",
      "Two peering links do not form a transit hub",
      "وصلا peering لا يشكّلان مركز عبور",
    ],
    english:
        "If A peers with B and B peers with C, A does not gain a peering path to C through B. Mark the direct adjacencies and any deliberately modeled transit service separately; apparent physical connectivity in a drawing is not transit permission.",
    arabic:
        "إذا اتصلت A بـB عبر peering واتصلت B بـC فلا تحصل A على طريق peering إلى C عبر B. ميّز الروابط المباشرة وأي خدمة عبور ممثلة عمداً؛ الاتصال الظاهر في الرسم لا يعني السماح بالعبور.",
    sourceLabel: "AWS Amazon VPC Peering Guide, peering limitations",
  ),
  NetworkStudyEntry(
    id: "virtual-cloud-subnet-default-context",
    title: "Two identical subnet names can have different actual routing",
    titleAr: "قد تحمل شبكتان الاسم نفسه وتختلف جداول توجيههما",
    aliases: [
      "aws subnet same public private name different route table association",
      "Two identical subnet names can have different actual routing",
      "قد تحمل شبكتان الاسم نفسه وتختلف جداول توجيههما",
    ],
    english:
        "Classify a subnet from its associated route table, not a label. Then separately inspect whether the modeled workload has the right address family and public address, and whether the independent controls permit the path.",
    arabic:
        "صنّف الشبكة الفرعية من جدول التوجيه المرتبط بها لا من اسمها. افحص بعد ذلك بشكل منفصل عائلة عنوان الحمل والعنوان العام المطلوب، وما إذا كانت الضوابط المستقلة تسمح بالمسار.",
    sourceLabel:
        "AWS Amazon VPC User Guide, subnet types and route table associations",
  ),
  NetworkStudyEntry(
    id: "virtual-gns3-node-method",
    title: "A GNS3 project can mix simulation and emulation",
    titleAr: "يمكن لمشروع GNS3 الجمع بين المحاكاة وتشغيل صور الأجهزة",
    aliases: [
      "gns3 emulated and simulated nodes in one project evidence",
      "A GNS3 project can mix simulation and emulation",
      "يمكن لمشروع GNS3 الجمع بين المحاكاة وتشغيل صور الأجهزة",
    ],
    english:
        "Classify each node, not the whole canvas: a built-in switch models a feature subset, while an emulated appliance executes a particular image. A missing capability on one node cannot be generalized to all devices in the project.",
    arabic:
        "صنّف كل عقدة لا اللوحة كلها: المبدّل المدمج يحاكي مجموعة ميزات، بينما يشغّل الجهاز المُماثَل صورة محددة. غياب قدرة في عقدة واحدة لا يجوز تعميمه على جميع أجهزة المشروع.",
    sourceLabel: "GNS3 Getting Started, Emulation versus Simulation",
  ),
  NetworkStudyEntry(
    id: "virtual-gns3-vpcs-host-limits",
    title: "A VPCS test is evidence for only the host functions it implements",
    titleAr: "اختبار VPCS دليل على وظائف المضيف التي ينفّذها فقط",
    aliases: [
      "gns3 vpcs ping does not prove os app feature",
      "A VPCS test is evidence for only the host functions it implements",
      "اختبار VPCS دليل على وظائف المضيف التي ينفّذها فقط",
    ],
    english:
        "A successful VPCS lab ping is useful evidence of its implemented IP path. It does not validate a browser, operating-system resolver policy or application client; distinguish these from the test actually performed.",
    arabic:
        "نجاح ping في مختبر VPCS دليل مفيد على مسار IP الذي يدعمه. لكنه لا يتحقق من متصفح أو سياسة DNS لنظام التشغيل أو عميل تطبيق؛ افصل ذلك عن الاختبار الذي أُجري فعلاً.",
    sourceLabel: "GNS3 documentation, VPCS emulator",
  ),
  NetworkStudyEntry(
    id: "virtual-gns3-ethernet-node-cli",
    title: "The built-in Ethernet switch is not an IOS switch",
    titleAr: "مبدّل Ethernet المدمج ليس مبدّل IOS",
    aliases: [
      "gns3 built in ethernet switch no ios command vlan port settings",
      "The built-in Ethernet switch is not an IOS switch",
      "مبدّل Ethernet المدمج ليس مبدّل IOS",
    ],
    english:
        "Read the configured switch port modes from the supplied project or screen. The built-in Ethernet switch provides a documented feature subset and is not evidence that commands from an IOS appliance exist there.",
    arabic:
        "اقرأ أوضاع منافذ المبدّل من المشروع أو اللقطة المرفقة. يقدّم مبدّل Ethernet المدمج مجموعة ميزات موثقة ولا يثبت وجود أوامر جهاز IOS فيه.",
    sourceLabel: "GNS3 documentation, built-in Hub and Switch devices",
  ),
  NetworkStudyEntry(
    id: "virtual-gns3-server-not-ui",
    title: "A locally open GNS3 GUI can manage a different execution host",
    titleAr: "واجهة GNS3 المحلية قد تدير مضيف تشغيل آخر",
    aliases: [
      "gns3 local gui remote compute appliance installed wrong host",
      "A locally open GNS3 GUI can manage a different execution host",
      "واجهة GNS3 المحلية قد تدير مضيف تشغيل آخر",
    ],
    english:
        "The interface may display a node whose appliance runs on the GNS3 VM or another configured compute. Read node placement and image availability together; availability of a file on the GUI computer is not evidence the appliance can access it.",
    arabic:
        "قد تعرض الواجهة عقدة تعمل على GNS3 VM أو مضيف تشغيل مهيأ آخر. اقرأ موضع تشغيل العقدة وتوفر الصورة معاً؛ وجود الملف على حاسوب الواجهة لا يثبت أن الجهاز المُماثَل يستطيع استخدامه.",
    sourceLabel:
        "GNS3 Getting Started, local and remote servers; GNS3 Server documentation",
  ),
  NetworkStudyEntry(
    id: "virtual-gns3-image-version-compare",
    title: "An icon can be unchanged while the imported image differs",
    titleAr: "قد تبقى الأيقونة نفسها مع اختلاف الصورة المستوردة",
    aliases: [
      "gns3 same appliance icon different software image version",
      "An icon can be unchanged while the imported image differs",
      "قد تبقى الأيقونة نفسها مع اختلاف الصورة المستوردة",
    ],
    english:
        "For comparison, record the appliance template, emulator type and software version shown by the supplied capture. A matching device name/icon is not enough to transfer command expectations or defaults to another image.",
    arabic:
        "في المقارنة سجّل قالب الجهاز ونوع تشغيله وإصدار البرمجيات الذي تُظهره اللقطة المرفقة. تطابق اسم الجهاز أو أيقونته لا يكفي لنقل توقعات الأوامر أو الإعدادات الافتراضية إلى صورة أخرى.",
    sourceLabel:
        "GNS3 appliance documentation, Installing an appliance from the GNS3 Marketplace",
  ),
  NetworkStudyEntry(
    id: "virtual-gns3-port-map-physical",
    title: "A model port name need not match the emulator adapter index",
    titleAr: "اسم المنفذ المخطط قد لا يطابق فهرس محوّل التشغيل",
    aliases: [
      "gns3 emulator adapter port index differs plan interface name",
      "A model port name need not match the emulator adapter index",
      "اسم المنفذ المخطط قد لا يطابق فهرس محوّل التشغيل",
    ],
    english:
        "Compare endpoints in the saved link record and the appliance's displayed adapter/port names. Avoid matching the first available port when the named port cannot be identified; mark that endpoint unknown instead.",
    arabic:
        "قارن الطرفين في سجل الوصلة المحفوظ مع أسماء المنافذ والمحوّلات المعروضة للجهاز. لا تستخدم أول منفذ متاح بديلاً إذا تعذّر تحديد المنفذ المسمّى؛ اترك الطرف غير معروف.",
    sourceLabel: "GNS3 Server API, link endpoint and node ports reference",
  ),
  NetworkStudyEntry(
    id: "virtual-gns3-capture-link-context",
    title: "A capture on one cable does not cover adjacent cables",
    titleAr: "التقاط وصلة واحدة لا يشمل الوصلات المجاورة",
    aliases: [
      "gns3 capture link wrong cable orientation offline compare",
      "A capture on one cable does not cover adjacent cables",
      "التقاط وصلة واحدة لا يشمل الوصلات المجاورة",
    ],
    english:
        "A saved capture belongs to a specific link and time window. Map its endpoints to the diagram before comparing against the modeled path; a missing reply on a different cable is not proof it never existed.",
    arabic:
        "تعود اللقطة المحفوظة إلى وصلة محددة وفترة زمنية معينة. اربط طرفيها بالمخطط قبل المقارنة بالمسار الممثّل؛ غياب الرد على وصلة أخرى لا يثبت أن الرد لم يوجد.",
    sourceLabel: "GNS3 documentation, packet capture with Wireshark",
  ),
  NetworkStudyEntry(
    id: "virtual-gns3-nat-vs-cloud-boundary",
    title: "A NAT node is not a direct attachment to the host network",
    titleAr: "عقدة NAT ليست اتصالاً مباشراً بشبكة المضيف",
    aliases: [
      "gns3 disconnected lab nat vs cloud attachment boundary",
      "A NAT node is not a direct attachment to the host network",
      "عقدة NAT ليست اتصالاً مباشراً بشبكة المضيف",
    ],
    english:
        "A GNS3 NAT node and a Cloud attachment represent different boundaries. In an offline diagram label any connection to an outside network explicitly, and classify as isolated only if there is no such attachment or configured egress path.",
    arabic:
        "تمثّل عقدة NAT ووصلة Cloud في GNS3 حدين مختلفين. في المخطط المعزول اذكر بوضوح أي اتصال بشبكة خارجية ولا تصنّف المختبر كمعزول إلا عند غياب هذا الاتصال وأي مسار خروج مهيأ.",
    sourceLabel: "GNS3 documentation, NAT node and Cloud node",
  ),
  NetworkStudyEntry(
    id: "virtual-gns3-saved-plan-vs-runtime",
    title: "A project snapshot is not proof of all running device state",
    titleAr: "لقطة المشروع لا تثبت حالة تشغيل جميع الأجهزة",
    aliases: [
      "gns3 topology save does not prove startup running config current",
      "A project snapshot is not proof of all running device state",
      "لقطة المشروع لا تثبت حالة تشغيل جميع الأجهزة",
    ],
    english:
        "A saved topology describes nodes and cables, while each appliance's configuration and live state may require separate evidence. In an offline comparison label the topology revision and whether supplied configuration output is startup, running, or unknown.",
    arabic:
        "يصف المخطط المحفوظ العقد والوصلات، لكن إعدادات كل جهاز وحالته الجارية قد تحتاج دليلاً مستقلاً. في المراجعة المعزولة دوّن إصدار المخطط وصنّف المخرجات كإعداد إقلاع أو تشغيل أو غير معروفة.",
    sourceLabel:
        "GNS3 Server API, project and node resources; Cisco IOS configuration management",
  ),
  NetworkStudyEntry(
    id: "virtual-gns3-disconnected-console",
    title: "A console connection and a working forwarding path are different",
    titleAr: "اتصال وحدة الطرفية يختلف عن عمل مسار التمرير",
    aliases: [
      "gns3 console connected black screen not link reachability",
      "A console connection and a working forwarding path are different",
      "اتصال وحدة الطرفية يختلف عن عمل مسار التمرير",
    ],
    english:
        "A reachable console establishes access to an emulator control channel, not successful boot or packet forwarding. Compare the supplied boot/status output against the lab topology and avoid treating an open terminal window as a readiness signal.",
    arabic:
        "الوصول إلى وحدة الطرفية يثبت اتصال قناة تحكم بالمُماثل، لا نجاح الإقلاع أو تمرير الرزم. قارن مخرجات الإقلاع والحالة المرفقة بالمخطط ولا تعتبر فتح نافذة طرفية إشارة جاهزية.",
    sourceLabel: "GNS3 documentation, console access and node controls",
  ),
  NetworkStudyEntry(
    id: "virtual-gns3-copy-node-identity",
    title: "A copied node name is a label, not stable identity",
    titleAr: "اسم العقدة المنسوخة تسمية لا هوية ثابتة",
    aliases: [
      "gns3 same node names copied projects compare uuid endpoints",
      "A copied node name is a label, not stable identity",
      "اسم العقدة المنسوخة تسمية لا هوية ثابتة",
    ],
    english:
        "When comparing two saved projects, use project and node identities within each snapshot to interpret links, and explicitly map matching devices between snapshots. A copied label or similar position does not guarantee the same underlying device record.",
    arabic:
        "عند مقارنة مشروعين محفوظين استخدم هويات المشروع والعقد ضمن كل لقطة لفهم الوصلات، وطابق الأجهزة بين اللقطتين بصورة صريحة. نسخ الاسم أو تشابه الموضع لا يضمن أنهما سجل الجهاز نفسه.",
    sourceLabel: "GNS3 Server API, project/node identifiers and link resources",
  ),
  NetworkStudyEntry(
    id: "virtual-gns3-autostart-vs-observed",
    title: "A reported running node does not verify the route converged",
    titleAr: "حالة عقدة قيد التشغيل لا تثبت تعافي التوجيه",
    aliases: [
      "gns3 node state started vs protocol route convergence evidence",
      "A reported running node does not verify the route converged",
      "حالة عقدة قيد التشغيل لا تثبت تعافي التوجيه",
    ],
    english:
        "Node process status, neighbor establishment, installed routes, and a test workload success are different observations. For supplied artifacts mark their timestamps separately; never infer convergence merely because the appliance was reported as started.",
    arabic:
        "حالة عملية العقدة وقيام الجوار وتثبيت المسارات ونجاح حمل اختباري ملاحظات مختلفة. دوّن أزمنة الأدلة المرفقة كلّاً على حدة؛ لا تستنتج التعافي بمجرد الإبلاغ عن تشغيل الجهاز.",
    sourceLabel:
        "GNS3 Server API, node status; RFC 9232, Network Telemetry Framework",
  ),
];
