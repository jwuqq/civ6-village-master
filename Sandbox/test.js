const assert=require('node:assert/strict'),e=require('./engine'),fs=require('fs'),verify=require('./verify');
let s=e.start(),init=JSON.stringify(s);
for(let move of [0,1,2]){s.cost.move=move;for(let [r,path] of Object.entries(e.search(s,38).found)){let t={s};for(let a of path)t=e.play(t.s,a);assert.equal(t.result.reward,r)}}
s.cost.move=0;assert.equal(JSON.stringify(s),init);
assert.throws(()=>e.play(s,[0,4]));
// Normal-map capital founding (+1 buyable-plot picker) vs 0-buyable range (saved_001, +0).
assert.equal(s.cost.found,1);assert.equal(s.cost.foundBranch,2);
let t=e.play(s,['found']).s;assert.equal(t.city,49);assert.equal(t.cities.length,1);assert.equal(t.u[2].p,-1);assert.equal(t.seed,e.advance(s.seed,1));
t.cost.build=3;for(let i=0;i<2;i++)t=e.play(t,['turn']).s;
assert.equal(t.prod,0);assert.equal(t.seed,e.advance(s.seed,4));
const s0=e.start();s0.cost.found=0;const t0=e.play(s0,['found']).s;assert.equal(t0.seed,s0.seed);assert.equal(t0.cities.length,1);
// Branch-city founding (+2: GetNextBuyablePlot picker + Choosing a City Name) + real_01 T26 replay.
let b={...e.start(4140066597),city:49,cities:[49],u:[{p:37,mp:3},{p:48,mp:2},{p:45,mp:2}],turn:26,rules:'gs',speed:100,met:true,contact:true,relic:true,hurt:false,canXP:true,trade:false,resource:false,techOK:true,freeTech:true,civicOK:true,secretSocietyRoll:false,h:'CF'};
assert(e.actions(b).some(a=>a[0]==='found'),'Settler with existing capital must allow branch founding');
const rPre=e.roll(b.seed,true,b.h,b);assert.equal(rPre.id,'GOODYHUT_ONE_CIVIC_BOOST');
const b2=e.play(b,['found']).s;
assert.equal(b2.city,49);assert.equal(b2.cities.length,2);assert.equal(b2.seed,2145429163);assert.equal(b2.seed,e.advance(4140066597,2));
const rPost=e.roll(b2.seed,true,b2.h,b2);assert.equal(rPost.id,'GOODYHUT_SMALL_GOLD');
let u=e.play(s,[0,38]);assert.equal(u.s.huts.length,5);assert.equal(u.s.u[0].mp,2);
assert(e.play(s,[0,36]).s.u[0].mp===1);
const v=e.start();v.minor=17;v.cost.meet=1;let w=e.play(v,[0,27]).s;assert(w.met);assert(w.seen.length>v.seen.length);
let hist='',seed=1098262189;
for(const [n,x,m,y,reward,next] of [[2400,1705,55,18,'tech',376278064],[2000,1081,20,0,'xp',58684974],[1600,655,55,32,'civic',1868725861],[1200,1005,55,15,'tech',-204820152],[1000,957,55,27,'tech',1873567687],[900,606,20,14,'xp',-1122298595]]){
 const r=e.roll(seed,false,hist);assert.deepEqual([r.n,r.x,r.m,r.y,r.reward,r.seed],[n,x,m,y,reward,next>>>0]);hist+=r.key;seed=r.seed}
const log=fs.readFileSync('../snapshot/Mixed1-saved001-run2/Lua.log','utf8');
assert(verify(log).startsWith('完整实验 · 配对命中 6/6'));
assert(!verify(log+'\nVL|UI ready|mixed1').includes('6/6'));
const start=log.lastIndexOf('VL|AUTO|start|mixed');
const tail='VL|UI ready|mixed1\n'+log.slice(start);
const badCity=tail.replace(/VL\|CITY\|[^\r\n]+/,'VL|CITY');
const badFlag=tail.replace('|hit','|miss');
const noMark=tail.split(/\r?\n/).filter(l=>!l.includes('VL|MARK|')).join('\n');
const dupKey=tail.match(/VL\|CASE\|[^\r\n]+/g)[0].split('|').at(-1);
const badKey=tail.replace(/(VL\|CASE\|[^\r\n]+\|)[^|\r\n]+/g,'$1'+dupKey);
for(const bad of [badCity,badFlag,noMark,badKey])assert(!verify.strict(bad).accepted);
assert(verify.strict(tail).accepted);
const weighted=e.roll(123,true,'C'.repeat(80)+'G'.repeat(80)+'F'.repeat(80)+'M'.repeat(80)+'S'.repeat(80)+'P'.repeat(80)+'D'.repeat(80),{...e.start(),city:49,turn:100});
assert(weighted && weighted.n>0, 'positive groups retain weight floor of one');
assert(e.audit({...e.start(),canXP:false}).find(r=>r.id==='GOODYHUT_GRANT_EXPERIENCE').why.length>0);
const historicBench=verify.benchAudit(fs.readFileSync('../snapshot/Bench100-saved001-run2/Lua.log','utf8'));
assert.equal(historicBench.hits,100);assert.equal(historicBench.rows,100);assert.equal(historicBench.pre,0);assert(historicBench.complete&&!historicBench.fullyPaired);
const bench=['VL|BENCH_START|100|speed=67'];
for(let i=1;i<=100;i++){const id='GOODYHUT_SMALL_GOLD';bench.push('VL|BENCH_BEFORE|'+[i,1,i,0,1,5,id].join('|'),'VL|BENCH|'+[i,1,i,'test',id,'test',id,'hit'].join('|'))}
bench.push('VL|BENCH_DONE|complete|100|100|0');
assert(verify.benchAudit(bench.join('\n')).fullyPaired);
assert(!verify.benchAudit(bench.join('\n').replace('BENCH_BEFORE|1|1|1|','BENCH_BEFORE|1|1|2|')).fullyPaired);
assert(!verify.benchAudit(bench.join('\n').replace('|hit','|miss')).complete);
console.log('PASS: strict real Mixed1 + four malformed fixtures, Bench100 before/result cases, positive weight floor and XP filter');
for(const rules of ['base','rf','gs']){
 let diff=[0,0,0,0,0,0];
 for(let i=0;i<1024;i++){
  let state={...e.start(Math.imul(i,2654435761)),rules};
  let a=e.mixed(state),b=e.mixed(state,1);
  assert.equal(a.length,6);assert.deepEqual(a.slice(0,4),b.slice(0,4));
  assert.equal(e.advance(a[4].seed,1),b[4].seed);
  a.forEach((r,j)=>diff[j]+=Number(r.id!==b[j].id));
 }
 console.log(rules,'1024 pairs, changed subtypes',diff);
}
console.log(e.mixed(e.start()).map(r=>r.reward),e.mixed(e.start(),1).map(r=>r.reward))
