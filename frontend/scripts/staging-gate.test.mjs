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
