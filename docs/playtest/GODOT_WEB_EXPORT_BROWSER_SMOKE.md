# Godot Web export — browser smoke (Chrome / SwiftShader)

`RC2_READY=false` · `V1_0_0_RELEASE_AUTHORIZED=false` · `HUMAN_ART_APPROVED=false`

This documents how we prove an **exported** Godot Web build reaches the **main menu** in a headless browser, without mistaking the pre-boot `visibility:hidden` splash layer for a running game.

## Prerequisites

- Authentic export directory (`index.html`, `index.js`, `index.wasm`, `index.pck`) from Godot **4.5.stable** `--export-release Web`.
- Google Chrome at `/Applications/Google Chrome.app/Contents/MacOS/Google Chrome` (macOS).
- Host gate before starting Chrome (same as other `runtime/heavy.lock` work): `swap_free_mb ≥ 700`, `load1 < 12`, `kern.memorystatus_vm_pressure_level ≤ 3`. If load is high, the evidence script **polls up to 45 minutes** then continues with longer post-boot settle via `settleMsForLoad(load1)`.

## SwiftShader path (recommended for CI / headless)

Headless Chrome with `--disable-gpu` alone shows Godot’s “missing WebGL2” notice. Use ANGLE + SwiftShader:

```bash
/Applications/Google\ Chrome.app/Contents/MacOS/Google\ Chrome \
  --headless=new \
  --disable-gpu \
  --use-gl=angle \
  --use-angle=swiftshader \
  --enable-unsafe-swiftshader \
  --remote-debugging-port=19223 \
  --user-data-dir=/tmp/godot-web-chrome-profile \
  http://127.0.0.1:18765/index.html
```

Serve the export with `python3 -m http.server 18765` from the export root.

## Automated receipt

```bash
chmod +x scripts/godot-web-browser-menu-evidence.sh
./scripts/godot-web-browser-menu-evidence.sh /path/to/web/export
```

Artifacts (default scratch):

- `web-main-menu-swiftshader.png` — screenshot after boot + paint heuristic
- `GODOT_WEB_MAIN_MENU_BROWSER.json` — pass/fail + boot/menu state
- `godot-web-menu-report.log` — CDP waiter output

Unit tests for the waiter helpers:

```bash
node --test scripts/godot-web-boot-wait.test.mjs
```

## Waiter rules (avoid the 300×150 black canvas trap)

1. Require **loader activity** (`#status` visible or progress > 0), **or** accept Godot 4.5+ removing `#status` from the DOM after `setStatusMode('hidden')`.
2. Require Godot canvas **internal size** ≥ 640×360 (not the default 300×150 stub).
3. After boot, apply **load-aware settle** (`4–20s`).
4. Capture PNG via CDP; **fail** if mean luma is near zero (empty WebGL).

Do **not** treat `visibility:hidden` on `#status` alone as “engine ready”.

## Manual contrast check (optional)

Run the same URL **without** SwiftShader flags (`--disable-gpu` only) and confirm the missing-WebGL2 notice appears — proves the SwiftShader path is doing real WebGL work.