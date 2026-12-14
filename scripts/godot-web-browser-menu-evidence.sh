#!/usr/bin/env bash
# Godot Web export: Chrome + SwiftShader main-menu browser receipt (not a release gate).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
COORD="${GUNNCHOS_V1_COORD_ROOT:-$ROOT/../../../v1-completion-coordination-20261103}"
WEB_DIST="${1:-${GODOT_WEB_DIST:-}}"
OUT_DIR="${2:-/Volumes/gunnchOS-Archives/gunnchos-development-scratch/cursor-a-assignment-a-20261214/web-browser}"
HEAD_SHA="$(git -C "$ROOT" rev-parse HEAD)"
OWNER="CURSOR-A-web-main-menu-${HEAD_SHA:0:8}"
TS="$(date -u +%Y%m%dT%H%M%SZ)"
PORT="${GODOT_WEB_HTTP_PORT:-18765}"
CDP_PORT="${GODOT_WEB_CDP_PORT:-19223}"
GATE_WAIT_MAX_SEC="${GODOT_WEB_GATE_WAIT_SEC:-2700}"

if [[ -z "$WEB_DIST" ]]; then
  echo "usage: $0 <web-export-dir> [out-dir]" >&2
  exit 2
fi
if [[ ! -f "$WEB_DIST/index.html" ]]; then
  echo "missing index.html in $WEB_DIST" >&2
  exit 2
fi

mkdir -p "$OUT_DIR" "$COORD/runtime/receipts" 2>/dev/null || true

read_metrics() {
  SWFREE="$(sysctl -n vm.swapusage | sed -E 's/.*free = ([0-9.]+)M.*/\1/')"
  LOAD1="$(sysctl -n vm.loadavg | awk '{print $2}')"
  PRESSURE="$(sysctl -n kern.memorystatus_vm_pressure_level)"
}

gate_ok() {
  awk -v s="$SWFREE" -v l="$LOAD1" -v p="$PRESSURE" \
    'BEGIN{exit !(s>=700 && l<12 && p<=3)}'
}

echo "::notice::Waiting for host gate swap_free>=700 load1<12 pressure<=3 (max ${GATE_WAIT_MAX_SEC}s)"
gate_start=$(date +%s)
while true; do
  read_metrics
  if gate_ok; then
    echo "::notice::Host gate OK swap_free=${SWFREE}MB load1=${LOAD1} pressure=${PRESSURE}"
    break
  fi
  now=$(date +%s)
  if (( now - gate_start >= GATE_WAIT_MAX_SEC )); then
    echo "::warning::Host gate still high swap_free=${SWFREE}MB load1=${LOAD1} pressure=${PRESSURE}; continuing with extended settle"
    break
  fi
  sleep 30
done

LOCK_DIR="$COORD/runtime/heavy.lock"
mkdir -p "$LOCK_DIR" 2>/dev/null || true
ACQ="$COORD/runtime/receipts/${TS}-${OWNER}-acquired.json"
REL="$COORD/runtime/receipts/${TS}-${OWNER}-released.json"
printf '{"event":"acquire","at":"%s","owner":"%s","purpose":"Chrome SwiftShader Web main menu","swap_free_mb":%s,"load1":%s,"pressure_level":%s,"head_sha":"%s"}\n' \
  "$(date -u +%FT%TZ)" "$OWNER" "$SWFREE" "$LOAD1" "$PRESSURE" "$HEAD_SHA" >"$ACQ" 2>/dev/null || true

cleanup() {
  if [[ -n "${HTTP_PID:-}" ]]; then kill "$HTTP_PID" 2>/dev/null || true; fi
  if [[ -n "${CHROME_PID:-}" ]]; then kill "$CHROME_PID" 2>/dev/null || true; fi
  printf '{"event":"release","at":"%s","owner":"%s","node_exit":%s}\n' \
    "$(date -u +%FT%TZ)" "$OWNER" "${EXIT_CODE:-1}" >"$REL" 2>/dev/null || true
  rmdir "$LOCK_DIR" 2>/dev/null || true
}
trap cleanup EXIT

cd "$WEB_DIST"
python3 -m http.server "$PORT" >"$OUT_DIR/http-menu.log" 2>&1 &
HTTP_PID=$!
sleep 1

CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
PROFILE="$OUT_DIR/chrome-profile-swiftshader"
mkdir -p "$PROFILE"
"$CHROME" \
  --headless=new \
  --disable-gpu \
  --use-gl=angle \
  --use-angle=swiftshader \
  --enable-unsafe-swiftshader \
  --remote-debugging-port="$CDP_PORT" \
  --user-data-dir="$PROFILE" \
  "http://127.0.0.1:${PORT}/index.html" &
CHROME_PID=$!
sleep 3

MENU_PNG="$OUT_DIR/web-main-menu-swiftshader.png"
set +e
node "$ROOT/scripts/godot-web-wait-main-menu.mjs" "$CDP_PORT" "$MENU_PNG" "--load1=$LOAD1" \
  | tee "$OUT_DIR/godot-web-menu-report.log"
EXIT_CODE=$?
set -e

SHA_FILE="$OUT_DIR/web-bundle-sha256.txt"
shasum -a 256 "$WEB_DIST/index.html" "$WEB_DIST/index.wasm" "$WEB_DIST/index.pck" >"$SHA_FILE" 2>/dev/null || true

RESULT_JSON="$OUT_DIR/GODOT_WEB_MAIN_MENU_BROWSER.json"
node -e "
const fs=require('fs');
const reportLine=fs.readFileSync('$OUT_DIR/godot-web-menu-report.log','utf8').split('\n').find(l=>l.startsWith('GODOT_WEB_MENU_REPORT'));
const report=reportLine?JSON.parse(reportLine.replace('GODOT_WEB_MENU_REPORT ','')):{};
const out={
  schema:'gunnchos.godot_web.main_menu_evidence.v1',
  generated_at_utc:new Date().toISOString(),
  head_sha:'$HEAD_SHA',
  web_dist:'$WEB_DIST',
  chrome:'swiftshader_angle_headless',
  host:{swap_free_mb:Number('$SWFREE'), load1:Number('$LOAD1'), pressure_level:Number('$PRESSURE')},
  exit_code:$EXIT_CODE,
  pass: $EXIT_CODE===0,
  screenshot:'$(basename "$MENU_PNG")',
  report,
  RC2_READY:false,
  V1_0_0_RELEASE_AUTHORIZED:false,
  HUMAN_ART_APPROVED:false,
};
fs.writeFileSync('$RESULT_JSON', JSON.stringify(out,null,2)+'\n');
console.log(JSON.stringify(out));
"

exit "$EXIT_CODE"