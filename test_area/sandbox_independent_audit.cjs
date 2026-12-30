// Independent audit: no changes to Sandbox, mod or saves.
// Run: node test_area/sandbox_independent_audit.cjs [path-to-Lua.log]
'use strict';
const fs=require('node:fs'), assert=require('node:assert/strict');
const e=require('../Sandbox/engine'), legacy=require('../Sandbox/verify');
const catalog=require('./reward_catalog.json').catalogs.gs;
const positive=new Set(catalog.rows.filter(r=>r.weight>0).map(r=>r.id));
const conditions=['no_city','no_city','city','city','after_warrior','after_warrior'];
const coordinates=[[6,8],[8,8],[6,12],[8,12],[6,4],[8,4]];
const int=x=>/^\d+$/.test(x||'')&&Number.isSafeInteger(+x);
const seed=x=>/^-?\d+$/.test(x||'')&&+x>=-2147483648&&+x<=4294967295;
const normalized=x=>(+x)>>>0;
function strict(log){
 let active=false, mode=false, done=null, cases=[], changes=[], errors=[], c=null, setup=null;
 let keys=new Set(), units=[], player=null;
 const error=x=>errors.push(x);
 function reset(){done=null;cases=[];changes=[];errors=[];c=null;setup=null;keys=new Set();units=[];player=null;}
 for(const l of log.split(/\r?\n/)){
  if(!l.includes('VL|'))continue;
  const p=l.split('VL|')[1].trim().split('|'), [tag,a,b]=p;
  if(tag==='UI ready'){reset();mode=a==='mixed1';active=false;continue}
  if(!mode)continue;
  if(tag==='AUTO'&&a==='start'&&b==='mixed'){reset();active=true;continue}
  if(!active)continue;
  if(tag==='SETUP'){
   if(setup||cases.length||p.length!==4||!int(a)||!b)error('SETUP missing/malformed/late');
   else{setup=p;player=a;}continue
  }
  if(tag==='CITY'||tag==='DETOUR'){
   const expected=tag==='CITY'?2:4;
   if(c||cases.length!==expected||p.length!==(tag==='CITY'?3:6)||!seed(p.at(-2))||!seed(p.at(-1))||
      (tag==='DETOUR'&&!p.slice(1,4).every(int)))error('Invalid or out-of-order '+tag);
   if(changes.includes(tag))error('Duplicate '+tag);
   changes.push(tag);continue
  }
  if(tag==='CASE'){
   if(c)error('Unpaired previous CASE');
   const i=cases.length, xy=coordinates[i], key=p[9]||'', k=key.split('/');
   if(!setup||p.length!==10||a!==String(i+1)||b!==conditions[i]||!xy||
      +p[3]!==xy[0]||+p[4]!==xy[1]||+p[5]!== (i%2===0?1:2)||
      !int(p[6])||!int(p[7])||+p[7]<+p[5]||!seed(p[8]))error('Invalid CASE '+a);
   if(!xy||k.length!==6||k[0]!=='1'||k[1]!==player||!int(k[2])||+k[2]!==xy[0]+24*xy[1]||
      !int(k[3])||!seed(k[4])||!seed(p[8])||normalized(k[4])!==normalized(p[8])||!k[5])error('CASE key does not bind to the initial state');
   if(keys.has(key))error('Duplicate CASE key');keys.add(key);
   if(i%2===0){if(units.includes(k[3]))error('Scout reused across pairs');units.push(k[3]);}
   else if(k[3]!==units.at(-1))error('Different scout within pair');
   if(i>=2&&!changes.includes('CITY'))error('Missing CITY before case '+a);
   if(i>=4&&!changes.includes('DETOUR'))error('Missing DETOUR before case '+a);
   c={key,step:a,mark:false,before:null,actual:null};cases.push(c);continue
  }
  if(tag==='MARK'){
   if(!c||c.key!==a||b!=='D'||c.mark||c.before)error('Invalid MARK');
   else c.mark=true;continue
  }
  if(tag==='BEFORE'){
   if(!c||c.key!==a||!c.mark||c.before||!positive.has(b))error('Invalid or repeated BEFORE');
   else c.before=b;continue
  }
  if(tag==='CHECK'){
   if(!c||c.key!==a||!c.before||b!==c.before||!positive.has(p[3])||p[4]!== (b===p[3]?'hit':'miss'))error('Invalid CHECK or hit/miss flag');
   else c.actual=p[3];
   c=null;continue
  }
  if(tag==='SKIP'&&c){error('Skipped CASE '+c.step);c=null;continue}
  if(tag==='AUTO'&&a!=='tick'){done=p.slice(1);active=false;}
 }
 const scored=cases.filter(x=>x.before&&x.actual), hits=scored.filter(x=>x.before===x.actual).length;
 if(!done||done.join('|')!=='complete|6|'+hits||cases.length!==6||scored.length!==6||changes.join(',')!=='CITY,DETOUR')error('Incomplete run or count mismatch');
 return {accepted:errors.length===0,hits,scored:scored.length,errors};
}
function fixture(){
 const rows=['VL|UI ready|mixed1','VL|AUTO|start|mixed','VL|SETUP|0|123|0'];
 for(let i=0;i<6;i++){
  if(i===2)rows.push('VL|CITY|1|1103527590');
  if(i===4)rows.push('VL|DETOUR|10|3|4|2|2207042835');
  const [x,y]=coordinates[i],u=100+(i>>1),s=500+i,key=[1,0,x+24*y,u,s,u+':0:100:2'].join('/');
  const id='GOODYHUT_GRANT_EXPERIENCE';
  rows.push('VL|CASE|'+[i+1,conditions[i],x,y,i%2?2:1,0,3,s,key].join('|'),'VL|MARK|'+key+'|D','VL|BEFORE|'+key+'|'+id,'VL|CHECK|'+key+'|'+id+'|'+id+'|hit');
 }
 rows.push('VL|AUTO|complete|6|6');return rows.join('\n');
}
function runAudit(){
 const good=fixture();assert.equal(strict(good).accepted,true);
 const key=good.split('\n').find(l=>l.includes('VL|CASE|')).split('|').at(-1);
 const bad=good.split('\n').map(l=>{if(l.includes('VL|CASE|')){const p=l.split('|');p[p.length-1]=key;return p.join('|')}
 if(/VL\|(MARK|BEFORE|CHECK)\|/.test(l)){const p=l.split('|');p[2]=key;return p.join('|')}return l}).join('\n');
 const malformed=good.replace('VL|CITY|1|1103527590','VL|CITY');
 const wrongFlag=good.replace('|hit','|miss');
 const missingMark=good.split('\n').filter(l=>!l.startsWith('VL|MARK|')).join('\n');
 for(const [name,log] of [['duplicate_key',bad],['malformed_city',malformed],['wrong_hit_flag',wrongFlag],['missing_mark',missingMark]]){
  assert(!legacy(log).startsWith('完整实验'));assert.equal(strict(log).accepted,false);
  console.log(name,JSON.stringify({legacy:legacy(log).split('\n')[0],strict:strict(log)}));
 }
 const state=e.start(),simTurns=e.mixed(state).map(r=>r.turn);
 assert.deepEqual(simTurns,[1,1,1,2,2,2]);console.log('scenario_turns',simTurns,'actual mod fixed turn: 1');
 const configured={...state,rules:'gs',turn:100,city:49,hurt:false,trade:true,resource:true,relic:false,techOK:false,freeTech:false,civicOK:false,contact:true};
 const js=e.audit(configured).filter(r=>!r.why.length).map(r=>r.id);
 const yes=x=>['true','1'].includes(String(x).toLowerCase());
 // Direct transcription of VLForecast.pool filters with speed present and at least one minor.
 const lua=catalog.rows.filter(r=>r.weight>0&&configured.turn>=Math.floor((r.Turn||0)*configured.speed/100)&&
 !['GOODYHUT_RESOURCES','GOODYHUT_GRANT_TRADER'].includes(r.id)&&(configured.city>=0||!yes(r.MinOneCity))&&(configured.hurt||+(r.Heal||0)===0)).map(r=>r.id);
 console.log('candidate_divergence',JSON.stringify({jsCount:js.length,luaCount:lua.length,onlySandbox:js.filter(x=>!lua.includes(x)),onlyLua:lua.filter(x=>!js.includes(x))}));
 assert.notDeepEqual(js,lua);
 const h={...e.start(1),turn:100,hurt:true};const heal=e.play(h,[0,38]);
 assert.equal(heal.result.reward,'HEAL');assert.equal(heal.s.hurt,false);
 console.log('healing_state_fixed',JSON.stringify({reward:heal.result.reward,before:h.hurt,after:heal.s.hurt}));
 console.log('Independent regression: both parsers reject malformed fixtures; healing now updates state. Candidate divergence comparison is historical, not current Lua.');
}
if(require.main===module){
 if(process.argv[2]){const r=strict(fs.readFileSync(process.argv[2],'utf8'));console.log(JSON.stringify(r,null,2));process.exitCode=r.accepted?0:2;}
 else runAudit();
}
module.exports={strict,runAudit};
