'use strict';
const names={tech:'科技尤里卡',xp:'经验',civic:'市政鼓舞',gold:'金币',relic:'圣遗物',population:'人口',builder:'建造者',scout:'侦察兵'};
// Live-verified sync RNG costs (saved_001 + saved_002 + T26/T41 live): plain move=0, capital found=1 (0 on 0-buyable range), branch city found=2 (buyable plot + city name), first CS meet=2 (quest+sub), melee combat=5 (2 dmg + 3 CombatResults), ranged=4 (1 dmg + 3 CombatResults), landmark reveal=1.
// Assumptions:
// - found: 1 assumes normal map has >=1 buyable 2nd-ring plot (GetNextBuyablePlot picker); use found: 0 on 0-buyable range (saved_001).
// - foundBranch: 2 = GetNextBuyablePlot picker (+1) + Choosing a City Name (+1), verified 4/4 (real_01 T26, Map2 T208/T210, Bench100 T29), excluding extra fog landmarks or border-popped huts.
const units=['侦察兵','战士','开拓者'],costs={move:0,found:1,foundBranch:2,meet:2,build:0,reveal:0};
function draw(s,n){s=(Math.imul(s,1103515245)+12345)>>>0;return [s,Math.floor((s>>>16)*n/65536)]}
function advance(s,k){while(k-->0)s=draw(s,1)[0];return s}
const catalogs=require('../test_area/reward_catalog.json').catalogs;
const codes={CULTURE:'C',GOLD:'G',FAITH:'F',MILITARY:'M',SCIENCE:'S',SURVIVORS:'P',DIPLOMACY:'D'};
const alias={ONE_RELIC:'relic',ONE_CIVIC_BOOST:'civic',SMALL_GOLD:'gold',GRANT_SCOUT:'scout',GRANT_EXPERIENCE:'xp',ONE_TECH_BOOST:'tech',ADD_POP:'population',GRANT_BUILDER:'builder'};
Object.assign(names,{gold:'小额金币',TWO_CIVIC_BOOSTS:'两项市政鼓舞',LARGE_GOLD:'大额金币',MEDIUM_GOLD:'中额金币',LARGE_FAITH:'大量信仰',MEDIUM_FAITH:'中量信仰',SMALL_FAITH:'少量信仰',GRANT_UPGRADE:'单位升级',HEAL:'治疗',ONE_TECH:'完整科技',TWO_TECH_BOOSTS:'两项尤里卡',GRANT_TRADER:'商人',GRANT_SETTLER:'开拓者',GOVERNOR_TITLE:'总督头衔',ENVOY:'使者',FAVOR:'外交支持',RESOURCES:'战略资源'});
const settings={rules:'gs',speed:100,hurt:false,trade:false,relic:true,resource:false,techOK:true,freeTech:true,civicOK:true,canXP:true,contact:null,secretSocietyRoll:false};
function audit(s){
 const c=catalogs[s.rules];
 return c.rows.map(r=>{
  const id=r.id.slice(9),reward=alias[id]||id,why=[];
  const turn=Math.floor((r.Turn||0)*s.speed/100);
  if(!r.weight)why.push('零权重');
  if(s.turn<turn)why.push('第'+turn+'回合起');
  function need(test,value,label){if(test&&!value)why.push(value==null?'待确认'+label:'缺少'+label)}
  const yes=x=>['true','1'].includes(String(x).toLowerCase());
  need(yes(r.MinOneCity),s.city>=0,'城市');
  need(yes(r.RequiresUnit),s.unit!==false,'单位');
  need(yes(r.Relic),s.relic,'遗物槽');
  need(yes(r.Trader),s.trade,'商路容量');
  need(+r.Heal>0,s.hurt,'伤势');
  need(yes(r.Experience),s.canXP!==false,'可获经验');
  need(yes(r.xp2.CityState),s.contact??s.met,'城邦接触');
  need(yes(r.xp2.StrategicResources),s.resource,'资源资格');
  need(r.label==='technology',s.freeTech??s.techOK,'可用完整科技');
  need(r.label==='tech_boost',s.techOK,'可用科技鼓舞');
  need(r.label==='civic_boost',s.civicOK,'可用市政');
  return {id:r.id,group:r.GoodyHut,reward,weight:r.weight,why};
 });
}
function roll(seed,city,h='',s={...settings,turn:1,city:city?0:-1,met:false}){
 const rows=audit(s),pool=[];
 for(const [group,g] of Object.entries(catalogs[s.rules].groups)){
  const k=codes[group.slice(9)],v=rows.filter(r=>r.group===group&&!r.why.length).map(r=>[r,r.weight]);
  const w=g.Weight>0&&v.length?Math.max(1,Math.floor(+g.Weight*8/2**(h.split(k).length-1)+0.5)):0;
  if(v.length&&w)pool.push([[k,v],w]);
 }
 if(!pool.length)return null;
 function choose(list){let n=list.reduce((t,e)=>t+e[1],0);if(!n)throw Error('奖励池已空');let [a,x]=draw(seed,n);seed=a;let t=0;return [list.find(e=>(t+=e[1])>x)[0],n,x]}
 const [[key,sub],n,x]=choose(pool),[{reward,id},m,y]=choose(sub);
 // Live-confirmed: ADD_POP is 0 extra RNG (1-city & 2-city); ONE_TECH is +1; secretSocietyRoll adds +1 post-reward while Voidsingers is undiscovered.
 const extra=(['civic','tech','relic','ONE_TECH'].includes(reward)?1:['TWO_CIVIC_BOOSTS','TWO_TECH_BOOSTS'].includes(reward)?2:0)+(s.secretSocietyRoll?1:0);
 return {id,key,reward,n,x,m,y,seed:advance(seed,extra)}
}
const W=11,H=8,cells=Array.from({length:W*H},(_,i)=>i);
function dist(a,b){const r=Math.floor(a/W),s=Math.floor(b/W),x=a%W-b%W-Math.floor(r/2)+Math.floor(s/2);return Math.max(Math.abs(x),Math.abs(r-s),Math.abs(x+r-s))}
const near=cells.map(i=>cells.filter(j=>dist(i,j)===1)),vision=cells.map(i=>cells.filter(j=>dist(i,j)<=2));
function visible(s){return new Set([...s.u.map(v=>v.p),s.city,...(s.cities||[])].filter(p=>p>=0).flatMap(p=>vision[p]))}
function start(seed=1098262189){
 let s={...settings,seed:seed>>>0,u:[{p:37,mp:3},{p:48,mp:2},{p:49,mp:2}],city:-1,cities:[],h:'',turn:1,prod:0,met:false,minor:18,huts:[38,25,57,61,15,42],land:cells.map(i=>[0,1,11,22,33,44,76,86,87,10,21].includes(i)?3:[4,27,40,51,66,74].includes(i)?2:(i%7===2&&i!==37)||i===36?1:0),seen:[],cost:{...costs},log:[]};
 s.seen=[...visible(s)];return s
}
function actions(s){
 const out=[];
 s.u.forEach(({p,mp},i)=>{if(p<0)return;
 if(i===2&&mp)out.push(['found']);
 for(let j of near[p])if(j!==s.minor&&s.land[j]!==3&&mp>=(s.land[j]?2:1)&&!s.u.some(v=>v.p===j))out.push([i,j])});
 return out
}
function play(src,a,fast=false){
 if(a[0]!=='turn'&&!actions(src).some(b=>b.join()===a.join()))throw Error('无法执行该动作');
 let s={...src,cities:(src.cities||(src.city>=0?[src.city]:[])).slice(),u:src.u.map(v=>({...v})),log:fast?[]:src.log.slice(-99)},result=null;
 const note=t=>{if(!fast)s.log.push(t)},event=k=>{s.seed=advance(s.seed,s.cost[k]);};
 if(a[0]==='turn'){
 s.turn++;s.u.forEach((v,i)=>v.mp=v.p<0?0:i?2:3);note('第 '+s.turn+' 回合');
 if(s.prod>0&&!--s.prod){event('build');note('纪念碑完工')}
 }else if(a[0]==='found'){
 const p=s.u[2].p;
 if(s.city<0){s.city=p;s.cities.push(p);s.u[2]={p:-1,mp:0};s.prod=2;event('found');note('建立首都（假设有2环可扩地块：RNG+'+s.cost.found+'） · 开工建造纪念碑')}
 else{s.cities.push(p);s.u[2]={p:-1,mp:0};event('foundBranch');note('建立分城（扩界+城名：RNG+'+s.cost.foundBranch+'，未计额外揭雾地标）')}
 }else{
 let [i,j]=a,v=s.u[i];v.p=j;v.mp-=s.land[j]?2:1;event('move');note(units[i]+' → '+pos(j));
 const fresh=vision[j].filter(p=>!s.seen.includes(p));
 if(fresh.length){s.seen=s.seen.concat(fresh);event('reveal');note('新发现 '+fresh.length+' 格')}
 if(!s.met&&vision[j].includes(s.minor)){s.met=true;event('meet');note('首次接触城邦')}
 if(s.huts.includes(j)){result=roll(s.seed,s.city>=0,s.h,s);if(!result){if(fast)return {s:null,result:null};throw Error("候选池为空，请检查实验条件")}s.h+=result.key;s.seed=result.seed;s.huts=s.huts.filter(p=>p!==j);
 if(result.reward==='HEAL')s.hurt=false;
 if(result.reward==='relic')s.relic=false; // sandbox's single-slot abstraction
 if(result.reward==='GRANT_TRADER')s.trade=false; // single free route abstraction
 if(['civic','tech','TWO_CIVIC_BOOSTS','TWO_TECH_BOOSTS','ONE_TECH'].includes(result.reward))note('科技/市政可用性需手动更新（简化模型）');
 note('村庄 · '+names[result.reward]+'  ['+result.x+'/'+result.n+' · '+result.y+'/'+result.m+']')}
 }
 return {s,result}
}
function pos(i){return '('+i%W+','+Math.floor(i/W)+')'}
function search(s,target,depth=4){
 const seen=new Set(),found={},q=[[s,[]]];let k=0;
 while(k<q.length&&k<10000){let [b,path]=q[k++];
 for(let a of actions(b)){
 if(b.huts.includes(a[1])&&a[1]!==target)continue;
 let {s:c,result:r}=play(b,a,true),p=path.concat([a]);
 if(!c)continue;if(r){if(!found[r.reward])found[r.reward]=p;continue}
 if(p.length>=depth)continue;
 let id=[c.seed,c.city,c.cities?c.cities.length:(c.city>=0?1:0),c.met,...c.u.flatMap(v=>[v.p,v.mp]),...c.seen.slice().sort((a,b)=>a-b)].join();
 if(!seen.has(id)){seen.add(id);q.push([c,p])}
 }}
 return {found,k,cut:k<q.length}
}
function mixed(input,offset=0){
 // saved_001 24x16 target range has 0 buyable 2nd-ring plots so capital found = 0.
 let s={...start(input.seed),...Object.fromEntries(Object.keys(settings).map(k=>[k,input[k]])),turn:input.turn,
   cost:{...costs,found:0},
   huts:[38,39,40,41,42,43],land:cells.map(()=>0),minor:0};
 const rows=[];
 for(const a of [[0,38],[0,39],['found'],[0,40],['turn'],[0,41],[1,47],[0,42],[0,43]]){
  if(a[0]===1)s.seed=advance(s.seed,offset);
  const seed=s.seed;
  const step=play(s,a);s=step.s;
  if(step.result)rows.push({seed,turn:s.turn,...{id:step.result.id,reward:step.result.reward}});
 }
 return rows;
}
if(typeof module!=='undefined')module.exports={mixed,audit,settings,draw,roll,start,search,actions,play,dist,advance,names};

