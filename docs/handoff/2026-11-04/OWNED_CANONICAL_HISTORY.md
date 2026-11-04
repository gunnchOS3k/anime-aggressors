# Canonical action history — local source candidate

**TESTING / RUNTIME_PENDING. Not ENGINEERING_VERIFIED.** ANI-03 stays open, along with ANI-01, ANI-04, ANI-05 and INV-ANI. Branch `integration/v1-preserved-candidate-20261025`, implementation parent `039f0aaf61e61f0e2810fc6d386bb6f50672f62a`. Final commit and five file SHA-256 values are recorded in the immutable COORD release receipt, avoiding a circular self-hash here.

Authority: `v1-completion-coordination-20261103/inbox/20261104T165705Z-CODEX-COMBAT-lease-039f0aaf.md`, existing session `01a12297-1185-7261-9169-412ada60d4b9`. No new worker/controller, other checkout or ART-ROS assignment. Five leased paths only; the earlier initiating-action handoff and its fixture remain unchanged.

## Implemented behavior

- Seventh `configure_from_live` argument enables history explicitly and requires canonical routing. Defaults preserve the v2 jab-only and v3 one-initiating-action contracts, including their negative tests. History uses **version-4 snapshots**.
- Grounded neutral follows the production `jab_1` → `jab_2` → `jab_finisher` → `jab_1` selector. There is no invented idle, hurt or recovery timeout/reset. Other commands do not advance the chain. Unsupported Rook armor fails before consuming the chain; the shared replay transaction aborts the entire step.
- Every real start, including a whiff or interrupted action, enters the production eight-move FIFO before hit resolution. The existing HitResolver obtains the real repeat count and applies unchanged `CombatMath.stale_multiplier` and `combo_decay`. No replacement damage resolver, fake contact or new balancing value.
- Raw per-frame edges and production-style sampled action reads are distinct. Hitstop/hurt freeze action reads; guarding/landing do not silently consume an attack. Held inputs do not repeat or become an invented cancel buffer. Grounded heavy still needs two fresh buttons; a heavy chord during a locked attack is not a single-button authored cancel.
- Cancellation uses real MoveRunner body confirmation and its exact named-target/frame rule. No targetless taxonomy window becomes a blanket cancel. Input commands are looked up in each fighter's own manifest, including special IDs; a legitimate unsupported special/armor/aerial target is rejected, never substituted. Wrong command, whiff, defended contact and closed-window inputs retain the production no-cancel outcome.
- Existing FSM action eligibility is preserved, including recovery becoming actionable before the runner necessarily ends. No extra full-runner lock or new recovery duration was added. Each admitted replacement owns a fresh activation, target ledger, whiff state and resolved move.
- BASE moves resolve through production AuraScaler/AuraIdentity at the actual starting aura, which is snapshotted. Higher aura tiers/forms, identity-cancel/armor timers, pending CPU commands, and the opt-in single-pass BASE tuning candidate remain outside the history binding. Critical-launch feedback stays explicitly fenced as in the parent. Crossing the unsupported aura boundary rejects the experimental step atomically; shipping progression is unchanged.
- Snapshots capture jab position, FIFO, sampled buttons, selected ID/start aura and the bounded authored-cancel ledger. Full validation precedes installation, including catalog identity, history size/types, named windows, activation order and owned clocks. Resim additionally pins the history mode. Input normalization, confirmed-input immutability, contiguous replay, transaction abort and transport ACK behavior remain unchanged.

Production references inspected read-only: `fighter.gd:_handle_actions`, `_try_authored_attack_cancel`, `_start_move_by_command`, `record_move_use`, `stale_repeat_count`, `_input_edge`, `_read_attack_pressed`, `_read_special_pressed`; `move_runner.gd:can_cancel_to`; the real FSM and combat math; all nine original move manifests. These shipping files and values were not edited.

## Coverage boundary

Raw source inspection: **216 original records unchanged; 69 admissible grounded normal records; 20 named normal-to-normal links**. Eight original fighters contribute eight normal records each; Rook contributes five, with forward tilt, dash attack and finisher armor still excluded. The link counts are Ember 2, Rook 1, Juno 3, Kaia 2, Nix 3, Orion 3, Vesper 2, Yin 2, Yang 2. Counts are source capability, not executed combos or completed original animation.

The generic command/target lookup preserves character-specific IDs. Rosamere's immutable Cursor source `1d7eda52a49cc394d6865353b36034ab11663c41`, three manifestations and six Trials remain separate and unmodified; no second implementation or new Rosamere runtime acceptance. The ten-fighter roster contract, original art, missing projectile-flight audio and earned-campaign requirements remain open.

## Verification actually performed

macOS, existing Python/Git, source-only, no downloads/dependency installs:

- HEAD/session/lease and owned-path checks; no newer conflicting source appeared. Tracked index was clean before writes; protected untracked `outputs/` retained.
- Byte comparison of all original manifests/216 records against `039f0aaf`; raw admission/link inspection reported the counts above without executing GDScript.
- Unchanged-function comparisons: world input validation/normalization, frame ownership, overlap fence, replay begin/abort, public restore entry and portable checksum; resim correction, advance, snapshot retention and failure/transaction helpers. Whole-record restore only adds v4 history/clock validation before existing installation.
- Byte-identical excluded initiating-action/BodyVertical fixtures, shipping Fighter, LAN/private netplay/rollback, MoveRunner and CombatMath. Delimiter scan and `git diff --check` passed. A delimiter scan is not a parser.
- The first inline preservation scan exited 1 on `normalize_input`: its `^func` extractor accidentally included newly inserted static functions. The corrected boundary `^(?:static )?func` passed the same unchanged-function assertions. This was a source-check utility defect, not a Godot pass or a changed acceptance assertion; the failed attempt remains recorded here and in the release receipt.

**Godot parser/import/runtime: NOT RUN. Independent review: NOT RUN.** Historical engine passes remain tied to their earlier sources. No new CI, native art/audio footage, genuine guaranteed-combo, device or human acceptance is claimed.

At **2026-11-04T17:42:36Z**, internal statvfs availability was **19,333,120,000 bytes / 18.005371 GiB**, `df -g` available **18**. The lease requires at least **20** and no existing Godot, plus the inherited after-allocation reserve. No heavy job was started or acquired. The existing Git index is 3,025,564 bytes; allow its replacement plus 1 MiB for new source objects/metadata (4,074,140 bytes total), checking the 18 GiB remainder immediately before committing. No cleanup, protected-art reads, caches, media or imports were generated.

## Pending executable acceptance

Use only `/Applications/Godot.app/Contents/MacOS/Godot`, serially, after shared resource qualification. First prepare a fresh **public-asset isolated profile** using the existing guarded review/CI preparation code, current tracked source and exact source receipt; the profile basename must start `aa-native-`. Never run against the owner's normal profile or edit the production project configuration. These commands assume that qualified preparation already supplied absolute paths in the task-specific variables:

```sh
/Applications/Godot.app/Contents/MacOS/Godot --headless --editor --import --path "$ANIME_HISTORY_PROJECT" --quit
/Applications/Godot.app/Contents/MacOS/Godot --headless --path "$ANIME_HISTORY_PROJECT" --script res://tests/integration/OwnedCanonicalHistory.gd -- --ordinary-output="$ANIME_HISTORY_OUTPUT" --history-fighter=kaia-windrow
```

The new fixture uses actual public Training actors/InputMap controls: sequential neutral order, no idle chain reset, both bodies/seats/facings, FIFO eviction, real stale contact damage, complete admitted named normal chains, whiff/shield/Perfect Guard/wrong-direction/late/chord negatives, guard-release freshness, exact replay, changed late inputs, immutable confirmation and atomic unsupported correction. Rook additionally checks that its armored finisher aborts without consuming history. The `late` probe reports NOT_APPLICABLE when the source window leaves no locked post-window frame. Raw engine and owned gameplay clocks are retained separately; all semantic cancel frame/activation/target fields are compared.

Run one original fighter per serial `--history-fighter` batch with unique output/profile. Requested identities must actually load; never forge signed unlocks or substitute another fighter to pass. These are declared idle Training/developer-selection fixtures, not active CPU, earned Story, strict guaranteed combos or independent human clients.

Then execute affected `OwnedCanonicalActions.gd`, BodyVerticalReplay v3 (`--canonical-actions`) and its legacy invocation, plus existing applicable deterministic replay/atomic/input-history checks. They are unmodified and not run here. Preserve parser/assertion/shutdown failures with exact source IDs. Do not launch a two-process ENet test under this single-Godot resource lease; actual 2/4/6/8-client acceptance needs its own qualified assignment.

## Handoff and remaining dependency

Cursor must wait for the new immutable **LEASE_RELEASED** inbox receipt before source review/integration. No source files are to be overwritten in anime-s2 or immutable Rosamere sources. Shipping LAN/resim stays disabled; no shipping balance/data/Story/art/controller files changed. Five final hashes and the local commit are in that receipt; no remote push is authorized.

Next bounded request: pending history/action runtime acceptance when qualified, then source-owned Rook armor parity in the same experimental world using its existing authored values/timer policy and a new focused fixture. Rook armor, spacing/platforms, projectiles, grabs/throws, forms/aura, terminal state, complete-world effects/results/progression correctness, reviewed shipping integration and real independent-client multiplayer remain required, deferred work. Original art, native audio/device/human and full V1 requirements remain open.

`HUMAN=false`, `HUMAN_ART_APPROVED=false`, `RUNTIME_PAIRED_CONTACT_VERIFIED=false`, `RC2_READY=false`, `RC2_OWNER_AUTHORIZED=false`, `V1_0_0_RELEASE_AUTHORIZED=false`.
