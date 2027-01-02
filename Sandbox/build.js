const fs=require('fs'),read=f=>fs.readFileSync(f,'utf8');
const {traceAudit}=require('./trace');
const dir='../snapshot/Rome-NoCity-6/';
const archive=traceAudit(read(dir+'Lua.log'),read(dir+'RandCalls.csv'));
if(archive.rewards.length!==6||archive.rewards.some(r=>!r.range))throw Error('Archive mismatch');
const engine=read('engine.js').replace("require('../test_area/reward_catalog.json').catalogs",()=>JSON.stringify(require('../test_area/reward_catalog.json').catalogs));
fs.writeFileSync('VillageLab.html',read('ui.html').replace('//ENGINE',()=>[engine,read('forecast_ui.js'),read('verify.js'),read('trace.js'),'const archive='+JSON.stringify(archive)+';'].join('\n')));
