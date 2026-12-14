// Run after building the custom-domain staging bundle. No live API or credentials.
import {readFile} from 'node:fs/promises';
import assert from 'node:assert/strict';
const source = await readFile(new URL('../build/cloudflare-pages/_worker.js', import.meta.url), 'utf8');
const {default: worker} = await import('data:text/javascript;base64,' + Buffer.from(source).toString('base64'));
const origin = 'https://staging.ginata.co.ke';
const env = {STAGING_PASSWORD:'x'.repeat(40), ASSETS: {fetch(req) {
  assert.equal(req.headers.has('Authorization'),false);
  return new Response('ok');
}}};
const auth = {headers: {Authorization: 'Basic ' + btoa('tester:' + env.STAGING_PASSWORD)}};
const app = origin + '/app/';
assert.equal((await worker.fetch(new Request(app), {})).status, 503);
for (const path of ['/app/', '/stay/test', '/host/test', '/deployment.json']) {
  assert.equal((await worker.fetch(new Request(origin+path), env)).status, 401);
}
assert.equal((await worker.fetch(new Request(app, auth), env)).status, 200);
for (const name of ['ginata.co.ke','app.ginata.co.ke']) {
  assert.equal((await worker.fetch(new Request('https://' + name + '/app/', auth), env)).status, 503);
}
const old = 'https://codex-staging-ui.ginata-application.pages.dev/app/?mode=signup';
const redirect = await worker.fetch(new Request(old), env);
assert.equal(redirect.status, 302);
assert.equal(redirect.headers.get('location'), app+'?mode=signup');
assert.equal((await worker.fetch(new Request(old,{method:'POST'}),env)).status,503);
console.log('Custom domain staging gate passed');
