from pathlib import Path
import sys, subprocess, json, random
root=Path(__file__).resolve().parent
sys.path.insert(0,str(root.parent/'test_area'))
from reward_pool import State,read_rules,evaluate
db=json.loads((root.parent/'test_area/reward_catalog.json').read_text(encoding='utf8'))['catalogs']
rng=random.Random(42)
cases=[]
keys='city unit hurt city_state trade_slot strategic_resource relic_slot technology_available civic_available'.split()
for rules,c in db.items():
 assert c==read_rules(ruleset=rules)
 for speed in [50,67,100,150,300]:
  for i in range(512):
   flags=dict(zip(keys,[bool(i&(1<<j)) for j in range(9)]))
   turn=rng.choice([1,14,15,19,20,29,30,39,40,49,50,59,60,100,200])
   state=State(turn,speed,**flags)
   js=dict(zip('city unit hurt met trade resource relic techOK civicOK'.split(),flags.values()))
   js.update(freeTech=flags["technology_available"],city=49 if state.city else -1,rules=rules,turn=turn,speed=speed,contact=None)
   cases.append([js,[r['id'] for r in evaluate(c,state) if r['status']=='candidate']])
code="""
const e=require('./engine'),assert=require('assert/strict');
for(let [s,ids] of JSON.parse(require('fs').readFileSync(0,'utf8'))){
 let a=e.audit(s);assert.deepEqual(a.filter(r=>!r.why.length).map(r=>r.id),ids);
 for(let r of a)assert(e.names[r.reward]);
}
"""
subprocess.run(['node','-e',code],input=json.dumps(cases).encode(),cwd=root,check=True)
print('XML and eligibility PASS',len(cases))
