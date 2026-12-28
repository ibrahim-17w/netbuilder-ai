import argparse, collections, decimal, json, pathlib, re, runpy, sys
sys.stdout.reconfigure(encoding="utf8")
p=pathlib.Path(".dart_tool/netbuilder_holdout_20261224")
base=runpy.run_path("test/fixtures/netbuilder_mass_20261224_semantic.py")
strict=base["strict"]; normalized=base["normalized"]
verified,failed,unknown=base["PASS"],base["FAIL"],base["UNKNOWN"]
mapping={
"ipv4-free-factory":"address-reservations","camera-stadium":"camera-bandwidth",
"file-lecture":"link-transfer","wired-training":"growth-budget",
"ports-lab-uplink":"switch-ports","port-future-kiosks":"port-shortfall",
"desk-insurance-rooms":"desks-per-room","poe-museum-spare":"power-left",
"poe-campsite-budget":"device-power","range-wildlife":"address-range",
"prefix-catering":"subnet-size","shared-night-counters":"shared-shifts",
"wired-courtroom":"wireless-vs-wired",
}
def grade(r):
 t=normalized(r["reply"]).strip()
 if not t or r["error"] or r["mutated"]:return failed
 if r["intent"]=="offtopic":return failed
 f=r["family"]; n=r["expected"]
 if f in mapping:
  if f=="prefix-catering":
   # The original CIDR scorer checks exact usable-host count, minimal prefix and smaller-block capacity.
   # This new fixture supplies a numeric prefix plus independent requested-host operand.
   need=r["operands"][0]
   oneline=t.splitlines()[0]
   pref=re.match(r"^/(?P<actual>\d{1,2})\b",oneline)
   if not pref:return failed if not re.search(rf"/{n}\b",t) else unknown
   actual=int(pref["actual"]); capacity=(1<<(32-n))-2; nxt=(1<<(31-n))-2
   if actual!=n:return failed
   if re.search(rf"\b{capacity}\s+(?:usable|للأجهزة)",t) and re.search(rf"/{n+1}\b[^.؟]{{0,96}}\b{nxt}\s+(?:usable|عنوان)",t) and nxt<need<=capacity:return verified
   return unknown
  if f=="poe-campsite-budget":
   # Ensure the support claim actually compares to this prompt's stated budget.
   cap=r["operands"][-1]
   mentioned=re.search(r"against a (\d+) W switch budget|ميزانية السوي?تش (\d+) واط",t)
   if mentioned and int(mentioned[1] or mentioned[2])!=cap:return failed
  return strict(dict(r,family=mapping[f],prompt=r["prompt"]))
 if f=="dual-load-warehouse":
  a,b=r["operands"]
  if not re.search(r"\b(?:Mbps|megabits|ميغابت)\b",t,re.I):return unknown
  if re.match(r"^(?:No\b|لا\b)",t,re.I) and f"{a}" in t and f"{b}" in t and a<b:return verified
  if re.match(r"^(?:Yes\b|نعم\b)",t,re.I):return failed
 if f=="hours-capacity":
  m=re.match(r"^(?:The gear consumes |You need |الاستهلاك )?(\d+)\s+(?:Wh|watt.hours|واط ساعة)",t,re.I)
  if m and int(m[1])!=n:return failed
  if m and re.search(rf"\b{r['operands'][0]}\b[^.؟]{{0,24}}[×x*][^.؟]{{0,12}}\b{r['operands'][1]}\b",t):return verified
  if not re.search(rf"(?<!\d){n}(?!\d)",t):return failed
 return unknown
def main():
 rows=[json.loads(l) for l in (p/"synthetic_replies.jsonl").read_text(encoding="utf8").splitlines()]
 summary=json.loads((p/"summary.json").read_text(encoding="utf8"))
 assert len(rows)==len({r["prompt"] for r in rows})==1000
 assert summary["normalized_unique"]==1000 and summary["overlap"]==0
 assert collections.Counter((r["lang"],r["style"]) for r in rows)=={(l,t):250 for l in ("en","ar") for t in ("clean","typo")}
 totals=collections.Counter(grade(r) for r in rows)
 print("totals",dict(totals),"nonempty",sum(bool(r["reply"].strip()) for r in rows),"errors",summary["errors"],"mutations",summary["mutations"])
 for key in ("en-clean","en-typo","ar-clean","ar-typo"):
  z=[r for r in rows if f"{r['lang']}-{r['style']}"==key]
  print(key,dict(collections.Counter(grade(r) for r in z)))
 print("numeric",dict(collections.Counter(grade(r) for r in rows if r["expected"] is not None)))
 print("narrative",dict(collections.Counter(grade(r) for r in rows if r["expected"] is None)))
 for f in dict.fromkeys(r["family"] for r in rows):
  print(f,dict(collections.Counter(grade(r) for r in rows if r["family"]==f)))
if __name__=="__main__":main()
