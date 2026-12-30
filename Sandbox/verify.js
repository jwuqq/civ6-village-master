function verify(data){
 let mode=false,run=false,rows=[],c,done='',events=[],shifts=[];
 for(let l of data.split(/\r?\n/)){
 if(!l.includes('VL|'))continue;
 let p=l.split('VL|')[1].trim().split('|'),[tag,a,b,d]=p;
 if(tag==='UI ready'){mode=a==='mixed1';run=false;rows=[];events=[];done='';c=null}
 if(!mode)continue;
 if(tag==='AUTO'&&a==='start'&&b==='mixed'){run=true;rows=[];events=[];shifts=[];c=null;done='';continue}
 if(!run)continue;
 if(tag==='AUTO'&&a!=='tick'){done=p.slice(1).join('|');run=false}
 if(tag==='CITY'||tag==='DETOUR')events.push(tag+rows.length);
 if(tag==='CITY'||tag==='DETOUR'){
 const [from,to]=p.slice(-2);let delta='无法确定';
 if([from,to].every(v=>/^-?\d+$/.test(v))){
 let state=Number(from)>>>0;
 for(let i=0;i<=256;i++){
 if(state===(Number(to)>>>0)){delta=i+' 步';break}
 state=(Math.imul(state,1103515245)+12345)>>>0
 }}
 shifts.push((tag==='CITY'?'建城':'战士移动')+'前后 RNG 状态间隔 · '+delta)
 }
 if(tag==='CASE'){c={key:p[9],step:a,type:b,xy:p[3]+','+p[4]};rows.push(c)}
 if(c&&c.key===a&&tag==='BEFORE')c.guess=b;
 if(c&&c.key===a&&tag==='CHECK'&&b&&b===c.guess&&d){c.actual=d;c=null}
 if(tag==='SKIP')c=null
 }
 if(!rows.length)return '没有找到最新 Mixed1 会话的拾取记录';
 let scored=rows.filter(r=>r.actual),hit=scored.filter(r=>r.guess===r.actual).length;
 let valid=done==='complete|6|'+hit&&scored.length===6&&rows.length===6&&events.join()==='CITY2,DETOUR4'&&new Set(rows.map(r=>r.xy)).size===6&&rows.every((r,i)=>r.step==i+1&&r.type===['no_city','city','after_warrior'][i>>1]);
 return [(valid?'完整实验':'不完整或条件不符')+' · 配对命中 '+hit+'/'+scored.length,...shifts,...rows.map(r=>r.step+' '+r.type+' '+(r.guess||'?')+' → '+(r.actual||'未配对'))].join('\n')
}
if(typeof module!=='undefined')module.exports=verify;
