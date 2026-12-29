const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const src = fs.readFileSync(__dirname + '/../ginata property website/assets/metrics.js','utf8');
const origin = 'https://ginata.co.ke';
function run(path, consent, configured = true, gpc = false) {
  const scripts = [], buttons = [], window = {};
  let click;
  const context = {
    window, URL, navigator: {globalPrivacyControl:gpc},
    location: Object.assign(new URL(path, origin), {reload(){}}),
    localStorage: {getItem:()=>consent, setItem:(_,v)=>context.saved=v},
    document: {
      cookie:'_ga=test',
      createElement:()=>({style:{},append:(_,b)=>buttons.push(b)}),
      querySelector:()=>({before(){}}),
      head:{append:s=>scripts.push(s)},
      addEventListener:(_,fn)=>click=fn,
    },
  };
  vm.runInNewContext(configured ? src.replace("const id = '';","const id = 'G-TEST123456';") : src, context);
  return {scripts, window, buttons, context, follow:href=>click({target:{closest:()=>({href})}})};
}
for (const path of ['/admin/', '/app/', '/stay/abc', '/?invite=private', '/#token', 'https://staging.ginata.co.ke/']) {
  assert.equal(run(path,'yes').scripts.length,0);
}
assert.equal(run('/','yes',false).scripts.length,0);
assert.equal(run('/','yes',true,true).scripts.length,0);
const initial = run('/',null);
assert.equal(initial.scripts.length,0);
initial.buttons[0].onclick();
assert.equal(initial.context.saved,'yes');
const active = run('/download','yes');
assert.equal(active.scripts.length,1);
active.follow(origin+'/app/?mode=signup');
active.follow('https://github.com/ginataapp-debug/Ginata.application/releases/download/android-v1.0.0-build.27/Ginata-android-universal.apk');
active.follow(origin+'/app/?invite=private');
assert.equal(active.window.dataLayer.filter(a=>a[0]==='event').map(a=>a[1]).join(','),'page_view,signup_click,apk_download_click');
assert.ok(!JSON.stringify(active.window.dataLayer).includes('private'));
active.buttons[0].onclick();
assert.equal(active.context.saved,'no');
assert.equal(active.window['ga-disable-G-TEST123456'],true);
console.log('Public page scope, opt-in, events and withdrawal passed');
