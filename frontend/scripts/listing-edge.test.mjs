import assert from "node:assert/strict";
import test from "node:test";
import { serve } from "./listing-edge.mjs";

test("cache listing markup but always recheck photos and date queries", async () => {
  const responses = new Map();
  globalThis.caches = {
    default: {
      match: async (key) => responses.get(key.url)?.clone(),
      put: async (key, value) => responses.set(key.url, value.clone()),
    },
  };
  const requests = [];
  globalThis.fetch = async (url) => {
    requests.push(url.toString());
    if (url.pathname.endsWith("/missing")) return new Response("", { status: 404 });
    const headers = url.pathname.includes("/media/")
      ? { "Content-Type": "image/webp" }
      : { "X-Ginata-Edge-Cache": "listing" };
    return new Response("origin", { headers });
  };
  const read = async (url, path, photo = false) => {
    const pending = [];
    const response = await serve({
      request: new Request(url),
      waitUntil: (promise) => pending.push(promise),
    }, path, photo);
    await Promise.all(pending);
    return response;
  };

  const listing = "https://ginata.example/stay/house/signed";
  assert.equal((await read(listing, "/api/listing")).headers.get("X-Ginata-Cache"), "MISS");
  const hit = await read(listing, "/api/listing");
  assert.equal(hit.headers.get("X-Ginata-Cache"), "HIT");
  assert.match(hit.headers.get("X-Robots-Tag"), /noindex/);
  assert.equal(hit.headers.get("Referrer-Policy"), "no-referrer");
  assert.equal(hit.headers.get("Cache-Control"), "private, no-store");
  assert.equal(responses.get(listing).headers.get("Cache-Control"), "public, max-age=60");
  for (let i = 0; i < 2; i++) {
    const availability = await read(listing + "?guests=2&ignore=token", "/api/listing");
    assert.equal(availability.headers.get("X-Ginata-Cache"), "BYPASS");
  }
  assert.deepEqual(requests.slice(1), [
    "https://ginata-backend.onrender.com/api/listing?guests=2",
    "https://ginata-backend.onrender.com/api/listing?guests=2",
  ]);
  const photo = "https://ginata.example/stay-media/image.webp";
  assert.equal((await read(photo, "/api/media/image.webp", true)).status, 200);
  assert.equal(responses.has(photo), false);
  responses.set(photo, new Response("previously published"));
  const revoked = await read(photo, "/api/media/missing", true);
  assert.equal(revoked.status, 404);
  assert.equal(revoked.headers.get("X-Ginata-Cache"), "BYPASS");
  assert.equal((await read(listing + "/missing", "/api/missing")).status, 404);
  assert.equal(responses.has(listing + "/missing"), false);
});

test("storefronts bypass caches and revocation is reflected on the next request", async () => {
  const { default: worker } = await import("./listing-edge.mjs");
  const token = "A".repeat(43);
  const path = "/host/" + token;
  let attempts = 0;
  globalThis.fetch = async (url, init) => {
    assert.equal(url.href, "https://staging.example.com" + path);
    assert.equal(init.cache, "no-store");
    assert.equal(init.headers, undefined);
    attempts++;
    if (attempts > 1) return new Response(null, {status: 404});
    return new Response("<h1>Garden Homes</h1>", {headers: {"Content-Type": "text/html"}});
  };
  const env = {GINATA_API_ORIGIN: "https://staging.example.com"};
  const read = () => worker.fetch(new Request("https://preview.example.com" + path + "?ignored=1", {
    headers: {Cookie: "private=session", Authorization: "Bearer private"},
  }), env);
  assert.equal((await read()).status, 404);
  assert.equal(attempts, 0);
  env.STOREFRONT_SHARING = "true";
  const first = await read();
  assert.equal(first.status, 200);
  assert.equal(first.headers.get("Cache-Control"), "private, no-store");
  assert.equal(first.headers.get("Referrer-Policy"), "no-referrer");
  assert.match(await first.text(), /Garden Homes/);
  const revoked = await read();
  assert.equal(revoked.status, 404);
  assert.equal(revoked.headers.get("Cache-Control"), "private, no-store");
  assert.equal(attempts, 2);
});

test("storefront forwards only guest filters", async () => {
  const {default: worker} = await import("./listing-edge.mjs");
  const path = "/host/" + "B".repeat(43);
  let forwarded;
  globalThis.fetch = async url => {
    forwarded = Object.fromEntries(url.searchParams);
    return new Response("ok", {headers: {"Content-Type":"text/html"}});
  };
  await worker.fetch(new Request("https://test.example"+path+"?city=Lake&guests=2&budget=9000&token=hidden"),
    {STOREFRONT_SHARING:"true", GINATA_API_ORIGIN:"https://example.com"});
  assert.deepEqual(forwarded, {guests:"2",city:"Lake",budget:"9000"});
});

test("old listing links keep path and dates on the Kenyan domain", async () => {
  const worker = (await import("./listing-edge.mjs")).default;
  const path = "/stay/home/signed?check_in=2027-02-01&guests=2";
  const response = await worker.fetch(new Request("https://ginata-application.pages.dev" + path), {}, {});
  assert.equal(response.status, 302);
  assert.equal(response.headers.get("location"), "https://ginata.co.ke" + path);
  assert.equal((await worker.fetch(new Request("https://ginata.co.ke" + path), {}, {waitUntil(){}})).status, 404);
});

test("web entry points redirect only the old host and preserve query parameters", async () => {
  const worker = (await import("./listing-edge.mjs")).default;
  const {readFile} = await import("node:fs/promises");
  const script = await readFile(new URL("./build_cloudflare.sh",import.meta.url),"utf8");
  const routes = JSON.parse(script.split("\n").find(line => line.startsWith('{"version":1'))).include;
  for (const path of ["/", "/app/", "/app", "/admin", "/download", "/privacy", "/account-deletion", "/robots.txt", "/sitemap.xml"]) {
    assert.ok(routes.includes(path));
    const suffix = path + "?mode=signup&source=test";
    const res = await worker.fetch(new Request("https://ginata-application.pages.dev" + suffix), {}, {});
    assert.equal(res.status,302);
    const www = await worker.fetch(new Request("https://www.ginata.co.ke" + suffix), {}, {});
    assert.equal(www.headers.get("Location"), "https://ginata.co.ke" + suffix);
    assert.equal(res.headers.get("Location"),"https://ginata.co.ke" + suffix);
    const env = {ASSETS:{fetch: () => new Response("app")}};
    assert.equal((await worker.fetch(new Request("https://ginata.co.ke" + suffix), env, {})).status,200);
  }
});

test("production storefront preserves the search on a temporary failure and respects opt-out", async () => {
  const worker = (await import("./listing-edge.mjs")).default;
  const request = new Request("https://ginata.co.ke/host/" + "a".repeat(43) + "?city=Garden&guests=2");
  let calls = 0;
  globalThis.fetch = async () => { calls++; throw new Error("timeout"); };
  const result = await worker.fetch(request, {});
  assert.equal(result.status,503);
  assert.equal(result.headers.get("Retry-After"),"5");
  assert.match(result.headers.get("Cache-Control"),/no-store/);
  const html=await result.text();
  assert.match(html, /href="">Try again/);
  assert.ok(!html.includes("Garden"));
  assert.equal((await worker.fetch(request, {STOREFRONT_SHARING:"false"})).status,404);
  assert.equal(calls,1);
});

test("storefront loads the same accessible date and guest picker as single listings", async () => {
  const worker = (await import("./listing-edge.mjs")).default;
  globalThis.fetch = async () => new Response("<html><head></head><body>Homes</body></html>",{headers:{"Content-Type":"text/html"}});
  const response = await worker.fetch(new Request("https://ginata.co.ke/host/"+"b".repeat(43)),{});
  assert.equal(response.status,200);
  assert.match(response.headers.get("Content-Security-Policy"),/script-src 'self'/);
  const html=await response.text();
  assert.match(html,/stay-picker\.css/);
  assert.match(html,/stay-picker\.js/);
});
