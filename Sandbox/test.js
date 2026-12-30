const assert=require('node:assert/strict'),e=require('./engine'),fs=require('fs'),verify=require('./verify');
let s=e.start(),init=JSON.stringify(s);
for(let move of [0,1,2]){s.cost.move=move;for(let [r,path] of Object.entries(e.search(s,38).found)){let t={s};for(let a of path)t=e.play(t.s,a);assert.equal(t.result.reward,r)}}
s.cost.move=0;assert.equal(JSON.stringify(s),init);
assert.throws(()=>e.play(s,[0,4]));
let t=e.play(s,['found']).s;assert.equal(t.city,49);assert.equal(t.u[2].p,-1);
t.cost.build=3;for(let i=0;i<2;i++)t=e.play(t,['turn']).s;
assert.equal(t.prod,0);assert.equal(t.seed,e.advance(s.seed,3));
let u=e.play(s,[0,38]);assert.equal(u.s.huts.length,5);assert.equal(u.s.u[0].mp,2);
assert(e.play(s,[0,36]).s.u[0].mp===1);
const v=e.start();v.minor=17;v.cost.meet=1;let w=e.play(v,[0,27]).s;assert(w.met);assert(w.seen.length>v.seen.length);
let hist='',seed=1098262189;
for(const [n,x,m,y,reward,next] of [[2400,1705,55,18,'tech',376278064],[2000,1081,20,0,'xp',58684974],[1600,655,55,32,'civic',1868725861],[1200,1005,55,15,'tech',-204820152],[1000,957,55,27,'tech',1873567687],[900,606,20,14,'xp',-1122298595]]){
 const r=e.roll(seed,false,hist);assert.deepEqual([r.n,r.x,r.m,r.y,r.reward,r.seed],[n,x,m,y,reward,next>>>0]);hist+=r.key;seed=r.seed}
let logs=['UI ready|mixed1','AUTO|start|mixed'];for(let i=1;i<=6;i++){if(i===3)logs.push('CITY');if(i===5)logs.push('DETOUR');logs.push('CASE|'+i+'|'+(i<3?'no_city':i<5?'city':'after_warrior')+'|'+i+'|2|1|0|2|12|K'+i,'BEFORE|K'+i+'|xp','CHECK|K'+i+'|xp|'+(i===2?'tech':'xp')+'|hit')}
logs.push('AUTO|complete|6|5');let log=logs.map(l=>'VL|'+l).join('\n');assert(verify(log).startsWith('完整实验 · 配对命中 5/6'));assert(verify(log.replace('BEFORE|K2','BEFORE|Z')).startsWith('不完整'));assert(!verify(log+'\nVL|UI ready|mixed1').includes('5/6'));
console.log('PASS: six archived reward pairs and states, route replay, immutability, movement, fog, contact, production, log isolation');
assert(verify(log.replace('VL|CITY','VL|CITY|0|12345')).includes('1 步'))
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
