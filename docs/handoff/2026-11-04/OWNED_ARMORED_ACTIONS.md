# Rook armored normals — experimental delivery

**Rook armor runtime PASS; overall action/history acceptance FAIL / TESTING.** ANI-03 stays open. This mode is not installed shipping rollback, original-art acceptance or independently controlled multiplayer.

Accepted lease: `v1-completion-coordination-20261103/inbox/20261104T181200Z-CODEX-COMBAT-lease-rook-armor-bd193c42.md`. Existing session `01a12297-1185-7261-9169-412ada60d4b9`, branch `integration/v1-preserved-candidate-20261025`, parent `bd193c426b7f051fba13fc81366173d6abd4b215`. Exactly five leased files. Final commit, all five file hashes and explicit release are in the NEW immutable coordination inbox receipt; no push or integrated target SHA.

## Implementation and preserved authority

- Eighth `configure_from_live` argument explicitly enables Rook armor and requires canonical actions plus action history. New v5 snapshots and resim mode pin; existing v2/v3/v4 modes remain opt-out. Cross-version snapshot interchange is not claimed.
- Only Rook's authored grounded melee normals extend the existing catalog: `forward_tilt` 3 frames, `dash_attack` 5, `jab_finisher` 4. Existing BASE resolution supplies every value. Specials/forms/projectiles/self movement remain unsupported; their armor is not stripped to admit them.
- Reuses production `AuraSpecialRuntime.begin_move_armor` / `tick_fighter`: activation starts the seconds-based timer, max(existing,new) preserves longer armor, positive mechanical hitstop pauses it. Exact floating arithmetic and residual fractions are preserved. Ordinary completion/cancel does not invent an early reset.
- Existing HitResolver owns target consumption, Perfect Guard priority and armor detection. Armor contact consumes its target ledger and produces zero damage, shield damage and launch, without body confirmation, combo/aura gain or a body-confirm cancel.
- Two feedback hitstop frames remain metadata. Like shipping `receive_hit`, the owned actor returns before mechanical hitstop, damage, velocity, hurt and cancellation writes. Expiry restores ordinary interruption/damage. Armor is not invincibility; grabs/throws are outside this lease.
- Genuine `jab_2` body confirmation now reaches armored `jab_finisher` throughout the existing 7–14 window. No added cancel/stun/damage/freshness/recovery values. Snapshots validate remaining armor before installation and restore it with history; armor events require v5. Input validation/normalization, frame ownership, confirmations, contiguous replay and atomic abort algorithms are unchanged.

Two bounded integration repairs were necessary inside the leased module. Explicit bool annotations fix actual Godot inference errors at `guard_allowed` / `heavy_chord`. Rook's fractional body dimensions exposed scalar/Vector2 rounding that could falsely unground an already snapped root. In v5 only, flat-plane integration and validation compare the representable root computed from the SAME floor/shape formula. No new geometry, plane, stage support, tolerance, body offset, scaling or attack range; legacy floor checks are unchanged.

## Engine evidence

Evidence root: `/Users/gunnchos/Downloads/gunnchos-7gc-research-product-spine/repos/_anime_v1_integrated_20261025/outputs/`.

Actual engine: `/Applications/Godot.app/Contents/MacOS/Godot`, `4.7.1.stable.official.a13da4feb`, macOS headless public Training with isolated `aa-native-*` profiles, November 4 Chicago time / November 5 UTC. Tests ran before commit; `TEST_SOURCE.json` binds the parent, dirty-source digest and exact three code/test hashes. The final committed bytes must match those receipts.

| Directory beneath evidence root | Actual result |
| --- | --- |
| `rook_armor_runtime_20261105T023811Z/armor_all_final` | **PASS**, exit 0, 18,758 checks, zero failures, 234.10 s; no script/shutdown errors. 44 gameplay cases plus ONE explicitly seeded clock unit. Final fixture bytes. |
| `rook_armor_runtime_20261105T022331Z/armor_motion` | PASS 3,908 checks / 8 cases: forward/dash activation/timer, live restore/replay, invalid timers. |
| `rook_armor_runtime_20261105T022331Z/armor_contact` | PASS 12,020 / 24: three normals, active/expired armor, both bodies and both slots/facings, actual opposing contacts and interruption. |
| `rook_armor_runtime_20261105T022331Z/armor_window` | PASS 1,604 / 8: genuine body-confirmed second jab, every frame 7–14, frame 6 closed. |
| `rook_armor_runtime_20261105T022331Z/armor_defense` | PASS 1,036 / 2: ordinary shield and fresh Perfect Guard against armored normal. |
| `rook_armor_runtime_20261105T022331Z/armor_correction` | Functional PASS 172 / 2: input corrections remove/restore armor and chain ownership; immutable confirmation and same-input replay. Shutdown WARNINGS: 7 leaked ObjectDB instances / 2 resources still in use. Preserved, not root-caused; absent in final combined run. |
| `rook_armor_runtime_20261105T023625Z/armor_clock` | PASS 38; trusted-state unit seeds only `_hitstop` using the real Perfect Guard constant, checks pause/resume and restores live origin. NOT ordinary-play contact evidence. |
| `rook_armor_runtime_20261105T022331Z/history` | **FAIL**, exit 1, 646 checks / 8 failures. Earlier source-only history claims are not promoted to runtime acceptance. |
| `rook_armor_runtime_20261105T023204Z/actions` | **FAIL**, exit 1, 393 checks / 10 failures: 8 P2-facing checks and 2 missing heavy contacts. |
| `rook_armor_runtime_20261105T023204Z/vertical_v3` and `vertical_legacy` | PASS 22 each, unchanged fixtures and opt-out modes. |

Each directory retains its JSON and `engine.log`. The individual groups preceded the clock addition; the final combined run binds the final complete fixture. Replay observation callbacks in diagnostic arrays are not additional authoritative contacts/damage.

Failed attempts remain: `rook_armor_runtime_20261105T021331Z` has real type-inference errors (exit 0 correctly rejected for SCRIPT ERROR); `...T021539Z` has 333 behavioral failures exposing floor precision and fixture-facing setup; `...T021926Z` is an interrupted diagnostic, not PASS. Public import also emitted duplicate run/walk animation-name diagnostics; those art/import issues were not suppressed or repaired here.

Coverage is Rook/Juno, both presentations/slots for motion and contacts. Window/defense/correction use male Rook versus female Juno in slot one. Ordinary directional inputs establish opposing facing, without assigning roots/facing. Declared idle Training is not active CPU, earned campaign, strict guaranteed combo, rendered/audio/device or independent-human-client acceptance. No protected-art reads or Rosamere edits/integration; ten-fighter roster contract remains intact.

## Preserved source and open failures

`outputs/rook_armor_source_verification_20261105T024448Z.json` records PASS: 14 unchanged input/replay/transaction functions, 14 unchanged production/fixture files, all 216 original-nine moves byte-identical, complete regular owner-save tree (229 files) hash-identical with no added/deleted paths, final test hashes match, whitespace check passes. Earlier inline audit utility attempts had a missing helper argument and an absent bridge path; corrected audit passed without changing production assertions.

Two concrete shipping hazards were inspected read-only:

1. `fighter.gd:_ready` chooses facing before Training assigns slot 2; `configure` does not reset it. `training/training_battle_scene.gd:_spawn_fighters` adds actors before configuration. This explains observed P2-facing failures and missed heavy-contact cases.
2. `fighter.gd:input_display` calls mutating `_read_attack_pressed()` / `_read_grab_pressed()`. HUD polling can consume gameplay edges. This explains part of history discrepancy; **all eight history failures are not fully attributed**. Do not imitate destructive UI polling in the deterministic model.

Shipping Fighter, HUD, existing action/history fixtures, MoveRunner/HitResolver/math/aura runtime, GameState, Story, LAN and shipping rollback were not edited. The immutable release receipt makes ONE next lease request for startup-facing and non-consuming input observation, a focused engine fixture and unchanged baseline regressions. No new scope is claimed until acknowledged. Broader integration remains blocked by the failures above.

Final tested SHA-256:

| File | SHA-256 |
| --- | --- |
| `game-godot/scripts/net/experimental/flat_combat_trial.gd` | `0596aa7c8e16f3b4d0c6bc14f78679c1494a27154d8750308cdda83d6626d83e` |
| `game-godot/scripts/net/experimental/flat_combat_resim.gd` | `7f8a90e5be67fa2afc3ba73a7ffa7f0bc1c5309fef8f6579843e398685014042` |
| `game-godot/tests/integration/OwnedArmoredActions.gd` | `f757d1c2b064ef8f7b5daef6e7c48f51a60eb322557009723d1c2a0e777747cc` |

## Reproduction and resources

After shared-slot acquisition and fresh 20 GiB start / 18 GiB after-allocation qualification, use the preserved isolated PUBLIC clone and a new output directory. Do not run on owner saves. Supported `--armor-group`: motion, contact, window, defense, correction, clock, all (default).

```sh
ANIME_ARMOR_PROJECT="/Users/gunnchos/Downloads/gunnchos-7gc-research-product-spine/repos/_anime_v1_integrated_20261025/outputs/rook_armor_runtime_20261105T023811Z/game-godot"
# Set ANIME_ARMOR_OUTPUT to a new absolute directory and create it first.
/Applications/Godot.app/Contents/MacOS/Godot --headless --path "$ANIME_ARMOR_PROJECT" --script res://tests/integration/OwnedArmoredActions.gd -- --ordinary-output="$ANIME_ARMOR_OUTPUT" --armor-group=all
```

Existing `tools/integration/run_playable_review.py --import-only --frames 1` prepared the isolated profile. Later runs reused its public import cache, refreshed tracked source and explicitly copied the new fixture. Exit status alone is insufficient: inspect JSON, SCRIPT ERROR, import and shutdown diagnostics separately.

Initial free: 31,129,600,000 bytes / 28.991699 GiB. Forecast 5 GiB for initial import, 3 GiB for serial reuse; child RSS ceiling 1.5 GiB, timeout 360 s each. Final combined run start 29,808,386,048 bytes; measured minimum 28,997,832,704, peak RSS 330,121,216; children exited before release. COORD receipt pair: `runtime/receipts/20261105T023811Z-CODEX-COMBAT-rook-runtime-{acquired,released}.json`. Final source audit: 27.427673 GiB free; memory 42% free / 8 GiB; encrypted swap 6,101.94 MiB used of 7,168 MiB. No Godot/Blender/ffmpeg remained; heavy.lock absent. No guard weakened, owner app stopped, private art accessed, media/export/CI generated or external action performed.

## Integration boundary

Cursor must wait for immutable **LEASE_RELEASED** with the local SHA and all five hashes, then review outstanding regression failures before integration. Independent review, CI, rendered/native art/audio and physical-device acceptance NOT RUN. All earlier resume bytes are preserved, with one scoped entry appended.

Spacing/platforms, projectiles, grabs/throws, forms/aura, terminal state, whole-world effects/progression/results, shipping integration, actual 2/4/6/8 clients, full canonical art/combat and earned campaigns remain required. No further source writes after release without the next accepted lease.

HUMAN=false; HUMAN_ART_APPROVED=false; RUNTIME_PAIRED_CONTACT_VERIFIED=false; RC2_READY=false; RC2_OWNER_AUTHORIZED=false; V1_0_0_RELEASE_AUTHORIZED=false.
