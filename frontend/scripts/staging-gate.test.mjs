import test from "node:test";
import assert from "node:assert/strict";
import {stagingGate} from "./staging-gate.mjs";

test("staging denies unknown origins, missing secrets and incorrect credentials", async () => {
  const origin = "https://test-staging.pages.dev";
  const env = {STAGING_PASSWORD: "X".repeat(40)};
  const request = new Request(origin + "/app/");
  assert.equal((await stagingGate(request, {}, origin)).status, 503);
  assert.equal((await stagingGate(request, env, "https://other.pages.dev")).status, 503);
  assert.equal((await stagingGate(request, env, origin)).status, 401);
  request.headers.set("Authorization", "Basic " + btoa("tester:invalid"));
  assert.equal((await stagingGate(request, env, origin)).status, 401);
  request.headers.set("Authorization", "Basic " + btoa("tester:" + env.STAGING_PASSWORD));
  const cleaned = await stagingGate(request, env, origin);
  assert.equal(cleaned.headers.has("Authorization"), false);
  assert.equal(cleaned.url, request.url);
});

test("configuration problems remain locked with no credential in responses", async () => {
  const origin = "https://staging.ginata.co.ke";
  const req = new Request(origin + "/app/");
  for (const password of ["", "short-test", "a".repeat(40) + " ", "a".repeat(129)]) {
    const response = await stagingGate(req, {STAGING_PASSWORD: password}, origin);
    assert.equal(response.status, 503);
    assert.match(response.headers.get("Cache-Control"), /no-store/);
    const text = await response.text();
    assert.match(text, password ? /format is invalid/ : /setting is missing/);
    if (password) assert.ok(!text.includes(password));
  }
});
