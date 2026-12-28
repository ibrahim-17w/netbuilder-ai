"""Frozen old-cohort regression comparison (never an app release signal)."""
import collections,json,pathlib,runpy,sys
sys.stdout.reconfigure(encoding="utf8")
scorer=runpy.run_path("test/fixtures/netbuilder_mass_20261224_semantic.py")["strict"]
p=pathlib.Path(".dart_tool/netbuilder_mass_20261224")
def blob(p):
  return json.loads((p/"summary.json").read_text(encoding="utf8")), [json.loads(x) for x in (p/"synthetic_replies.jsonl").read_text(encoding="utf8").splitlines()]
archive=p.with_name(p.name+"_verified_offline_1048")
aa,a=blob(archive)
current=pathlib.Path(sys.argv[1]) if len(sys.argv)>1 else p
ss,b=blob(current)
assert len(a)==len(b)==1048
assert all((x["id"],x["prompt"],x["expected"])==(y["id"],y["prompt"],y["expected"]) for x,y in zip(a,b))
graded_a,graded_b=list(map(scorer,a)),list(map(scorer,b))
assert collections.Counter(graded_a)=={"verified":1048}
print("baseline",collections.Counter(graded_a),"current",collections.Counter(graded_b))
print("legacy baseline",sum(r["pass"] for r in a),"legacy current",sum(r["pass"] for r in b))
changes=[(x,y) for x,y in zip(a,b) if (x["reply"],x["intent"])!=(y["reply"],y["intent"])]
print("changed families",collections.Counter(x["family"] for x,y in changes))
for x,y in changes:
 print(x["id"],"strict",scorer(y),"intent",x["intent"],"->",y["intent"])
 if scorer(y)!="verified":print("LOST",y["reply"][:550])
assert all(r["reply"].strip() and not r["mutated"] and not r["error"] for r in b)
assert ss["errors"]==ss["mutations"]==0
assert collections.Counter(graded_b)=={"verified":1048}, "Old fixture regressed"
