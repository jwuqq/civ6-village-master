const {traceAudit,describeTrace}=require('./trace'),{draw}=require('./engine');
const assert=require('node:assert/strict'),read=f=>require('fs').readFileSync('../snapshot/'+f,'utf8');
const lua=read('Rome-NoCity-6/Lua.log'),csv=read('Rome-NoCity-6/RandCalls.csv');
let result=traceAudit(lua,csv);
assert.deepEqual([result.sync,result.invalid,result.pairs],[652,0,6]);
assert.deepEqual(result.rewards.map(r=>r.extra.length),[1,0,1,1,1,0]);
assert.equal(result.rewards.filter(r=>r.gap===0).length,5);
assert.equal(traceAudit(lua,csv+'\n'+csv).rewards.filter(r=>r.range).length,0);
assert.equal(traceAudit(lua+'\nVL|UI ready|mixed1',csv).rewards.length,0);
assert.equal(traceAudit(lua,csv.replace('2400, 1705','2400, 1706')).pairs,5);
const header='VL|UI ready|mixed1\nVL|AUTO|start|mixed\n';
let rows=[],states=[123];
for(let i=0;i<300;i++){
 const seed=states.at(-1),[next,x]=draw(seed,50);
 rows.push('1, 50, '+x+', '+seed+', sync, event');states.push(next);
}
const log=header+'VL|CITY|123|'+(states[299]|0)+'\nVL|DETOUR|7|2|3|'+states[299]+'|'+states[300];
const events=(r,l=log)=>traceAudit(l,r.join('\n')).events;
assert.deepEqual(events(rows).map(e=>e.count),[299,1]);
assert.equal(events(rows.slice(1))[0].count,undefined);
assert.equal(events(rows.concat(rows))[0].count,undefined);
assert.equal(events(rows.filter((_,i)=>i!==80))[0].count,undefined);
assert.equal(events(rows,header+'VL|CITY|0|0')[0].count,undefined);
assert.equal(events(rows,header+'VL|CITY|NA|2')[0].count,undefined);
assert.equal(events(rows,log+'\nVL|UI ready|mixed1').length,0);
for(const dir of ['','Range-1731/','Rome-NoCity-6/']){
 const data=traceAudit(dir?read(dir+'Lua.log'):'',read(dir+'RandCalls.csv'));
 console.log(dir||'snapshot/',data.sync,data.invalid,data.pairs)
}
console.log('trace tests PASS')
