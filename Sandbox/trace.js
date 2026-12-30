'use strict';
const HUT='Choosing a Goody Hut Type',SUB='Choosing a Sub Type';
function seed32(x){
 if(!/^-?\d+$/.test(x)||+x< -2147483648||+x>4294967295)return null;
 return +x>>>0
}
function traceAudit(lua,csv){
 const calls=[],starts=new Map(),ends=new Map();
 const add=(map,k,i)=>{if(!map.has(k))map.set(k,[]);map.get(k).push(i)};
 const lines=csv.split(/\r?\n/);
 for(let i=0;i<lines.length;i++){
  const line=lines[i].trim();if(!line||/^Game Turn,/i.test(line))continue;
  const [t,n,x,s,stream,...rest]=line.split(',').map(v=>v.trim());
  if(stream&&stream!=='sync')continue;
  const seed=seed32(s),index=calls.length;
  if(stream!=='sync'||seed===null||![t,n,x].every(z=>/^\d+$/.test(z))||+n<1||+n>4294967295){
   calls.push({valid:false});continue
  }
  const next=(Math.imul(seed,1103515245)+12345)>>>0;
  const row={turn:+t,n:+n,x:+x,seed,next,label:rest.join(', '),line:i+1,valid:Math.floor((next>>>16)*n/65536)===+x};
  calls.push(row);add(starts,row.turn+':'+seed,index);add(ends,row.turn+':'+next,index)
 }
 const linked=(i,j)=>calls[i]?.valid&&calls[j]?.valid&&calls[i].turn===calls[j].turn&&calls[i].next===calls[j].seed;
 const pairs=[];
 for(let i=0;i<calls.length;i++)if(calls[i].label===HUT&&calls[i+1]?.label===SUB&&linked(i,i+1))pairs.push(i);
 let events=[],rewards=[],active=false,mixed=false,ready=false;
 for(const line of lua.split(/\r?\n/)){
  if(!line.includes('VL|'))continue;
  const p=line.split('VL|')[1].trim().split('|'),[tag,a,b]=p;
  if(tag==='UI ready'){events=[];rewards=[];active=false;mixed=a==='mixed1';ready=true;continue}
  if(!ready)continue;
  if(tag==='AUTO'&&a==='start'&&b==='mixed'&&mixed){events=[];rewards=[];active=true;continue}
  if(tag==='AUTO'&&a!=='tick')active=false;
  if(mixed&&!active)continue;
  if(tag==='GoodyHutReward'&&p[4]==='0')rewards.push({turn:+b,after:seed32(p[3]),hash:p[7]});
  if(active&&['CITY','DETOUR'].includes(tag)){
   const shape=p.length===(tag==='CITY'?3:6);
   events.push({name:tag==='CITY'?'建城':'战士移动',from:shape?seed32(p.at(-2)):null,to:shape?seed32(p.at(-1)):null})
  }
 }
 for(const ev of events){
  const {from,to}=ev;
  if(from===null||to===null){ev.status='标记无效';continue}
  const at=starts.get('1:'+from)||[];
  if(from===to){ev.status='前后状态相同，无法独立归因';continue}
  if(at.length!==1){ev.status=at.length?'起点重复':'未找到起点';continue}
  let i=at[0];
  while(i<calls.length&&i-at[0]<4096&&calls[i].valid&&(i===at[0]||linked(i-1,i))){
   if(calls[i].next===to){
    ev.count=i-at[0]+1;ev.status='连续 '+ev.count+' 次调用';ev.labels=calls.slice(at[0],i+1).map(r=>r.label);break
   }
   i++
  }
  if(!ev.status)ev.status='未找到连续终点';
 }
 let previous=-1;
 for(const r of rewards){
  const end=ends.get(r.turn+':'+r.after)||[];
  if(end.length!==1){r.status=end.length?'重复终点':'无匹配终点';continue}
  const j=end[0];let i=j;
  while(i>0&&j-i<4096&&calls[i].label!==SUB&&calls[i].label!==HUT&&linked(i-1,i))i--;
  if(i<=0||calls[i].label!==SUB||calls[i-1].label!==HUT||!linked(i-1,i)||i-1<=previous){r.status='断链或顺序异常';continue}
  const g=calls[i-1],sub=calls[i];
  r.before=g.seed;r.line=g.line;r.range=[g.n,g.x,sub.n,sub.x];r.extra=calls.slice(i+1,j+1).map(v=>v.label);
  r.gap=previous>=0&&i-1===previous+1&&linked(previous,i-1)?0:null;
  previous=j;r.status='已对齐'
 }
 return {sync:calls.length,invalid:calls.filter(r=>!r.valid).length,pairs:pairs.length,events,rewards}
}
function describeTrace(a){
 const ok=a.rewards.filter(r=>r.range);
 return ['同步记录 '+a.sync+' · 异常 '+a.invalid+' · 连续抽取对 '+a.pairs,
 '奖励回调对齐 '+ok.length+'/'+a.rewards.length+' · 相邻拾取间无额外调用 '+ok.filter(r=>r.gap===0).length+' 段',
 ...a.events.map(e=>e.name+' · '+e.status+(e.labels?'\n'+e.labels.slice(0,6).join(' → '):'')),
 ...a.rewards.map((r,i)=>(i+1)+' · '+(r.range?'第 '+r.line+' 行 · '+r.range[1]+'/'+r.range[0]+' → '+r.range[3]+'/'+r.range[2]+' · 后续 '+r.extra.length+' 次':r.status)),
 ...(a.events.length?[]:['无 Mixed1 建城或战士移动标记'])].join('\n')
}
if(typeof module!=='undefined')module.exports={traceAudit,describeTrace};
