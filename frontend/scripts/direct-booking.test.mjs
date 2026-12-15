import {test} from "node:test";
import assert from "node:assert/strict";
import {readFile} from "node:fs/promises";
import worker from "./listing-edge.mjs";

const host = "https://preview.example";
const id = "a".repeat(36), signature = "b".repeat(64);
const path = host+"/stay/"+id+"/"+signature;
const env = {DIRECT_BOOKING:"true", GINATA_API_ORIGIN:"https://staging.example",
  ASSETS:{fetch:async()=>new Response(await readFile(new URL("../../ginata property website/assets/stay-template.txt",import.meta.url)))}};
const post = (body, origin=host) => ({method:"POST",body,headers:{Origin:origin,"Content-Type":"application/json",
  Cookie:"session=private",Authorization:"Bearer private"}});
const run = (suffix="", init={}, flags=env) => worker.fetch(new Request(path+suffix,init),flags,{waitUntil(){}});
test("listing HTML escapes public text, uses only approved keys and supports social tracking URLs", async()=>{
  globalThis.fetch = async url=>{
    assert.equal(url,"https://staging.example/api/v1/properties/"+id+"/listing/"+signature+"/details");
    return Response.json({name:'A & B</title><script>alert(1)</script>', today:"2026-12-13",photos:["https://example.com/cover.jpg"],internal:"HIDDEN"});
  };
  const response=await run("?utm_source=chat");
  const html=await response.text();
  assert.match(html,/A &amp; B&lt;\/title&gt;/);
  assert.match(html,/og:image/);
  assert.doesNotMatch(html,/<script>alert|HIDDEN|@@/);
  assert.match(response.headers.get("Cache-Control"),/no-store/);
});
test("storefront dates keep booking enabled without forwarding search data to details", async()=>{
  globalThis.fetch=async url=>{
    assert.ok(String(url).endsWith("/details"));
    return Response.json({name:"Villa",today:"2027-01-01",photos:[]});
  };
  const legacy=await run("?check_in=2027-01-12&check_out=2027-01-15&guests=3");
  assert.equal(legacy.status,200);
  assert.match(await legacy.text(), /Villa/);
  const response=await run("?from=storefront&check_in=2027-01-12&check_out=2027-01-15&guests=3");
  assert.equal(response.status,200);
  assert.match(await response.text(),/Villa/);
});
test("legacy enquiries remain available with switch off or property disabled",async()=>{
  globalThis.caches={default:{match:async()=>null}};
  globalThis.fetch=async url=>String(url).endsWith("details")?new Response("",{status:404}):new Response("legacy");
  assert.equal(await (await run()).text(),"legacy");
  assert.equal(await (await run("",{},{DIRECT_BOOKING:"false"})).text(),"legacy");
  assert.equal((await run("/requests",post("{}"),{})).status,405);
});
test("reject cross-site, oversized or wrong-method writes locally",async()=>{
  globalThis.fetch=()=>assert.fail("unexpected fetch");
  assert.equal((await run("/quote",post("{}","https://other.example"))).status,403);
  assert.equal((await run("/requests",post("a".repeat(4097)))).status,413);
  assert.equal((await run("/requests")).status,405);
  assert.equal((await run("/requests?data=1",post("{}"))).status,400);
});
test("requests forward no browser credentials, preserve retries, filter response, never cache",async()=>{
  const body=JSON.stringify({idempotency_key:"example"});
  let sends=0;
  globalThis.fetch=async(url,options)=>{
    assert.ok(url.endsWith("/requests"));
    assert.equal(new TextDecoder().decode(options.body),body);
    assert.deepEqual(options.headers,{"Content-Type":"application/json"});
    assert.equal(options.cache,"no-store");
    sends++;
    return Response.json({reference:"R1",status:"pending",email:"hidden"},{status:201});
  };
  for(let i=0;i<2;i++){
    const result=await run("/requests",post(body));
    assert.equal(result.status,201);
    assert.deepEqual(await result.json(),{reference:"R1",status:"pending"});
    assert.match(result.headers.get("Cache-Control"),/no-store/);
  }
  assert.equal(sends,2);
});
test("conflict status survives without personal details",async()=>{
  globalThis.fetch=async()=>new Response("sensitive",{status:409});
  const res=await run("/quote",post("{}"));
  assert.equal(res.status,409);
  assert.doesNotMatch(await res.text(),/sensitive/);
});
