const origin = "https://ginata-backend.onrender.com";
const dates = new Set(["check_in", "check_out", "guests"]);

export async function serve(context, originPath, photo = false) {
  const { request, waitUntil } = context;
  const incoming = new URL(request.url);
  const availability = !photo && incoming.search.length > 0;
  const upstream = new URL(originPath, context.apiOrigin || origin);
  if (availability) {
    for (const [key, value] of incoming.searchParams) {
      if (dates.has(key)) upstream.searchParams.set(key, value);
    }
  }
  const key = new Request(incoming.origin + incoming.pathname);
  if (!availability) {
    const hit = await caches.default.match(key);
    if (hit) return browserResponse(hit, "HIT");
  }
  let response;
  try {
    response = await fetch(upstream, {
      redirect: "manual",
      cache: "no-store",
      signal: AbortSignal.timeout(25000),
    });
  } catch {
    return new Response("The listing is temporarily unavailable. Please try again.", {
      status: 503,
      headers: { "Cache-Control": "no-store", "Retry-After": "10" },
    });
  }

  const type = response.headers.get("Content-Type") || "";
  const optedIn = photo ? type.startsWith("image/") : response.headers.get("X-Ginata-Edge-Cache") === "listing";
  if (!availability && response.ok && optedIn && !response.headers.has("Set-Cookie")) {
    const copy = new Response(response.clone().body, response);
    copy.headers.set("Cache-Control", `public, max-age=${photo ? 300 : 60}`);
    waitUntil(caches.default.put(key, copy).catch(console.error));
  }
  return browserResponse(response, availability ? "BYPASS" : "MISS");
}

function browserResponse(response, status) {
  const result = new Response(response.body, response);
  result.headers.set("Cache-Control", "private, no-store");
  result.headers.set("X-Ginata-Cache", status);
  result.headers.set("X-Robots-Tag", "noindex, nofollow");
  result.headers.set("Referrer-Policy", "no-referrer");
  result.headers.delete("X-Ginata-Edge-Cache");
  return result;
}

const privateHeaders = {"Cache-Control": "private, no-store", "Referrer-Policy": "no-referrer",
  "X-Content-Type-Options": "nosniff", "X-Robots-Tag": "noindex, nofollow"};
const error = status => new Response("Please reopen the listing or try again later.", {status, headers: privateHeaders});
const escapeHtml = value => String(value ?? "").replace(/[&<>"']/g, ch =>
  ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"})[ch]);

async function booking(request, env, api, action) {
  const url = new URL(request.url);
  const write = action !== "details";
  const init = {redirect:"manual", cache:"no-store", signal:AbortSignal.timeout(55000)};
  if (write) {
    if (request.method !== "POST") return error(405);
    if (request.headers.get("Origin") !== url.origin) return error(403);
    if (url.search || request.headers.get("Content-Type")?.split(";")[0] !== "application/json") return error(400);
    if (+request.headers.get("Content-Length") > 4096) return error(413);
    const reader = request.body?.getReader();
    if (!reader) return error(400);
    const chunks = [];
    let size = 0;
    while (true) {
      const {value, done} = await reader.read();
      if (done) break;
      size += value.byteLength;
      if (size > 4096) { await reader.cancel(); return error(413); }
      chunks.push(value);
    }
    init.method = "POST";
    init.headers = {"Content-Type":"application/json"};
    init.body = await new Blob(chunks).arrayBuffer();
  }
  try {
    const result = await fetch(api + "/" + action, init);
    // An active listing without direct booking keeps its original enquiry page.
    if (!write && result.status === 404) return null;
    if (!result.ok) return error([404,409,413,422,429].includes(result.status) ? result.status : 503);
    const data = await result.json();
    if (write) {
      const fields = action === "quote"
        ? ["quote_id","nights","room_total","cleaning_fee","tax","total","currency","expires_at"]
        : ["reference","status"];
      return Response.json(Object.fromEntries(fields.map(k => [k, data[k]])), {headers:privateHeaders,status:result.status});
    }
    if (!data.name || !data.today) return error(503);
    const template = await env.ASSETS.fetch(new URL("/assets/stay-template.txt", url));
    if (!template.ok) return error(503);
    const fields = ["name","location","host_name","description","photos","amenities","house_rules",
      "cancellation_policy","max_guests","bedrooms","bathrooms","currency","nightly_rate","cleaning_fee","today"];
    const listing = Object.fromEntries(fields.map(k => [k,data[k]]));
    listing.photos = (Array.isArray(listing.photos) ? listing.photos : []).filter(
      src => typeof src === "string" && /^(https:\/\/|\/stay-media\/)/.test(src)
    );
    const values = {
      TITLE:escapeHtml(listing.name),
      PLACE:escapeHtml(listing.location),
      COVER:listing.photos.length ? '<meta property="og:image" content="'+escapeHtml(new URL(listing.photos[0],url).href)+'">' : "",
      DATA:escapeHtml(JSON.stringify(listing))
    };
    const html = (await template.text()).replace(/@@(TITLE|PLACE|COVER|DATA)@@/g, (_,key) => values[key]);
    return new Response(html, {headers:{...privateHeaders,"Content-Type":"text/html; charset=utf-8",
      "Content-Security-Policy":"default-src 'self'; img-src 'self' https:; object-src 'none'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'"}});
  } catch { return error(503); }
}

function storefrontDelay() {
  // An empty href reloads the current GET, preserving dates without reflecting guest input.
  return new Response(`<!doctype html><html lang="en"><head><meta charset="utf-8">
    <meta name="viewport" content="width=device-width,initial-scale=1">
    <title>Loading homes · Ginata</title>
    <style>body{background:#f6f8f5;color:#143a30;font:17px/1.55 system-ui;margin:0}
    main{max-width:28rem;margin:15vh auto;padding:26px}h1{font:36px/1.1 Georgia}
    a{display:inline-block;padding:12px 22px;border-radius:12px;background:#104838;color:white;text-decoration:none}</style>
    </head><body><main><strong>Ginata</strong><h1>Homes are taking longer to load</h1>
    <p>Please try again in a few seconds. Your search filters will stay in place.</p>
    <a href="">Try again</a></main></body></html>`, {status:503,headers:{
      ...privateHeaders,"Retry-After":"5","Content-Type":"text/html; charset=utf-8",
      "Content-Security-Policy":"default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; frame-ancestors 'none'"
    }});
}

async function storefront(request, apiOrigin, path) {
  if (!/^\/host\/[A-Za-z0-9_-]{43}$/.test(path)) return error(404);
  if (request.method !== "GET") return error(405);
  try {
    const upstream = new URL(path, apiOrigin);
    const filters = new URL(request.url).searchParams;
    for (const key of [...dates, "city", "budget"]) {
      if (filters.has(key)) upstream.searchParams.set(key, filters.get(key));
    }
    const result = await fetch(upstream, {
      cache: "no-store", redirect: "manual", signal: AbortSignal.timeout(55000),
    });
    if (result.status === 404) return error(404);
    if (!result.ok || !result.headers.get("Content-Type")?.startsWith("text/html")) return storefrontDelay();
    const markup = (await result.text()).replace("</head>",
      '<link rel="stylesheet" href="/assets/stay-picker.css"><script defer src="/assets/stay-picker.js"></script></head>');
    return new Response(markup, {headers: {
      ...privateHeaders, "Content-Type": "text/html; charset=utf-8",
      "Content-Security-Policy": "default-src 'none'; img-src 'self' https:; script-src 'self'; style-src 'self' 'unsafe-inline'; base-uri 'none'; frame-ancestors 'none'",
    }});
  } catch {
    return storefrontDelay();
  }
}

export default {
  async fetch(request, env, context) {
    const incoming = new URL(request.url);
    if (incoming.hostname === "ginata.co.ke") {
      env = {ASSETS:env.ASSETS, GINATA_API_ORIGIN:env.GINATA_API_ORIGIN,
        DIRECT_BOOKING:env.DIRECT_BOOKING ?? "true",
        STOREFRONT_SHARING:env.STOREFRONT_SHARING ?? "true"};
    }
    if (["ginata-application.pages.dev", "www.ginata.co.ke"].includes(incoming.hostname)) {
      incoming.host = "ginata.co.ke";
      return Response.redirect(incoming.href, 302);
    }
    const path = incoming.pathname;
    const apiOrigin = env.GINATA_API_ORIGIN || origin;
    if (path.startsWith("/host/")) {
      return env.STOREFRONT_SHARING === "true" ? storefront(request, apiOrigin, path) : error(404);
    }
    const listing = path.match(/^\/stay\/([0-9a-f-]{36})\/([0-9a-f]{64})$/);
    const photo = path.match(/^\/stay-media\/((?:[A-Za-z0-9-]{1,64}_)?[a-f0-9]{32}\.(?:jpg|png|webp|gif))$/);
    if (!path.startsWith("/stay/") && !path.startsWith("/stay-media/")) {
      return env.ASSETS.fetch(request);
    }
    const route = path.match(/^\/stay\/([0-9a-f-]{36})\/([0-9a-f]{64})(?:\/(quote|requests))?$/);
    if (route && env.DIRECT_BOOKING === "true") {
      const action = route[3];
      const params = incoming.searchParams;
      if (action || (request.method === "GET" && (params.get("from") === "storefront" || !Array.from(dates).some(key => params.has(key))))) {
        const api = apiOrigin + `/api/v1/properties/${route[1]}/listing/${route[2]}`;
        const response = await booking(request, env, api, action || "details");
        if (response) return response;
      }
    }
    if (request.method !== "GET") {
      return new Response("Method not allowed", { status: 405, headers: { Allow: "GET" } });
    }
    const options = { request, apiOrigin, waitUntil: context.waitUntil.bind(context) };
    if (listing) {
      return serve(options, `/api/v1/properties/${listing[1]}/listing/${listing[2]}`);
    }
    if (photo) {
      return serve(options, `/api/v1/media/${photo[1]}`, true);
    }
    return new Response("Listing or photo not found", {
      status: 404,
      headers: { "Cache-Control": "no-store" },
    });
  },
};
