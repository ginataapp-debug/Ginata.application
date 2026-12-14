// Run explicitly with Node 20+. Public read-only checks. No credentials or writes.
import assert from "node:assert/strict";
const live = "https://ginata.co.ke";
const stage = "https://staging.ginata.co.ke";
const preview = "https://codex-staging-ui.ginata-application.pages.dev";
const api = "https://ginata-backend.onrender.com";
const testApi = "https://ginata-staging-api.onrender.com";
async function check(url, status, inspect, options={}) {
  const res = await fetch(url, {redirect:"manual",signal:AbortSignal.timeout(100000),...options});
  assert.equal(res.status,status,url);
  if(inspect) await inspect(res);
  if(!res.bodyUsed) await res.body?.cancel();
  console.log("PASS",status,url,options.headers?.Origin ?? "");
}
function preflight(server, origin, allowed) {
  return check(server+"/api/v1/auth/login",allowed?200:400,
    r=>assert.equal(r.headers.get("access-control-allow-origin"),allowed?origin:null),
    {method:"OPTIONS",headers:{Origin:origin,"Access-Control-Request-Method":"POST","Access-Control-Request-Headers":"content-type"}});
}
const checks = [
  check(live+"/app/",200,r=>assert.match(r.headers.get("content-type")??"",/text\/html/)),
  check(live+"/sitemap.xml",200,async r=>assert.match(await r.text(),/<loc>https:\/\/ginata\.co\.ke\/<\/loc>/)),
  check(live+"/robots.txt",200,async r=>assert.ok((await r.text()).includes("Sitemap: "+live+"/sitemap.xml"))),
  check("https://ginata-application.pages.dev/app/?mode=signup",302,r=>assert.equal(r.headers.get("location"),live+"/app/?mode=signup")),
  check(preview+"/app/",302,r=>assert.equal(r.headers.get("location"),stage+"/app/")),
  ...["/","/app/","/deployment.json","/host/test","/stay/test"].map(path=>check(stage+path,401,r=>assert.match(r.headers.get("www-authenticate")??"",/^Basic /i))),
  check(testApi+"/staging/ready",200,async r=>{const j=await r.json();assert.equal(j.environment,"staging");assert.equal(j.ready,true)}),
  preflight(api,live,true),preflight(api,stage,false),preflight(testApi,stage,true),preflight(testApi,live,false)
];
for(const result of await Promise.allSettled(checks)) if(result.status==="rejected"){
  console.error("FAIL",result.reason.message,result.reason.cause?.code??"");
  process.exitCode=1;
}
