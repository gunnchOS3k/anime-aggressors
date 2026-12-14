import assert from "node:assert/strict";
import test from "node:test";
import {
  GATE_MAX_LOAD1,
  hostGateOk,
  isBootComplete,
  isEngineCanvasReady,
  looksLikeMainMenuPaint,
  scoreScreenshotRgba,
  settleMsForLoad,
  sawLoaderActivity,
} from "./lib/godot-web-boot-wait.mjs";

test("host gate thresholds match coordination receipts", () => {
  assert.equal(hostGateOk({ swapFreeMb: 700, load1: 11.9, pressureLevel: 2 }), true);
  assert.equal(hostGateOk({ swapFreeMb: 699, load1: 4, pressureLevel: 1 }), false);
  assert.equal(hostGateOk({ swapFreeMb: 1200, load1: GATE_MAX_LOAD1, pressureLevel: 1 }), false);
});

test("engine canvas must leave 300x150", () => {
  assert.equal(isEngineCanvasReady({ canvas: "300x150" }), false);
  assert.equal(isEngineCanvasReady({ canvas: "1280x720" }), true);
});

test("boot complete accepts removed status overlay (Godot 4.5 web)", () => {
  const removed = { statusPresent: false, canvas: "1280x720", notice: "" };
  assert.equal(isBootComplete(removed, false), true);
  const legacy = { statusPresent: true, vis: "hidden", canvas: "1280x720", notice: "" };
  assert.equal(isBootComplete(legacy, false), false);
  assert.equal(sawLoaderActivity({ statusPresent: true, vis: "visible", progress: 0 }), true);
  assert.equal(isBootComplete(legacy, true), true);
});

test("settle scales with load1 under gate max", () => {
  assert.equal(settleMsForLoad(2), 4000);
  assert.equal(settleMsForLoad(6), 8000);
  assert.equal(settleMsForLoad(10), 12000);
});

test("main menu paint rejects near-black frame", () => {
  const rgba = new Uint8ClampedArray(64 * 64 * 4);
  const black = scoreScreenshotRgba(64, 64, rgba);
  assert.equal(looksLikeMainMenuPaint(black), false);
  for (let i = 0; i < rgba.length; i += 4) {
    rgba[i] = 80;
    rgba[i + 1] = 90;
    rgba[i + 2] = 120;
    rgba[i + 3] = 255;
  }
  const painted = scoreScreenshotRgba(64, 64, rgba);
  assert.equal(looksLikeMainMenuPaint(painted), true);
});