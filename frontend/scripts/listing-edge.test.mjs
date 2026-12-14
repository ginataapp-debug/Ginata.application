import assert from "node:assert/strict";
import test from "node:test";
import { serve } from "./listing-edge.mjs";

test("cache only listing markup and photos, always fetch date queries", async () => {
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
  await read(photo, "/api/media/image.webp", true);
  assert.equal((await read(photo, "/api/media/image.webp", true)).headers.get("X-Ginata-Cache"), "HIT");
  assert.equal(responses.get(photo).headers.get("Cache-Control"), "public, max-age=300");
  assert.equal((await read(listing + "/missing", "/api/missing")).status, 404);
  assert.equal(responses.has(listing + "/missing"), false);
});

test("old listing links keep path and dates on the Kenyan domain", async () => {
  const worker = (await import("./listing-edge.mjs")).default;
  const path = "/stay/home/signed?check_in=2027-02-01&guests=2";
  const response = worker.fetch(new Request("https://ginata-application.pages.dev" + path), {}, {});
  assert.equal(response.status, 302);
  assert.equal(response.headers.get("location"), "https://ginata.co.ke" + path);
  assert.equal(worker.fetch(new Request("https://ginata.co.ke" + path), {}, {waitUntil(){}}).status, 404);
});

test("web entry points redirect only the old host and preserve query parameters", async () => {
  const worker = (await import("./listing-edge.mjs")).default;
  const {readFile} = await import("node:fs/promises");
  const script = await readFile(new URL("./build_cloudflare.sh",import.meta.url),"utf8");
  const routes = JSON.parse(script.split("\n").find(line => line.startsWith('{"version":1'))).include;
  for (const path of ["/", "/app/", "/app", "/admin", "/download", "/privacy", "/account-deletion", "/robots.txt", "/sitemap.xml"]) {
    assert.ok(routes.includes(path));
    const suffix = path + "?mode=signup&source=test";
    const res = worker.fetch(new Request("https://ginata-application.pages.dev" + suffix), {}, {});
    assert.equal(res.status,302);
    const www = worker.fetch(new Request("https://www.ginata.co.ke" + suffix), {}, {});
    assert.equal(www.headers.get("Location"), "https://ginata.co.ke" + suffix);
    assert.equal(res.headers.get("Location"),"https://ginata.co.ke" + suffix);
    const env = {ASSETS:{fetch: () => new Response("app")}};
    assert.equal(worker.fetch(new Request("https://ginata.co.ke" + suffix), env, {}).status,200);
  }
});
