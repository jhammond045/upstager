#!/usr/bin/env node
// Runs Upstager's command-line tool (and MCP server) from the Upstager app, installing the
// matching release from GitHub into ~/Applications the first time if the app isn't there.
//
//   npx upstager status            any Upstager command
//   npx upstager mcp               MCP server on stdin/stdout, for AI agents
//   npx upstager install-app       (re)install the app version matching this package
//   npx upstager where             print the app path in use
"use strict";

const { spawn, spawnSync } = require("node:child_process");
const crypto = require("node:crypto");
const fs = require("node:fs");
const https = require("node:https");
const os = require("node:os");
const path = require("node:path");

const VERSION = require("../package.json").version;
const REPO = "jhammond045/upstager";
const USER_APPS = path.join(os.homedir(), "Applications");
const EXECUTABLE = "Contents/MacOS/Upstager";

// Everything but the tool's own output goes to stderr, so `mcp` keeps stdout clean.
const say = (msg) => process.stderr.write(`upstager: ${msg}\n`);

function candidates() {
  const list = [];
  if (process.env.UPSTAGER_APP) list.push(process.env.UPSTAGER_APP);
  list.push("/Applications/Upstager.app", path.join(USER_APPS, "Upstager.app"));
  return list;
}

function findApp() {
  return candidates().find((app) => fs.existsSync(path.join(app, EXECUTABLE)));
}

function get(url, redirects = 5) {
  return new Promise((resolve, reject) => {
    https
      .get(url, { headers: { "User-Agent": "upstager-npm" } }, (res) => {
        if (res.statusCode >= 300 && res.statusCode < 400 && res.headers.location && redirects > 0) {
          res.resume();
          resolve(get(new URL(res.headers.location, url).toString(), redirects - 1));
          return;
        }
        if (res.statusCode !== 200) {
          res.resume();
          reject(new Error(`GET ${url} answered ${res.statusCode}`));
          return;
        }
        const chunks = [];
        res.on("data", (c) => chunks.push(c));
        res.on("end", () => resolve(Buffer.concat(chunks)));
        res.on("error", reject);
      })
      .on("error", reject);
  });
}

async function installApp() {
  const base = `https://github.com/${REPO}/releases/download/v${VERSION}`;
  const zipName = `Upstager-${VERSION}.zip`;
  say(`installing Upstager ${VERSION} into ${USER_APPS} …`);
  const [zip, sums] = await Promise.all([get(`${base}/${zipName}`), get(`${base}/SHA256SUMS.txt`)]);
  const line = sums.toString().split("\n").find((l) => l.trim().endsWith(zipName));
  const expected = line && line.trim().split(/\s+/)[0];
  const actual = crypto.createHash("sha256").update(zip).digest("hex");
  if (!expected || expected !== actual) throw new Error(`checksum mismatch for ${zipName}`);

  const work = fs.mkdtempSync(path.join(os.tmpdir(), "upstager-"));
  try {
    const zipPath = path.join(work, zipName);
    fs.writeFileSync(zipPath, zip);
    const out = path.join(work, "out");
    const unzip = spawnSync("/usr/bin/ditto", ["-x", "-k", zipPath, out], { stdio: "inherit" });
    if (unzip.status !== 0) throw new Error("couldn't unpack the app");
    fs.mkdirSync(USER_APPS, { recursive: true });
    const dest = path.join(USER_APPS, "Upstager.app");
    fs.rmSync(dest, { recursive: true, force: true });
    const move = spawnSync("/usr/bin/ditto", [path.join(out, "Upstager.app"), dest], { stdio: "inherit" });
    if (move.status !== 0) throw new Error("couldn't copy the app");
    say(`installed ${dest}`);
    return dest;
  } finally {
    fs.rmSync(work, { recursive: true, force: true });
  }
}

async function main() {
  if (process.platform !== "darwin") {
    say("Upstager runs on macOS 14 or later only.");
    process.exit(1);
  }
  const args = process.argv.slice(2);
  if (args[0] === "install-app") {
    await installApp();
    return;
  }
  let app = findApp();
  if (args[0] === "where") {
    if (!app) {
      say("Upstager isn't installed. Run: npx upstager install-app");
      process.exit(1);
    }
    process.stdout.write(app + "\n");
    return;
  }
  if (!app) app = await installApp();
  const child = spawn(path.join(app, EXECUTABLE), args, { stdio: "inherit" });
  for (const sig of ["SIGINT", "SIGTERM", "SIGHUP"]) process.on(sig, () => child.kill(sig));
  child.on("exit", (code, signal) => process.exit(signal ? 1 : code ?? 0));
}

main().catch((err) => {
  say(err.message);
  process.exit(1);
});
