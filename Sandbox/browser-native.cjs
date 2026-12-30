const fs=require('node:fs'),os=require('node:os'),path=require('node:path'),{spawn}=require('node:child_process'),{pathToFileURL}=require('node:url'),assert=require('node:assert/strict');
const chromePath=process.env.CHROME_PATH||'C:/Program Files/Google/Chrome/Application/chrome.exe';
const profile=fs.mkdtempSync(path.join(os.tmpdir(),'VillageLabBeta-test-'));
const chrome=spawn(chromePath,['--headless=new','--disable-gpu','--remote-debugging-port=0','--user-data-dir='+profile,'--no-first-run','--no-default-browser-check','--disable-extensions','about:blank'],{windowsHide:true,stdio:'ignore'});
const delay=ms=>new Promise(r=>setTimeout(r,ms));
let ws;
async function waitFor(f,label,n=50){let detail;for(let i=0;i<n;i++){try{const v=await f();if(v)return v}catch(e){detail=e.message}await delay(140)}throw Error('timed out: '+label+' '+(detail||''))}
(async()=>{try{
 const port=await waitFor(()=>fs.readFileSync(path.join(profile,'DevToolsActivePort'),'utf8').split(/\r?\n/)[0],'browser port');
 const tab=await waitFor(async()=>{let a=await(await fetch('http://127.0.0.1:'+port+'/json/list')).json();return a.find(x=>x.type==='page')},'browser target');
 ws=new WebSocket(tab.webSocketDebuggerUrl);await new Promise((ok,fail)=>{ws.onopen=ok;ws.onerror=fail});
 let id=0,pending=new Map(),errors=[];
 ws.onmessage=e=>{const m=JSON.parse(e.data);if(m.method==='Runtime.exceptionThrown')errors.push(m.params.exceptionDetails.exception?.description||m.params.exceptionDetails.text);if(m.id&&pending.has(m.id)){const [ok,fail]=pending.get(m.id);pending.delete(m.id);m.error?fail(Error(m.error.message)):ok(m.result)}};
 const send=(method,params={})=>new Promise((ok,fail)=>{const i=++id;pending.set(i,[ok,fail]);ws.send(JSON.stringify({id:i,method,params}))});
 const evalJS=async expression=>{const x=await send('Runtime.evaluate',{expression,returnByValue:true});if(x.exceptionDetails)throw Error(x.exceptionDetails.exception?.description||x.exceptionDetails.text);return x.result.value};
 await send('Page.enable');await send('Runtime.enable');await send('DOM.enable');
 await send('Page.navigate',{url:pathToFileURL(path.resolve(__dirname,'VillageLab.html')).href});
 await waitFor(async()=>{if(errors.length)throw Error(errors.join(';'));return await evalJS("document.querySelector('#baseline')?.textContent.trim()==='6/6'")},'initial replay');
 assert.equal(await evalJS("document.querySelector('#baseline').textContent.trim()"),'6/6');
 assert.equal(await evalJS("document.querySelector('#flag_canXP')!==null && document.querySelector('#flag_freeTech')!==null"),true);
 await evalJS("document.querySelector('#mix').click()");
 assert.equal(await evalJS("document.querySelectorAll('#mixout div').length"),6);
 async function importLog(rel,expected){
   const root=(await send('DOM.getDocument')).root.nodeId;
   const nodeId=(await send('DOM.querySelector',{nodeId:root,selector:'#file'})).nodeId;
   await send('DOM.setFileInputFiles',{nodeId,files:[path.resolve(__dirname,rel)]});
   await waitFor(async()=>{if(errors.length)throw Error(errors.join(';'));return await evalJS("document.querySelector('#report').textContent.includes("+JSON.stringify(expected)+")")},expected);
 }
 await importLog('../snapshot/Mixed1-saved001-run2/Lua.log','完整实验 · 配对命中 6/6');
 await importLog('../snapshot/Bench100-saved001-run2/Lua.log','Bench100：100/100');
 assert.equal(await evalJS("document.querySelector('#report').textContent.includes('预先独立记录 0/100')"),true);
 assert.deepEqual(errors,[]);
 console.log('HEADLESS CHROME PASS: startup, 6/6 replay, settings, mixed, actual log import, legacy Bench100 provenance warning, zero page exceptions.');
 }finally{if(ws)ws.close();chrome.kill();await delay(500);const resolved=path.resolve(profile);if(path.dirname(resolved)===path.resolve(os.tmpdir())&&path.basename(resolved).startsWith('VillageLabBeta-test-')){try{fs.rmSync(resolved,{recursive:true,force:true,maxRetries:3,retryDelay:100})}catch(e){console.log('Temporary isolated browser profile cleanup pending')}}}})().catch(e=>{console.error(e);process.exitCode=1});
