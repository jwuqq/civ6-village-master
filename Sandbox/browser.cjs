const {chromium}=require('playwright'), assert=require('node:assert/strict');
(async()=>{const b=await chromium.launch({headless:true,executablePath:'C:/Program Files/Google/Chrome/Application/chrome.exe'});
try{
const p=await b.newPage(),errors=[];p.on('pageerror',err=>errors.push(err.message));p.setDefaultTimeout(5000);
await p.goto(require('url').pathToFileURL(require('path').resolve('VillageLab.html')).href);
assert.equal(await p.innerText('#baseline'),'6/6');
const dir='../snapshot/Rome-NoCity-6/';
await p.setInputFiles('#file',[dir+'Lua.log',dir+'RandCalls.csv']);
await p.waitForFunction(()=>document.querySelector('#report').textContent.startsWith('无 Mixed1')&&document.querySelector('#report').textContent.includes('对齐 6/6'));
await p.setInputFiles('#file',[dir+'RandCalls.csv']);
await p.waitForFunction(()=>document.querySelector('#report').textContent.includes('请选择'));
await p.click('#sample');assert((await p.innerText('#report')).includes('5 段'));
await p.click('#found');await p.fill('#at','100');await p.press('#at','Enter');await p.selectOption('#contact','yes');
for(let k of ['hurt','trade','resource'])await p.check('#flag_'+k);
await p.click('#counts');
for(let [name,n] of [['base',18],['rf',18],['gs',22]]){
 await p.selectOption('#rules',name);assert.equal(await p.locator('#entries .ok').count(),n);
 await p.selectOption('#target','38');await p.click('#go');
 let expected=await p.innerText('#next');await p.locator('#routes button').first().click();
 assert((await p.innerText('#events')).includes(expected));await p.click('#undo');
 assert.equal(await p.innerText('#next'),expected);
}
await p.click('#reset');await p.click('#mix');assert.equal(await p.locator('#mixout div').count(),6);await p.click('#demo');console.log(await p.innerText('#stats'));
await p.setViewportSize({width:390,height:844});console.log('width',await p.evaluate(()=>document.documentElement.scrollWidth));assert.deepEqual(errors,[]);console.log('browser PASS')
}finally{await b.close()}})()

