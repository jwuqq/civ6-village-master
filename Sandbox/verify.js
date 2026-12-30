const verify=(()=>{
const conditions=['no_city','no_city','city','city','after_warrior','after_warrior'];
const coordinates=[[6,8],[8,8],[6,12],[8,12],[6,4],[8,4]];
const int=x=>/^\d+$/.test(x||'')&&Number.isSafeInteger(+x);
const seed=x=>/^-?\d+$/.test(x||'')&&+x>=-2147483648&&+x<=4294967295;
const normalized=x=>(+x)>>>0;
function strict(log){
 const positive=new Set((typeof module!=="undefined"?require("../test_area/reward_catalog.json").catalogs.gs:catalogs.gs).rows.filter(r=>r.weight>0).map(r=>r.id));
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
   if(setup||cases.length||p.length!==4||!int(a)||!seed(b)||!int(p[3]))error('SETUP missing/malformed/late');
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
   if(!c||c.key!==a||b!=='D'||p.length!==3||c.mark||c.before)error('Invalid MARK');
   else c.mark=true;continue
  }
  if(tag==='BEFORE'){
   if(!c||c.key!==a||!c.mark||c.before||p.length!==3||!positive.has(b))error('Invalid or repeated BEFORE');
   else c.before=b;continue
  }
  if(tag==='CHECK'){
   if(!c||c.key!==a||!c.before||p.length!==5||b!==c.before||!positive.has(p[3])||p[4]!== (b===p[3]?'hit':'miss'))error('Invalid CHECK or hit/miss flag');
   else c.actual=p[3];
   c=null;continue
  }
  if(tag==='SKIP'&&c){error('Skipped CASE '+c.step);c=null;continue}
  if(tag==='AUTO'&&a!=='tick'){done=p.slice(1);active=false;}
 }
 const scored=cases.filter(x=>x.before&&x.actual), hits=scored.filter(x=>x.before===x.actual).length;
 if(!done||done.join('|')!=='complete|6|'+hits||cases.length!==6||scored.length!==6||changes.join(',')!=='CITY,DETOUR')error('Incomplete run or count mismatch');
 return {accepted:errors.length===0,hits,scored:scored.length,errors,cases};
}

function benchAudit(data){
 let run=null,runCount=0;
 const positives=new Set((typeof module!=="undefined"?require("../test_area/reward_catalog.json").catalogs.gs:catalogs.gs).rows.filter(r=>r.weight>0).map(r=>r.id));
 for(const l of data.split(/\r?\n/)){
  if(!l.includes('VL|'))continue;
  const p=l.split('VL|')[1].trim().split('|'),tag=p[0];
  if(tag==='BENCH_START'){runCount++;run={target:Number(p[1]),before:new Map(),rows:new Map(),errors:[],done:null};continue}
  if(!run)continue;
  if(tag==='BENCH_BEFORE'){
   const k=Number(p[1]);
   if(run.done||p.length!==8||!int(p[1])||!int(p[2])||!seed(p[3])||!p.slice(4,7).every(int)||!positives.has(p[7])||run.before.has(k))run.errors.push('无效或重复BENCH_BEFORE '+k);
   else run.before.set(k,p);
  }
  if(tag==='BENCH'){
   const k=Number(p[1]);
   if(run.done||p.length!==9||!int(p[1])||!int(p[2])||!seed(p[3])||!positives.has(p[5])||!positives.has(p[7])||p[8]!== (p[5]===p[7]?'hit':'miss')||run.rows.has(k)||k!==run.rows.size+1)run.errors.push('无效或重复BENCH '+k);
   else{
    const b=run.before.get(k);
    if(b&&(b[2]!==p[2]||normalized(b[3])!==normalized(p[3])||b[7]!==p[5]))run.errors.push('预先记录与实际配对不一致 '+k);
    run.rows.set(k,{p,pre:!!b});
   }
  }
  if(tag==='BENCH_DONE'){if(run.done)run.errors.push('重复BENCH_DONE');run.done=p}
 }
 if(!run)return null;
 const rows=[...run.rows.values()],hits=rows.filter(x=>x.p[5]===x.p[7]).length,pre=rows.filter(x=>x.pre).length;
 const complete=!!run.done&&run.target===100&&run.done[1]==='complete'&&Number(run.done[2])===run.target&&rows.length===run.target&&Number(run.done[3])===hits&&Number(run.done[4])===rows.length-hits;
 const uniqueSeeds=new Set(rows.map(x=>normalized(x.p[3]))).size;
 if(run.before.size!==0&&run.before.size!==rows.length)run.errors.push('预先记录数量与结果不符');
 return {runs:runCount,rows:rows.length,hits,pre,uniqueSeeds,complete:complete&&!run.errors.length,fullyPaired:complete&&!run.errors.length&&pre===rows.length,errors:run.errors};
}
function verify(data){
 const result=strict(data);
 const bench=benchAudit(data);
 const benchLine=bench?('\nBench100：'+bench.hits+'/'+bench.rows+'；'+(bench.complete?'受控批次完成':'未完成或无效')+'；预先独立记录 '+bench.pre+'/'+bench.rows+'；'+(bench.fullyPaired?'新格式配对通过':'旧格式/缺失预先记录，不能当作严格配对证明')+(bench.errors.length?'；'+bench.errors.join('；'):'') ):'';
 if(!result.cases.length)return '没有找到最新 Mixed1 会话的拾取记录'+benchLine;
 const shifts=[];
 for(const l of data.split(/\r?\n/)){
  if(!l.includes('VL|'))continue;
  const p=l.split('VL|')[1].trim().split('|');
  if(p[0]==='AUTO'&&p[1]==='start'&&p[2]==='mixed')shifts.length=0;
  if(p[0]!=='CITY'&&p[0]!=='DETOUR')continue;
  const [a,b]=p.slice(-2);
  let delta='无法确定';
  if(seed(a)&&seed(b)){let n=normalized(a);for(let k=0;k<=256;k++){
   if(n===normalized(b)){delta=k+' 步';break}n=(Math.imul(n,1103515245)+12345)>>>0;
  }}
  shifts.push((p[0]==='CITY'?'建城':'战士移动')+'前后 RNG 状态间隔 · '+delta);
 }
 return [(result.accepted?'完整实验':'不完整或条件不符')+' · 配对命中 '+result.hits+'/'+result.scored,
  ...result.errors,...shifts,...result.cases.map(r=>r.step+' '+(r.before||'?')+' → '+(r.actual||'未配对'))].join('\n')+benchLine;
}
verify.strict=strict;verify.benchAudit=benchAudit;return verify;
})();
if(typeof module!=='undefined')module.exports=verify;
