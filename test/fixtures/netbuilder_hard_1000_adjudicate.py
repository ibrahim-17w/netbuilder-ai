
import collections,hashlib,json,pathlib,re
d=pathlib.Path('.dart_tool/netbuilder_hard_1000')
f=json.loads((d/'fixture.json').read_bytes())
rows=[json.loads(l) for l in (d/'synthetic_replies.jsonl').open(encoding='utf-8')]
assert len(f)==len(rows)==1000 and [{k:r[k] for k in f[0]} for r in rows]==f
s=json.loads((d/'summary.json').read_bytes());assert s['nonempty']==1000 and not (s['exceptions'] or s['returnedRepairs'] or s['overlap'])
partial={'same-hop':'en','dns-private':'en','dhcp-relay':'ar'}
scope={'same-hop':'both','tag-pvid':'both','dhcp-relay':'ar'}
reasons=dict(zip(('campus ospf vlan-site serial services ring undersized dhcp-overlap wan-busy cross-link floor-sockets poe-dual wifi-airtime buffer backup-rto mtu summarize one-uplink same-hop dns-private dhcp-relay asym tag-pvid fiber-margin route-choice').split(),[
 'No site/VLAN/address plan; generic export/DHCP only.','No requested router triangle/OSPF and relay design.','No separately routed address/VLAN ownership.','No three-router serial RIPv2 plan.','No exact trunk/subinterfaces/DHCP-DNS-HTTP policy.','No closed ring/exact devices.','No infeasibility explanation: /26+/27 cannot fit /26.','No exact unique-overlap dynamic lease count.','No simultaneous upload deficit.','No crossing-only camera demand deficit.','No physical socket budget.','No watts short from specified powered devices.','No modeled remaining airtime.','No exact decimal queued megabytes.','No exact ideal elapsed seconds.','No exact inner payload from stated MTU and overhead.','Interprets first two subnet starts as a raw endpoint range, or generic CIDR lesson.','No decision that respects physical single-uplink constraint.','EN partly identifies the common router but proposes disruptive maintenance tests; AR NAT configuration.','EN partial query/architecture commentary; AR generic DNS, neither anchored enough to the exact split response.','EN sizing instead of gateway relay inspection; AR generic configuration despite pertinent relay mention.','No grounded asymmetric return and firewall state diagnosis.','EN turns comparison into changing SPAN; AR mentions native VLAN but proposes trunk changes.','No computed optical margin paired with safe read-only evidence.','EN chooses /24 and ignores /26; AR generic advice.']))
statuses=collections.Counter(); shapes=set(); lanes=collections.defaultdict(collections.Counter); flags=collections.Counter()
with (d/'review.jsonl').open('w',encoding='utf-8') as o:
 for r in rows:
  k, lang = r['family'],r['lang']
  st='partial_unresolved' if partial.get(k)==lang else 'confirmed_requirement_miss'
  flag=scope.get(k) in ('both',lang)
  statuses[st]+=1; lanes[lang+'-'+r['style']][st]+=1
  if flag:flags[k]+=1
  shapes.add((k,lang,re.sub(r'[0-9٠-٩]+(?:\.[0-9٠-٩]+)?','#',r['reply'])))
  o.write(json.dumps({'id':r['id'],'status':st,'reason':reasons[k],'scope_conflicting_advice':flag,'reply_sha256':hashlib.sha256(r['reply'].encode()).hexdigest()},ensure_ascii=False)+'\n')
assert statuses=={'confirmed_requirement_miss':940,'partial_unresolved':60}
assert sum(flags.values())==100
report=f"""# NetBuilder hard offline benchmark: 1,000 new prompts

Windows Flutter run 56719. Hard fixture SHA-256 {hashlib.sha256((d/'fixture.json').read_bytes()).hexdigest()}; the input and all 588 Dart-file contents were unchanged through execution.

- 1,000/1,000 replies, all nonempty; 0 exceptions and 0 returned plan repairs. 250 each English/Syrian Arabic clean/misspelled. 1,000 unique normalized inputs, no overlap against 2,048 earlier archived prompt rows (2,045 keys under the stricter normalization here). Neither old cohort was rerun.
- 25 mechanisms x 10 fixture rows x four linguistic renders. Some advice rows vary only site context; this is not 1,000 unique designs. 280 design/feasibility, 360 quantitative, 360 diagnosis/concept prompts.
- Grouped manual semantic review: 0 fully verified, 940 confirmed misses, 60 partial/unresolved. Under this rubric partial is not pass. Reviewed {len(shapes)} family/language reply shapes; one entry per raw reply in review.jsonl. Breakdown: {dict((k,dict(v)) for k,v in lanes.items())}.
- Narrow automatic arithmetic screen: 0/360 candidate clauses matching result, units and goal. Incidental numeral matches don't count.
- At least 100 responses in {dict(flags)} gave advice outside explicit read-only/no-change constraints. Text recommendations only, not executed. 40 English no-export cases showed generic export guidance; no file or actual plan was created by this offline replay.
- Examples: OSPF triangle became WAN hub/spoke; overlap leaves 56 dynamic addresses but answer classifies the address as private; 1 Gbps inter-switch link is short 116 Mbps but app asks for more topology; 62 physical sockets instead returns TCP/UDP service ports; expected 17 W deficit instead yields PoE class brochure; /26 route via C omitted in favor of /24. The impossible /26 allocation was not safely diagnosed.
- Scope: OfflineAssistantService on Windows only, not selected native ChatScreen/planner tests, cloud, Android, physical infrastructure, or Packet Tracer execution. No runtime edit, external action, installer build, push or deployment.

Raw fixture/results/ledger: .dart_tool/netbuilder_hard_1000/{'{fixture.json,synthetic_replies.jsonl,summary.json,review.jsonl}'}
"""
p=pathlib.Path('test/fixtures/netbuilder_hard_1000_20261224_results.md')
p.write_text(report,encoding='utf-8')
print(p.read_text(encoding='utf-8'))
