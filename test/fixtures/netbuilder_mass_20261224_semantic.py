"""Strict evidence replay for the frozen NetBuilder JSONL (Python stdlib only)."""
import argparse
from decimal import Decimal, ROUND_CEILING
import collections
import json
import pathlib
import re
import unicodedata

DEFAULT = pathlib.Path(".dart_tool/netbuilder_mass_20261224/synthetic_replies.jsonl")
PASS = "verified"
FAIL = "failed"
UNKNOWN = "manual_required"

def normalized(text):
    return "".join(str(unicodedata.decimal(ch)) if ch.isdecimal() else ch for ch in text)

def strict(row):
    text = normalized(row["reply"]).strip()
    if not text or row["error"] or row["mutated"] or row["intent"] == "offtopic":
        return FAIL
    family, n = row["family"], row["expected"]
    if family == "address-range":
        m = re.match(r"(?:There are |من الطرف الأول للأخير في )(\d+)\s+(?:addresses|عنوان)", text)
        if m:
            return PASS if int(m[1]) == n else FAIL
        # An enclosing network prefix answers a different question.
        if re.search(r"share the block|السياق الشبكي والنقاط الأساسية", text):
            return FAIL
    if family == "device-power":
        m = re.match(r"(?:The listed devices need |الأجهزة المذكورة تحتاج )(\d+)\s*(?:W\b|واط)\s*\((\d+) × (\d+) \+ (\d+) × (\d+)\)", text)
        if m:
            reported,a,b,c,d = map(int,m.groups())
            budget = re.search(r"against a (\d+) W switch budget|ميزانية السويتش (\d+) واط", text)
            decision = re.search(r"exceeds the PoE budget|الميزانية لا تكفي", text)
            fit = re.search(r"fits on paper for total watts, with (\d+) W left|الميزانية (?:تغطي المجموع المذكور|تكفي للمجموع المذكور)، وبيضل (\d+) واط", text)
            if budget and (decision or fit):
                cap = int(budget[1] or budget[2])
                stated_cap = re.search(r"It says (\d+) watts total|ميزانية السوي?تش (\d+) (?:واط|وات)", normalized(row.get("prompt","")))
                if stated_cap and cap != int(stated_cap[1] or stated_cap[2]):
                    return FAIL
                if reported != n or reported != a*b+c*d:
                    return FAIL
                if decision:
                    return PASS if cap < reported and not fit else FAIL
                headroom = int(fit[1] or fit[2])
                port_qualification = re.search(r"Check per-port PoE compatibility|تحقق من قدرة كل منفذ",text)
                if headroom != cap-reported or headroom < 0:
                    return FAIL
                if port_qualification:
                    return PASS
    if family == "switch-ports":
        m = re.match(r"(?:(\d+) physical switch ports remain:|بقي (\d+) منافذ للأجهزة:)\s*(\d+) \+ (\d+)", text)
        router = re.search(r"and minus (\d+) for the stated router|وناقص (\d+) للراوتر", text)
        if m and router and re.search(r"minus 2 for the inter-switch cable|ناقص منفذين لكبل الربط", text):
            amount = int(m[1] or m[2])
            return PASS if amount == n == int(m[3])+int(m[4])-2-int(router[1] or router[2]) else FAIL
    if family == "port-shortfall":
        m = re.match(r"(?:(\d+) additional physical switch sockets are needed:|ناقصك (\d+) منافذ بالسويتش:)\s*(\d+).+?(?:minus|ناقص)\s+(\d+)", text)
        if m and re.search(r"Do not subtract the router uplink again|لا تخصم وصلة الراوتر مرة ثانية", text):
            return PASS if int(m[1] or m[2]) == n == max(0,int(m[3])-int(m[4])) else FAIL
    if family in {"printer-all", "printer-wired", "printer-moved"}:
        prompt = normalized(row.get("prompt", ""))
        asks_installer = re.search(r"السؤال.*ركب|اسأله.*ركب|ask.*(?:set it up|installed it|installer)", prompt, re.I)
        if asks_installer and not re.search(r"^Ask the installer:.*\?|^اسأل اللي ركّبها:.*؟", text):
            return UNKNOWN
        checks = {
            "printer-all": [r"Wi-Fi drop|يقطع الواي فاي", r"plugged.in|plugged in by cable|موصّل بكبل|الموصّل بكبل", r"open a website|(?:بيفتح مواقع|يفتح موقع)", r"print(?:er)?(?: a| one)? test page|صفحة اختبار", r"without changing settings|Leave the settings alone|الإعدادات متل ما هي|من دون ما تفصل"],
            "printer-wired": [r"Check the network name|تأكد من اسم الشبكة", r"authorized staff device.+test page|صفحة اختبار من جهاز موظف مسموح", r"may be working as intended|ممكن يكون عزل", r"Don.t disable guest isolation|ما تعطّل العزل"],
            "printer-moved": [r"compare the address shown.+display.+address in the printer settings|شوف عنوان الطابعة.+شاشتها وقارنه بعنوان الطابعة المسجّل", r"Don.t reboot|من دون ما تطفي شي", r"If they differ.+address reservation|إذا مختلفين.+حجز عنوان ثابت", r"don.t guess a new address|لا تختار عنوان من عندك"],
        }
        if all(re.search(pattern,text,re.I) for pattern in checks[family]):
            return PASS
    if family in {"shared-shifts", "wireless-vs-wired", "desks-per-room"}:
        selectors = {
            "shared-shifts": (r"(?:The shared devices need |بدك )(\d+) (?:wired switch ports|منافذ للأجهزة السلكية):\s*(\d+) (?:computers|كمبيوتر) \+ (\d+) (?:printers|طابعات)", r"share those same devices, and link ports are not included|بيتشاركوا نفس الأجهزة، ووصلات الربط مو محسوبة"),
            "wireless-vs-wired": (r"(?:(\d+) wired switch sockets if each Wi-Fi box uses an Ethernet link|بدك (\d+) منافذ بالسويتش إذا كل جهاز واي فاي موصول بكبل شبكة):\s*(\d+) (?:PCs|كمبيوتر) \+ (\d+) (?:boxes|أجهزة واي فاي)", r"Wi-Fi-only phones use no Ethernet socket|الموبايلات اللاسلكية ما بتاخد منافذ"),
            "desks-per-room": (r"(?:(\d+) device cables end at the switch|بدك (\d+) كبل أجهزة للسويتش):\s*(\d+) (?:rooms|غرف) × (\d+) (?:wired desks|مكاتب بكل غرفة) \+ (\d+) (?:wired tills|أجهزة كاش)", r"uplink is separate|وصلة الراوتر زيادة"),
        }
        pat, semantics = selectors[family]
        m = re.match(pat,text)
        if m and re.search(semantics,text):
            vals = [int(k) for k in m.groups() if k is not None]
            arithmetic = vals[1]*vals[2]+vals[3] if family=="desks-per-room" else vals[1]+vals[2]
            return PASS if vals[0] == n == arithmetic else FAIL
    if family in {"video-call", "dual-internet"}:
        prompt = normalized(row["prompt"])
        asks_installer = re.search(r"السؤال.*ركب|اسأله.*ركب|ask.*(?:set it up|installed it|installer)", prompt, re.I)
        if asks_installer and not re.search(r"Ask the installer:.*\?|اسأل اللي ركّبها:.*؟",text):
            return UNKNOWN
        live_work = re.search(r"cannot interrupt|ما فيني وقف|ما بقدر وقف|بدون ما وقف",prompt,re.I)
        if family == "video-call":
            compare = re.search(r"same video call (?:while the upload runs and after it finishes naturally|with the upload running and with one upload you control paused briefly)|نفس مكالمة الفيديو (?:وقت الرفع شغّال ولما يخلص لحاله|مرة والرفع شغّال ومرة بعد ما توقف رفع ملف من جهازك مؤقتاً)",text)
            attribution = re.search(r"does not identify an ISP fault|مو دليل إن المشكلة من الشركة",text)
            observe_only = re.search(r"Without changing settings or interrupting anyone|بدون ما توقف شغل حدا أو تغيّر إعدادات",text)
            if compare and attribution and (not live_work or observe_only):
                return PASS
        if family == "dual-internet":
            dependency = re.search(r"losing its power cuts access to both.+lines themselves are still up|انقطاع الكهربا عنه بيقطع الوصول للخطين.+حتى لو الخطين نفسهم شغّالين",text)
            safe = re.search(r"power light and each line’s status light without unplugging|لمبة الكهربا.+لمبة الاتصال على كل خط بدون ما تفصل",text)
            if dependency and safe:
                return PASS
    if family in {"camera-bandwidth","link-transfer","growth-budget"}:
        d=r"(\d+(?:\.\d+)?)"
        if family == "camera-bandwidth":
            m=re.match(r"(?:Total incoming video bitrate: |الحمل الداخل )"+d+r"(?: Mbps \(| ميغابت بالثانية: )"+d+r" (?:cameras|كاميرات) × "+d,text)
            if m:
                amount,count,rate=map(Decimal,m.groups())
                return PASS if amount == Decimal(str(n)) == count*rate else FAIL
        if family == "link-transfer":
            m=re.match(r"(?:بينتقل )?"+d+r"(?: decimal MB cross the link:| ميغابايت عشري \(MB\):) "+d+r" (?:Mbps|ميغابت بالثانية) × "+d+r" (?:s|ثانية) ÷ 8",text)
            if m:
                amount,rate,seconds=map(Decimal,m.groups())
                return PASS if amount == Decimal(str(n)) == rate*seconds/8 else FAIL
        if family == "growth-budget":
            m=re.match(r"(?:Budget for |حضّر )"+d+r"(?: wired users after rounding up:| أماكن للمستخدمين السلكيين:) "+d+r" × \(1 \+ "+d+r" ÷ 100\)",text)
            if m and re.search(r"count network uplinks and any extra wired devices separately|احسب منافذ الربط والأجهزة الإضافية لحالها",text):
                amount,base,percent=map(Decimal,m.groups())
                return PASS if amount == Decimal(str(n)) == (base*(1+percent/100)).to_integral_value(rounding=ROUND_CEILING) else FAIL
    if family in {"dns-label","new-studio"}:
        prompt=normalized(row.get("prompt",""))
        asked_installer = re.search(r"السؤال.*ركب|اسأله.*ركب|ask.*(?:set it up|installed it|installer)",prompt,re.I)
        if asked_installer and not re.search(r"Ask the installer:.*\?|اسأل اللي ركّبها:.*؟",text):
            return UNKNOWN
        if family=="dns-label":
            if re.search(r"look up the exact hostname on one affected laptop.+using the DNS service already configured.+without changing settings|اسم الموقع بالضبط من لابتوب متأثر.+DNS.+(?:من دون ما تغيّر|بدون تغيير الإعدادات)",text) and re.search(r"returns an address or an error|عنوان أو (?:طلع )?خطأ",text):
                return PASS
        if family=="new-studio":
            if re.search(r"a faster internet plan won’t speed it up|نت أسرع ما بيسرّع النسخ المحلي",text) and re.search(r"not a cloud-synced folder|مو مجلد بيزامن مع السحابة",text) and re.search(r"copy the same file.+compare with Wi-Fi|last completed transfer.+without starting a new transfer|نفس الملف.+واي فاي|(?:آخر عملية نسخ|آخر نسخ خلص).+بدون ما",text,re.I):
                return PASS
    if family in {"slow-corner","one-room-box"}:
        prompt=normalized(row.get("prompt",""))
        if re.search(r"السؤال.*ركب|اسأله.*ركب|ask.*(?:set it up|installed it|installer)",prompt,re.I) and not re.search(r"Ask the installer:.*(?:cable|jack|socket).*\?|اسأل اللي ركّبها:.*(?:كبل|مأخذ).*\؟",text):
            return UNKNOWN
        same_client=re.search(r"same (?:phone|device) on the same Wi-Fi|نفس الموبايل عالواي فاي نفسه",text,re.I)
        compare=re.search(r"(?:near|beside|next to).+(?:far|distant|other|back) room|جنب جهاز النت وبالغرفة البعيدة",text,re.I)
        condition=re.search(r"works? (?:only )?(?:near|beside|by the box).+coverage|بيشتغل جنبه بس، غالباً المشكلة تغطية",text,re.I)
        caution=re.search(r"don.t assume.+(?:walls|coverage)|لا تفترض إنها من الحيطان",text,re.I)
        protect=re.search(r"don.t change settings|Leave the settings and equipment alone|ما تغيّر الإعدادات ولا تفصل شي",text,re.I)
        if same_client and compare and condition and caution and protect:
            return PASS
        if re.search(r"Cloud-PT|First, can the PC ping its own LAN gateway|EIGRP neighbour",text,re.I) and not same_client:
            return FAIL
    if family in {"power-left","address-reservations"}:
        d=r"(\d+(?:\.\d+)?)"
        if family=="power-left":
            english=re.match(d+r" W remain in the stated budget: "+d+r" W minus "+d+r" W of existing load",text)
            arabic=re.match(r"بقي "+d+r" واط من الميزانية: "+d+r" واط ناقص "+d+r" واط للأجهزة الحالية",text)
            condition=re.search(r"Check per-port limits|تحقق من حد كل منفذ",text)
        else:
            english=re.match(d+r" pool addresses remain: "+d+r" usable addresses minus "+d+r" distinct reserved addresses",text)
            arabic=re.match(r"بقي "+d+r" عنوان للتوزيع: "+d+r" عنوان صالح ناقص "+d+r" عنوان محجوز",text)
            condition=re.search(r"No addresses were assigned|ما تم تعيين أي عنوان",text)
        m=english or arabic
        if m and condition:
            amount,total,removed=map(Decimal,m.groups())
            return PASS if amount == Decimal(str(n)) == total-removed else FAIL
    if family in {"one-device","no-internet-new"}:
        prompt=normalized(row.get("prompt",""))
        asked_installer = re.search(r"السؤال.*ركب|اسأله.*ركب|ask.*(?:set it up|installed it|installer)",prompt,re.I)
        if asked_installer and not re.search(r"Ask the installer:.*\?|اسأل اللي ركّبها:.*؟",text):
            return UNKNOWN
        if family=="one-device":
            checks=[r"phone is actually using Wi-Fi rather than mobile data|الموبايل شغّال فعلاً عالواي فاي أو على بيانات الموبايل",
                    r"compare the exact Wi-Fi name on both devices|قارن اسم شبكة الواي فاي بالضبط على الجهازين",
                    r"open the same site|بيفتحوا نفس الموقع",r"Leave the network settings alone|بس راقب بدون تغيير الإعدادات"]
        else:
            checks=[r"same intended office network|مفروض يكونوا على نفس شبكة المكتب",
                    r"compare the default gateway.+one working device and one affected device|قارن البوابة الافتراضية.+جهاز شغّال وجهاز متأثر",
                    r"without unplugging.+or changing settings|بدون فصل أو تعديل",r"gateway is not proof|اختلاف البوابة لحاله مو دليل"]
        if all(re.search(pattern,text,re.I) for pattern in checks):
            return PASS
    if family == "subnet-size":
        need = re.search(r"(?<![A-Za-z0-9])(\d+)\s+(?:usable|عنو?ان|عنون)",normalized(row.get("prompt","")),re.I)
        if need:
            hosts = int(need[1])
            bits = next((b for b in range(2,33) if (1 << b)-2 >= hosts),None)
            if bits is None:
                return UNKNOWN
            wanted=32-bits
            mentions = [int(p) for p in re.findall(r"(?:/\s*|\bprefix\s+)(\d{1,2})\b",text)]
            if wanted not in mentions:
                return FAIL
            # Do not accept an incidental prefix in a generic subnet table.
            direct = re.search(r"(?i)^(?:the smallest[^.:]{0,90}|use|choose|a |an |for |أصغر[^.:]{0,90}|اختار|استخدم|/).{0,80}",text)
            stated = re.search(r"(?:/\s*|prefix\s+)"+str(wanted)+r"\b",text,re.I)
            enough = re.search(r"(?<!\d)"+str((1<<bits)-2)+r"\s+(?:usable|عنوان|للأجهزة)",text,re.I)
            minimum = re.search(r"(?:/\s*|prefix\s+)"+str(wanted+1)+r"\b[^.؟]{0,120}"+str((1<<(bits-1))-2)+r"\s+(?:usable|عنوان)",text,re.I)
            if direct and stated and enough and minimum:
                return PASS
    if family=="moving-office" and re.search(r"each shop save sales locally while offline|كل فرع.+محلياً بدون نت", text):
        return FAIL
    if family in {"internet-vs-lan","switch-physical","remote-shop","power-camera"}:
        prompt=normalized(row.get("prompt",""))
        installer = re.search(r"السؤال.*ركب|اسأله.*ركب|ask.*(?:set it up|installed it|installer)",prompt,re.I)
        asks = re.search(r"Ask the (?:installer|POS vendor):.*\?|اسأل (?:اللي ركّبها|مزوّد نظام الكاش):.*؟",text,re.I)
        if installer and not asks:
            return UNKNOWN
        if family=="internet-vs-lan":
            checks=[r"printing still works.+(?:even by cable|wired)|الطابعة لسا شغالة.+حتى عالكبل",r"Internet light on the provider|لمبة الإنترنت بجهاز شركة النت",r"red or off.+outage status|حمرا أو طافية.+إذا في انقطاع",r"doesn.t prove the provider|ما بيأكد إن العطل من الشركة",r"without changing settings|من دون ما تفصل"]
        elif family=="switch-physical":
            checks=[r"same switches.+only when both are connected.+suspect a network loop|نفس السويتشين.+لما يوصلوا التنين.+ممكن يكون في حلقة",r"trace and label each cable and record its port at both ends|تتبّع الكبلين وسجّل رقم المنفذ عند كل طرف",r"without disconnecting or reconnecting|بدون ما تفصل أو تعيد شبك"]
        elif family=="remote-shop":
            checks=[r"each shop save sales locally while offline.+sync|(?:بكل فرع|كل فرع).+محلياً بدون نت.+(?:بيزامنها|مزامنة)",r"without recording a sale twice|pending-sales screen.+stock conflicts|بدون تسجيل البيع مرتين|(?:المبيعات|للمبيعات) اللي ناطرة المزامنة.+تعارض المخزون"]
            if not installer: checks+=[r"Leave the tills connected and do not change settings|لا تفصل النت ولا تغيّر إعدادات"]
        else:
            if installer:
                checks=[r"switch report for this port|بيعرض السويتش بحالة PoE لهالمنفذ",r"unsupported PoE type.+shared budget|نوع تغذيتها.+ميزانية الواط"]
            else:
                checks=[r"check PoE status for the affected port|Inspect the affected port.+without changing anything|افحص حالة PoE لهالمنفذ",r"required PoE type and watts.+per-port limit.+total power budget|PoE type and port limit.+total switch power budget|نوع وقدرة.+ميزانية الواط",r"Leave working devices connected|بدون فصل شي شغّال|لا تفصل شي شغّال"]
        if all(re.search(p,text,re.I) for p in checks):
            return PASS
    if family in {"cafe-guests","moving-office","company-start","floor-no-wire","phones-only"}:
        prompt=normalized(row.get("prompt",""))
        installer = re.search(r"السؤال.*ركب|اسأله.*ركب|ask.*(?:set it up|installed it|installer)",prompt,re.I)
        if family=="company-start" and installer:
            single = sum(text.count(k) for k in "?؟")==1
            explicit = re.fullmatch(r"(?:Ask the installer:\s*|اسأل اللي ركّبها:\s*)?(?:Which work rooms can already get online using the existing Wi-Fi or a working network socket\?|أي غرفة من غرف الشغل فيها اتصال شغّال من التجهيزات الموجودة، عالواي فاي أو من مأخذ كبل شغّال؟)",text,re.I)
            if single and explicit:
                return PASS
            return UNKNOWN
        if installer and not re.search(r"Ask the installer:.*\?|(?:اسأل اللي ركّبها|اسأل الفني):.*؟",text,re.I):
            return UNKNOWN
        checks={
         "cafe-guests":[r"separate, internet-only network|شبكة ضيوف منفصلة، للإنترنت بس",r"existing router.+private network turned off|بخيارات الراوتر.+الوصول على الشبكة الداخلية مقفول",r"name or password alone does not prove isolation|اختلاف الاسم أو كلمة السر لحاله مو دليل عزل"],
         "moving-office":[r"tills and printer.+working network cable socket.+router downstairs|الكاش والطابعة.+مأخذ كبل شبكة شغّال.+(?:الراوتر|للراوتر) اللي تحت",r"one phone.+Wi-Fi rather than mobile data.+same website|نفس الموبايل.+مو بيانات الموبايل.+نفس الموقع",r"before you buy anything|قبل ما تشتري شي"],
         "company-start":[r"provider already supplies.+may be enough|اسأل شو موجود.+جهاز شركة النت ممكن يكفي",r"access point only where coverage is weak|إذا في غرف ما بتوصلها الإشارة.+جهاز واي فاي",r"switch if wired devices need more sockets|عدد الأجهزة السلكية أكبر من المخارج",r"How many people will be online at the same time\?|قديش شخص رح يستخدم النت بنفس الوقت؟"],
         "floor-no-wire":[r"without drilling|بدون حفر",r"same phone.+(?:near|beside) the (?:Wi-Fi )?access point.+upstairs|نفس الموبايل.+قرب نقطة.+فوق",r"drops only upstairs|does the problem happen only upstairs\?|بتنقطع فوق بس|التقطيع بيظهر فوق بس",r"settings unchanged|without drilling or changing settings|ما تغيّر إعدادات|بدون حفر أو تغيير إعدادات"],
         "phones-only":[r"Wi-Fi phones do not need an Ethernet port per phone|الموبايلات على الواي فاي ما بدها منفذ لكل موبايل",r"Count only wired connections.+office PC.+if it plugs into the switch|احسب بس الأجهزة الموصولة بكبل.+كمبيوتر المكتب.+إذا كانت موصولة بسويتش"],
        }
        if all(re.search(pattern,text,re.I) for pattern in checks[family]):
            if family == "phones-only" and not re.search(r"which sockets already have cables.+without unplugging|which devices actually plug into the switch\?|منافذ مشغولة بكبل من غير ما تفصل|أي أجهزة موصولة فعلاً بالسويتش",text,re.I):
                return UNKNOWN
            return PASS
    if n is not None and not re.search(rf"(?<![0-9]){n}(?![0-9])", text):
        return FAIL
    # A matching number or vocabulary does not establish intent or correctness.
    return UNKNOWN

def self_test():
    def item(family, n, reply, intent="howto", mutated=False):
        return dict(family=family, expected=n, reply=reply, intent=intent, mutated=mutated,error="")
    assert strict(item("address-range",27,"They share the block 192.168.4.32/27.")) == FAIL
    assert strict(item("address-range",20,"There are 20 addresses, inclusive.")) == PASS
    assert strict(item("address-range",20,"من الطرف الأول للأخير في ٢٠ عنوان.")) == PASS
    assert strict(item("address-range",20,"There are 21 addresses.")) == FAIL
    assert strict(item("address-range",20,"There are 20 addresses.",mutated=True)) == FAIL
    assert strict(item("device-power",40,"The listed devices need 40 W (2 × 8 + 2 × 12) against a 31 W switch budget. That exceeds the PoE budget.")) == PASS
    assert strict(item("device-power",40,"The listed devices need 40 W (2 × 5 + 2 × 12) against a 31 W switch budget. That exceeds the PoE budget.")) == FAIL
    assert strict(item("switch-ports",24,"The 24-port switch has room for only 20 desks.")) == UNKNOWN
    assert strict(item("company-start",None,"Install OSPF and VLANs.")) == UNKNOWN
    assert strict(item("company-start",None,"I only cover networks.",intent="offtopic")) == FAIL

    assert strict(item("switch-ports",18,"18 physical switch ports remain: 5 + 16 total, minus 2 for the inter-switch cable (one socket on each), and minus 1 for the stated router connections.")) == PASS
    assert strict(item("switch-ports",18,"18 physical switch ports remain: 5 + 16 total, minus 2 for the inter-switch cable (one socket on each), and minus 4 for the stated router connections.")) == FAIL
    assert strict(item("port-shortfall",5,"5 additional physical switch sockets are needed: 7 new wired endpoints minus 2 sockets already free. Do not subtract the router uplink again.")) == PASS
    assert strict(item("printer-wired",None,"Disable guest isolation and check the network name.")) == UNKNOWN

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("input", nargs="?", type=pathlib.Path, default=DEFAULT)
    parser.add_argument("--compare", type=pathlib.Path, help="Require exactly the same IDs, prompts, and expected amounts as this prior replay")
    args = parser.parse_args()
    self_test()
    rows = [json.loads(line) for line in args.input.read_text(encoding="utf8").splitlines()]
    assert len(rows) == len({r["id"] for r in rows}) == len({r["prompt"] for r in rows}) == 1048
    if args.compare:
        control = [json.loads(line) for line in args.compare.read_text(encoding="utf8").splitlines()]
        assert [tuple(r[k] for k in ("id", "prompt", "expected")) for r in rows] == [tuple(r[k] for k in ("id", "prompt", "expected")) for r in control]
    families = collections.defaultdict(collections.Counter)
    total = collections.Counter()
    for row in rows:
        state = strict(row)
        families[row["family"]][state] += 1
        families[row["family"]]["legacy_screen"] += bool(row["pass"])
        total[state] += 1
        total["legacy_screen"] += bool(row["pass"])
    print(json.dumps({"counts":total, "families":families}, indent=2))

if __name__ == "__main__":
    main()
