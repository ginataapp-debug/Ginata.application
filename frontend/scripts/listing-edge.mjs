const origin = "https://ginata-backend.onrender.com";
const dates = new Set(["check_in", "check_out", "guests"]);

export async function serve(context, originPath, photo = false) {
  const { request, waitUntil } = context;
  const incoming = new URL(request.url);
  const availability = !photo && incoming.search.length > 0;
  const upstream = new URL(originPath, origin);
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
  result.headers.delete("X-Ginata-Edge-Cache");
  return result;
}

export default {
  fetch(request, env, context) {
    const incoming = new URL(request.url);
    if (["ginata-application.pages.dev", "www.ginata.co.ke"].includes(incoming.hostname)) {
      incoming.host = "ginata.co.ke";
      return Response.redirect(incoming.href, 302);
    }
    const path = incoming.pathname;
    const listing = path.match(/^\/stay\/([0-9a-f-]{36})\/([0-9a-f]{64})$/);
    const photo = path.match(/^\/stay-media\/((?:[A-Za-z0-9-]{1,64}_)?[a-f0-9]{32}\.(?:jpg|png|webp|gif))$/);
    if (!path.startsWith("/stay/") && !path.startsWith("/stay-media/")) {
      return env.ASSETS.fetch(request);
    }
    if (request.method !== "GET") {
      return new Response("Method not allowed", { status: 405, headers: { Allow: "GET" } });
    }
    const options = { request, waitUntil: context.waitUntil.bind(context) };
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
