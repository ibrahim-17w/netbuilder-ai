import 'network_study_entry.dart';

/// Physical-layer planning and interpretation of offline or authorized evidence.
const List<NetworkStudyEntry> networkStudyPhysical = [
  NetworkStudyEntry(
    id: "phy-permanent-channel",
    title: "Can a passing channel certify the permanent link?",
    titleAr: "هل نجاح اختبار القناة يعتمد الوصلة الدائمة؟",
    aliases: [
      "Can a passing channel certify the permanent link",
      "هل نجاح اختبار القناة يعتمد الوصلة الدائمة",
    ],
    english:
        "No. The channel includes its patch cords and uses different limits. The permanent-link report must test the fixed segment with the correct adapters and profile.",
    arabic:
        "لا. تشمل القناة كابلات التوصيل ولها حدود مختلفة. يجب اختبار الجزء الثابت بالملحقات وملف الحدود المناسبين لإصدار تقرير الوصلة الدائمة.",
    sourceLabel:
        "Fluke Networks DSX CableAnalyzer Series specifications and copper test guidance",
  ),
  NetworkStudyEntry(
    id: "phy-mptl",
    title:
        "What test applies to a cable terminated directly at an access point?",
    titleAr: "ما اختبار الكابل المنتهي مباشرة عند نقطة الوصول؟",
    aliases: [
      "What test applies to a cable terminated directly at an access point",
      "ما اختبار الكابل المنتهي مباشرة عند نقطة الوصول",
    ],
    english:
        "For a modular plug terminated link, the plug end needs the specified patch-cord adapter and the fixed jack end a permanent-link adapter. A generic channel pass does not prove MPTL compliance.",
    arabic:
        "في الوصلة المنتهية بقابس معياري، يحتاج طرف القابس إلى ملحق كابل التوصيل المحدد وطرف المقبس الثابت إلى ملحق الوصلة الدائمة. نجاح اختبار قناة عادية لا يثبت مطابقة الوصلة.",
    sourceLabel:
        "Fluke Networks DSX CableAnalyzer Series specifications and copper test guidance",
  ),
  NetworkStudyEntry(
    id: "phy-qualify-certify",
    title: "Does a speed qualification equal cabling certification?",
    titleAr: "هل تأهيل سرعة الاتصال يعادل اعتماد الكابل؟",
    aliases: [
      "Does a speed qualification equal cabling certification",
      "هل تأهيل سرعة الاتصال يعادل اعتماد الكابل",
    ],
    english:
        "No. Qualification checks a supported application; certification measures prescribed parameters against a named cabling standard and profile. Save that profile with the acceptance evidence.",
    arabic:
        "لا. يتحقق التأهيل من دعم تطبيق معين، بينما يقيس الاعتماد معاملات محددة وفق معيار وملف حدود مسمّيين. احفظ ملف الحدود مع دليل الاستلام.",
    sourceLabel:
        "Fluke Networks DSX CableAnalyzer Series specifications and copper test guidance",
  ),
  NetworkStudyEntry(
    id: "phy-wiremap-split",
    title: "Why can pin continuity pass on a split pair?",
    titleAr: "لماذا قد تنجح استمرارية السنون مع زوج منقسم؟",
    aliases: [
      "Why can pin continuity pass on a split pair",
      "لماذا قد تنجح استمرارية السنون مع زوج منقسم",
    ],
    english:
        "Pin numbers can match even when the two conductors assigned to a pair belong to different physical twists. A split-pair-capable wire-map test detects what continuity alone misses.",
    arabic:
        "قد تتطابق أرقام السنون رغم أن موصلي الزوج مأخوذان من لفتين مختلفتين. يكشف اختبار التوصيلات الداعم للأزواج المنقسمة ما يفوته فحص الاستمرارية وحده.",
    sourceLabel:
        "Fluke Networks DSX CableAnalyzer Series specifications and copper test guidance",
  ),
  NetworkStudyEntry(
    id: "phy-wiremap-open-short",
    title:
        "What is the difference between an open and a short in wire-map evidence?",
    titleAr: "ما الفرق بين الانقطاع والقصر في تقرير خريطة التوصيل؟",
    aliases: [
      "What is the difference between an open and a short in wire-map evidence",
      "ما الفرق بين الانقطاع والقصر في تقرير خريطة التوصيل",
    ],
    english:
        "An open lacks the expected continuity; a short is unintended connection between conductors. The distance estimate narrows the location but is not a rack label or exact tape measurement.",
    arabic:
        "الانقطاع يعني غياب الاستمرارية المتوقعة، والقصر اتصال غير مقصود بين موصلين. تقدير المسافة يضيّق نطاق البحث لكنه ليس اسم نقطة في الحامل ولا قياساً شريطياً دقيقاً.",
    sourceLabel:
        "Fluke Networks DSX CableAnalyzer Series specifications and copper test guidance",
  ),
  NetworkStudyEntry(
    id: "phy-wiremap-reversal",
    title: "What distinguishes reversed conductors from crossed pairs?",
    titleAr: "ما الفرق بين عكس موصلي زوج وتبادل الأزواج؟",
    aliases: [
      "What distinguishes reversed conductors from crossed pairs",
      "ما الفرق بين عكس موصلي زوج وتبادل الأزواج",
    ],
    english:
        "A reversal swaps the two conductors within one pair. Crossed pairs exchange their pair positions. Compare the exact pin mapping with the intended termination, not just a broad wire-map failure label.",
    arabic:
        "يعكس الخطأ الأول موصلي زوج واحد، بينما يبدّل الثاني مواقع أزواج كاملة. قارن خريطة السنون الفعلية بطريقة الإنهاء المقصودة، لا عنوان الفشل العام وحده.",
    sourceLabel:
        "Fluke Networks DSX CableAnalyzer Series specifications and copper test guidance",
  ),
  NetworkStudyEntry(
    id: "phy-nvp-distance",
    title: "Why is the reported copper length different from the route record?",
    titleAr: "لماذا يختلف طول النحاس في التقرير عن سجل المسار؟",
    aliases: [
      "Why is the reported copper length different from the route record",
      "لماذا يختلف طول النحاس في التقرير عن سجل المسار",
    ],
    english:
        "The tester estimates length from propagation time and its configured nominal velocity. Verify the cable NVP setting and remember the routed path includes slack and vertical sections.",
    arabic:
        "يقدّر الجهاز الطول من زمن الانتشار وقيمة سرعة الانتشار الاسمية المضبوطة. تحقق من قيمة الكابل وتذكر أن مساره يشمل الارتخاء والمقاطع الرأسية.",
    sourceLabel:
        "Fluke Networks DSX CableAnalyzer Series specifications and copper test guidance",
  ),
  NetworkStudyEntry(
    id: "phy-delay-skew",
    title:
        "A four-pair link has acceptable length but fails delay skew. What failed?",
    titleAr:
        "وصلة بأربعة أزواج طولها مقبول لكنها تفشل في تفاوت التأخير. ماذا يعني؟",
    aliases: [
      "A four-pair link has acceptable length but fails delay skew. What failed",
      "وصلة بأربعة أزواج طولها مقبول لكنها تفشل في تفاوت التأخير. ماذا يعني",
    ],
    english:
        "The fastest and slowest pairs differ too much in arrival time for the selected profile. Compare per-pair delay values rather than reducing the result to average delay or link length.",
    arabic:
        "الفرق بين زمن وصول أسرع زوج وأبطئه أكبر من حد الملف المختار. قارن تأخير كل زوج ولا تختزل النتيجة في متوسط التأخير أو طول الوصلة.",
    sourceLabel:
        "Fluke Networks DSX CableAnalyzer Series specifications and copper test guidance",
  ),
  NetworkStudyEntry(
    id: "phy-insertion-loss-heat",
    title: "Why can copper insertion-loss margin shrink in a warm pathway?",
    titleAr: "لماذا قد يتناقص هامش فقد الإدخال للنحاس في مسار حار؟",
    aliases: [
      "Why can copper insertion-loss margin shrink in a warm pathway",
      "لماذا قد يتناقص هامش فقد الإدخال للنحاس في مسار حار",
    ],
    english:
        "Warmer copper cabling can attenuate more; long or tightly bundled runs may have less margin. Compare tests under documented conditions and use the cable system temperature guidance.",
    arabic:
        "قد يزداد توهين كابلات النحاس مع الحرارة، فيقل الهامش في المسارات الطويلة أو الحزم الكثيفة. قارن الاختبارات في ظروف موثقة وارجع لإرشادات الحرارة الخاصة بالنظام.",
    sourceLabel:
        "Fluke Networks DSX CableAnalyzer Series specifications and copper test guidance",
  ),
  NetworkStudyEntry(
    id: "phy-return-loss",
    title: "Why does a copper report fail return loss but pass insertion loss?",
    titleAr: "لماذا يفشل فقد الرجوع للنحاس مع نجاح فقد الإدخال؟",
    aliases: [
      "Why does a copper report fail return loss but pass insertion loss",
      "لماذا يفشل فقد الرجوع للنحاس مع نجاح فقد الإدخال",
    ],
    english:
        "Return loss measures energy reflected by impedance changes, not simply signal lost end to end. A connector transition, damaged cable, or inappropriate component can leave attenuation acceptable yet cause reflection.",
    arabic:
        "يقيس فقد الرجوع الطاقة المنعكسة بسبب تغير المعاوقة، لا مجرد توهين الإشارة من طرف لآخر. قد يظل التوهين مقبولاً رغم انعكاس سببه موصل أو تلف أو مكوّن غير مناسب.",
    sourceLabel:
        "Fluke Networks DSX CableAnalyzer Series specifications and copper test guidance",
  ),
  NetworkStudyEntry(
    id: "phy-next-end-margin",
    title: "Why record the tested end of a NEXT failure?",
    titleAr: "لماذا ندوّن جهة الاختبار عند فشل التداخل قرب الطرف؟",
    aliases: [
      "Why record the tested end of a NEXT failure",
      "لماذا ندوّن جهة الاختبار عند فشل التداخل قرب الطرف",
    ],
    english:
        "NEXT is measured at the transmitting end; results can differ between ends. Record the end, pair combination, and frequency before comparing another result.",
    arabic:
        "يقاس التداخل القريب عند جهة الإرسال وقد تختلف النتيجة بين الطرفين. سجّل الجهة وتركيبة الأزواج والتردد قبل مقارنة نتيجة أخرى.",
    sourceLabel: "Fluke Networks DSX Near-End Crosstalk Troubleshooting",
  ),
  NetworkStudyEntry(
    id: "phy-power-sum-next",
    title: "How can pair-to-pair NEXT pass but PSNEXT fail?",
    titleAr: "كيف ينجح قياس التداخل بين زوجين بينما يفشل مجموع التداخل؟",
    aliases: [
      "How can pair-to-pair NEXT pass but PSNEXT fail",
      "كيف ينجح قياس التداخل بين زوجين بينما يفشل مجموع التداخل",
    ],
    english:
        "PSNEXT evaluates the combined coupling from multiple disturbing pairs into a victim pair. Each individual result passing does not guarantee the aggregate is below its limit.",
    arabic:
        "يقيس مجموع التداخل القريب الأثر المشترك لعدة أزواج مؤثرة على زوج واحد. نجاح كل نتيجة منفردة لا يضمن بقاء المحصلة ضمن الحد.",
    sourceLabel:
        "Fluke Networks DSX CableAnalyzer Series specifications and copper test guidance",
  ),
  NetworkStudyEntry(
    id: "phy-acr-near",
    title: "What does a small positive ACR-N margin mean?",
    titleAr: "ماذا يعني هامش موجب صغير في نسبة التوهين إلى التداخل القريب؟",
    aliases: [
      "What does a small positive ACR-N margin mean",
      "ماذا يعني هامش موجب صغير في نسبة التوهين إلى التداخل القريب",
    ],
    english:
        "ACR-N compares NEXT loss with insertion loss at the same frequency. A small positive margin relative to the specified limit passes, but offers little measured headroom; it is not a spare bandwidth figure.",
    arabic:
        "يقارن هذا المعامل فقد التداخل القريب بفقد الإدخال عند التردد نفسه. الهامش الموجب الصغير فوق الحد ينجح لكنه يوفر احتياطاً محدوداً، وليس قياساً لعرض نطاق إضافي.",
    sourceLabel:
        "Fluke Networks DSX CableAnalyzer Series specifications and copper test guidance",
  ),
  NetworkStudyEntry(
    id: "phy-acr-far",
    title:
        "Why is ACR-F more useful than raw FEXT for comparing cable results?",
    titleAr:
        "لماذا تكون نسبة التوهين إلى التداخل البعيد أنفع من التداخل الخام عند المقارنة؟",
    aliases: [
      "Why is ACR-F more useful than raw FEXT for comparing cable results",
      "لماذا تكون نسبة التوهين إلى التداخل البعيد أنفع من التداخل الخام عند المقارنة",
    ],
    english:
        "ACR-F accounts for attenuation so far-end coupling is evaluated relative to the weakened useful signal. Compare against the profile limit, not raw FEXT on a differently sized link.",
    arabic:
        "تأخذ النسبة التوهين بالحسبان لتقييم التداخل البعيد بالنسبة للإشارة النافعة الضعيفة. قارنها بحد الملف بدلاً من قيمة التداخل الخام لوصلة مختلفة الطول.",
    sourceLabel:
        "Fluke Networks DSX CableAnalyzer Series specifications and copper test guidance",
  ),
  NetworkStudyEntry(
    id: "phy-alien-victim",
    title:
        "Why does one cable pass alone but have alien-crosstalk risk in a bundle?",
    titleAr: "لماذا ينجح كابل منفرداً مع احتمال التداخل الخارجي داخل الحزمة؟",
    aliases: [
      "Why does one cable pass alone but have alien-crosstalk risk in a bundle",
      "لماذا ينجح كابل منفرداً مع احتمال التداخل الخارجي داخل الحزمة",
    ],
    english:
        "Alien crosstalk couples between separate cable links. An internal pair test does not measure it. Read any required bundle assessment with the identified victim and disturbing links recorded.",
    arabic:
        "يحدث التداخل الخارجي بين وصلات كابلات مختلفة ولا يقيسه اختبار الأزواج داخل الكابل. اقرأ تقييم الحزمة المطلوب مع توثيق الوصلة المتأثرة والوصلات المؤثرة.",
    sourceLabel: "Fluke Networks All About Alien Crosstalk Measurement",
  ),
  NetworkStudyEntry(
    id: "phy-dc-loop-vs-unbalance",
    title: "Can low DC loop resistance hide a PoE cabling fault?",
    titleAr:
        "هل يمكن لانخفاض مقاومة الحلقة إخفاء مشكلة كابل في التغذية عبر الشبكة؟",
    aliases: [
      "Can low DC loop resistance hide a PoE cabling fault",
      "هل يمكن لانخفاض مقاومة الحلقة إخفاء مشكلة كابل في التغذية عبر الشبكة",
    ],
    english:
        "Yes. A good total loop value does not guarantee balanced resistance across conductors or pairs. Use the relevant unbalance results separately when reviewing a powered design.",
    arabic:
        "نعم. مجموع مقاومة الحلقة المقبول لا يثبت توازن المقاومة بين الموصلات أو الأزواج. راجع نتائج عدم التوازن المناسبة بصورة مستقلة عند تقييم التصميم المغذّى.",
    sourceLabel:
        "Fluke Networks DSX CableAnalyzer Series specifications and copper test guidance",
  ),
  NetworkStudyEntry(
    id: "phy-shield-continuity",
    title: "Does shield continuity prove the full bonding design?",
    titleAr: "هل تثبت استمرارية الدرع سلامة تصميم الربط الأرضي بالكامل؟",
    aliases: [
      "Does shield continuity prove the full bonding design",
      "هل تثبت استمرارية الدرع سلامة تصميم الربط الأرضي بالكامل",
    ],
    english:
        "No. It can confirm an indicated continuity path under the tester's method, but it does not certify the building bonding arrangement or replace an installation review.",
    arabic:
        "لا. تثبت وجود مسار استمرارية بحسب طريقة الجهاز، لكنها لا تعتمد نظام الربط الأرضي في المبنى ولا تغني عن مراجعة التركيب.",
    sourceLabel:
        "Fluke Networks DSX CableAnalyzer Series specifications and copper test guidance",
  ),
  NetworkStudyEntry(
    id: "phy-tcl-conversion",
    title: "What does a TCL failure flag on balanced copper?",
    titleAr: "إلى ماذا يشير فشل فقد التحويل العرضي في النحاس المتوازن؟",
    aliases: [
      "What does a TCL failure flag on balanced copper",
      "إلى ماذا يشير فشل فقد التحويل العرضي في النحاس المتوازن",
    ],
    english:
        "It indicates insufficient balance against conversion between differential and common-mode signals under the test profile. It is not necessarily a broken pin or an insertion-loss failure.",
    arabic:
        "يشير إلى عدم كفاية التوازن أمام التحويل بين الإشارة التفاضلية والمشتركة حسب ملف الاختبار. ولا يعني بالضرورة انقطاع سن أو فشل فقد الإدخال.",
    sourceLabel:
        "Fluke Networks DSX CableAnalyzer Series specifications and copper test guidance",
  ),
  NetworkStudyEntry(
    id: "phy-plot-vs-worst",
    title: "What evidence should accompany a copper cable failure screenshot?",
    titleAr: "ما الدليل الذي ينبغي إرفاقه بصورة فشل كابل نحاسي؟",
    aliases: [
      "What evidence should accompany a copper cable failure screenshot",
      "ما الدليل الذي ينبغي إرفاقه بصورة فشل كابل نحاسي",
    ],
    english:
        "Save link identifier, standard and test boundary, worst margin, end, pair and frequency, plus plots if available. A red result without its profile does not identify the failed criteria.",
    arabic:
        "احفظ معرّف الوصلة والمعيار وحدود الجزء المختبر وأسوأ هامش والطرف والزوج والتردد، مع المخططات إن توفرت. النتيجة الحمراء وحدها لا تحدد معيار الفشل.",
    sourceLabel:
        "Fluke Networks DSX CableAnalyzer Series specifications and copper test guidance",
  ),
  NetworkStudyEntry(
    id: "phy-single-ended-claims",
    title:
        "Can one-ended copper measurements close a formal certification report?",
    titleAr: "هل تكفي قياسات النحاس من طرف واحد لإنهاء تقرير الاعتماد؟",
    aliases: [
      "Can one-ended copper measurements close a formal certification report",
      "هل تكفي قياسات النحاس من طرف واحد لإنهاء تقرير الاعتماد",
    ],
    english:
        "No. Some single-end checks are useful clues, but the formal profile requires measurements such as end-to-end insertion loss. Label the limited evidence instead of recording a pass.",
    arabic:
        "لا. تفيد بعض قياسات الطرف الواحد كمؤشرات، لكن الملف الرسمي يتطلب قياسات مثل فقد الإدخال من طرف لآخر. وثّق حدود الدليل ولا تسجّل نجاحاً.",
    sourceLabel:
        "Fluke Networks DSX CableAnalyzer Series specifications and copper test guidance",
  ),
  NetworkStudyEntry(
    id: "phy-star-marginal",
    title: "How should a copper tester asterisk near the limit be interpreted?",
    titleAr: "كيف نفسر النجمة قرب حد اختبار النحاس؟",
    aliases: [
      "How should a copper tester asterisk near the limit be interpreted",
      "كيف نفسر النجمة قرب حد اختبار النحاس",
    ],
    english:
        "On supported testers it flags a result near the limit within measurement uncertainty. Retain the exact indication and follow the project acceptance rules instead of normalizing it to a plain pass.",
    arabic:
        "في الأجهزة الداعمة تشير إلى نتيجة قريبة من الحد ضمن عدم يقين القياس. احتفظ بالإشارة كما هي واتبع ضوابط الاستلام بدلاً من تحويلها إلى نجاح عادي.",
    sourceLabel:
        "Fluke Networks DSX CableAnalyzer Series specifications and copper test guidance",
  ),
  NetworkStudyEntry(
    id: "phy-olts-otdr",
    title: "Why are OLTS and OTDR results not interchangeable?",
    titleAr:
        "لماذا لا يمكن استبدال نتائج قياس الفقد الضوئي بنتائج الانعكاس الزمني؟",
    aliases: [
      "Why are OLTS and OTDR results not interchangeable",
      "لماذا لا يمكن استبدال نتائج قياس الفقد الضوئي بنتائج الانعكاس الزمني",
    ],
    english:
        "OLTS directly measures end-to-end insertion loss. OTDR estimates loss via backscatter and locates individual events. Use the required acceptance test for the total and use the trace to explain where loss occurs.",
    arabic:
        "يقيس جهاز الفقد الضوئي التوهين الكلي مباشرة. يقدّره جهاز الانعكاس الزمني من التشتت المرتد ويحدد مواضع الأحداث. استخدم الاختبار المطلوب لاعتماد الإجمالي والأثر لتفسير موضع الفقد.",
    sourceLabel: "Fluke Networks OLTS & OTDR: A Complete Testing Strategy",
  ),
  NetworkStudyEntry(
    id: "phy-reference-method",
    title:
        "Can reports with different OLTS reference methods be compared directly?",
    titleAr:
        "هل تقارن مباشرة تقارير فقد الألياف التي استعملت طرق إسناد مختلفة؟",
    aliases: [
      "Can reports with different OLTS reference methods be compared directly",
      "هل تقارن مباشرة تقارير فقد الألياف التي استعملت طرق إسناد مختلفة",
    ],
    english:
        "Not without checking what each reference includes. Different methods can place different end connections inside the measurement boundary; use the prescribed method and record it explicitly.",
    arabic:
        "لا قبل تحديد ما تدخله كل طريقة ضمن المرجع. قد تشمل بعض الطرق وصلات طرفية تختلف عن غيرها؛ استخدم الطريقة المعتمدة وسجّلها صراحة.",
    sourceLabel: "Fluke Networks OLTS & OTDR: A Complete Testing Strategy",
  ),
  NetworkStudyEntry(
    id: "phy-negative-olts",
    title:
        "Does negative measured insertion loss mean the fiber amplified light?",
    titleAr: "هل يعني فقد الإدخال السالب أن الليف ضخّم الضوء؟",
    aliases: [
      "Does negative measured insertion loss mean the fiber amplified light",
      "هل يعني فقد الإدخال السالب أن الليف ضخّم الضوء",
    ],
    english:
        "Not for a passive link. A bad reference or changed test cords can produce an apparent gain. Mark the result invalid until the measurement setup is verified.",
    arabic:
        "ليس في وصلة سلبية. قد يُظهر مرجع غير صحيح أو تبدّل أسلاك الاختبار كسباً ظاهرياً. اعتبر النتيجة غير صالحة حتى يتحقق المختص من إعداد القياس.",
    sourceLabel: "Fluke Networks OLTS & OTDR: A Complete Testing Strategy",
  ),
  NetworkStudyEntry(
    id: "phy-ef-mmf",
    title: "Why is encircled flux specified for multimode loss tests?",
    titleAr:
        "لماذا تُحدد طريقة التدفق المحاط في اختبار فقد الألياف متعددة الأنماط؟",
    aliases: [
      "Why is encircled flux specified for multimode loss tests",
      "لماذا تُحدد طريقة التدفق المحاط في اختبار فقد الألياف متعددة الأنماط",
    ],
    english:
        "It controls the distribution of launched light across modes. An overfilled or underfilled launch can bias measured loss even if the installed link did not change.",
    arabic:
        "تضبط توزيع الضوء المحقون على الأنماط. قد يؤدي ملء الأنماط أكثر أو أقل من المطلوب إلى تحيّز قياس الفقد مع بقاء الوصلة نفسها دون تغيير.",
    sourceLabel: "Fluke Networks OLTS & OTDR: A Complete Testing Strategy",
  ),
  NetworkStudyEntry(
    id: "phy-launch-receive",
    title: "What is unmeasured without OTDR launch and receive fibers?",
    titleAr:
        "ما الذي لا يُقاس بلا ألياف إطلاق واستقبال في جهاز الانعكاس الزمني؟",
    aliases: [
      "What is unmeasured without OTDR launch and receive fibers",
      "ما الذي لا يُقاس بلا ألياف إطلاق واستقبال في جهاز الانعكاس الزمني",
    ],
    english:
        "The near and far end connections can fall outside the measurable event span. Launch and receive cords give backscatter on both sides of those connections and allow their loss assessment.",
    arabic:
        "قد تقع وصلتا البداية والنهاية خارج مجال قياس الأحداث. تعطي ألياف الإطلاق والاستقبال تشتتاً مرتداً قبل الوصلتين وبعدهما لتقييم فقدهما.",
    sourceLabel: "Fluke Networks OTDR Guide and Troubleshooting Fiber",
  ),
  NetworkStudyEntry(
    id: "phy-event-vs-attenuation",
    title: "Are the OTDR event and attenuation dead zones the same?",
    titleAr: "هل منطقة عمى الحدث هي نفسها منطقة عمى قياس التوهين؟",
    aliases: [
      "Are the OTDR event and attenuation dead zones the same",
      "هل منطقة عمى الحدث هي نفسها منطقة عمى قياس التوهين",
    ],
    english:
        "No. An event dead zone concerns distinguishing nearby events; attenuation dead zone concerns having recovered enough to measure loss accurately. Two visible events can still be too close for individual loss estimates.",
    arabic:
        "لا. تتعلق الأولى بتمييز حدثين متقاربين، بينما تتعلق الثانية باستعادة دقة قياس الفقد. قد يظهر حدثان دون إمكان تقدير فقد كل منهما.",
    sourceLabel:
        "Fluke Networks OptiFiber Pro Attenuation and Event Dead Zones",
  ),
  NetworkStudyEntry(
    id: "phy-pulse-width-tradeoff",
    title: "Why did the same OTDR trace show fewer events with a wider pulse?",
    titleAr: "لماذا أظهر أثر الانعكاس الزمني أحداثاً أقل عند توسيع النبضة؟",
    aliases: [
      "Why did the same OTDR trace show fewer events with a wider pulse",
      "لماذا أظهر أثر الانعكاس الزمني أحداثاً أقل عند توسيع النبضة",
    ],
    english:
        "A wider pulse typically improves reach but increases dead zones, merging close events. Label pulse settings when comparing traces; fine resolution and long reach are separate goals.",
    arabic:
        "تزيد النبضة الأعرض مدى القياس عادة لكنها توسّع مناطق العمى فتدمج الأحداث القريبة. سجّل إعداد النبضة عند المقارنة؛ الدقة العالية والمدى الطويل هدفان مختلفان.",
    sourceLabel:
        "Fluke Networks OptiFiber Pro Attenuation and Event Dead Zones",
  ),
  NetworkStudyEntry(
    id: "phy-ghost-event",
    title:
        "What suggests a ghost instead of a real connector on an OTDR trace?",
    titleAr: "ما الذي يرجّح وجود انعكاس شبحي لا موصل حقيقي؟",
    aliases: [
      "What suggests a ghost instead of a real connector on an OTDR trace",
      "ما الذي يرجّح وجود انعكاس شبحي لا موصل حقيقي",
    ],
    english:
        "Repeated reflections between strong reflectors can create a peak with no matching loss step, sometimes past the known end. Compare event spacing, route records and a corroborating trace before recording a splice.",
    arabic:
        "قد تصنع الانعكاسات المتكررة قمة بلا خطوة فقد مقابلة، وأحياناً بعد نهاية الليف المعلومة. قارن تباعد الأحداث وسجل المسار وأثراً مؤيداً قبل تسجيل وصلة.",
    sourceLabel: "Fluke Networks OTDR Guide and Troubleshooting Fiber",
  ),
  NetworkStudyEntry(
    id: "phy-bidirectional-gainer",
    title: "Why does a splice look like a gain in only one OTDR direction?",
    titleAr: "لماذا يبدو اللحام كأنه يكسب قدرة في اتجاه واحد فقط؟",
    aliases: [
      "Why does a splice look like a gain in only one OTDR direction",
      "لماذا يبدو اللحام كأنه يكسب قدرة في اتجاه واحد فقط",
    ],
    english:
        "Different backscatter coefficients can make one direction overstate and the other understate loss. Averaging aligned bidirectional event measurements estimates splice loss; it does not imply a passive amplifier.",
    arabic:
        "قد يؤدي اختلاف معامل التشتت المرتد إلى المبالغة في الفقد باتجاه وتقليله بالآخر. يقدّر متوسط قياسي الحدث المتطابقين الفقد ولا يعني وجود مضخّم سلبي.",
    sourceLabel: "Fluke Networks Bi-Direction Testing with an OTDR",
  ),
  NetworkStudyEntry(
    id: "phy-group-index",
    title: "Why do all OTDR event distances appear shifted proportionally?",
    titleAr: "لماذا تبدو مسافات كل أحداث الانعكاس الزمني منحرفة بنسبة واحدة؟",
    aliases: [
      "Why do all OTDR event distances appear shifted proportionally",
      "لماذا تبدو مسافات كل أحداث الانعكاس الزمني منحرفة بنسبة واحدة",
    ],
    english:
        "Distance is calculated from round-trip time and the configured fiber group index. An incorrect group index scales distances; compare the tester setting with the installed fiber data before blaming field records.",
    arabic:
        "تُحسب المسافة من زمن الذهاب والعودة ومعامل المجموعة المضبوط. يغيّر المعامل الخاطئ مقياس المسافة؛ قارنه ببيانات الليف قبل اتهام السجلات الميدانية.",
    sourceLabel: "Fluke Networks OTDR Guide and Troubleshooting Fiber",
  ),
  NetworkStudyEntry(
    id: "phy-macro-bend-wavelength",
    title: "How can wavelength comparison suggest a fiber macrobend?",
    titleAr: "كيف تساعد مقارنة الأطوال الموجية في كشف انحناء كبير في الليف؟",
    aliases: [
      "How can wavelength comparison suggest a fiber macrobend",
      "كيف تساعد مقارنة الأطوال الموجية في كشف انحناء كبير في الليف",
    ],
    english:
        "Some bends cause noticeably greater localized loss at a longer test wavelength. Compare traces on the same span and use route records as corroboration; a wavelength difference alone is not proof.",
    arabic:
        "تسبب بعض الانحناءات فقداً موضعياً أكبر بصورة ملحوظة عند طول موجي أطول. قارن أثري المقطع نفسه مع السجل؛ اختلاف القياس وحده ليس إثباتاً.",
    sourceLabel: "Fluke Networks OTDR Guide and Troubleshooting Fiber",
  ),
  NetworkStudyEntry(
    id: "phy-reflectance-vs-loss",
    title: "Can a connector pass insertion loss but fail reflectance?",
    titleAr: "هل يمكن أن ينجح الموصل في فقد الإدخال ويفشل في الانعكاسية؟",
    aliases: [
      "Can a connector pass insertion loss but fail reflectance",
      "هل يمكن أن ينجح الموصل في فقد الإدخال ويفشل في الانعكاسية",
    ],
    english:
        "Yes. Insertion loss quantifies forward signal loss; reflectance quantifies light sent back. A link can have acceptable total loss and still fail its reflection requirement.",
    arabic:
        "نعم. يقيس فقد الإدخال خسارة الإشارة المتجهة للأمام، بينما تقيس الانعكاسية الضوء العائد. قد يكون الفقد الكلي مقبولاً مع فشل شرط الانعكاس.",
    sourceLabel: "Fluke Networks OLTS & OTDR: A Complete Testing Strategy",
  ),
  NetworkStudyEntry(
    id: "phy-orl-vs-event-reflectance",
    title: "Is optical return loss the same as one connector's reflectance?",
    titleAr: "هل فقد الرجوع الضوئي هو انعكاسية موصل واحد؟",
    aliases: [
      "Is optical return loss the same as one connector's reflectance",
      "هل فقد الرجوع الضوئي هو انعكاسية موصل واحد",
    ],
    english:
        "No. Link ORL summarizes returned power for the span; event reflectance is localized. Higher positive ORL is better; more negative event reflectance is better. Compare the two to their own limits.",
    arabic:
        "لا. يلخص فقد الرجوع الضوئي الطاقة العائدة من المقطع، بينما الانعكاسية تخص حدثاً بعينه. قيمة فقد الرجوع الموجبة الأعلى أفضل، وقيمة الانعكاسية الأكثر سلبية أفضل.",
    sourceLabel: "Fluke Networks OTDR Guide and Troubleshooting Fiber",
  ),
  NetworkStudyEntry(
    id: "phy-never-direct-view",
    title: "Can I look into a fiber end to see if its laser is on?",
    titleAr: "هل أستطيع النظر في طرف الليف لأعرف إن كان الليزر يعمل؟",
    aliases: [
      "Can I look into a fiber end to see if its laser is on",
      "هل أستطيع النظر في طرف الليف لأعرف إن كان الليزر يعمل",
    ],
    english:
        "Never look into a fiber or optical port; dangerous light can be invisible. Leave an active circuit in place and have qualified staff follow local laser safety procedures for any approved inspection.",
    arabic:
        "لا تنظر أبداً في طرف الليف أو المنفذ الضوئي؛ قد يكون الإشعاع الخطر غير مرئي. اترك الدارة الحية في مكانها ودع مختصاً يتبع إجراءات سلامة الليزر المحلية لأي فحص مصرح.",
    sourceLabel:
        "Juniper Networks Network Cable and Site Planning: Laser and LED Safety; Fiber Maintenance",
  ),
  NetworkStudyEntry(
    id: "phy-endface-cap",
    title: "Does a protective dust cap prove a fiber end face is clean?",
    titleAr: "هل يثبت غطاء الغبار أن نهاية الليف نظيفة؟",
    aliases: [
      "Does a protective dust cap prove a fiber end face is clean",
      "هل يثبت غطاء الغبار أن نهاية الليف نظيفة",
    ],
    english:
        "No. A cap reduces exposure but does not certify cleanliness. In an approved safe bench workflow, qualified staff use the appropriate inspection and cleaning process and confirm the result before connection.",
    arabic:
        "لا. يقلل الغطاء التعرض للغبار لكنه لا يعتمد النظافة. في بيئة اختبار آمنة ومصرح بها يستخدم المختص طريقة الفحص والتنظيف الملائمة ويؤكد النتيجة قبل التوصيل.",
    sourceLabel:
        "Juniper Networks Network Cable and Site Planning: Laser and LED Safety; Fiber Maintenance",
  ),
  NetworkStudyEntry(
    id: "phy-apc-upc",
    title: "Can APC and UPC be mated because the shells fit?",
    titleAr: "هل يمكن وصل موصلي APC وUPC إذا توافق شكلهما الخارجي؟",
    aliases: [
      "Can APC and UPC be mated because the shells fit",
      "هل يمكن وصل موصلي APC وUPC إذا توافق شكلهما الخارجي",
    ],
    english:
        "No. They have different end-face geometry; a physical fit is not optical compatibility and may cause reflection, loss or damage. Use the specified polish at each mating interface.",
    arabic:
        "لا. هندسة السطح الطرفي مختلفة؛ التوافق الشكلي لا يعني توافقاً ضوئياً وقد يسبب انعكاساً أو فقداً أو ضرراً. استخدم نوع الصقل المحدد عند كل واجهة تزاوج.",
    sourceLabel: "Fluke Networks OptiFiber Angled Physical Contact Connectors",
  ),
  NetworkStudyEntry(
    id: "phy-bend-radius-values",
    title:
        "Which bend-radius limit applies during cable installation versus operation?",
    titleAr: "أي حد لنصف قطر الانحناء يطبق أثناء تركيب الليف وبعده؟",
    aliases: [
      "Which bend-radius limit applies during cable installation versus operation",
      "أي حد لنصف قطر الانحناء يطبق أثناء تركيب الليف وبعده",
    ],
    english:
        "Use the cable manufacturer's limits for the actual condition. A pulling or loaded minimum may be different from the static installed minimum; do not substitute a generic radius.",
    arabic:
        "التزم بحدود مصنع الكابل بحسب الحالة. قد يختلف الحد الأدنى أثناء السحب أو تحت الحمل عنه بعد التثبيت؛ لا تستبدله برقم عام.",
    sourceLabel:
        "Juniper Networks Network Cable and Site Planning: Laser and LED Safety; Fiber Maintenance",
  ),
  NetworkStudyEntry(
    id: "phy-suspect-fiber-end",
    title: "Does a strong OTDR peak always identify the intended far end?",
    titleAr: "هل تحدد القمة القوية نهاية الليف المقصودة دائماً؟",
    aliases: [
      "Does a strong OTDR peak always identify the intended far end",
      "هل تحدد القمة القوية نهاية الليف المقصودة دائماً",
    ],
    english:
        "No. An earlier open or other strong reflection may mimic an end, and noise or a nonreflective termination may obscure a real one. Compare the expected route length, trace shape and receive-cord evidence.",
    arabic:
        "لا. قد يحاكي انقطاع سابق أو انعكاس قوي النهاية، وقد تحجب الضوضاء أو نهاية غير عاكسة النهاية الحقيقية. قارن طول المسار المتوقع وشكل الأثر ودليل ليف الاستقبال.",
    sourceLabel: "Fluke Networks OTDR Guide and Troubleshooting Fiber",
  ),
  NetworkStudyEntry(
    id: "phy-test-reference-cords",
    title: "Why keep test reference cords separate from ordinary patch stock?",
    titleAr: "لماذا نحفظ أسلاك مرجع الاختبار بعيداً عن كابلات التوصيل العادية؟",
    aliases: [
      "Why keep test reference cords separate from ordinary patch stock",
      "لماذا نحفظ أسلاك مرجع الاختبار بعيداً عن كابلات التوصيل العادية",
    ],
    english:
        "Reference-grade ends and known performance protect the measurement baseline. Substituting an arbitrary cord can change reference loss and the uncertainty of the installed-link result.",
    arabic:
        "تحافظ النهايات المرجعية والأداء المعلوم على أساس القياس. قد يؤدي تبديلها بسلك عشوائي إلى تغيير الفقد المرجعي وعدم يقين نتيجة الوصلة المركبة.",
    sourceLabel: "Fluke Networks Fiber Optic Test Cords",
  ),
  NetworkStudyEntry(
    id: "phy-fiber-acceptance-record",
    title: "Which information makes a fiber acceptance result reproducible?",
    titleAr: "أي معلومات تجعل نتيجة استلام الألياف قابلة لإعادة القياس؟",
    aliases: [
      "Which information makes a fiber acceptance result reproducible",
      "أي معلومات تجعل نتيجة استلام الألياف قابلة لإعادة القياس",
    ],
    english:
        "Keep span ID, fiber and connector types, direction, wavelength, reference method, configured limits and raw traces where applicable. Site results cannot be compared reliably when those fields are missing.",
    arabic:
        "احفظ معرّف المقطع ونوع الليف والموصل والاتجاه والطول الموجي وطريقة الإسناد والحدود والأثر الخام عند توفره. لا يمكن مقارنة النتائج موثوقاً عند غياب هذه البيانات.",
    sourceLabel: "Fluke Networks OLTS & OTDR: A Complete Testing Strategy",
  ),
  NetworkStudyEntry(
    id: "phy-dbm-vs-db",
    title: "Why is receiver power in dBm but link loss in dB?",
    titleAr:
        "لماذا تقاس قدرة الاستقبال بالديسيبل ملي واط ويقاس الفقد بالديسيبل؟",
    aliases: [
      "Why is receiver power in dBm but link loss in dB",
      "لماذا تقاس قدرة الاستقبال بالديسيبل ملي واط ويقاس الفقد بالديسيبل",
    ],
    english:
        "dBm is an absolute power level relative to 1 mW; dB expresses a ratio. Subtracting estimated receive dBm from transmit dBm gives an estimated loss in dB, not a calibrated acceptance measurement.",
    arabic:
        "الديسيبل ملي واط قدرة مطلقة نسبة إلى ملي واط واحد، والديسيبل نسبة. طرح قدرة الاستقبال من الإرسال يعطي فقداً تقديرياً بالديسيبل، لا قياس اعتماد معايراً.",
    sourceLabel:
        "Cisco Best Practices for Deploying Multimode Bidirectional Pluggable Transceivers; Cisco Optics-to-Device Compatibility Matrix",
  ),
  NetworkStudyEntry(
    id: "phy-budget-passive",
    title: "How do I estimate remaining margin for a planned fiber link?",
    titleAr: "كيف أحسب الهامش المتبقي لوصلة ألياف مخططة؟",
    aliases: [
      "How do I estimate remaining margin for a planned fiber link",
      "كيف أحسب الهامش المتبقي لوصلة ألياف مخططة",
    ],
    english:
        "Start with the specified transmitter minimum and receiver sensitivity for the matched applications, then subtract expected passive loss and required reserves. Also check the maximum receive power and any explicit reach or channel constraints.",
    arabic:
        "ابدأ بحد الإرسال الأدنى وحساسية الاستقبال للتطبيقين المتوافقين ثم اطرح الفقد السلبي المتوقع والاحتياطي المطلوب. تحقق أيضاً من أقصى قدرة استقبال وأي قيد خاص بالمسافة أو القناة.",
    sourceLabel:
        "Cisco Best Practices for Deploying Multimode Bidirectional Pluggable Transceivers; Cisco Optics-to-Device Compatibility Matrix",
  ),
  NetworkStudyEntry(
    id: "phy-max-rx",
    title: "Why can a very short optical link exceed the receiver limit?",
    titleAr: "لماذا قد تتجاوز وصلة قصيرة جداً حد قدرة الاستقبال؟",
    aliases: [
      "Why can a very short optical link exceed the receiver limit",
      "لماذا قد تتجاوز وصلة قصيرة جداً حد قدرة الاستقبال",
    ],
    english:
        "Some optic pairs require minimum attenuation to keep the receiver below overload. Compare worst-case maximum transmit and minimum path loss to the exact receiver maximum; a short span is not automatically compliant.",
    arabic:
        "تحتاج بعض أزواج الوحدات إلى حد أدنى للتوهين لتجنب إغراق المستقبل. قارن أعلى إرسال وأقل فقد بأقصى قدرة استقبال للوحدة الفعلية؛ قصر المسافة لا يضمن المطابقة.",
    sourceLabel:
        "Cisco Best Practices for Deploying Multimode Bidirectional Pluggable Transceivers; Cisco Optics-to-Device Compatibility Matrix",
  ),
  NetworkStudyEntry(
    id: "phy-dom-not-certified",
    title: "Does normal DOM receive power certify the fiber plant?",
    titleAr:
        "هل تعتمد قراءة قدرة الاستقبال الطبيعية عبر المراقبة الرقمية مسار الألياف؟",
    aliases: [
      "Does normal DOM receive power certify the fiber plant",
      "هل تعتمد قراءة قدرة الاستقبال الطبيعية عبر المراقبة الرقمية مسار الألياف",
    ],
    english:
        "No. Module telemetry is an approximate operating reading, not calibrated plant loss, reflection or signal-quality evidence. Compare the model-specific limits and contract test results separately.",
    arabic:
        "لا. قياس الوحدة قراءة تشغيلية تقريبية وليست دليلاً معايراً على الفقد أو الانعكاس أو جودة الإشارة. قارن حدود الطراز ونتائج الاستلام بصورة منفصلة.",
    sourceLabel:
        "Cisco Best Practices for Deploying Multimode Bidirectional Pluggable Transceivers; Cisco Optics-to-Device Compatibility Matrix",
  ),
  NetworkStudyEntry(
    id: "phy-dom-missing",
    title: "Does DOM N/A mean there is no light on a lane?",
    titleAr: "هل تعني قراءة المراقبة الرقمية غير متاحة أنه لا ضوء في المسار؟",
    aliases: [
      "Does DOM N/A mean there is no light on a lane",
      "هل تعني قراءة المراقبة الرقمية غير متاحة أنه لا ضوء في المسار",
    ],
    english:
        "No. It can indicate unsupported measurement, unavailable data or an unread field. Report it as unknown; zero signal requires valid telemetry or separate authorized test evidence.",
    arabic:
        "لا. قد تعني أن القياس غير مدعوم أو لا تتوفر البيانات أو لم تُقرأ القيمة. سجّلها كمجهولة؛ انعدام الإشارة يحتاج إلى قياس صالح أو دليل مستقل مصرح.",
    sourceLabel:
        "Cisco Best Practices for Deploying Multimode Bidirectional Pluggable Transceivers; Cisco Optics-to-Device Compatibility Matrix",
  ),
  NetworkStudyEntry(
    id: "phy-dom-direction",
    title: "Which receive value goes with which transmitter in a link review?",
    titleAr: "أي قيمة استقبال تقارن مع أي مرسل عند مراجعة الوصلة؟",
    aliases: [
      "Which receive value goes with which transmitter in a link review",
      "أي قيمة استقبال تقارن مع أي مرسل عند مراجعة الوصلة",
    ],
    english:
        "Pair A Tx with B Rx and B Tx with A Rx, at the same time and corresponding lane where applicable. Subtracting local Tx from local Rx compares different directions and does not estimate either loss.",
    arabic:
        "قارن إرسال الطرف الأول باستقبال الثاني والعكس في الوقت نفسه وعلى المسار المقابل عند تعدد المسارات. طرح القراءتين المحليتين يقارن اتجاهين مختلفين ولا يقدّر فقد أي منهما.",
    sourceLabel:
        "Cisco Best Practices for Deploying Multimode Bidirectional Pluggable Transceivers; Cisco Optics-to-Device Compatibility Matrix",
  ),
  NetworkStudyEntry(
    id: "phy-lane-outlier",
    title:
        "Why can one lane explain a failure when average optical power is normal?",
    titleAr: "لماذا قد يفسر مسار واحد الفشل رغم أن متوسط القدرة طبيعي؟",
    aliases: [
      "Why can one lane explain a failure when average optical power is normal",
      "لماذا قد يفسر مسار واحد الفشل رغم أن متوسط القدرة طبيعي",
    ],
    english:
        "Averaging conceals an individual weak or unstable lane. Compare per-lane readings and errors with their exact limits, and keep the lane identity alongside observations.",
    arabic:
        "يخفي المتوسط مساراً ضعيفاً أو غير مستقر. قارن قيم وأخطاء كل مسار بحدوده الدقيقة وسجّل هويته مع القراءات.",
    sourceLabel:
        "Cisco Best Practices for Deploying Multimode Bidirectional Pluggable Transceivers; Cisco Optics-to-Device Compatibility Matrix",
  ),
  NetworkStudyEntry(
    id: "phy-bi-di-pair",
    title: "Can two single-fiber BiDi modules with the same label always pair?",
    titleAr:
        "هل تتزاوج وحدتا ألياف أحادية ثنائيتا الاتجاه تحملان الملصق نفسه دائماً؟",
    aliases: [
      "Can two single-fiber BiDi modules with the same label always pair",
      "هل تتزاوج وحدتا ألياف أحادية ثنائيتا الاتجاه تحملان الملصق نفسه دائماً",
    ],
    english:
        "Not necessarily. Complementary single-fiber designs need each end's transmit wavelength to fall in the peer's receive band. Check the exact U/D or vendor-defined pairing, lane rates and fiber type.",
    arabic:
        "ليس دائماً. تحتاج التصاميم المتكاملة إلى وقوع طول إرسال كل طرف في مجال استقبال الطرف الآخر. تحقق من الزوج المحدد في وثائق المصنع ومعدلات المسارات ونوع الليف.",
    sourceLabel:
        "Cisco Best Practices for Deploying Multimode Bidirectional Pluggable Transceivers; Cisco Optics-to-Device Compatibility Matrix",
  ),
  NetworkStudyEntry(
    id: "phy-same-speed-not-spec",
    title: "Why are two 100G modules not necessarily interoperable?",
    titleAr: "لماذا لا تتوافق وحدتا ألياف بسرعة ١٠٠ غيغابت بالضرورة؟",
    aliases: [
      "Why are two 100G modules not necessarily interoperable",
      "لماذا لا تتوافق وحدتا ألياف بسرعة ١٠٠ غيغابت بالضرورة",
    ],
    english:
        "Aggregate speed omits the optical application, wavelength or lane scheme, fiber type, reach and required FEC. Compare exact part numbers and interoperability records, not labels alone.",
    arabic:
        "السرعة الإجمالية لا توضح التطبيق الضوئي أو مخطط الأطوال الموجية والمسارات أو نوع الليف أو المدى أو تصحيح الأخطاء. قارن رقمي القطعتين وسجلات التوافق لا الملصق وحده.",
    sourceLabel:
        "Cisco Best Practices for Deploying Multimode Bidirectional Pluggable Transceivers; Cisco Optics-to-Device Compatibility Matrix",
  ),
  NetworkStudyEntry(
    id: "phy-host-vs-peer",
    title:
        "What is the difference between host support and peer interoperability?",
    titleAr: "ما الفرق بين دعم الجهاز للوحدة وتوافقها مع الطرف الآخر؟",
    aliases: [
      "What is the difference between host support and peer interoperability",
      "ما الفرق بين دعم الجهاز للوحدة وتوافقها مع الطرف الآخر",
    ],
    english:
        "Host support asks whether that platform, port and software release supports the module. Interoperability asks whether both actual optical endpoints can exchange the signal. A yes to one does not answer the other.",
    arabic:
        "يسأل دعم الجهاز إن كانت المنصة والمنفذ وإصدار البرنامج تدعم الوحدة. يسأل توافق الطرفين إن كانت الوحدتان قادرتين على تبادل الإشارة. نجاح أحدهما لا يثبت الآخر.",
    sourceLabel:
        "Cisco Best Practices for Deploying Multimode Bidirectional Pluggable Transceivers; Cisco Optics-to-Device Compatibility Matrix",
  ),
  NetworkStudyEntry(
    id: "phy-breakout-host",
    title:
        "Why does a breakout-capable optic not guarantee breakout on a switch port?",
    titleAr: "لماذا لا تضمن وحدة تدعم التقسيم عمله على منفذ المحول؟",
    aliases: [
      "Why does a breakout-capable optic not guarantee breakout on a switch port",
      "لماذا لا تضمن وحدة تدعم التقسيم عمله على منفذ المحول",
    ],
    english:
        "Both the host port and software must support the chosen breakout mode, as must the optic and cabling. In the plan, confirm the supported parent-to-child mapping and rates before reserving ports.",
    arabic:
        "يجب أن يدعم المنفذ وبرنامجه نمط التقسيم المطلوب، إضافة إلى الوحدة والكابلات. تحقق في المخطط من توزيع المنفذ الأب على الأبناء ومعدلاتهم قبل حجز المنافذ.",
    sourceLabel:
        "Cisco What Are Breakouts and How Do You Use Them?; Cisco 25G Transceiver FAQ",
  ),
  NetworkStudyEntry(
    id: "phy-mux-vs-parallel",
    title:
        "Why cannot a wavelength-multiplexed optic always break out with a passive fan-out?",
    titleAr: "لماذا لا يصلح موزع سلبي دائماً لتقسيم وحدة تجمع أطوالاً موجية؟",
    aliases: [
      "Why cannot a wavelength-multiplexed optic always break out with a passive fan-out",
      "لماذا لا يصلح موزع سلبي دائماً لتقسيم وحدة تجمع أطوالاً موجية",
    ],
    english:
        "Parallel optics expose separate optical paths for compatible breakout; multiplexed signals can share a path and may not expose usable independent Ethernet links. Use a verified breakout design, not a connector assumption.",
    arabic:
        "تعرض الوحدات المتوازية مسارات ضوئية منفصلة للتقسيم المتوافق، بينما قد تتشارك الإشارات المدمجة مساراً ولا توفر وصلات إيثرنت مستقلة. استخدم تصميماً موثقاً ولا تعتمد على شكل الموصل.",
    sourceLabel:
        "Cisco What Are Breakouts and How Do You Use Them?; Cisco 25G Transceiver FAQ",
  ),
  NetworkStudyEntry(
    id: "phy-breakout-child-tracking",
    title: "What should a record show when only one breakout child is down?",
    titleAr: "ماذا يسجّل عند تعطل منفذ فرعي واحد من التقسيم؟",
    aliases: [
      "What should a record show when only one breakout child is down",
      "ماذا يسجّل عند تعطل منفذ فرعي واحد من التقسيم",
    ],
    english:
        "Record parent and child identity, far-end port, both rates, each part number and child-specific evidence. A green parent or sibling does not establish that every child path is sound.",
    arabic:
        "سجّل هوية المنفذ الأب والفرعي والطرف المقابل ومعدل كل طرف ورقمي القطعتين ودليل المسار الفرعي. سلامة الأب أو أحد الأشقاء لا تثبت سلامة كل المسارات.",
    sourceLabel:
        "Cisco What Are Breakouts and How Do You Use Them?; Cisco 25G Transceiver FAQ",
  ),
  NetworkStudyEntry(
    id: "phy-dac-aoc",
    title: "How does a passive DAC differ from an AOC during planning?",
    titleAr:
        "ما الفرق التخطيطي بين كابل النحاس المباشر السلبي والكابل البصري النشط؟",
    aliases: [
      "How does a passive DAC differ from an AOC during planning",
      "ما الفرق التخطيطي بين كابل النحاس المباشر السلبي والكابل البصري النشط",
    ],
    english:
        "A passive DAC uses a copper assembly; an AOC incorporates optical components at the ends. Check assembly length, host support at both ends and form-factor constraints rather than treating either like generic patch fiber.",
    arabic:
        "يستخدم الكابل المباشر السلبي تجميعة نحاسية ويحتوي الكابل البصري النشط على مكونات ضوئية عند طرفيه. تحقق من طول التجميعة ودعم الجهازين ونوع القابس بدلاً من معاملتها كألياف عادية.",
    sourceLabel:
        "Cisco What Are Breakouts and How Do You Use Them?; Cisco 25G Transceiver FAQ",
  ),
  NetworkStudyEntry(
    id: "phy-fec-match",
    title:
        "Could mismatched FEC explain link down while optical light is present?",
    titleAr: "هل يفسر عدم تطابق تصحيح الأخطاء سقوط الوصلة رغم وجود الضوء؟",
    aliases: [
      "Could mismatched FEC explain link down while optical light is present",
      "هل يفسر عدم تطابق تصحيح الأخطاء سقوط الوصلة رغم وجود الضوء",
    ],
    english:
        "Yes, depending on the applicable interface and negotiated modes. Presence of light does not establish a working encoded link. Compare both endpoint capabilities, actual mode and vendor requirements before assigning the cause.",
    arabic:
        "نعم بحسب نوع الواجهة والأوضاع المتفاوض عليها. وجود الضوء لا يثبت وجود وصلة مشفّرة ترميزياً عاملة. قارن قدرات الطرفين والوضع الفعلي ومتطلبات المصنع قبل نسبة السبب.",
    sourceLabel: "Cisco Troubleshoot FEC on Catalyst 9000 Switches",
  ),
  NetworkStudyEntry(
    id: "phy-fec-corrected",
    title: "What do increasing corrected FEC counts say if no frames are lost?",
    titleAr: "ماذا تعني زيادة تعداد تصحيحات الأخطاء بلا فقد أطر؟",
    aliases: [
      "What do increasing corrected FEC counts say if no frames are lost",
      "ماذا تعني زيادة تعداد تصحيحات الأخطاء بلا فقد أطر",
    ],
    english:
        "Correction is working but the channel is presenting errors. Compare the rate against a baseline and the vendor metric; a cumulative number alone is not a physical-fault diagnosis or a packet-loss count.",
    arabic:
        "آلية التصحيح تعمل لكن القناة تقدم أخطاء. قارن المعدل بمرجع سابق وبمقياس المصنع؛ العدد التراكمي وحده ليس تشخيص عطل مادي ولا تعداد حزم ضائعة.",
    sourceLabel: "Cisco Troubleshoot FEC on Catalyst 9000 Switches",
  ),
  NetworkStudyEntry(
    id: "phy-fec-uncorrected",
    title:
        "Are uncorrectable FEC codewords a one-for-one count of lost packets?",
    titleAr:
        "هل تساوي كلمات ترميز التصحيح غير القابلة للإصلاح عدد الحزم المفقودة؟",
    aliases: [
      "Are uncorrectable FEC codewords a one-for-one count of lost packets",
      "هل تساوي كلمات ترميز التصحيح غير القابلة للإصلاح عدد الحزم المفقودة",
    ],
    english:
        "No. The counter is for units of physical coding, not packet identities. Correlate changes with frame errors and service impact over the same interval, without equating the units.",
    arabic:
        "لا. العداد لوحدات الترميز المادي لا لهويات الحزم. اربط تغيره بأخطاء الأطر وأثر الخدمة ضمن الفترة نفسها دون مساواة الوحدات.",
    sourceLabel: "Cisco Troubleshoot FEC on Catalyst 9000 Switches",
  ),
  NetworkStudyEntry(
    id: "phy-fec-pre-post",
    title: "Why can pre-FEC error rates rise while post-FEC errors remain low?",
    titleAr: "لماذا تزيد أخطاء ما قبل التصحيح مع بقاء أخطاء ما بعده منخفضة؟",
    aliases: [
      "Why can pre-FEC error rates rise while post-FEC errors remain low",
      "لماذا تزيد أخطاء ما قبل التصحيح مع بقاء أخطاء ما بعده منخفضة",
    ],
    english:
        "Correctable errors can be removed by decoding. Rising input errors can still indicate reduced headroom. Compare like metrics with the specified mode and sampling interval.",
    arabic:
        "قد يصحح فك الترميز الأخطاء القابلة للإصلاح. زيادة أخطاء الدخل قد تشير إلى تضاؤل الهامش. قارن مقاييس متماثلة ضمن النمط وفترة القياس المحددين.",
    sourceLabel: "Cisco Troubleshoot FEC on Catalyst 9000 Switches",
  ),
  NetworkStudyEntry(
    id: "phy-temperature-correlate",
    title:
        "Why trend optical temperature alongside errors rather than replacing the module on one high value?",
    titleAr:
        "لماذا نتابع حرارة الوحدة مع الأخطاء بدلاً من استبدالها بسبب قراءة مرتفعة واحدة؟",
    aliases: [
      "Why trend optical temperature alongside errors rather than replacing the module on one high value",
      "لماذا نتابع حرارة الوحدة مع الأخطاء بدلاً من استبدالها بسبب قراءة مرتفعة واحدة",
    ],
    english:
        "Telemetry can vary with location, load and device design. Compare time-aligned readings to the actual module thresholds and follow approved diagnostics; correlation does not prove the module itself failed.",
    arabic:
        "قد تختلف قراءة المراقبة باختلاف الموضع والحمل وتصميم الجهاز. قارن القراءات المتزامنة بحدود الوحدة الفعلية واتبع التشخيص المعتمد؛ التزامن لا يثبت عطل الوحدة نفسها.",
    sourceLabel:
        "Cisco Best Practices for Deploying Multimode Bidirectional Pluggable Transceivers; Cisco Optics-to-Device Compatibility Matrix",
  ),
  NetworkStudyEntry(
    id: "phy-mmf-grade",
    title:
        "Does the same LC plug mean two multimode fiber grades have equal reach?",
    titleAr:
        "هل يعني موصل LC نفسه أن درجتين من الألياف متعددة الأنماط لهما المدى نفسه؟",
    aliases: [
      "Does the same LC plug mean two multimode fiber grades have equal reach",
      "هل يعني موصل LC نفسه أن درجتين من الألياف متعددة الأنماط لهما المدى نفسه",
    ],
    english:
        "No. Connector form does not convey the cable's modal bandwidth. Document the installed grade and use the exact optic's table for that grade, not a generic reach claim.",
    arabic:
        "لا. شكل القابس لا يبين عرض النطاق النمطي للكابل. وثّق درجة الليف المركب واستخدم جدول الوحدة الفعلية لتلك الدرجة لا رقماً عاماً للمدى.",
    sourceLabel:
        "Cisco Best Practices for Deploying Multimode Bidirectional Pluggable Transceivers; Cisco Optics-to-Device Compatibility Matrix",
  ),
  NetworkStudyEntry(
    id: "phy-bidirectional-threshold",
    title:
        "Should two different but approved optics use the same DOM low-power threshold?",
    titleAr:
        "هل ينبغي لوحدتين مختلفتين ومتوافقتين استعمال حد تحذير القدرة الأدنى نفسه؟",
    aliases: [
      "Should two different but approved optics use the same DOM low-power threshold",
      "هل ينبغي لوحدتين مختلفتين ومتوافقتين استعمال حد تحذير القدرة الأدنى نفسه",
    ],
    english:
        "Not by default. Thresholds and significant per-lane readings can differ by design. Compare each endpoint against its own published bounds and retain both directional readings.",
    arabic:
        "ليس افتراضياً. قد تختلف الحدود وقراءات المسارات المهمة حسب التصميم. قارن كل طرف بحدوده المنشورة واحتفظ بقراءتي الاتجاهين.",
    sourceLabel:
        "Cisco Best Practices for Deploying Multimode Bidirectional Pluggable Transceivers; Cisco Optics-to-Device Compatibility Matrix",
  ),
];
