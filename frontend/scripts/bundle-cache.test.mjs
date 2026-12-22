import test from "node:test";
import assert from "node:assert/strict";
import {readFileSync} from "node:fs";

const script = readFileSync(new URL("./build_cloudflare.sh", import.meta.url), "utf8");
const rules = script.split('cat > "$OUTPUT_DIR/_headers"')[1].split("\nEOF")[0].replaceAll("\r", "");
function policy(path) {
  const rows = rules.split("\n");
  const index = rows.indexOf(path);
  assert.ok(index>=0, path);
  return rows[index+1].trim();
}
test("Host JS can use a conditional GET, with version validation on every load", () => {
  assert.equal(policy("/app/main.dart.js"), "Cache-Control: private, no-cache, must-revalidate");
});
test("Admin, entrypoints, push scripts and release metadata remain uncached", () => {
  for (const path of ["/admin/*","/app/","/app/index.html","/app/flutter_bootstrap.js","/app/ginata-push.js","/app/ginata-alerts.js","/app/flutter_service_worker.js","/deployment.json"]) {
    assert.match(policy(path), /no-store/, path);
  }
});
