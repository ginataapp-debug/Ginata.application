import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
import test from "node:test";

const read = name => readFileSync(new URL("../../ginata property website/" + name, import.meta.url), "utf8");
const origin = "https://ginata.co.ke";

test("Pages includes only public canonical marketing URLs in the sitemap", () => {
  const build = readFileSync(new URL("./build_cloudflare.sh", import.meta.url), "utf8");
  for (const path of ["robots.txt", "sitemap.xml"]) {
    assert.ok(build.includes("ginata property website/" + path));
  }
  assert.ok(read("robots.txt").includes("Sitemap: " + origin + "/sitemap.xml"));
  const urls = [...read("sitemap.xml").matchAll(/<loc>([^<]+)<[/]loc>/g)].map(m => m[1]);
  const pages = ["", "download", "privacy", "account-deletion"];
  assert.deepEqual(urls, pages.map(page => origin + "/" + page));
  for (const page of pages) {
    const html = read((page || "index") + ".html");
    assert.ok(html.includes('rel="canonical" href="' + origin + '/' + page + '"'));
    assert.ok(html.includes('property="og:image"'));
  }
});

test("Android download and release notes match the displayed version and build", () => {
  const html = read("download.html");
  const version = html.match(/Version (\d+\.\d+\.\d+) · Build (\d+) · [\d.]+ MB/);
  assert.ok(version, "Show the public Android release and file size");
  const tag = 'android-v' + version[1] + '-build.' + version[2];
  const releases = 'https://github.com/ginataapp-debug/Ginata.application/releases/';
  const download = html.match(/id="apk-download"[^>]*href="([^"]+)"/);
  assert.equal(download?.[1], releases + 'download/' + tag + '/Ginata-android-universal.apk');
  assert.ok(html.includes('href="' + releases + 'tag/' + tag + '"'));
});
