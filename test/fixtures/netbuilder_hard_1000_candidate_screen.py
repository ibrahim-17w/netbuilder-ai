
import json,pathlib,re,collections
D=pathlib.Path('.dart_tool/netbuilder_hard_1000')
rows=[json.loads(s) for s in (D/'synthetic_replies.jsonl').open(encoding='utf-8')]
units={
 'dhcp-overlap':r'addresses|leases|عنوان|عناوين',
 'wan-busy':r'Mbps|ميغابت',
 'cross-link':r'Mbps|ميغابت',
 'floor-sockets':r'ports?|sockets?|منفذ|منافذ',
 'poe-dual':r'\bW\b|watts?|واط',
 'wifi-airtime':r'\bms\b|milliseconds?|ملي ثانية',
 'buffer':r'\bMB\b|megabytes?|ميغابايت',
 'backup-rto':r'\bseconds?\b|ثانية|ثوان',
 'mtu':r'\bbytes?\b|بايت',
}
goal={
 'dhcp-overlap':r'remain|left|available|بقي|بيضل|متبق',
 'wan-busy':r'short|over|deficit|ناقص|عجز|زايد|زيادة',
 'cross-link':r'short|over|deficit|ناقص|عجز|زايد|زيادة',
 'floor-sockets':r'occupied|used|uses|need|مشغول|مستخدم|بيشغل|بدك',
 'poe-dual':r'short|over|deficit|ناقص|عجز|زايد|زيادة',
 'wifi-airtime':r'remain|left|available|بقي|بيضل|متبق',
 'buffer':r'accumul|queue|buffer|backlog|يتراكم|بيتراكم|طابور',
 'backup-rto':r'take|duration|transfer|نقل|تستغرق|مدة|ثانية',
 'mtu':r'payload|max|حمولة|اكبر|أكبر',
}
def clean(s):
 return s.translate(str.maketrans('٠١٢٣٤٥٦٧٨٩','0123456789')).replace(',','')
def numeric(r):
 s=clean(r['reply']); exp=str(r['n']); exp=exp[:-2] if exp.endswith('.0') else exp
 if r['mutated'] or r['error']:return 'contradiction'
 p=r'(?<![\d.])'+re.escape(exp)+r'(?:\.0+)?(?![\d.])'
 for l in re.split(r'[\r\n]|(?<!\d)[.!?؛](?!\d)',s):
  # Short result clause only, excludes long incidental copied premises.
  if len(l)>160:continue
  if re.search(p+r'\s*(?:'+units[r['family']]+')',l,re.I) and re.search(goal[r['family']],l,re.I):
   return 'candidate'
 return 'not_validated'
assert len(rows)==1000
by=collections.defaultdict(collections.Counter)
clusters=collections.defaultdict(list)
for r in rows:
 st=numeric(r) if r['kind']=='number' else 'needs_review'
 by[r['family']][st]+=1
 if st=='candidate':print('CANDIDATE',r['id'],str(r['reply'])[:250])
 if r['i'] in (0,5) and r['style']=='clean':clusters[(r['family'],r['lang'])].append(r)
for f, counts in by.items():print(f,dict(counts))
with (D/'stratified_examples.jsonl').open('w',encoding='utf-8') as f:
 for items in clusters.values():
  for r in items:f.write(json.dumps({k:r[k] for k in ('id','goal','n','prompt','reply','intent')},ensure_ascii=False)+'\n')
