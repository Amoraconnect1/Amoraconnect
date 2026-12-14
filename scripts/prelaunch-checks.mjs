import fs from "node:fs";
import path from "node:path";
import assert from "node:assert/strict";
const read = (p) => fs.readFileSync(p, "utf8");
const html = read("index.html");
const app = read("app.js");
const sw = read("service-worker.js");
const manifest = JSON.parse(read("manifest.webmanifest"));
const htmlIds = [...html.matchAll(/\bid=["']([^"']+)["']/g)].map((m) => m[1]);
assert.equal(new Set(htmlIds).size, htmlIds.length, "HTML contains duplicate IDs");
const appVersion = html.match(/app\.js\?v=(\d+)/)?.[1];
assert.ok(appVersion, "index.html must version app.js");
assert.ok(sw.includes('"./app.js?v=' + appVersion + '"'), "service worker must precache current app.js");
const filesBlock = sw.match(/const FILES = \[([\s\S]*?)\];/);
assert.ok(filesBlock, "service worker FILES list is missing");
const cachedFiles = [...filesBlock[1].matchAll(/["']\.\/([^"'?]+)(?:\?[^"']*)?["']/g)].map((m) => m[1]);
for (const file of cachedFiles) assert.ok(fs.existsSync(file), "Missing precached asset: " + file);
const localRefs = [...html.matchAll(/(?:src|href)=["']\.\/([^"'?#]+)(?:[?#][^"']*)?["']/g)].map((m) => m[1]);
for (const file of localRefs) assert.ok(fs.existsSync(file), "Missing HTML asset: " + file);
for (const icon of manifest.icons ?? []) {
  const src = icon.src.replace(/^\.\//, "");
  assert.ok(fs.existsSync(src), "Missing PWA icon: " + src);
}
assert.equal(manifest.display, "standalone", "PWA display must be standalone");
const tierSkins = {
  free: ["classic-crown","modern-edge","star-glow","cherry-blossom","golden-star","ice-crystal"],
  plus: ["pink-hearts","rose-dream","love-glow","neon-heart","purple-galaxy","velvet-bloom"],
  vip: ["royal-gold","dark-queen","golden-heart","neon-crown","fire-glow","black-luxury"],
  premium: ["crystal-aura","galaxy-dream","fire-phoenix","angel-wings","diamond-royale","aurora"]
};
const spriteFiles = { free:"free-skins.svg", plus:"plus-skins.svg", vip:"vip-skins.svg", premium:"premium-skins.svg" };
for (const [tier, ids] of Object.entries(tierSkins)) {
  assert.equal(ids.filter((id) => html.includes('data-skin-id="' + id + '"')).length, 6, tier + " collection must show six skins");
  const sprite = read(spriteFiles[tier]);
  for (const id of ids) {
    assert.ok(app.includes('"' + id + '": "' + tier + '"'), "Missing " + tier + " access mapping for " + id);
    assert.ok(sprite.includes('id="' + id + '"'), "Missing SVG sprite " + id);
  }
}
assert.ok(html.includes('data-skin-id="obsidian-diamond"'), "Obsidian Diamond card is missing");
assert.ok(html.includes("KSh70"), "Obsidian Diamond price is missing");
const sqlFiles = [];
function walk(dir) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) walk(full);
    else if (entry.name.endsWith(".sql")) sqlFiles.push(read(full));
  }
}
walk("supabase/migrations");
sqlFiles.push(read("supabase/dev/CORE_SCHEMA_SNAPSHOT.sql"));
const sql = sqlFiles.join("\n");
const rpcNames = [...new Set([...app.matchAll(/\.rpc\(["']([a-zA-Z0-9_]+)["']\)/g)].map((m) => m[1]))];
for (const name of rpcNames) assert.ok(sql.toLowerCase().includes("function public." + name.toLowerCase() + "("), "No SQL definition found for app RPC: " + name);
const storageRefs = [...new Set([...app.matchAll(/storage\.from\(["']([^"']+)["']\)/g)].map((m) => m[1]))];
const buckets = new Set(["avatars","moments","verification-selfies","chat-media","profile-media"]);
for (const bucket of storageRefs) assert.ok(buckets.has(bucket), "Storage bucket missing: " + bucket);
console.log("PASS: " + htmlIds.length + " unique HTML IDs, " + cachedFiles.length + " precached assets, " +
  Object.values(tierSkins).flat().length + " tier skins, " + rpcNames.length + " app RPC definitions, " +
  storageRefs.length + " storage buckets.");
