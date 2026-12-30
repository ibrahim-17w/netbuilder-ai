import 'package:flutter/widgets.dart';

/// Localize shared UI captions at render time, including const widget trees.
String uiCopy(BuildContext context, String caption) =>
    Localizations.maybeLocaleOf(context)?.languageCode == 'ar'
    ? _arabic[caption] ?? caption
    : caption;

const _arabic = <String, String>{
  "/64 subnets inside": "الشبكات الفرعية ‎/64 ضمن النطاق",
  "192.168.10.0/24  or  255.255.255.0": "‎192.168.10.0/24 أو ‎255.255.255.0",
  "2001:db8::1 or fe80::1%12": "‎2001:db8::1 أو ‎fe80::1%12",
  "A correction you taught stopped verifying. It is reported, never silently dropped - re-teach it or un-teach it below.":
      "لم يعد أحد التصحيحات المكتسبة يجتاز التحقق. يظهر هنا دون حذفه تلقائيًا. أعد تعليمه أو ألغِه أدناه.",
  "A minimal AWS VPC example; device topology and network policies require additional cloud resources.":
      "مثال مبسط لشبكة AWS VPC. يتطلب تمثيل الأجهزة وسياسات الشبكة موارد سحابية إضافية.",
  "A ready-to-paste standard ACL entry.": "قاعدة تحكم قياسية جاهزة للصق.",
  "ACL number": "رقم قائمة التحكم",
  "AI fix suggestions (selected model)":
      "إصلاحات مقترحة بالذكاء الاصطناعي من النموذج المحدد",
  "API key": "مفتاح API",
  "API keys": "مفاتيح API",
  "Active assistant": "المساعد النشط",
  "Add": "إضافة",
  "Address": "العنوان",
  "Address facts": "بيانات العنوان",
  "Address or network (CIDR)": "عنوان أو شبكة بصيغة CIDR",
  "Addresses": "العناوين",
  "Addressing": "العناوين",
  "After a run that keeps failing the same way, the engine looks for a fix on its own - no button press. A fix is still only trusted after it verifies on screen.":
      "عند تكرار الإخفاق نفسه يبحث المحرك تلقائيًا عن حل دون ضغط زر. لا يُعتمد الإصلاح قبل التحقق منه على الشاشة.",
  "Allocation (largest first)": "التخصيص بدءًا بالأكبر",
  "Analysis in progress": "جارٍ التحليل",
  "Analysis results": "نتائج التحليل",
  "Analyze and fix": "تحليل وإصلاح",
  "Analyze is read-only. It reads live Packet Tracer devices, interfaces, routing state, PC/server addressing, server service panels, and red link indicators, or reviews pasted IOS command output with explicit approval before any fix. For offline .pkt file audits/diffs without Packet Tracer, use Open & inspect .pkt.":
      "التحليل للقراءة فقط. يفحص أجهزة Packet Tracer وواجهاتها وحالة التوجيه وعناوين الحواسيب والخوادم ولوحات الخدمات والوصلات الحمراء، أو يراجع مخرجات IOS الملصقة. يتطلب أي إصلاح موافقة صريحة. لفحص ملفات ‎.pkt أو مقارنتها محليًا اختر «فتح ملف ‎.pkt وفحصه».",
  "Answer again": "إعادة الإجابة",
  "Answer length and tone": "طول الإجابة ونبرتها",
  "Apply": "تطبيق",
  "Architecture summary, device inventory, IPAM table, cabling schedule, and Mermaid diagram.":
      "ملخص البنية وجرد الأجهزة وجدول العناوين وجدول الكابلات ومخطط Mermaid.",
  "Assumptions I made": "الافتراضات",
  "Audit results": "نتائج التدقيق",
  "Auto-learn": "التعلم التلقائي",
  "Automatic checks on the open plan.": "فحوص تلقائية للمخطط المفتوح.",
  "Automatically look up unanswered networking questions in Cloud mode. For a manual lookup, type /lookup in chat and approve the redacted query.":
      "ابحث تلقائيًا عن أسئلة الشبكات التي تعذّرت إجابتها في الوضع السحابي. للبحث اليدوي اكتب ‎/lookup في المحادثة ووافق على الاستعلام المنقّح.",
  "Autopilot learning (failure journal)":
      "تعلّم التشغيل التلقائي من سجل الإخفاقات",
  "Available on this phone": "متاح على هذا الهاتف",
  "Back": "رجوع",
  "Binary": "ثنائي",
  "Block to allocate from": "النطاق المخصص للتوزيع",
  "Blocked now": "محظور حاليًا",
  "Broadcast": "البث",
  "Build": "بناء",
  "Build an ACL line": "إنشاء سطر ACL",
  "Build and save .pkt files": "بناء ملفات ‎.pkt وحفظها",
  "Build evidence": "أدلة البناء",
  "Built .pkt": "تم بناء ملف ‎.pkt",
  "Built .pkt files": "ملفات ‎.pkt المبنية",
  "Built-in coverage and saved review material. Nothing leaves the device.":
      "التغطية المدمجة ومواد المراجعة المحفوظة. لا تغادر البيانات الجهاز.",
  "CLI probes": "استعلامات سطر الأوامر",
  "Cabling schedule (CSV)": "جدول الكابلات بصيغة CSV",
  "Cancel": "إلغاء",
  "Canonical (RFC 5952)": "الصيغة القياسية (RFC 5952)",
  "Chat context budget": "حد سياق المحادثة",
  "Checking...": "جارٍ الفحص…",
  "Checks": "الفحوص",
  "Checks pass": "اجتازت الفحوص",
  "Choose network design": "اختيار تصميم الشبكة",
  "Choose the service used for model-written answers. Planning and local .pkt tools still work without a key.":
      "اختر خدمة توليد الإجابات. تعمل أدوات التخطيط وملفات ‎.pkt المحلية دون مفتاح.",
  "Cisco IOS configuration": "إعدادات Cisco IOS",
  "Classful": "حسب الفئة",
  "Clear": "مسح",
  "Clear all memory": "مسح الذاكرة بالكامل",
  "Close": "إغلاق",
  "Compared against every pair above, plus the two range endpoints.":
      "تُقارن جميع الأزواج أعلاه وطرفا النطاق.",
  "Compiled locally": "أُنشئ محليًا",
  "Concepts": "المفاهيم",
  "Confirm": "تأكيد",
  "Context detail": "تفاصيل السياق",
  "Continue": "متابعة",
  "Controls": "عناصر التحكم",
  "Conversation with the NetBuilder assistant": "محادثة مع مساعد NetBuilder",
  "Copied": "تم النسخ",
  "Copied every result": "نُسخت جميع النتائج",
  "Copied remediation CLI script": "نُسخت أوامر الإصلاح",
  "Copied to the clipboard": "تم النسخ إلى الحافظة",
  "Copy": "نسخ",
  "Copy message": "نسخ الرسالة",
  "Could not read that": "تعذرت القراءة",
  "Coverage": "التغطية",
  "Crash reports (opt-in)": "تقارير الأعطال الاختيارية",
  "Creates a local redacted archive you can send to me. It excludes API keys, passwords, raw configurations, and .pkt files by default.":
      "ينشئ أرشيفًا محليًا منقّحًا يمكنك مشاركته. يستبعد افتراضيًا مفاتيح API وكلمات المرور والإعدادات الخام وملفات ‎.pkt.",
  "Current plan": "المخطط الحالي",
  "Current plan checks": "فحوص المخطط الحالي",
  "Default target": "الهدف الافتراضي",
  "Delete": "حذف",
  "Deletes every learned rule, phrasing, preference and the attempt history from this device. It cannot be undone.":
      "يحذف كل القواعد والصياغات والتفضيلات المكتسبة وسجل المحاولات على هذا الجهاز. لا يمكن التراجع.",
  "Describe it. It builds it.": "صف شبكتك وسيتولى التطبيق بناءها",
  "Design chosen": "تم اختيار التصميم",
  "Desktop Engine & Packet Tracer": "محرك الحاسوب وPacket Tracer",
  "Deterministic config / export from this plan":
      "إعدادات وتصدير مستمدان من المخطط وفق قواعد ثابتة",
  "Developer and sidecar tools live here, out of the way of building the plan. Nothing here changes the plan itself.":
      "أدوات المطور والخدمة المساعدة منفصلة عن عملية البناء ولا تعدّل المخطط.",
  "Device configuration copied": "نُسخت إعدادات الجهاز",
  "Devices": "الأجهزة",
  "Diagnostics": "التشخيص",
  "Do these two overlap?": "هل يتداخل النطاقان؟",
  "Done": "تم",
  "Drives the desktop engine and Packet Tracer window to open, back up, and save verified .pkt files. For offline inspection, diffing, or grading without Packet Tracer, use Open & inspect .pkt.":
      "يستخدم محرك الحاسوب ونافذة Packet Tracer لفتح ملفات ‎.pkt ونسخها احتياطيًا وحفظها بعد التحقق. للفحص أو المقارنة أو التقييم محليًا اختر «فتح ملف ‎.pkt وفحصه».",
  "Each button starts one kind of run; nothing runs on its own.":
      "يبدأ كل زر نوعًا واحدًا من التشغيل. لا يبدأ أي إجراء تلقائيًا.",
  "Each file stays linked to the plan version that produced it.":
      "يرتبط كل ملف بنسخة المخطط التي أنشأته.",
  "Edit": "تعديل",
  "Edited lab": "مختبر معدّل",
  "Endpoint": "نقطة الاتصال",
  "Engine base URL": "عنوان URL الأساسي للمحرك",
  "Engine log": "سجل المحرك",
  "Engineering HLD / LLD (Markdown)":
      "التصميم الهندسي العام والتفصيلي بصيغة Markdown",
  "Engineering report (HTML)": "تقرير هندسي بصيغة HTML",
  "Environment": "البيئة",
  "Every button here touches the engine and takes a backup.":
      "يستخدم كل زر المحرك وينشئ نسخة احتياطية.",
  "Everything is a button": "كل عنصر زر تفاعلي",
  "Everything this run has done, newest last.":
      "جميع إجراءات التشغيل الحالي من الأقدم إلى الأحدث.",
  "Evidence": "الأدلة",
  "Execution is blocked until the validator errors above are fixed. Warnings are review items and do not block a run.":
      "صحح أخطاء المدقق أعلاه قبل التنفيذ. التحذيرات للمراجعة ولا تمنع التشغيل.",
  "Execution log": "سجل التنفيذ",
  "Existing .pkt path": "مسار ملف ‎.pkt الحالي",
  "Export": "تصدير",
  "Export or restore local networks, chats, rules, and preferences. Passwords, keys, and the separate Packet Tracer journal are excluded.":
      "تصدير الشبكات والمحادثات والقواعد والتفضيلات المحلية أو استعادتها. تُستبعد كلمات المرور والمفاتيح وسجل Packet Tracer المنفصل.",
  "File generation and read-back do not imply a native open or live connectivity pass.":
      "إنشاء الملف وإعادة قراءته لا يثبتان فتحه في المحاكي أو نجاح الاتصال المباشر.",
  "File report": "تقرير الملف",
  "Find a device": "البحث عن جهاز",
  "Findings": "النتائج",
  "Findings from saved configuration": "نتائج الإعدادات المحفوظة",
  "Findings from supplied evidence": "نتائج الأدلة المقدمة",
  "First /64 children": "أول النطاقات الفرعية ‎/64",
  "First address": "أول عنوان",
  "Fits or not": "مدى ملاءمة السعة",
  "Free device voice and microphone. No API key is needed.":
      "صوت الجهاز والميكروفون مجانًا دون مفتاح API.",
  "Fully expanded": "الصيغة الكاملة",
  "GNS3 2.2+ requires HTTP auth by default (user admin). Credentials are sent as Basic auth on every call.":
      "يتطلب GNS3 من الإصدار 2.2 مصادقة HTTP افتراضيًا بالمستخدم admin. تُرسل بيانات الاعتماد بالمصادقة الأساسية في كل طلب.",
  "GNS3 project JSON": "مشروع GNS3 بصيغة JSON",
  "GNS3 server": "خادم GNS3",
  "Gemini key · Free keys: aistudio.google.com":
      "مفتاح Gemini · مفاتيح مجانية من aistudio.google.com",
  "Generated .pkt files": "ملفات ‎.pkt المولّدة",
  "Generated answers and web lookups are kept as drafts for review, not reused as facts. Repetition does not verify an answer. Notes you deliberately teach are labeled when recalled.":
      "تُحفظ الإجابات المولدة ونتائج البحث كمسودات للمراجعة. التكرار لا يوثّق الإجابة. تُميّز الملاحظات التي تعلّمها للتطبيق عند استرجاعها.",
  "Generated config": "الإعدادات المولّدة",
  "Hand the loaded topology to the read-only Analyze screen. Stopping a running analysis is offered while it runs, above.":
      "انقل الشبكة المحمّلة إلى شاشة التحليل للقراءة فقط. يظهر خيار إيقاف التحليل أعلاه أثناء تشغيله.",
  "High severity": "خطورة مرتفعة",
  "Host bits": "بتات المضيف",
  "Host or address to probe": "المضيف أو العنوان المراد فحصه",
  "Host range": "نطاق المضيفين",
  "Hostname, interfaces, routing, security and lines for every device.":
      "اسم المضيف والواجهات والتوجيه والأمان وخطوط الدخول لكل جهاز.",
  "How it was built": "خطوات البناء",
  "IPAM & VLAN table (CSV)": "جدول IPAM وVLAN بصيغة CSV",
  "IPv6 address": "عنوان IPv6",
  "Import": "استيراد",
  "Improvements are only ever trusted after they verify.":
      "لا تُعتمد التحسينات إلا بعد التحقق منها.",
  "Inspect or open": "فحص أو فتح",
  "Interfaces": "الواجهات",
  "Keep shareable crash reports on this device":
      "الاحتفاظ بتقارير أعطال قابلة للمشاركة على الجهاز",
  "Key = value pairs the planner consults, e.g. addressing=10.0.0.0/16.":
      "أزواج المفاتيح والقيم التي يراجعها المخطّط مثل ‎addressing=10.0.0.0/16.",
  "Knowledge packs": "حزم المعرفة",
  "Last address": "آخر عنوان",
  "Last operation": "آخر عملية",
  "Latest stable version for this key": "أحدث نسخة مستقرة لهذا المفتاح",
  "Learn automatically": "التعلم تلقائيًا",
  "Learned answers": "الإجابات المكتسبة",
  "Learned phrasings": "الصياغات المكتسبة",
  "Learned rules": "القواعد المكتسبة",
  "Learning": "التعلّم",
  "Learning events": "أحداث التعلم",
  "Learning queue": "قائمة انتظار التعلّم",
  "Learning stores": "مخازن التعلم",
  "Leave the prefix empty when only the address matters.":
      "اترك البادئة فارغة عند الحاجة إلى العنوان وحده.",
  "Let the engine ask the selected model when stuck":
      "السماح للمحرك باستشارة النموذج المحدد عند التعثر",
  "Link copied": "نُسخ الرابط",
  "Link-local (fe80::/64)": "عنوان محلي للوصلة ‎(fe80::/64)",
  "Links": "الوصلات",
  "Live Audit & IOS Review": "التدقيق المباشر ومراجعة IOS",
  "Live Packet Tracer control": "التحكم المباشر في Packet Tracer",
  "Live connectivity tests": "اختبارات الاتصال المباشر",
  "Live reachability and DNS results; other service and security checks stay marked manual until tested.":
      "نتائج الوصول المباشر وDNS. تبقى فحوص الخدمات والأمان الأخرى يدوية حتى اختبارها.",
  "Loading…": "جارٍ التحميل…",
  "Local engine": "المحرك المحلي",
  "Log tail (80 lines)": "آخر 80 سطرًا من السجل",
  "MAC address": "عنوان MAC",
  "Manual bug recap": "ملخص يدوي للمشكلة",
  "Masks": "الأقنعة",
  "Memory backup": "نسخة احتياطية للذاكرة",
  "Memory database": "قاعدة بيانات الذاكرة",
  "Metadata": "البيانات الوصفية",
  "Misparse rate": "معدل أخطاء الفهم",
  "Misparse review": "مراجعة أخطاء الفهم",
  "Model": "النموذج",
  "Model and context": "النموذج والسياق",
  "Needs a computer": "يتطلب حاسوبًا",
  "NetBuilder crash reports": "تقارير أعطال NetBuilder",
  "Network": "الشبكة",
  "Network (CIDR) or subnet mask": "الشبكة بصيغة CIDR أو قناع الشبكة الفرعية",
  "Network design": "تصميم الشبكة",
  "Network toolkit": "أدوات الشبكة",
  "New output .pkt path": "مسار ملف ‎.pkt الجديد",
  "Next": "التالي",
  "Next block": "الكتلة التالية",
  "Next step": "الخطوة التالية",
  "No": "لا",
  "No allocation": "لا يوجد تخصيص",
  "No differences found": "لم تُكتشف اختلافات",
  "No findings - nothing looks wrong": "لم تظهر مشكلات",
  "No findings in this view": "لا توجد نتائج في هذا العرض",
  "No local Ollama (:11434) or LM Studio (:1234) server responded on 127.0.0.1.":
      "لم يستجب خادم Ollama المحلي على المنفذ 11434 أو LM Studio على المنفذ 1234 في ‎127.0.0.1.",
  "No plan is open": "لا يوجد مخطط مفتوح",
  "No results yet - run a check above.": "لا توجد نتائج بعد. شغّل فحصًا أعلاه.",
  "Nodes, templates and links, ready to import.":
      "عقد وقوالب ووصلات جاهزة للاستيراد.",
  "None": "لا شيء",
  "Not a valid IPv4 network": "شبكة IPv4 غير صالحة",
  "Not a valid IPv6 address": "عنوان IPv6 غير صالح",
  "Not running": "متوقف",
  "Not valid": "غير صالح",
  "Note": "ملاحظة",
  "OCR and permissions": "التعرّف البصري والأذونات",
  "OK": "موافق",
  "OSPF networks": "شبكات OSPF",
  "Off by default. When on, a redacted copy of each crash is kept on this device so you can share it yourself. Nothing is sent automatically - NetBuilder has no server to send to, and the always-local app log is unchanged either way.":
      "معطلة افتراضيًا. عند تفعيلها تُحفظ نسخة منقحة من كل عطل على الجهاز لتشاركها بنفسك. لا تُرسل تلقائيًا ولا يتغير سجل التطبيق المحلي.",
  "Offline (No Packet Tracer Needed)": "محلي دون الحاجة إلى Packet Tracer",
  "Offline mode: findings are advice only - nothing can be applied from here. Run a live audit (Audit Network) to fix the real devices.":
      "في الوضع المحلي تقتصر النتائج على التوصيات ولا يمكن تطبيقها هنا. شغّل تدقيق الشبكة المباشر لإصلاح الأجهزة الفعلية.",
  "On a rejected command the engine asks your selected model for a replacement, tries it, and remembers it only if the terminal proves it worked. Off in Private Mode.":
      "عند رفض أمر يطلب المحرك بديلًا من النموذج ويجرّبه ولا يحفظه إلا إذا أثبتت الطرفية نجاحه. معطّل في الوضع الخاص.",
  "One printable file: topology, inventory, IPAM and cabling tables. Opens in any browser, works offline.":
      "ملف واحد قابل للطباعة يشمل رسم الشبكة وجداول الجرد والعناوين والكابلات. يفتح في أي متصفح دون اتصال.",
  "One row per site or department.": "صف لكل موقع أو قسم.",
  "Online model key": "مفتاح النموذج السحابي",
  "Open": "فتح",
  "Open & inspect .pkt": "فتح ملف ‎.pkt وفحصه",
  "Open questions": "أسئلة معلّقة",
  "OpenAI-compatible provider": "مزود متوافق مع OpenAI",
  "Optional. Supports hosted gateways and local runtimes such as Ollama.":
      "اختياري. يدعم البوابات المستضافة ومحركات التشغيل المحلية مثل Ollama.",
  "Output": "المخرجات",
  "PT Autopilot requirements": "متطلبات التشغيل التلقائي في Packet Tracer",
  "PT click calibration": "معايرة النقر في Packet Tracer",
  "Packet Tracer CLI": "سطر أوامر Packet Tracer",
  "Packet Tracer build engine": "محرك بناء Packet Tracer",
  "Packet Tracer compatibility": "توافق Packet Tracer",
  "Packet Tracer files": "ملفات Packet Tracer",
  "Packet Tracer lab": "مختبر Packet Tracer",
  "Parse failures": "إخفاقات التحليل",
  "Partly readable": "مقروء جزئيًا",
  "Passed": "نجح",
  "Password": "كلمة المرور",
  "Pause parks at the next safe boundary and keeps every step. Stop cancels all autopilot work immediately.":
      "يتوقف الإيقاف المؤقت عند أقرب نقطة آمنة ويحفظ الخطوات. يلغي الإيقاف كل إجراءات التشغيل التلقائي فورًا.",
  "Plan JSON": "المخطط بصيغة JSON",
  "Plan and preview": "التخطيط والمعاينة",
  "Plan under check": "المخطط قيد الفحص",
  "Port (optional)": "المنفذ (اختياري)",
  "Port budget": "سعة المنافذ",
  "Port-to-port link matrix with cable media types.":
      "مصفوفة الوصلات بين المنافذ وأنواع وسائط الكابلات.",
  "Practice with Packet Tracer labs": "تدرّب باستخدام مختبرات Packet Tracer",
  "Preferences": "التفضيلات",
  "Prefix": "البادئة",
  "Prefix (CIDR)": "البادئة بصيغة CIDR",
  "Prefix facts": "بيانات البادئة",
  "Prefixes, one per line": "كل بادئة في سطر",
  "Preview before you commit": "عاين التغييرات قبل اعتمادها",
  "Preview the drawings first. The selected device positions carry into the Windows build and Packet Tracer file.":
      "عاين الرسومات أولًا. تُستخدم مواضع الأجهزة المحددة في بناء Windows وملف Packet Tracer.",
  "Previous block": "الكتلة السابقة",
  "Project name for live analysis": "اسم المشروع للتحليل المباشر",
  "Proof": "الإثبات",
  "Proof it works": "دليل نجاح التشغيل",
  "Propose fixes after a failing run": "اقتراح إصلاحات بعد إخفاق التشغيل",
  "Proposes fixes for steps that keep failing, then judges each proposal with a second AI pass. Accepted label/skip fixes are saved as PROPOSED corrections - run Verify to prove one on screen. Point/CLI suggestions stay as advice.":
      "يقترح إصلاحات للخطوات المتعثرة ويراجعها بجولة ثانية. تُحفظ تعديلات التسميات والتخطي المقبولة كمقترحات. شغّل التحقق لتأكيدها على الشاشة. تظل اقتراحات المواضع والأوامر استشارية.",
  "Quarantined": "معزول",
  "Questions the assistant has not answered yet. The count is how often it came up - the top of this list is worth teaching first. An answer you add here works offline from then on. On this device only.":
      "الأسئلة التي لم يُجب عنها المساعد وعدد مرات تكرارها. ابدأ بالأكثر تكرارًا. تتوفر الإجابات التي تضيفها دون اتصال على هذا الجهاز فقط.",
  "Read-only tools that inspect the app, the sidecar and PT.":
      "أدوات للقراءة فقط تفحص التطبيق والخدمة المساعدة وPacket Tracer.",
  "Readiness": "الجاهزية",
  "Ready": "جاهز",
  "Ready on this phone": "جاهز على هذا الهاتف",
  "Recent build attempts": "محاولات البناء الأخيرة",
  "Recent builds": "عمليات البناء الأخيرة",
  "Recent events (newest first)": "الأحداث الأخيرة بدءًا بالأحدث",
  "Recorded for review - not applied to plans":
      "مسجل للمراجعة دون تطبيقه على المخططات",
  "Red links": "الوصلات الحمراء",
  "Redacted through the same credential filter as the app log. Review the queued count below, share the file from here, or clear it unread.":
      "تُنقّح التقارير بمرشح بيانات الاعتماد نفسه المستخدم للسجل. راجع العدد أدناه وشارك الملف هنا أو امسحه دون قراءته.",
  "Remote engine addresses are unsupported. The app will not send provider keys to another host; run the engine on this PC.":
      "عناوين المحرك البعيد غير مدعومة. لن تُرسل مفاتيح المزود إلى مضيف آخر. شغّل المحرك على هذا الحاسوب.",
  "Remove": "إزالة",
  "Remove credentials before pasting. NetBuilder reviews this text locally using the evidence you supply.":
      "أزل بيانات الاعتماد قبل اللصق. يراجع NetBuilder النص محليًا حسب الأدلة التي تقدمها.",
  "Repeat-run safety": "سلامة تكرار التشغيل",
  "Repeated fuzzy fixes in the local diagnostics log. Consistent ones (over 80%) are safe typo-table entries; mixed ones need a human look before anyone freezes a guess.":
      "تصحيحات متكررة في سجل التشخيص المحلي. يمكن اعتماد المتسقة بنسبة تتجاوز 80٪. تحتاج الحالات المتباينة إلى مراجعة بشرية.",
  "Requirements": "المتطلبات",
  "Reset": "إعادة ضبط",
  "Results": "النتائج",
  "Retry": "إعادة المحاولة",
  "Reverse DNS": "استعلام DNS عكسي",
  "Reverse zone": "منطقة البحث العكسي",
  "Review a lab, configuration or command output":
      "مراجعة مختبر أو إعدادات أو مخرجات الأوامر",
  "Review these open questions": "راجع الأسئلة المعلّقة",
  "Routing": "التوجيه",
  "Rows on disk": "الصفوف على القرص",
  "Rules change the next plan. Rate one to keep the good ones trusted - a rule with more misses is ranked lower.":
      "تؤثر القواعد في المخطط التالي. قيّمها للحفاظ على موثوقية المفيد منها. ينخفض ترتيب القواعد كثيرة الإخفاق.",
  "Run log": "سجل التشغيل",
  "Run one bounded teach pass to prove a proposed fix on the real Packet Tracer window, and promote it only if the screen agrees.":
      "تشغيل جولة تعليمية محدودة لاختبار الإصلاح في نافذة Packet Tracer الفعلية واعتماده فقط إذا أكدت الشاشة نجاحه.",
  "Run this plan": "تنفيذ المخطط",
  "Running": "قيد التشغيل",
  "Runtime context window": "حجم نافذة السياق عند التشغيل",
  "SLAAC from a MAC (EUI-64)": "تكوين SLAAC من عنوان MAC ‏(EUI-64)",
  "Save": "حفظ",
  "Save a previewed JSON summary without private logs or identifiers. Nothing is uploaded.":
      "حفظ ملخص JSON بعد معاينته دون السجلات الخاصة أو المعرّفات. لا يُرفع شيء.",
  "Saved drawing style": "نمط الرسم المحفوظ",
  "Saved trunk configuration": "إعدادات المنفذ الجذعي المحفوظة",
  "Saving files": "حفظ الملفات",
  "Saving never overwrites: the sidecar keeps the old copy.":
      "تحتفظ الخدمة المساعدة بالنسخة السابقة عند الحفظ.",
  "Scope": "النطاق",
  "Seamless networking lookup when online":
      "البحث التلقائي في الشبكات عند الاتصال",
  "Search": "بحث",
  "Search actions": "البحث عن إجراء",
  "Search for a fix": "البحث عن إصلاح",
  "Searches leave this machine only when you press the button.":
      "لا تُرسل عمليات البحث من الجهاز إلا عند ضغط الزر.",
  "Select": "اختيار",
  "Semantic search encoder (optional)": "مُرمّز البحث الدلالي الاختياري",
  "Services": "الخدمات",
  "Session": "الجلسة",
  "Settings": "الإعدادات",
  "Severity": "الخطورة",
  "Share or back up learned answers, concepts, and phrasings as a redacted, checksummed `.nbpack.json` file. Confirmed local entries are never overwritten on import.":
      "شارك الإجابات والمفاهيم والصياغات المكتسبة أو انسخها احتياطيًا في ملف ‎.nbpack.json منقّح ومزوّد بقيمة تحقق. لا يستبدل الاستيراد الإدخالات المحلية المؤكدة.",
  "Sidecar live status": "حالة الخدمة المساعدة المباشرة",
  "Sidecar offline": "الخدمة المساعدة غير متصلة",
  "Single port": "منفذ واحد",
  "Solicited-node multicast": "البث المتعدد للعقدة المطلوبة",
  "Solicited-node of the link-local": "عنوان العقدة المطلوبة للوصلة المحلية",
  "Spelling corrections mined from this device":
      "تصحيحات إملائية مستخرجة من هذا الجهاز",
  "Spreadsheet-ready device interface addressing and masks.":
      "عناوين واجهات الأجهزة وأقنعتها جاهزة لجداول البيانات.",
  "Standalone labeled vector topology diagram for reports.":
      "رسم متجهي مستقل للشبكة مع التسميات للتقارير.",
  "Standard/extended ACL entry": "قاعدة تحكم قياسية أو موسعة",
  "Starting...": "جارٍ التشغيل…",
  "Status": "الحالة",
  "Subnet mask": "قناع الشبكة الفرعية",
  "Subnets, one per line": "كل شبكة فرعية في سطر",
  "Teach a correction": "تعليم تصحيح",
  "Teaching-loop corrections": "تصحيحات جولات التعليم",
  "Tester diagnostics": "تشخيص المختبرين",
  "That split is too large": "هذا التقسيم كبير جدًا",
  "The autopilot checks each remembered canvas slot before acting. A matching device skips placement, and an exact previously verified router/switch configuration skips retyping. Recoverable placement and command errors are retried and saved to learning memory. If the screen is still uncertain, it stops that device rather than stacking another one. Use \"Cables + CLI only\" for an existing topology; the Fixes action intentionally re-applies selected commands.":
      "يفحص التشغيل التلقائي كل موضع محفوظ قبل التنفيذ. يتخطى وضع الجهاز المطابق وإعادة كتابة إعدادات الموجّه أو المبدّل التي سبق التحقق من مطابقتها. يعيد محاولة معالجة أخطاء الوضع والأوامر القابلة للإصلاح ويحفظها في ذاكرة التعلّم. عند استمرار الغموض يتوقف عن معالجة الجهاز لتجنب تكراره. استخدم «الكابلات وسطر الأوامر فقط» لمخطط قائم. يعيد خيار الإصلاحات تطبيق الأوامر المحددة.",
  "The brief, what was understood, what was assumed and what the checks say - before any device is touched.":
      "الوصف وما فُهم منه والافتراضات ونتائج الفحوص قبل تعديل أي جهاز.",
  "The engine is optional: most of the app never needs it.":
      "المحرك اختياري. تعمل معظم الميزات دونه.",
  "The everyday network tools and Packet Tracer file builder run here.":
      "تعمل أدوات الشبكة المعتادة وأداة إنشاء ملفات Packet Tracer هنا.",
  "The rule is saved to memory and reused for matching targets.":
      "تُحفظ القاعدة في الذاكرة وتُستخدم مع الأهداف المطابقة.",
  "The same plan shaped for Packet Tracer devices.":
      "المخطط نفسه مهيّأ لأجهزة Packet Tracer.",
  "The screen closed before the viewer could open.":
      "أُغلقت الشاشة قبل فتح العارض.",
  "The whole intent, for a ticket, an archive or a diff.":
      "المخطط الكامل للتذاكر أو الأرشفة أو المقارنة.",
  "The workspace and Packet Tracer builder use this drawing.":
      "تستخدم مساحة العمل وأداة بناء Packet Tracer هذا الرسم.",
  "Thinking": "جارٍ التفكير",
  "This device builds .pkt files on-device with its bundled templates. Live Packet Tracer control needs the desktop app; a phone cannot connect to a PC engine.":
      "ينشئ الجهاز ملفات ‎.pkt باستخدام القوالب المدمجة. يتطلب التحكم المباشر في Packet Tracer تطبيق الحاسوب، ولا يتصل الهاتف بمحرك الحاسوب.",
  "This phone builds .pkt files on-device with its bundled templates. Live Packet Tracer control needs the desktop app. Connecting to a PC engine is not supported.":
      "ينشئ الهاتف ملفات ‎.pkt بالقوالب المدمجة. يتطلب التحكم المباشر تطبيق الحاسوب. لا يدعم الهاتف الاتصال بمحرك حاسوب.",
  "This report is read-only. Suggested fixes still require approval in Analyze.":
      "هذا التقرير للقراءة فقط. تتطلب الإصلاحات المقترحة الموافقة في شاشة التحليل.",
  "This step saves your design choice. It does not start Packet Tracer or run the lab.":
      "تحفظ هذه الخطوة التصميم دون تشغيل Packet Tracer أو المختبر.",
  "Topology": "مخطط الشبكة",
  "Topology analysis": "تحليل مخطط الشبكة",
  "Topology diagram (SVG)": "رسم الشبكة بصيغة SVG",
  "Total addresses": "إجمالي العناوين",
  "Trusted": "موثوق",
  "Type": "النوع",
  "Typing into a Packet Tracer window, reading its CLI, and controlling a live run require the desktop app. This phone does not connect to a PC engine.":
      "يتطلب إدخال الأوامر في Packet Tracer وقراءة طرفيته والتحكم المباشر تطبيق الحاسوب. لا يتصل الهاتف بمحرك حاسوب.",
  "Unknown": "غير معروف",
  "Unsaved provider changes — press Save + test provider to store them.":
      "توجد تغييرات غير محفوظة للمزود. اضغط «حفظ واختبار المزود» لتخزينها.",
  "Use local network tools": "استخدام أدوات الشبكة المحلية",
  "User": "المستخدم",
  "VLANs": "شبكات VLAN",
  "Validator": "مدقق المخطط",
  "Verification": "التحقق",
  "Verified artifact": "ملف تم التحقق منه",
  "Verified live": "تم التحقق مباشرة",
  "Verify fixes on screen automatically":
      "التحقق تلقائيًا من الإصلاحات على الشاشة",
  "Voice": "الصوت",
  "Web address": "عنوان الويب",
  "What I understood": "ما فهمته",
  "What a host self-assigns: the MAC spliced with ff:fe and the universal bit flipped.":
      "العنوان الذي يخصصه المضيف لنفسه بإدراج ‎ff:fe في عنوان MAC وعكس بت النطاق العام.",
  "What each run actually did, including the failures.":
      "الإجراءات الفعلية في كل جولة بما فيها الإخفاقات.",
  "What needs what": "متطلبات كل ميزة",
  "What the app learned, organized by topic: a differently-worded question reaches the same knowledge offline. Tap a row to correct it; the source and verification status are shown on every entry. On this device only.":
      "ما تعلّمه التطبيق حسب الموضوع، لتصل إلى المعرفة نفسها بصياغات مختلفة محليًا. اضغط على صف لتصحيحه. يظهر المصدر وحالة التحقق لكل إدخال على هذا الجهاز فقط.",
  "What the app understood, what you meant, and how many times it took you to fix it. Teach replays your fix on the next parse; dismiss keeps it out of the parser for good.":
      "ما فهمه التطبيق وما قصدته وعدد مرات التصحيح. يطبق التعليم تصحيحك في التحليل التالي ويستبعد التجاهل التصحيح من المحلل نهائيًا.",
  "What the last request carried": "محتوى الطلب الأخير",
  "What you may want to fix": "مقترحات الإصلاح",
  "When a run ends with recurring failures, ask the model for a hypothesis without waiting for you to press Suggest.":
      "عند انتهاء التشغيل بإخفاقات متكررة يطلب التطبيق تفسيرًا من النموذج دون انتظار الضغط على «اقتراح».",
  "When a vague request got clarified, the pair \"your words -> the resolved brief\" is remembered. Next time you say it, the parser replays the plan instead of guessing. On this device only.":
      "عند توضيح طلب غامض يحفظ التطبيق صياغتك والوصف النهائي محليًا ليعيد استخدام المخطط عند تكرار الطلب.",
  "Where this app looks for the engine.":
      "العنوان الذي يبحث فيه التطبيق عن المحرك.",
  "Where your data lives": "مكان حفظ بياناتك",
  "Why this plan looks like this": "أسباب اختيار هذا المخطط",
  "Wildcard (ACL)": "قناع البدل لقائمة التحكم",
  "With no engine at all": "دون محرك",
  "With the engine (no Packet Tracer needed)":
      "مع المحرك دون الحاجة إلى Packet Tracer",
  "With the engine and Packet Tracer open": "مع المحرك وPacket Tracer مفتوحًا",
  "Xenova/multilingual-e5-small INT8 ONNX (~118 MB one-time download). Improves Arabic & English paraphrase matching completely offline and auto-unloads after 3 minutes idle.":
      "يتطلب Xenova/multilingual-e5-small INT8 ONNX تنزيل نحو 118 ميغابايت مرة واحدة. يحسّن مطابقة الصياغات بالعربية والإنجليزية دون اتصال ويُفرغ من الذاكرة بعد 3 دقائق من الخمول.",
  "Yes": "نعم",
  "You asked": "طلبك",
  "after repeated failure": "بعد تكرار الإخفاق",
  "checkpoint": "نقطة استعادة",
  "corrected": "تم التصحيح",
  "failed": "أخفق",
  "failed candidates": "مقترحات أخفقت",
  "failure journal": "سجل الإخفاقات",
  "planned": "مخطط",
  "up": "متصل",
  "verified": "تم التحقق",
  "Subnet calculator": "حاسبة الشبكات الفرعية",
  "IPv6 inspector": "فاحص IPv6",
  "VLSM and splitting": "الأقنعة متغيرة الطول وتقسيم الشبكات",
  "Summarization and ranges": "تلخيص المسارات ونطاقات العناوين",
  "Address plan checks": "فحص خطة العنونة",
  "ACL and masks": "قوائم التحكم والأقنعة",
  "Live diagnostics": "التشخيص المباشر",
  "This machine": "هذا الجهاز",
  "Config auditor": "تدقيق الإعدادات",
  "Config and IaC exports": "تصدير الإعدادات والبنية التحتية كرمز",
  "Network, mask, wildcard, host range, scope and the binary view.":
      "الشبكة والقناع والقناع العكسي ونطاق الأجهزة ومجال العنوان والعرض الثنائي.",
  "Canonical form, address type, EUI-64 from a MAC, solicited-node multicast and prefix sizes.":
      "الصيغة القياسية ونوع العنوان واشتقاق EUI-64 من عنوان MAC ومجموعة البث المتعدد للعقدة المطلوبة وأحجام البادئات.",
  "Allocate a block by host counts, or carve it into equal subnets.":
      "وزّع كتلة عناوين حسب عدد الأجهزة أو قسّمها إلى شبكات فرعية متساوية.",
  "Aggregate prefixes into summary routes, or turn an address range into CIDRs.":
      "اجمع البادئات في مسارات ملخّصة أو حوّل نطاق عناوين إلى كتل CIDR.",
  "Duplicate addresses, overlapping subnets and reserved-address misuse.":
      "كشف العناوين المكررة وتداخل الشبكات الفرعية وسوء استخدام العناوين المحجوزة.",
  "Inverse masks, mask-to-prefix, reverse DNS and ready ACL lines.":
      "الأقنعة العكسية وتحويل القناع إلى بادئة واستعلام DNS العكسي وقواعد ACL جاهزة.",
  "DNS, TCP ports, HTTP and ICMP - run from this machine to your target.":
      "تشغيل فحوص DNS ومنافذ TCP وHTTP وICMP من هذا الجهاز إلى الوجهة.",
  "Interfaces, ARP table, route table and open connections.":
      "الواجهات وجدول ARP وجدول التوجيه والاتصالات المفتوحة.",
  "Audit Cisco IOS, MikroTik, FortiGate and Junos configs for security and cross-device issues.":
      "تدقيق إعدادات Cisco IOS وMikroTik وFortiGate وJunos للكشف عن المشكلات الأمنية والتعارضات بين الأجهزة.",
  "Cisco IOS, Packet Tracer CLI, GNS3 project and Terraform from the current plan.":
      "إنشاء إعدادات Cisco IOS وأوامر Packet Tracer ومشروع GNS3 وملفات Terraform من الخطة الحالية.",
  "An address in the block is fine - the network is derived.":
      "أدخل أي عنوان داخل الكتلة لحساب عنوان الشبكة تلقائيًا.",
  "Compressed, full, embedded IPv4 and zone forms all read.":
      "يدعم الصيغة المختصرة والكاملة وعناوين IPv4 المضمّنة ومعرّفات النطاق.",
  "Size, first address and the first /64 children.":
      "الحجم وأول عنوان وأول الشبكات الفرعية ذات البادئة ‎/64.",
  "Shows the link-local, the solicited-node group and the address inside your prefix when it is a /64.":
      "يعرض العنوان المحلي للوصلة ومجموعة العقدة المطلوبة والعنوان ضمن بادئتك إذا كان طولها ‎/64.",
  "Adjacent blocks merge into the shortest covering list.":
      "تُدمج الكتل المتجاورة في أقصر قائمة تغطيها.",
  "Finishes with the pairs that share addresses.":
      "يعرض في النهاية الأزواج التي تشترك في عناوين.",
  "A wildcard mask is derived either way.": "يُحسب القناع العكسي في الحالتين.",
  "Used by DNS, ports, ICMP and the route path.":
      "يُستخدم لفحوص DNS والمنافذ وICMP وتتبع المسار.",
};
