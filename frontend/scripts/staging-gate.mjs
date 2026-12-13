// Included only in the isolated Pages bundle. Never forward the tester secret.
export async function stagingGate(request, env, expectedOrigin) {
  const headers = {"Cache-Control": "private, no-store", "X-Robots-Tag": "noindex, nofollow"};
  if (new URL(request.url).origin !== expectedOrigin ||
      !/^[!-~]{32,128}$/.test(env.STAGING_PASSWORD || "")) {
    return new Response("Staging unavailable", {status: 503, headers});
  }
  const digest = value => crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  const expected = new Uint8Array(await digest("Basic " + btoa("tester:" + env.STAGING_PASSWORD)));
  const actual = new Uint8Array(await digest(request.headers.get("Authorization") || ""));
  let mismatch = 0;
  for (let i = 0; i < expected.length; i++) mismatch |= expected[i] ^ actual[i];
  if (mismatch) {
    return new Response("Sign in to staging", {status: 401, headers: {
      ...headers, "WWW-Authenticate": 'Basic realm="Ginata staging"',
    }});
  }
  const clean = new Request(request);
  clean.headers.delete("Authorization");
  return clean;
}
