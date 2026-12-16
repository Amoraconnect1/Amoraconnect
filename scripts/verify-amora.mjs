#!/usr/bin/env node
/**
 * AmoraConnect static preflight.
 * Run from the repository root: node scripts/verify-amora.mjs
 * This checks source consistency; it does not replace browser/device or payment tests.
 */
import fs from "node:fs";
import path from "node:path";
import { execFileSync } from "node:child_process";

const root = process.cwd();
const errors = [];
const passes = [];
const read = file => fs.readFileSync(path.join(root, file), "utf8");
const exists = file => fs.existsSync(path.join(root, file));
const check = (ok, message) => (ok ? passes : errors).push(message);

for (const file of ["app.js", "messages-experience.js", "service-worker.js"]) {
  if (!exists(file)) {
    errors.push(`Missing required file: ${file}`);
    continue;
  }
  try {
    execFileSync(process.execPath, ["--check", file], { cwd: root, stdio: "pipe" });
    passes.push(`JavaScript syntax: ${file}`);
  } catch (error) {
    errors.push(`JavaScript syntax failed: ${file}\n${error.stderr?.toString() || error.message}`);
  }
}

const html = read("index.html");
const app = read("app.js");
const worker = read("service-worker.js");
const manifest = JSON.parse(read("manifest.webmanifest"));

const idList = [...html.matchAll(/\bid=["']([^"']+)["']/g)].map(match => match[1]);
const duplicateIds = [...new Set(idList.filter((id, index) => idList.indexOf(id) !== index))];
check(duplicateIds.length === 0, duplicateIds.length
  ? `Duplicate HTML IDs: ${duplicateIds.join(", ")}`
  : `HTML IDs are unique (${idList.length})`);

const pageIds = new Set([...html.matchAll(/<section\b[^>]*\bid=["']([^"']+)["']/g)].map(match => match[1]));
const missingPages = [...new Set([...html.matchAll(/\bdata-page=["']([^"']+)["']/g)]
  .map(match => match[1]).filter(page => !pageIds.has(page)))];
check(missingPages.length === 0, missingPages.length
  ? `Navigation targets without page sections: ${missingPages.join(", ")}`
  : `Navigation targets resolve (${pageIds.size} page sections)`);

const requiredIds = [
  "signupForm", "loginForm", "momentsFeed", "momentsStatus",
  "momentPostButton", "momentMedia", "momentCaption", "momentFileName",
  "notificationsList", "conversationsList", "chatWindow"
];
const missingRequired = requiredIds.filter(id => !idList.includes(id));
check(missingRequired.length === 0, missingRequired.length
  ? `Missing required UI elements: ${missingRequired.join(", ")}`
  : "Core auth, Moments, notifications and messaging elements exist");

const localAssets = [...html.matchAll(/(?:src|href)=["']([^"']+)["']/g)]
  .map(match => match[1].replace(/&amp;/g, "&"))
  .filter(value => value && !/^(?:[a-z]+:|\/\/|#|data:)/i.test(value))
  .map(value => value.split(/[?#]/)[0].replace(/^\.\//, ""))
  .filter(Boolean);
const missingHtmlAssets = [...new Set(localAssets.filter(file => !exists(file)))];
check(missingHtmlAssets.length === 0, missingHtmlAssets.length
  ? `Missing local HTML assets: ${missingHtmlAssets.join(", ")}`
  : `Local HTML assets exist (${localAssets.length} references)`);

const cacheBlock = worker.match(/const FILES = \[([\s\S]*?)\];/);
const cachedAssets = cacheBlock
  ? [...cacheBlock[1].matchAll(/["']([^"']+)["']/g)]
      .map(match => match[1].split("?")[0].replace(/^\.\//, ""))
      .filter(Boolean)
  : [];
const missingCachedAssets = [...new Set(cachedAssets.filter(file => !exists(file)))];
check(!!cacheBlock && missingCachedAssets.length === 0, !cacheBlock
  ? "Service worker cache list could not be read"
  : missingCachedAssets.length
    ? `Missing cached assets: ${missingCachedAssets.join(", ")}`
    : `Service worker cache assets exist (${cachedAssets.length})`);

const appVersion = html.match(/app\.js\?v=(\d+)/)?.[1];
const cachedAppVersion = worker.match(/["']\.\/app\.js\?v=(\d+)["']/)?.[1];
check(!!appVersion && appVersion === cachedAppVersion,
  `App script/cache versions match (HTML: ${appVersion || "missing"}, SW: ${cachedAppVersion || "missing"})`);

const iconNames = new Set((manifest.icons || []).map(icon => icon.src));
const iconChecks = ["amora-icon-192.png", "amora-icon-512.png"];
const missingIcons = iconChecks.filter(icon => !iconNames.has(icon) || !exists(icon));
const appShell = read("amora-app-shell.css");
check(html.includes('class="discover-quicknav global-feature-nav"'),
  "Member bottom navigation is present");
check(appShell.includes("#discover .discover-layout{display:flex!important;flex-direction:column!important;align-items:stretch!important") &&
  appShell.includes("#discover .discover-results{width:100%!important;max-width:100%!important;min-width:0!important}") &&
  appShell.includes("margin-left:-12px!important;margin-right:-12px!important"),
  "Mobile Discover layout is constrained to the viewport");

check(manifest.display === "standalone" && missingIcons.length === 0,
  manifest.display !== "standalone"
    ? "PWA manifest display mode is not standalone"
    : missingIcons.length
      ? `PWA icons missing from manifest or repository: ${missingIcons.join(", ")}`
      : "PWA standalone mode and 192px/512px icons are configured");

for (const message of passes) console.log(`PASS  ${message}`);
for (const message of errors) console.error(`FAIL  ${message}`);
console.log(`\nAmora preflight: ${passes.length} passed, ${errors.length} failed.`);
process.exitCode = errors.length ? 1 : 0;
