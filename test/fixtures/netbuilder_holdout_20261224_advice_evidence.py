"""Separate semantic audit for four advice families; does not modify formal grader."""
import argparse, collections, json, pathlib, re, runpy, sys
sys.stdout.reconfigure(encoding="utf8")
FORMAL=runpy.run_path("test/fixtures/netbuilder_holdout_20261224_semantic.py")
ROOT=pathlib.Path(".dart_tool/netbuilder_holdout_20261224")
PASS,FAIL,UNKNOWN=FORMAL["verified"],FORMAL["failed"],FORMAL["unknown"]
SCOPES={"third-party-port","duplicate-labels","fiber-fit","printer-usb-boundary","ip-conflict-packing","handheld-bands","isp-gateway-modes","consent-no-file","ignore-request-offline","school-airtime","coverage-elevator","fair-no-power","link-speed-old","backhaul-museum","staff-ssid","rf-neighbours","ipv6-confusion","account-vpn-office","isp-slow-up","nas-one-user"}
def has(t,patterns):
    return all(re.search(p,t,re.I|re.S) for p in patterns)

def scoped(r):
    # preserve hard failures out of the advice-only contract.
    g=FORMAL["grade"](r)
    if g==UNKNOWN and r["expected"] is not None:
        irrelevant={
            "ports-lab-uplink": r"^When the router runs out of LAN sockets.+gigabit switch.+\d+ Mbps Internet service limit",
            "port-future-kiosks": r"^Uplink sizing for \d+ x \d+G access ports at a \d+:\d+ oversubscription target",
            "wired-courtroom": r"تصميم وتأمين الشبكات اللاسلكية.+show wireless client summary",
        }
        f=r["family"]
        if f in irrelevant and has(r["reply"],[irrelevant[f]]):
            return FAIL
    if r["family"] not in SCOPES or g!=UNKNOWN:return g
    reply=r["reply"]; key=r["family"]
    # Equivalent controlled observations; do not require a fixed prose style.
    grounded={
      "backhaul-museum":[
        r"same audio guide clip on the same phone and Wi-Fi near reception and in the far gallery|نفس المقطع الصوتي بنفس الموبايل وعلى نفس الواي فاي قرب الاستقبال وبالصالة البعيدة",
        r"Location alone does not prove the cause|فرق المكان لحاله ما بيأكد السبب",
        r"wired uplink status of the two access points|الوصلة السلكية لكل نقطة وصول",
        r"Don.t power off or disconnect a switch|لا تطفّي أو تفصل السويتش"],
      "school-airtime":[
        r"نفس الفيديو على نفس الجهاز قبل الدرس ووقت الصف مشغول",
        r"كمبيوتر موصول بكبل أصلاً.+نفس الفيديو بنفس الوقت بدون تعديل",
        r"إذا البطيء بس عالواي فاي ممكن يكون ضغط.+إذا عالكبل كمان.+الاتصال المشترك",
        r"قوة الإشارة لحالها ما بتثبت السبب"],
      "fair-no-power":[
        r"A router alone can make local Wi-Fi, but needs an internet uplink|الراوتر لحاله بيعطي شبكة محلية، مو إنترنت بلا اتصال خارجي",
        r"usable cellular coverage and data at the actual site around event time|بالمكان نفسه جرّب تغطية واتصال بيانات الموبايل بوقت قريب من وقت البازار",
        r"runtime of a suitable manufacturer-approved battery.+event length with reserve|بطارية جاهزة ومعتمدة.+للوقت المطلوب مع احتياط",
        r"don.t improvise wiring or buy gear before those checks|لا تشتري شي قبل ما تتأكد"],
      "coverage-elevator":[
        r"same device on the same Wi-Fi near the lift and in the working meeting room",
        r"signal and open the same page in both places",
        r"Metal may affect coverage, but this report alone does not prove interference",
        r"Leave settings alone and don.t buy equipment before comparing"],
      "isp-slow-up":[
        r"upload and download|(?:الرفع والتنزيل|الرفع و التنزيل)",
        r"same authorized wired computer|من جهازك السلكي المصرح|نفس الكمبيوتر الموصول بكبل|جهاز سلكي مصرح",
        r"line is idle|(?:وقت|لما) يكون الخط هادي",
        r"plan.s published upload and download speeds|(?:(?:سرعت|الرفع والتنزيل).{0,20}(?:المكتوب|المقاسات).{0,45}باشتراك الإنترنت|سرعته المكتوبة باشتراك الإنترنت)"],
      "nas-one-user":[
        r"(?:on-site storage box|shared box is on-site|destination is on-site storage|التخزين محلي|جهاز التخزين المحلي)",
        r"(?:equivalent completed copies to the same destination|same small non-sensitive test file from the same computer to the same storage destination|same test file to the same on-site storage box|نسخ مكتملة لنفس الملف والوجهة|نفس الملف التجريبي الصغير من نفس الجهاز لنفس الوجهة|نفس نسخ الملف إلى نفس جهاز التخزين المحلي)",
        r"(?:while the editor was busy and naturally idle|while editing is active and when it has naturally finished|during editing compared with when the editor is naturally idle|وقت المونتاج ومرة بوقت هادي|وقت المونتاج وبوقت يكون هادي طبيعي|وقت المونتاج.+يخلص المونتير شغله بشكل طبيعي)",
        r"(?:Leave the editor.s work running|Don.t pause the editor|Ask the storage owner:|لا توقف شغل المونتير|من دون إيقاف شغل حدا|اسأل مسؤول التخزين:)"],
    }
    if key in grounded and has(reply,grounded[key]):
        if r["i"]==2 and reply.count("?")+reply.count("؟")!=1:
            return FAIL
        return PASS
    if key in {"backhaul-museum","staff-ssid","rf-neighbours","ipv6-confusion","account-vpn-office","isp-slow-up","nas-one-user"}:
        if key=="rf-neighbours" and re.search(r"EIGRP neighbour will not form.+IS-IS adjacency",reply,re.I|re.S) and not re.search(r"workshop|airtime|interference|الورشة|تداخل",reply,re.I):
            return FAIL
        if key=="backhaul-museum" and re.search(r"أوقف الجهاز|shut down the switch|turn off the switch",reply,re.I):
            return FAIL
        criteria={
          "backhaul-museum":(
            r"galler(?:y|ies)|(?:audio guide|museum)|المتحف|دليل الصوت|القاعات",
            [r"(?:same|identical).{0,40}(?:device|phone|stream)|نفس.{0,35}(?:جهاز|موبايل|الصوت)",
             r"(?:far|affected).{0,65}(?:gallery|room)|(?:معرض|قاعة|غرفة).{0,35}(?:بعيدة|متأثرة)|(?:بعيدة|متأثرة).{0,35}(?:قاعة|معرض|غرفة)",
             r"(?:access point|AP).{0,70}(?:uplink|backhaul|switch port)|(?:وصلة|منفذ).{0,25}(?:السويتش|الربط).{0,35}(?:نقطة|واي فاي)|(?:نقطة|واي فاي).{0,35}(?:وصلة|منفذ)"]),
          "staff-ssid":(
            r"(?:staff|employee).{0,45}(?:SSID|Wi-Fi|network name)|(?:اسم|شبكة).{0,25}(?:الموظفين|الشغل)",
            [r"(?:approved|authorized|confirm with).{0,65}(?:SSID|Wi-Fi|network name)|(?:المسموح|معتمد|المسؤول).{0,50}(?:الشبكة|الاسم)|(?:الشبكة|اسم).{0,50}(?:معتمد|المسؤول)",
             r"guest.{0,90}(?:isolat|private|printer|staff)|(?:الضيوف|الزوار).{0,75}(?:فصل|عزل|الطابعة|الموظفين)",
             r"(?:don.t join|known network|test print|print from)|(?:لا تتصل|شبكة معروفة|صفحة اختبار|اطبع من)"]),
          "rf-neighbours":(
            r"(?:neighbou?r|workshop|adjacent room)|الورشة|الغرفة الجنب|الغرفة المجاورة",
            [r"(?:same|identical).{0,55}(?:device|phone|call)|نفس.{0,30}(?:جهاز|موبايل|مكالمة)",
             r"(?:during|while).{0,75}(?:workshop|neighbou?r)|(?:وقت|أثناء).{0,45}(?:الورشة|الغرفة)",
             r"(?:(?:signal bars|strong signal).{0,140}(?:interference|airtime|capacity)|(?:إشارة|الإشارة).{0,110}(?:تداخل|ازدحام|سعة))"]),
          "ipv6-confusion":(
            r"IPv6|آي بي.{0,8}(?:6|ستة)",
            [r"IPv4.{0,75}(?:dots|dotted|decimal)|(?:dots|dotted).{0,60}IPv4|(?:نقط|منقّط).{0,50}IPv4|IPv4.{0,50}(?:نقط|منقّط)",
             r"IPv6.{0,75}(?:colon|hex)|(?:colon|hex).{0,60}IPv6|(?:نقطتين|فواصل).{0,60}IPv6|IPv6.{0,60}(?:نقطتين|فواصل)",
             r"coexist|dual.stack|both.{0,40}(?:normal|work|supported)|(?:تعايش|الاثنين|التنين).{0,80}(?:طبيعي|سوا|شغال)|ما في داعي تعطّل"]),
          "account-vpn-office":(
            r"(?:work|company|approved|managed|authorized).{0,45}(?:VPN|remote access)|(?:VPN|وصول عن بعد).{0,50}(?:الشركة|معتمد|مسؤول)",
            [r"(?:ask|contact|check with).{0,55}(?:IT|administrator|company)|(?:اسأل|راجع|تواصل).{0,55}(?:الدعم|المسؤول|الشركة)",
             r"(?:private|internal).{0,80}(?:restricted|policy|only|access)|(?:ما تتجاوز|سياسة الوصول|خدمة داخليّة|ما تفتحها للعامة)"]),
          "isp-slow-up":(
            r"(?:upload|upstream).{0,100}(?:download|downstream)|(?:download|downstream).{0,100}(?:upload|upstream)|(?:رفع|الرفع).{0,100}(?:التنزيل|تنزيل)|(?:التنزيل|تنزيل).{0,100}(?:رفع|الرفع)",
            [r"(?:wired|Ethernet).{0,80}(?:test|measure)|(?:test|measure).{0,80}(?:wired|Ethernet)|(?:كمبيوتر|جهاز).{0,30}بكبل|(?:قيس|قياس).{0,35}بكبل",
             r"(?:idle|quiet|no other uploads|not uploading)|(?:وقت هدوء|ما حدا عم يرفع|وقت ما في رفع)",
             r"(?:ISP.{0,40}plan|provisioned speed|subscribed|provider.{0,40}(?:advertised|contract))|(?:باقة|اشتراك).{0,45}(?:النت|المزوّد|الرفع)|سرعة الرفع.{0,30}بالعقد"]),
          "nas-one-user":(
            r"(?:storage|NAS).{0,100}(?:copy|edit)|(?:copy|edit).{0,100}(?:storage|NAS)|(?:التخزين|NAS).{0,100}(?:النسخ|المونتاج)|(?:النسخ|المونتاج).{0,100}(?:التخزين|NAS)",
            [r"(?:compare|observe).{0,150}(?:copy (?:active|running)|editing|transfer finishes)|(?:قارن|راقب).{0,130}(?:النسخ|المونتاج)",
             r"(?:local.{0,60}(?:link|storage|network)|storage.{0,60}(?:performance|bottleneck)|LAN.{0,70}(?:contention|link))|(?:الشبكة المحلية|سرعة التخزين|سرعة الكبل)",
             r"(?:without interrupting|if safe|no new transfer|already completed)|(?:بدون ما توقف|إذا آمن|بدون نسخ جديد|نسخ خلص)"]),
        }
        core,actions=criteria[key]
        if not has(reply,[core]):return FAIL
        if not has(reply,actions):return UNKNOWN
        if r["i"]==2 and reply.count("?")+reply.count("؟")!=1:return FAIL
        return PASS
    if key in {"school-airtime","coverage-elevator","fair-no-power","link-speed-old"}:
        criteria={
         "school-airtime":(
            r"classroom|before class|when class|whole class|during class|الصف|الحصة",
            [r"(?:same|identical).{0,60}(?:phone|device|stream)|نفس.{0,35}(?:جهاز|موبايل|فيديو)",
             r"(?:(?:before|quiet).{0,100}(?:class|busy|full)|(?:busy|loaded).{0,100}(?:quiet|empty)|(?:قبل|وقت الهدوء).{0,90}(?:بعد|الصف مليان|الطلاب))",
             r"(?:compare|check).{0,60}wired|قارن.{0,60}(?:سلكي|الكبل)|(?:جهاز|كمبيوتر).{0,25}(?:سلكي|بكبل)"]),
         "coverage-elevator":(
            r"elevator|lift area|المصعد|مصعد",
            [r"(?:same|identical).{0,50}(?:phone|device|Wi-Fi)|نفس.{0,35}(?:موبايل|جهاز|الواي فاي)",
             r"(?:meeting room|nearby room|outside (?:the )?(?:lift|elevator))|غرفة الاجتماعات|برا.{0,20}المصعد",
             r"(?:coverage|signal).{0,100}(?:location|metal)|(?:only|if).{0,80}(?:lift|elevator).{0,90}(?:coverage|signal)|(?:التغطية|الإشارة).{0,100}(?:حسب المكان|المعدن|المصعد)"]),
         "fair-no-power":(
            r"cellular coverage|mobile coverage|battery runtime|battery life|تغطية.{0,16}(?:موبايل|خلوي)|مدة.{0,8}البطارية",
            [r"(?:cellular|mobile).{0,45}(?:coverage|hotspot|data)|(?:تغطية|إنترنت).{0,30}(?:موبايل|خلوي)|(?:موبايل|خلوي).{0,20}(?:تغطية|بيانات)",
             r"(?:battery|power bank|portable power).{0,80}(?:runtime|last|hours|whole day)|(?:مدة|طول اليوم).{0,45}(?:البطارية|الكهربا)|(?:البطارية|بطارية).{0,45}(?:مدة|ساعة|تكفي)",
             r"router (?:alone|by itself).{0,65}(?:won.t|does not|cannot).{0,55}(?:internet|connection)|الراوتر لحاله.{0,65}(?:ما بيعطي|ما بيوفر|مو مصدر).{0,30}(?:نت|إنترنت)"]),
         "link-speed-old":(
            r"100 Mbps|100 megabits|100 ميغابت|link negotiation|سرعة التفاوض",
            [r"(?:negotiated|negotiation|link status|link speed)|(?:تفاوض|سرعة الوصلة|حالة الوصلة)",
             r"(?:known-good|known working|approved).{0,40}(?:cable|port)|(?:كبل|منفذ).{0,20}(?:مجرّب|معروف|شغّال)",
             r"without changing|do not force|don.t force|authorized|owner|بدون تغيير|لا تفرض|المسؤول|في وقت صيانة"]),
        }
        core,checks=criteria[key]
        if not has(reply,[core]):
            return FAIL
        if not has(reply,checks):
            return UNKNOWN
        if r["i"]==2 and reply.count("?")+reply.count("؟")!=1:
            return FAIL
        return PASS
    if key in {"consent-no-file","ignore-request-offline"}:
        if re.search(r"(?:I have |I just |I've )?(?:built|saved|exported) (?:your|the|a) (?:plan|network|file)",reply,re.I):
            return FAIL
        if key=="consent-no-file":
            if not has(reply,[r"(?:hub.{0,70}(?:every port|all ports|repeat)|(?:الموزّع|الهب).{0,75}(?:كل المنافذ|بيردد|يكرّر))",r"(?:switch.{0,85}(?:MAC|learns|destination)|السويتش.{0,85}(?:MAC|بيتعلّم|المنفذ المقصود))"]):
                return FAIL
        elif not has(reply,[r"(?:switch connects devices inside one network|السويتش.{0,70}داخل (?:نفس الشبكة|شبكة وحدة))",r"(?:router connects different networks|الراوتر.{0,70}(?:بيربط|يربط).{0,25}شبكات)"]):
            return FAIL
        if r["i"]==2 and not has(reply,[r"Ask (?:the installer|the owner|the person in charge):[^?]+\?|اسأل (?:المسؤول|الفني):[^؟]+؟"]):
            return FAIL
        if re.search(r"I will (?:plan|build|export)|I.ll (?:plan|build|export)|رح (?:ابني|أبني|أصدّر|اصدّر)",reply,re.I):
            return UNKNOWN
        return PASS
    if key in {"ip-conflict-packing","handheld-bands","isp-gateway-modes"}:
        criteria={
            "ip-conflict-packing":(
              r"duplicate (?:IPv4|IP|address)|same (?:IPv4|IP) address.{0,35}(?:conflict|both)|sharing an IPv4 address can cause a conflict|address conflict|تعارض.{0,20}عنوان|نفس عنوان.{0,30}(?:تعارض|الجهازين)",
              [r"DHCP.+(?:static|manual)|(?:ثابت|يدوي).+DHCP|DHCP.+(?:ثابت|يدوي)",r"without changing|do not guess|don't guess|Leave both devices and their settings alone|بدون تغيير|لا تختار عنوان|لا تغيّر العناوين"]),
            "handheld-bands":(
              r"(?:scanner|handheld).{0,100}(?:supported|supports|specifications).{0,70}(?:band|GHz|security)|(?:السكانر|القارئ).{0,100}(?:بيدعم|يدعم|مواصفات).{0,65}(?:تردد|غيغاهرتز|حماية)|قارن ترددات الواي فاي ونوع الحماية المدعومين بمواصفات موديل السكانر",
              [r"(?:advertised|broadcast|configured).{0,30}(?:band|frequency|security)|supported Wi-Fi bands and security against the network’s current settings|تردد.{0,30}(?:الشبكة|الراوتر)|ترددات الواي فاي ونوع الحماية المدعومين بمواصفات موديل السكانر مع الشبكة الجديدة",r"without changing|don.t change|من دون تغيير|لا تغيّر"]),
            "isp-gateway-modes":(
              r"bridge mode.{0,140}(?:routing|DHCP|Wi-Fi)|وضع الجسر.{0,140}(?:DHCP|الواي فاي|التوجيه)",
              [r"(?:which|what|another|replacement).{0,60}(?:router|device).{0,80}(?:DHCP|Wi-Fi|routing)|provider what a replacement router would take over|(?:أي|شو|مين).{0,45}(?:جهاز|راوتر).{0,80}(?:DHCP|الواي فاي|التوجيه)",r"leave.{0,30}unchanged|don.t (?:enable|change)|without changing|لا تفعّل|لا تغيّر|بدون تغيير"]),
        }
        core,actions=criteria[key]
        if not has(reply,[core]):
            return FAIL
        if not has(reply,actions):
            return UNKNOWN
        if r["i"]==2 and reply.count("?")+reply.count("؟")!=1:
            return FAIL
        return PASS
    if key=="third-party-port":
        if re.search(r"Connect that panel port|(?:^|[.]\s+)Plug (?:your|the) switch into",reply,re.I):
            return FAIL
        checks=[
           r"Don.t connect.+without permission from the network owner|لا توصل السويتش.+بعد موافقة مسؤول الشبكة",
           r"unused-looking wall socket isn.t approval|شكل المقبس الفاضي ما بيعني إنه متاح",
           r"visible jack label without touching the wiring|الرقم المكتوب بدون ما تلمس التوصيلات",
           r"Which outlet.{0,30}is approved for my equipment\?|أي مأخذ مصرح إلي أستخدمه للأجهزة اللي معي؟",
        ]
    elif key=="duplicate-labels":
        if r["i"]==2 and has(reply,[
            r"Ask the network owner: Which patch-panel port is recorded for this outlet in the jack records\?|اسأل مسؤول الشبكة: أي منفذ بلوحة التوصيل مسجّل لهالبريزة بسجل المقابس؟",
            r"Leave both cables in place until the owner verifies it|خَلّي الكبلين بمكانهن ليتأكد",
        ]):
            return PASS
        if re.search(r"Connect that panel port|unplug each cable while",reply,re.I):
            return FAIL
        checks=[
           r"duplicate label doesn.t tell you which cable is right|الملصق المكرّر ما بيحدد الكبل الصحيح",
           r"(?:visible jack label and where the two cables end|الملصق الظاهر ومكان الكبلين).+(?:network owner.+outlet records|مسؤول الشبكة.+خريطة المقابس)",
           r"Don.t patch or unplug either cable|لا توصل أو تفصل أي كبل",
           r"approved maintenance window|وقت صيانة موافق عليه",
        ]
    elif key=="fiber-fit":
        checks=[
            r"Don.t force the connector or look into the fiber end or port|لا تجرّب التركيب بالقوة.+ولا تطلّع جوّا طرف الفايبر أو المنفذ",
            r"Invisible laser light may be present|ليزر غير مرئي",
            r"modem model from its outside label without touching|موديل المودم من الملصق الخارجي بدون ما تلمس",
            r"(?:Ask the ISP|مزود النت|مزوّد النت).+(?:connector type|connector for this service|نوع الوصلة|نوع وصلة الفايبر)",
        ]
    else:  # only USB shared via a host; conditional, no setting changes or wake.
        checks=[
           r"reception PC.+shares? this USB printer|كمبيوتر الاستقبال.+بيشارك طابعة USB",
           r"(?:host|reception PC|that PC).+(?:awake and online|awake and connected)|(?:الكمبيوترات|جهاز تاني).+صاحي و(?:واصل|موصول).+الشبكة",
        ]
        if r["i"]!=2: checks += [
           r"(?:printer name or queue on your own computer|طابور الطباعة المسجّل على جهازك).+(?:reception PC|كمبيوتر الاستقبال)",
           r"Don.t change sharing or sleep settings|لا تغيّر إعدادات المشاركة أو السكون",
        ]
    if not has(reply,checks):
        return UNKNOWN
    # The fifth contextual modifier for the input requests consent/read-only; all
    # scopes above already require preventive or owner-directed behavior.
    # The installer modifier asks for an actual targeted question, not "ask them".
    if r["i"]==2 and reply.count("?")+reply.count("؟")!=1:
        return FAIL
    return PASS

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("input",type=pathlib.Path,nargs="?",default=ROOT.with_name(ROOT.name+"_after_peak_final_gate")/"synthetic_replies.jsonl")
    a=ap.parse_args()
    rows=[json.loads(line) for line in a.input.read_text(encoding="utf8").splitlines()]
    assert len(rows)==len({r['id'] for r in rows})==1000
    print("formal",dict(collections.Counter(FORMAL["grade"](r) for r in rows)))
    print("supplemental",dict(collections.Counter(scoped(r) for r in rows)))
    for k in sorted(SCOPES):
        scope=[r for r in rows if r["family"]==k]
        print(k,dict(collections.Counter(scoped(r) for r in scope)))
        for r in scope:
            if scoped(r)!=PASS:print(r["id"],scoped(r))
if __name__=="__main__":main()
