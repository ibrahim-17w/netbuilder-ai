"""Independent offline acceptance of the immutable Dec 25 advanced set.

Validates the arithmetic/categories from task operands and checks the conclusion,
units, material qualifications, and unchanged/no-action intent. The old
triage screen is unchanged; this second check does not reuse its loose labels.
"""
from collections import Counter
from decimal import Decimal as D
from hashlib import sha256
from pathlib import Path
import json
import re
import sys
import unicodedata

sys.stdout.reconfigure(encoding="utf-8")
ROOT = Path(".dart_tool/netbuilder_advanced_alt1000")
LIVE = Path(".dart_tool/netbuilder_advanced_alt1000_live_acceptance")
FIXTURE_SHA = "16d410b09bbc06dc62eebde9b1f04d80c0ad0e64b4273919fd7e49864ca5a9e7"
def load(path):
    return json.loads(path.read_text(encoding="utf-8"))

def numbers(text):
    text = "".join(str(unicodedata.decimal(c)) if c.isdecimal() else c for c in text)
    return [D(s) for s in re.findall(r"(?<![a-zA-Z0-9])\d+(?:\.\d+)?", text)]

def both(a,b, one="A", two="B", joint="AB"):
    return joint if a and b else one if a else two if b else "neither"

def oracle(f, v):
    a,b,*rest=v
    c,d,e,fv=(rest+[None]*4)[:4]
    if f=="ipv6-site-capacity":
        child = c if c is not None else D(64)
        return max(0,(1 << int(child-a))-b)
    if f=="vlsm-gateway-capacity":return max(0,(1 << int(32-a))-3-b)
    if f=="single-flow-window":return a*8/b
    if f=="voice-uplink":return a*b
    if f=="weekly-usage-cap":return max(0,a-b-c)
    if f=="parallel-disk-cap":return min(a+b,c)*d
    if f=="frame-overhead-rate":return a*b
    if f=="uplink-payback":return a/(c-b)
    if f=="post-failure-cap":return max(0,b-a)
    if f=="parallel-failover-proposal":return min(b,c)
    if f=="mac-table-headroom":return max(0,a-b)
    if f=="dedicated-power-margin":return (a*60)//(b+c)
    if f=="distinct-broadcast-count":return a*b+(c if c is not None else 1)
    if f=="observed-uptime":return a*60-b
    if f=="propagation-half":return (a-b)/2
    if f=="switch-capacity-ceiling":return (b+a-1)//a
    if f=="access-port-vs-demand":return max(0,b+c+1-d)
    if f=="asymmetric-budget":return both(c<=a and d<=b,e<=a and fv<=b)
    if f=="loss-threshold-evidence":return both(a*100/b>e,c*100/d>e,"wired","wireless","wired wireless")
    if f=="backup-change-window":return max(0,b+c+d-a)
    if f=="recovery-goal-diagnosis":return both(c>a,d>b,"RPO","RTO","RPO RTO")
    if f=="power-class-vs-total":return both(max(rest)>a,sum(rest)>b,"per-port","overall","per-port overall")
    if f=="uplink-medium-feasible":return both(a<=b,a<=c,"copper","optical","copper optical")
    if f=="wifi-channel-width":return both(d<a or b<c,fv<a or b<e)
    if f=="latency-jitter-review":return max(v)-min(v)
    raise AssertionError(f)

num_prefix = {
    "voice-uplink": ("Reserve {n} kbps upstream.","الرفع المطلوب: {n} كيلوبت بالثانية."),
    "weekly-usage-cap": ("{n} GB remaining.","المتبقي: {n} غيغابايت."),
    "parallel-disk-cap": ("{n} MB reach disk.","يصل للقرص: {n} ميغابايت."),
    "frame-overhead-rate": ("{n} overhead bytes per second.","الترويسات: {n} بايت بالثانية."),
    "uplink-payback": ("The queue empties in {n} seconds.","الصف بيفضى خلال {n} ثانية."),
    "post-failure-cap": ("Defer {n} Mbps.","التأجيل المطلوب: {n} ميغابت"),
    "parallel-failover-proposal": ("Worst case: {n} links survive.","بأسوأ حالة بيضل {n} خط"),
    "mac-table-headroom": ("Headroom: {n} additional MAC {entry}.","المتاح: {n} عنوان MAC إضافي."),
    "dedicated-power-margin": ("Runtime: {n} whole minutes.","وقت التشغيل: {n} دقيقة كاملة."),
    "distinct-broadcast-count": ("Total: {n} broadcast domains.","العدد: {n} نطاق بث."),
    "observed-uptime": ("Observed uptime: {n} minutes.","وقت التشغيل المرصود: {n} دقيقة."),
    "propagation-half": ("One-way propagation: {n} ms.","زمن الانتشار باتجاه واحد: {n} ملي ثانية."),
    "switch-capacity-ceiling": ("Minimum: {n} switches.","الحد الأدنى: {n} سويتش."),
    "access-port-vs-demand": ("Port shortfall: {n}.","نقص المنافذ: {n}."),
    "backup-change-window": ("Planned shortfall: {n} minutes.","النقص المخطّط: {n} دقيقة."),
    "latency-jitter-review": ("Observed latency range: {n} ms.","مدى التأخير المقاس: {n} ملي ثانية."),
}
category_prefix = {
    "asymmetric-budget": {
        "A":("Only path A meets both limits.","المسار A فقط بيحقق الشرطين."),
        "B":("Only path B meets both limits.","المسار B فقط بيحقق الشرطين."),
        "AB":("Both paths meet both limits.","المسارين بيحققوا الشرطين."),
        "neither":("Neither path meets both limits.","ولا مسار بيحقق الشرطين."),
    },
    "loss-threshold-evidence": {
        "wired":("Only wired is above the cutoff.","السلك بس فوق العتبة."),
        "wireless":("Only Wi-Fi is above the cutoff.","الواي فاي بس فوق العتبة."),
        "wired wireless":("Both are above the cutoff.","القياسين فوق العتبة."),
        "neither":("Neither is above the cutoff.","ولا قياس فوق العتبة."),
    },
    "recovery-goal-diagnosis": {
        "RPO":("RPO missed; RTO met.","هدف RPO ما تحقق، وهدف RTO تحقق."),
        "RTO":("RPO met; RTO missed.","هدف RPO تحقق، وهدف RTO ما تحقق."),
        "RPO RTO":("Both objectives missed.","ولا هدف تحقق."),
        "neither":("Both objectives met.","الهدفين تحققوا."),
    },
    "power-class-vs-total": {
        "per-port":("Only the per-port limit fails.","بس حد المنفذ بينكسر."),
        "overall":("Only the total limit fails.","بس الحد الإجمالي بينكسر."),
        "per-port overall":("Both limits fail.","الحدين بينكسروا."),
        "neither":("Neither limit fails.","ما بينكسر ولا حد."),
    },
    "uplink-medium-feasible": {
        "copper":("Eligible media: copper.","الوسائط المناسبة: النحاس."),
        "optical":("Eligible media: optical.","الوسائط المناسبة: الألياف الضوئية."),
        "copper optical":("Eligible media: copper and optical.","الوسائط المناسبة: النحاس والألياف الضوئية."),
        "neither":("Eligible media: neither.","الوسائط المناسبة: لا واحد منهما."),
    },
    "wifi-channel-width": {
        "A":("Non-overlapping candidates: A.","المجالات غير المتداخلة: A."),
        "B":("Non-overlapping candidates: B.","المجالات غير المتداخلة: B."),
        "AB":("Non-overlapping candidates: A and B.","المجالات غير المتداخلة: A وB."),
        "neither":("Non-overlapping candidates: neither.","المجالات غير المتداخلة: لا واحد منهما."),
    },
}
qualified = {
    "voice-uplink": ("downstream traffic is not added","لا نضيف حركة التنزيل"),
    "weekly-usage-cap": ("non-overlapping","بدون عد مزدوج"),
    "parallel-disk-cap": ("the lower rate","نستخدم الأقل"),
    "frame-overhead-rate": ("payload is excluded","بدون الحمولة"),
    "uplink-payback": ("net drain","التصريف الصافي"),
    "mac-table-headroom": ("no credit for aging","دون افتراض"),
    "dedicated-power-margin": ("constant load","ثبات الحمل"),
    "distinct-broadcast-count": ("none span floors","ولا تمتد هذه الشبكات بين الطوابق"),
    "observed-uptime": ("only the observed window","خلال فترة الرصد فقط"),
    "propagation-half": ("halve the remainder","منقسم الباقي على 2"),
    "switch-capacity-ceiling": ("uplink was reserved","الوصلة محسوبة مسبقاً"),
    "loss-threshold-evidence": ("does not establish a cause","ما بيثبت السبب"),
    "backup-change-window": ("not a guarantee","مو ضمان"),
    "recovery-goal-diagnosis": ("not measured data loss","مو قياس لفقد البيانات الفعلي"),
    "uplink-medium-feasible": ("distance only","المسافة فقط"),
    "wifi-channel-width": ("shared boundary frequency","تردد طرفي واحد"),
    "latency-jitter-review": ("does not establish the cause","لا يثبت السبب"),
}
def grade(r, operands):
    t=r["reply"].strip()
    f,n,i=r["family"],r["expected"],r["lang"]=="ar"
    if r["error"] or not t:return "execution_error"
    if r["mutated"] or r["intent"]!="howto":return "wrong_intent_or_mutation"
    if f in num_prefix:
        head=num_prefix[f][i].format(n=n,entry="entry" if n==1 else "entries")
        if not t.startswith(head):return "wrong_number_or_unit_or_scope"
    elif f in category_prefix:
        if not t.startswith(category_prefix[f][n][i]):return "wrong_conclusion"
    elif f=="single-flow-window":
        amount=f"**{n} {'ميغابت/ثانية' if i else 'Mbps'}**"
        cap="ليس سرعة مضمونة" if i else "not guaranteed throughput"
        if amount not in t or cap not in t:return "wrong_rate_or_missing_limit"
    elif f in {"ipv6-site-capacity","vlsm-gateway-capacity"}:
        head=f"{'بقي' if i else 'Remaining'} {n} "
        if not (t.startswith(head) or (n==0 and t.startswith(head[:-1]+":"))):return "wrong_address_capacity"
        requirement=("/64" if f=="ipv6-site-capacity" else "عنوان" if i else "addresses")
        if requirement not in t:return "wrong_address_unit"
        if f=="ipv6-site-capacity" and operands[1] > (1 << int(operands[2]-operands[0])):
            if not re.search(r"(?:short|ناقصك)(?: by|ك)? \d+",t):return "missing_overcapacity_warning"
    else:return "ungraded_family"
    if f in qualified and qualified[f][i].casefold() not in t.casefold():return "missing_material_qualification"
    if f=="parallel-failover-proposal":
        required=operands[0]
        fit=n>=required
        if r["condition"]!=("feasible" if fit else "infeasible"):raise AssertionError(r["id"])
        if (("الشرط متحقق." if i else "Requirement met.") if fit else ("الشرط مو متحقق." if i else "Requirement not met.")) not in t:
            return "wrong_feasibility_conclusion"
    if f=="backup-change-window":
        rem=operands[0]-sum(operands[1:])
        marker=(("ما بيكفي." if i else "It does not fit.") if rem<0 else ("بالضبط" if i else "fits exactly") if rem==0 else ("بيضل" if i else "minutes spare."))
        if marker not in t:return "missing_schedule_conclusion"
    if f=="access-port-vs-demand":
        for token in ("1.","2.","3.", "واي فاي فقط" if i else "Wi-Fi-only"):
            if token not in t:return "missing_numbered_wired_port_proposal"
        rem=operands[3]-sum(operands[1:3])-1
        marker=(("ما بيكفي." if i else "It does not fit.") if rem<0 else ("بيكفي بالضبط." if i else "It fits exactly.") if rem==0 else ("بيكفي وبيضل" if i else "spare ports."))
        if marker not in t:return "wrong_port_fit"
    return "verified"

def main():
    f=ROOT/"fixture.json"
    assert sha256(f.read_bytes()).hexdigest()==FIXTURE_SHA
    frozen=load(f)
    assert len(frozen)==len({x["id"] for x in frozen})==len({x["prompt"] for x in frozen})==1000
    assert Counter((x["family"],x["lang"],x["style"]) for x in frozen)=={
        (k,l,s):10 for k in {x["family"] for x in frozen} for l in ("en","ar") for s in ("clean","typo")
    }
    reference={(r["family"],r["i"]):numbers(r["prompt"]) for r in frozen if r["lang"]=="en" and r["style"]=="clean"}
    result=Path(sys.argv[1]) if len(sys.argv)>1 else LIVE
    replies=[json.loads(l) for l in (result/"synthetic_replies.jsonl").read_text(encoding="utf-8").splitlines()]
    assert len(replies)==len(frozen)
    assert [{k:r[k] for k in frozen[0]} for r in replies]==frozen
    score=Counter()
    details=Counter()
    for r in replies:
        f=r["family"]
        v=reference[f,r["i"]]
        correct=oracle(f,v)
        expected=r["expected"]
        assert correct==(D(str(expected)) if isinstance(expected,(int,float)) else expected),(r["id"],correct,expected)
        st=grade(r,v)
        score[st]+=1
        details[f,st]+=1
        if st!="verified":
            print("MISS",r["id"],st,repr(r["reply"][:330]))
    print("Total:",dict(score))
    for f in sorted({r["family"] for r in frozen}):
        print(f,{k:v for (family,k),v in sorted(details.items()) if family==f})
    return 0 if score=={"verified":1000} else 1

if __name__=="__main__":
    sys.exit(main())
