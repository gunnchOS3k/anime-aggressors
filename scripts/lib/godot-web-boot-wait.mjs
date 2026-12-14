/**
 * Godot Web export boot / main-menu readiness helpers (browser harness).
 * Flags stay false; this only decides whether a screenshot looks past the 300×150 splash trap.
 */

/** @typedef {{ load1: number, swapFreeMb: number, pressureLevel: number }} HostMetrics */

export const GATE_MIN_SWAP_MB = 700;
export const GATE_MAX_LOAD1 = 12;
export const GATE_MAX_PRESSURE = 3;

/** @param {HostMetrics} m */
export function hostGateOk(m) {
  return (
    Number.isFinite(m.swapFreeMb) &&
    m.swapFreeMb >= GATE_MIN_SWAP_MB &&
    Number.isFinite(m.load1) &&
    m.load1 < GATE_MAX_LOAD1 &&
    Number.isFinite(m.pressureLevel) &&
    m.pressureLevel <= GATE_MAX_PRESSURE
  );
}

/**
 * Extra settle after canvas resize when the host is busy (load1-driven, not a blind fixed sleep).
 * @param {number} load1
 */
export function settleMsForLoad(load1) {
  if (!Number.isFinite(load1) || load1 <= 4) return 4000;
  if (load1 <= 8) return 8000;
  if (load1 < GATE_MAX_LOAD1) return 12000;
  return 20000;
}

/** @param {string} json */
export function parseBootState(json) {
  return JSON.parse(json);
}

/**
 * @param {{ vis?: string | null, progress?: number | null, statusPresent?: boolean }} state
 */
export function sawLoaderActivity(state) {
  if (state.statusPresent === false) return true;
  return state.vis === "visible" || (typeof state.progress === "number" && state.progress > 0);
}

/**
 * Canvas must leave Godot's default 300×150 export stub size.
 * @param {{ canvas?: string | null }} state
 */
export function isEngineCanvasReady(state) {
  const raw = state.canvas || "";
  const [wStr, hStr] = raw.split("x");
  const w = Number(wStr);
  const h = Number(hStr);
  if (!Number.isFinite(w) || !Number.isFinite(h)) return false;
  if (w <= 300 && h <= 150) return false;
  return w >= 640 && h >= 360;
}

/**
 * Godot 4.5+ removes `#status` from the DOM when boot finishes (not merely `visibility:hidden`).
 * @param {{ vis?: string | null, notice?: string, statusPresent?: boolean }} state
 * @param {boolean} sawLoader
 */
export function isBootComplete(state, sawLoader) {
  if (state.notice && /error|missing|failed/i.test(state.notice)) return false;
  if (state.statusPresent === false && isEngineCanvasReady(state)) return true;
  return sawLoader && state.vis === "hidden" && isEngineCanvasReady(state);
}

/**
 * @param {Uint8ClampedArray} rgba length = width*height*4
 */
export function scoreScreenshotRgba(width, height, rgba) {
  const pixels = width * height;
  let sum = 0;
  let dark = 0;
  for (let i = 0; i < pixels; i += 1) {
    const o = i * 4;
    const luma = (rgba[o] + rgba[o + 1] + rgba[o + 2]) / 3;
    sum += luma;
    if (luma < 24) dark += 1;
  }
  const meanLuma = sum / pixels;
  const darkRatio = dark / pixels;
  return { meanLuma, darkRatio, pixels };
}

/** Heuristic: main menu should paint non-black UI (not an empty WebGL surface). */
export function looksLikeMainMenuPaint({ meanLuma, darkRatio }) {
  return meanLuma >= 18 && darkRatio < 0.985;
}