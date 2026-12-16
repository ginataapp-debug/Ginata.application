import {readFileSync} from "node:fs";
import {runInNewContext} from "node:vm";
import {webcrypto,createHash} from "node:crypto";
import assert from "node:assert/strict";
import test from "node:test";

const source = readFileSync(new URL("../web/ginata-alerts.js",import.meta.url),"utf8");
const root = "https://ginata.co.ke/app/";
test("permission is requested only from enable, subscription can be rotated and removed",async()=>{
  const window={isSecureContext:true,PushManager:{},Notification:{}};
  let asks=0, reg, sub, unregistered=0;
  const Notification={permission:"default",async requestPermission(){asks++;return this.permission="granted"}};
  const endpoint="https://fcm.googleapis.com/fcm/send/example";
  const serviceWorker={
    async getRegistration(){return reg},
    async register(url,{scope}){
      assert.equal(url,"ginata-push.js");
      assert.equal(scope,root+"alerts/");
      return reg={scope,active:{},pushManager:{
        async getSubscription(){return sub},
        async subscribe(options){
          assert.ok(options.userVisibleOnly);
          return sub={options:{applicationServerKey:options.applicationServerKey.buffer},endpoint,
            toJSON(){return {endpoint,keys:{auth:"abc",p256dh:"def"}}},
            async unsubscribe(){sub=null;unregistered++}};
        }
      }};
    }
  };
  runInNewContext(source,{window,Notification,document:{baseURI:root},navigator:{serviceWorker},
                           URL,atob,TextEncoder,crypto:webcrypto});
  const run=async (action,key="Aw")=>JSON.parse(await window.ginataAlerts(action,key));
  assert.equal((await run("status")).state,"off");
  assert.equal(asks,0);
  const on=await run("enable");
  assert.equal(on.id,createHash("sha256").update(endpoint).digest("hex"));
  assert.equal((await run("status")).state,"on");
  assert.equal(asks,1);
  await run("enable","AQ");
  assert.equal(unregistered,1);
  assert.equal((await run("disable")).state,"off");
  assert.equal(unregistered,2);
  Notification.permission="denied";
  assert.equal((await run("enable")).state,"blocked");
  window.isSecureContext=false;
  assert.equal((await run("enable")).state,"unsupported");
});

test("a click opens only the inbox even for untrusted notification data", async()=>{
  const listeners={};
  let target,closed=false;
  const self={addEventListener:(k,v)=>listeners[k]=v,location:{href:root+"ginata-push.js"},
    clients:{openWindow:async url=>{target=url}}};
  runInNewContext(readFileSync(new URL("../web/ginata-push.js",import.meta.url),"utf8"),{self,URL});
  await new Promise(resolve=>listeners.notificationclick({waitUntil:resolve,notification:{
    data:{url:"https://example.org/"},close:()=>closed=true}}));
  assert.ok(closed);
  assert.equal(target,root+"?inbox=1");
});
