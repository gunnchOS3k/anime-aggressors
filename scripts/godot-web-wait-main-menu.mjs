#!/usr/bin/env node
/**
 * Wait for Godot Web boot via Chrome DevTools, then capture a main-menu screenshot.
 * Usage: node scripts/godot-web-wait-main-menu.mjs <cdpPort> <outPng> [--load1=N]
 */
import { writeFileSync } from "node:fs";
import {
  isBootComplete,
  isEngineCanvasReady,
  looksLikeMainMenuPaint,
  parseBootState,
  sawLoaderActivity,
  scoreScreenshotRgba,
  settleMsForLoad,
} from "./lib/godot-web-boot-wait.mjs";
import { decodePngRgba } from "./lib/png-rgba.mjs";

const port = process.argv[2] || "9223";
const out = process.argv[3];
const load1Arg = process.argv.find((a) => a.startsWith("--load1="));
const load1 = load1Arg ? Number(load1Arg.split("=")[1]) : 4;
const bootTimeoutMs = Number(process.env.GODOT_WEB_BOOT_TIMEOUT_MS || "300000");
const menuTimeoutMs = Number(process.env.GODOT_WEB_MENU_TIMEOUT_MS || "90000");

if (!out) {
  console.error("usage: node scripts/godot-web-wait-main-menu.mjs <cdpPort> <outPng> [--load1=N]");
  process.exit(2);
}

const list = await fetch(`http://127.0.0.1:${port}/json/list`).then((r) => r.json());
const page =
  list.find((t) => t.type === "page" && t.url && t.url.includes("index.html") && t.webSocketDebuggerUrl) ||
  list.find((t) => t.type === "page" && t.webSocketDebuggerUrl);
if (!page) {
  console.log("NO_PAGE", JSON.stringify(list.map((t) => ({ type: t.type, url: t.url }))));
  process.exit(2);
}

const ws = new WebSocket(page.webSocketDebuggerUrl);
let id = 0;
/** @type {Map<number, { resolve: (v: unknown) => void, reject: (e: Error) => void }>} */
const pending = new Map();

function send(method, params = {}) {
  const msgId = ++id;
  return new Promise((resolve, reject) => {
    pending.set(msgId, { resolve, reject });
    ws.send(JSON.stringify({ id: msgId, method, params }));
  });
}

ws.addEventListener("message", (ev) => {
  const msg = JSON.parse(ev.data);
  if (msg.id && pending.has(msg.id)) {
    const { resolve, reject } = pending.get(msg.id);
    pending.delete(msg.id);
    if (msg.error) reject(new Error(JSON.stringify(msg.error)));
    else resolve(msg.result);
  }
});

await new Promise((resolve) => ws.addEventListener("open", resolve, { once: true }));
await send("Runtime.enable");

const bootExpr = `(() => {
  const status = document.getElementById('status');
  const notice = document.getElementById('status-notice');
  const progress = document.getElementById('status-progress');
  const canvas = document.getElementById('canvas');
  return JSON.stringify({
    statusPresent: !!status,
    vis: status ? getComputedStyle(status).visibility : null,
    notice: notice ? (notice.textContent || '').trim().slice(0, 240) : '',
    progress: progress && 'value' in progress ? progress.value : null,
    canvas: canvas ? canvas.width + 'x' + canvas.height : null,
    client: canvas ? canvas.clientWidth + 'x' + canvas.clientHeight : null,
  });
})()`;

const bootStarted = Date.now();
let last = "";
let sawLoader = false;
let bootComplete = false;

while (Date.now() - bootStarted < bootTimeoutMs) {
  const result = await send("Runtime.evaluate", { expression: bootExpr, returnByValue: true });
  last = result.result.value;
  const state = parseBootState(last);
  if (sawLoaderActivity(state)) sawLoader = true;
  if (state.notice && /error|missing|failed/i.test(state.notice)) break;
  if (isBootComplete(state, sawLoader)) {
    bootComplete = true;
    break;
  }
  await new Promise((r) => setTimeout(r, 1000));
}

const settleMs = settleMsForLoad(load1);
await new Promise((r) => setTimeout(r, settleMs));

let menuReady = false;
let menuState = last;
let paint = null;
const menuStarted = Date.now();

while (Date.now() - menuStarted < menuTimeoutMs) {
  const result = await send("Runtime.evaluate", { expression: bootExpr, returnByValue: true });
  menuState = result.result.value;
  const state = parseBootState(menuState);
  const booted = state.statusPresent === false || state.vis === "hidden";
  if (!isEngineCanvasReady(state) || !booted) {
    await new Promise((r) => setTimeout(r, 1500));
    continue;
  }
  const shot = await send("Page.captureScreenshot", { format: "png" });
  const { width, height, rgba } = decodePngRgba(Buffer.from(shot.data, "base64"));
  paint = scoreScreenshotRgba(width, height, rgba);
  if (looksLikeMainMenuPaint(paint)) {
    writeFileSync(out, Buffer.from(shot.data, "base64"));
    menuReady = true;
    break;
  }
  await new Promise((r) => setTimeout(r, 2000));
}

if (!menuReady) {
  const shot = await send("Page.captureScreenshot", { format: "png" });
  writeFileSync(out, Buffer.from(shot.data, "base64"));
}

const report = {
  schema: "gunnchos.godot_web.main_menu_browser.v1",
  boot_complete: bootComplete,
  menu_ready: menuReady,
  boot_state: last ? parseBootState(last) : null,
  menu_state: menuState ? parseBootState(menuState) : null,
  paint,
  elapsed_ms: { boot: Date.now() - bootStarted, total: Date.now() - bootStarted },
  settle_ms: settleMs,
  load1,
};
console.log("GODOT_WEB_MENU_REPORT", JSON.stringify(report));
ws.close();
process.exit(menuReady && bootComplete ? 0 : 1);