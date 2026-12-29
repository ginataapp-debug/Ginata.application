import {spawn} from 'node:child_process';
import {mkdtemp, readFile, writeFile, rm, realpath} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join, resolve, relative, isAbsolute} from 'node:path';
import {pathToFileURL} from 'node:url';
import assert from 'node:assert/strict';
const repo=resolve(import.meta.dirname,'..');
const chrome=process.env.CHROME_PATH || 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe';
const output=process.env.GINATA_HOLIDAY_QA_OUTPUT;
const profile=await mkdtemp(join(tmpdir(),'ginata-holiday-qa-'));
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
const browser=spawn(chrome,['--headless=new','--no-first-run','--disable-default-apps',
  '--disable-background-networking','--disable-sync','--remote-debugging-port=0',
  '--user-data-dir='+profile,'--autoplay-policy=no-user-gesture-required','about:blank'],
  {windowsHide:true,stdio:'ignore'});
let socket, seq=0;
const pending=new Map(), errors=[];
async function until(fn,timeout=10000){
  const start=Date.now();
  while(Date.now()-start<timeout){try {const value=await fn();if(value)return value;}catch{} await sleep(45);}
  throw new Error('Timed out waiting for condition');
}
async function rpc(method,params={}){
  const id=++seq;
  return new Promise((resolve,reject)=>{
    const timer=setTimeout(()=>{pending.delete(id);reject(new Error('CDP timeout '+method));},10000);
    pending.set(id,{resolve:(value)=>{clearTimeout(timer);resolve(value)},reject:(e)=>{clearTimeout(timer);reject(e)}});
    socket.send(JSON.stringify({id,method,params}));
  });
}
async function evaluate(expression){
  const result=await rpc('Runtime.evaluate',{expression,returnByValue:true,awaitPromise:true});
  if(result.exceptionDetails)throw new Error(result.exceptionDetails.text);
  return result.result.value;
}
async function shot(name) {
  if(!output)return;
  const {data}=await rpc('Page.captureScreenshot',{format:'png',captureBeyondViewport:false});
  await writeFile(join(output,name),Buffer.from(data,'base64'));
}
async function mouse(type,x,y,buttons=0){
  await rpc('Input.dispatchMouseEvent',{type,x,y,button:type==='mouseMoved'?'none':'left',buttons,clickCount:type==='mouseMoved'?0:1});
}
try{
  const port=(await until(async()=>{const value=await readFile(join(profile,'DevToolsActivePort'),'utf8');return value.split(/\r?\n/)[0];})).trim();
  const targets=await (await fetch('http://127.0.0.1:'+port+'/json/list')).json();
  const tab=targets.find(x=>x.type==='page');
  socket=new WebSocket(tab.webSocketDebuggerUrl);
  await new Promise((res,rej)=>{socket.addEventListener('open',res,{once:true});socket.addEventListener('error',rej,{once:true});});
  socket.addEventListener('message',e=>{
    const msg=JSON.parse(e.data);
    if(msg.id&&pending.has(msg.id)){const p=pending.get(msg.id);pending.delete(msg.id);msg.error?p.reject(new Error(JSON.stringify(msg.error))):p.resolve(msg.result);}
    if(msg.method==='Runtime.exceptionThrown')errors.push(msg.params.exceptionDetails.exception?.description||msg.params.exceptionDetails.text);
  });
  await rpc('Page.enable');await rpc('Runtime.enable');await rpc('Network.enable');
  await rpc('Network.setBlockedURLs',{urls:['https://*','http://*']});
  await rpc('Page.addScriptToEvaluateOnNewDocument',{source:"Date.now=()=>Date.parse('2026-12-28T17:00:00Z')"});
  await rpc('Emulation.setDeviceMetricsOverride',{width:1366,height:900,deviceScaleFactor:1,mobile:false});
  await rpc('Page.navigate',{url:pathToFileURL(join(repo,'ginata property website','index.html')).href});
  await until(()=>evaluate("Boolean(document.querySelector('dialog.ginata-intro[open] .rope-grip'))"));
  await until(()=>evaluate("document.querySelector('.lodge-film video').readyState>=2"));
  assert.ok(await evaluate("document.querySelector('.lodge-film video').muted"),'film must be silent');
  await evaluate("(()=>{const v=document.querySelector('.lodge-film video');window.loops=0;let prev=v.currentTime;v.ontimeupdate=()=>{if(prev>5 && v.currentTime<2)window.loops++;prev=v.currentTime};v.playbackRate=3})()");
  await sleep(850);
  await shot('christmas-lodge-intro.png');
  await sleep(6200);
  assert.ok(await evaluate("window.loops>=2 && !document.querySelector('.lodge-film video').paused"),'lodge must play through multiple loops');
  await evaluate("document.querySelector('.lodge-film video').playbackRate=1");
  assert.ok(await evaluate("Boolean(document.querySelector('dialog.ginata-intro[open]'))"),'Splash must survive automatic animation duration');
  assert.ok(await evaluate("!document.querySelector('.intro-progress')"),'No splash timer UI');
  const stage = "JSON.stringify(['.ginata-intro','.snow-globe','.ginata-intro strong','.ginata-intro p','.intro-skip'].map(s=>document.querySelector(s).getBoundingClientRect()))";
  const before=await evaluate(stage);
  const resting=await evaluate("document.querySelector('.rope-ring').getAttribute('transform')");
  await mouse('mousePressed',180,290,1);
  await mouse('mouseMoved',180,490,1);
  await mouse('mouseReleased',180,490);
  await sleep(450);
  assert.equal(await evaluate(stage),before,'background swipes must not move the splash');
  await evaluate("document.querySelector('.glass-ball').click()");
  assert.ok(await evaluate("document.querySelector('.glass-ball').getAnimations().length>0 && document.querySelector('.flurry').getAnimations({subtree:true}).length>20"),'tap rocks the glass and tosses snow');
  await sleep(280);
  assert.equal(await evaluate(stage),before,'shaking never moves the fixed socket or greeting');
  assert.ok(await evaluate("(()=>{const base=document.querySelector('.globe-base').getBoundingClientRect(),cord=document.querySelector('.rope-main').getBoundingClientRect();return Math.abs(base.bottom-cord.top)<7 && Math.abs(base.left+base.width/2-cord.left)<9})()"),'rope meets the base');
  await shot('globe-shake.png');
  const grip=await evaluate("(()=>{const r=document.querySelector('.rope-grip').getBoundingClientRect();return {x:r.x+r.width/2,y:r.y+r.height/2}})()");
  await mouse('mousePressed',grip.x,grip.y,1);
  await mouse('mouseMoved',grip.x+34,grip.y-18,1);
  await sleep(70);
  assert.ok((await evaluate("document.querySelector('.rope-ring').getAttribute('transform')"))!==resting);
  assert.equal(await evaluate("document.querySelector('.pull-cue').textContent"),'Tug the gold star');
  assert.equal(await evaluate(stage),before,'only the pendant should move');
  await shot('christmas-rope-stretch.png');
  await mouse('mouseReleased',grip.x+34,grip.y-18);
  await sleep(750);
  await sleep(3400);
  assert.ok(await evaluate("Boolean(document.querySelector('dialog.ginata-intro[open]'))"),'Short drag must never trigger automatic reveal');
  assert.equal(await evaluate("document.querySelector('.rope-ring').getAttribute('transform')"),resting);
  const second=await evaluate("(()=>{const r=document.querySelector('.rope-grip').getBoundingClientRect();return {x:r.x+r.width/2,y:r.y+r.height/2}})()");
  await mouse('mousePressed',second.x,second.y,1);
  await mouse('mouseMoved',second.x-175,second.y-80,1);
  assert.equal(await evaluate("document.querySelector('.pull-cue').textContent"),'Release to open');
  await mouse('mouseReleased',second.x-175,second.y-80);
  await until(()=>evaluate("!document.querySelector('dialog.ginata-intro')"));
  const numbers=await evaluate("[...document.querySelectorAll('.ny-value')].map(x=>x.textContent)");
  assert.equal(await evaluate("document.querySelector('#new-year-clock').dataset.model"),'flip');
  assert.equal(await evaluate("document.querySelectorAll('[data-timer-model]').length"),0);
  assert.deepEqual(numbers,['03','04','00','00']);
  await shot('christmas-flip-desktop.png');
  await evaluate("document.querySelector('.holiday-replay').click()");
  await until(()=>evaluate("Boolean(document.querySelector('dialog.ginata-intro[open]'))"));
  await evaluate("document.querySelector('.intro-skip').click()");
  await until(()=>evaluate("!document.querySelector('dialog.ginata-intro')"));
  await rpc('Emulation.setDeviceMetricsOverride',{width:390,height:844,deviceScaleFactor:1,mobile:true});
  await rpc('Emulation.setEmulatedMedia',{features:[{name:'prefers-reduced-motion',value:'reduce'}]});
  await rpc('Page.reload');
  await until(()=>evaluate("Boolean(document.querySelector('.ny-value'))"));
  assert.ok(await evaluate("!document.querySelector('dialog.ginata-intro[open]')"));
  assert.ok(await evaluate("document.documentElement.scrollWidth<=innerWidth+1"),'mobile horizontal overflow');
  await shot('christmas-flip-mobile.png');
  await evaluate("document.querySelector('.menu-toggle').click()");
  assert.equal(await evaluate("document.querySelector('.menu-toggle').getAttribute('aria-expanded')"),'true');
  assert.ok(await evaluate("(()=>{const r=document.querySelector('.site-nav').getBoundingClientRect();return r.left>=0&&r.right<=innerWidth+1})()"));
  await shot('christmas-mobile-navbar-open.png');
  await evaluate("document.querySelector('.menu-toggle').click()");
  assert.equal(await evaluate("document.querySelector('.menu-toggle').getAttribute('aria-expanded')"),'false');
  await evaluate("sessionStorage.clear()");
  await rpc('Emulation.setEmulatedMedia',{features:[{name:'prefers-reduced-motion',value:'no-preference'}]});
  await rpc('Page.reload');
  await until(()=>evaluate("Boolean(document.querySelector('dialog.ginata-intro[open]'))"));
  await sleep(7000);
  assert.ok(await evaluate("Boolean(document.querySelector('dialog.ginata-intro[open]'))"),'Mobile intro must wait for the guest');
  assert.ok(await evaluate("(()=>{const r=document.querySelector('.rope-grip').getBoundingClientRect();return r.top>=0&&r.bottom<=innerHeight})()"),'mobile rope fits viewport');
  await shot('christmas-mobile-manual-intro.png');
  await rpc('Emulation.setDeviceMetricsOverride',{width:740,height:320,deviceScaleFactor:1,mobile:true});
  await sleep(250);
  assert.ok(await evaluate("['.rope-grip','.intro-skip','.pull-cue'].every(sel=>{const r=document.querySelector(sel).getBoundingClientRect();return r.top>=0&&r.bottom<=innerHeight})"),'landscape controls stay visible');
  await shot('landscape.png');
  await rpc('Emulation.setDeviceMetricsOverride',{width:390,height:844,deviceScaleFactor:1,mobile:true});
  await sleep(350);
  const mobileGrip=await evaluate("(()=>{const r=document.querySelector('.rope-grip').getBoundingClientRect();return {x:r.x+r.width/2,y:r.y+r.height/2}})()");
  await rpc('Emulation.setTouchEmulationEnabled',{enabled:true});
  const touch=(type,x=0,y=0)=>rpc('Input.dispatchTouchEvent',{type,touchPoints:
    type==='touchEnd'||type==='touchCancel'?[]:[{x:mobileGrip.x+x,y:mobileGrip.y+y,id:1}]});
  await touch('touchStart');
  await touch('touchMove',-90,12);
  await touch('touchCancel');
  await sleep(750);
  assert.ok(await evaluate("Boolean(document.querySelector('dialog.ginata-intro[open]'))"),'cancel returns the charm');
  await touch('touchStart');
  await touch('touchMove',90,-80);
  await until(()=>evaluate("document.querySelector('.pull-cue').textContent==='Release to open'"));
  await shot('mobile-tug.png');
  await touch('touchEnd');
  await until(()=>evaluate("!document.querySelector('dialog.ginata-intro')"));
  assert.deepEqual(errors,[]);
  console.log('PASS: repeated playback, fixed stage, touch cancel and release, landscape, manual desktop and mobile splash after waiting, spring reset without auto-reveal, diagonal release, flip-only clock, replay, responsive navigation, reduced motion.');
}finally{
  try{socket?.close()}catch{}
  browser.kill();await sleep(400);
  try{
    const realProfile=await realpath(profile), realTemp=await realpath(tmpdir());
    const rel=relative(realTemp,realProfile);
    if(rel.startsWith('ginata-holiday-qa-')&&!rel.includes('..')&&!isAbsolute(rel)) {
      await rm(realProfile,{recursive:true,force:true,maxRetries:2,retryDelay:200});
    }
  }catch{}
}
