# Owned canonical grounded actions — source candidate

Status: **TESTING / RUNTIME_PENDING**, not ENGINEERING_VERIFIED. Canonical task ANI-03; ANI-01, ANI-04, ANI-05 and INV-ANI remain open. Local branch `integration/v1-preserved-candidate-20261025`, parent `4d00e43fc8132406a6594a2e11f0299d17f4792f`. The final commit and six file hashes are in the immutable COORD release receipt; this document deliberately does not claim its own circular commit hash.

Authority: `v1-completion-coordination-20261103/inbox/20261104T162151Z-CODEX-COMBAT-lease-update-4d00e43f.md`, combat session `01a12297-1185-7261-9169-412ada60d4b9`. Only the six paths in that lease were edited. The earlier reconciliation is preserved, not repeated. No push, remote workflow, other checkout, private-art read, cleanup or new worker was used.

## Actual implementation

- `flat_combat_trial.gd`: the sixth `configure_from_live` argument explicitly opts into canonical initiating normals. Default remains the existing jab-only proof, including its version-2 snapshot and second-actor attack fence. Candidate mode uses version 3 and admits one initiating action **per actor**, not an unimplemented combo history.
- Routes actual button edges and analog directions to grounded neutral, forward/up/down tilt, dash or fresh Attack+Special heavy. Heavy takes precedence over directions; dash precedes up/down; up precedes down, matching `fighter.gd:_handle_actions`, `_resolve_attack_command` and `_start_move_by_command`. Holding a chord does not generate another activation. Inputs contain buttons, never a requested move ID or combat result.
- Reads each actor's own manifest through production `DataLoader`, `AuraScaler` and `AuraIdentity`. Initial neutral uses that manifest's `jab_1`; no Kaia move is substituted for another fighter. Clean, unspent, grounded BASE sources are required. BASE forms with move overrides, used stale/jab history, nonzero aura/damage, active attacks and nonneutral source ownership are rejected.
- Both actors use the same production MoveRunner, FSM, PerfectGuard, HitResolver, CombatOutcome, body-motion and reaction policies. Contact targets the opposite actor and preserves its target ledger and attribution. Canonical snapshots bind the complete resolved registry and selected command; malformed/mismatched action state is rejected before installation.
- Uses resolved hitbox dimensions directly, as shipping `_update_hitbox_from_move` does. Does **not** invent scaling from the otherwise-unused `hitHurtProfile.hitboxScale`. No collision data or spacing implementation changed.
- Timing-only feedback retains authored normal hitstop, the production shield clamp and Perfect Guard result without emitting audio, VFX or progression during replay. The admitted registry requires explicit positive feedback timing. A production-predicted critical launch rejects the step because its extra feedback cooldown/terminal ledger is outside this lease. No danger timing is silently discarded.
- `flat_combat_resim.gd`: pins the initial action contract/mode during retained history, preserving immutable confirmations and atomic correction. Existing frame/epoch continuity, snapshot restore validation, replay transaction abort and portable-checksum algorithms remain byte-identical. Transport ACK code is untouched.
- `BodyVerticalReplay.gd`: optional `--canonical-actions` exercises the existing native jab/body/vertical parity journey with the new schema. Default legacy behavior remains available. No tolerance or expected result was relaxed.

## Source capability, not runtime or art acceptance

The raw manifest inspection found 52 admissible selections out of 54 original-nine initiating-normal candidates. Each original fighter still has all 24 unchanged BASE records (216 total).

| Fighter | Raw normal candidates admitted | Explicit gap in this candidate |
| --- | --- | --- |
| Ember | 6/6 | Subsequent actions and nonnormal mechanics not implemented here |
| Rook | 4/6 | Forward tilt and dash retain authored armor; rejected rather than stripped |
| Juno | 6/6 | Subsequent actions and nonnormal mechanics not implemented here |
| Kaia | 6/6 | Subsequent actions and nonnormal mechanics not implemented here |
| Nix | 6/6 | Subsequent actions and nonnormal mechanics not implemented here |
| Orion | 6/6 | Subsequent actions and nonnormal mechanics not implemented here |
| Vesper | 6/6 | Subsequent actions and nonnormal mechanics not implemented here |
| Yin | 6/6 | Subsequent actions and nonnormal mechanics not implemented here |
| Yang | 6/6 | Subsequent actions and nonnormal mechanics not implemented here |
| Rosamere | No manifest added to this preserved branch | Cursor's immutable `1d7eda52a49cc394d6865353b36034ab11663c41` remains separate; no competing implementation, manifestations or source edits |

The router takes fighter/body identity from the genuine source actors; this is not runtime verification of 18 or 20 bodies. No original animation, audiovisual asset or character art was produced. Rosamere's three manifestations, six Trials, missing projectile-flight sound, original art and ordinary earned-campaign acceptance stay open under their existing ownership.

## Checks actually executed

On 2026-11-04, macOS source-only checks completed with exit 0:

1. Allowed-path, base HEAD and untracked-file checks: only leased files changed; protected `outputs/` retained.
2. Byte comparison against `4d00e43f`: all nine original manifests/216 records unchanged. Source admission constraints identify the two Rook armor exclusions above. This Python inspection does **not** execute the GDScript resolver.
3. Extracted-function byte comparisons: `advance_owned`, `begin_replay_transaction`, `end_replay_transaction`, `restore`, `_restore_record`, `portable_state_checksum`, plus resim `_nearest_snapshot_at_or_before`, `_finish_transaction` and `_fail` unchanged. Confirmed-input normalization/immutability and contiguous replay code reviewed; shipping input/ACK files unchanged.
4. `git diff --check` and a bounded delimiter scan passed. A delimiter scan is not GDScript parsing. No standalone GDScript parser is installed; none was downloaded.

Self-review only. **Godot parse/import and both affected runtime fixtures: NOT RUN.** Prior exact-source engine receipts in `CONFLICT_AWARE_HANDOFF.md` remain historical passes, not evidence for these changed bytes. There is no new CI result, video or physical/native acceptance.

Resource observation 2026-11-04T16:41:34Z: filesystem-available internal capacity **19,824,640,000 bytes / 18.463135 GiB**. This does not pass the existing 19 GiB start guard or prior 19.598 GiB native forecast. Controller also retained Godot PID 64099; sandbox process listing was denied, so this session cannot claim that slot is free. No heavy stage or slot acquisition occurred. Scoped source allocations are under 0.1 MiB plus the small local Git objects; no imports/caches/captures were generated. All original stronger guards remain in force.

## Queued real-engine acceptance

Once Cursor verifies the shared slot is free and the full resource forecast passes, use the existing authorized isolated-profile runner with installed verified Godot. Do not run these merely because a lock file is absent:

- `res://tests/integration/OwnedCanonicalActions.gd`, isolated `aa-native-*` profile and fresh `--ordinary-output` directory. Tests actual public Kaia/Juno Training inputs for six normal commands, both seats/facings and both bodies; real approach/heavy body and held-shield contact; source damage/launch/active-frame/hitstop parity; exact replay; malformed schema/actions; held chords; atomic unsupported correction; immutable confirmations; independent confirmed-history checksum. Declared idle Training actors are **not** active CPU, two actual clients or human gameplay acceptance.
- `res://tests/integration/BodyVerticalReplay.gd` with `--canonical-actions`: retain every existing body/air/changed-defense parity assertion in version 3.
- Its legacy invocation without `--canonical-actions` remains the affected compatibility check for existing jab-only consumers. Do not edit the excluded LAN/FlatCombat fixtures to accept new behavior. Shipping remains disabled regardless of these results.

Retain any failing parse/assertion/shutdown evidence with the tested commit before repairing it. Do not promote source inventory or pending fixtures into a passing engine receipt.

## Integration and next request

Wait for this combat session's immutable COORD **LEASE_RELEASED** receipt before Cursor copies or applies these six files into a clean owned candidate. Do not edit anime-s2 `f05beb33`, immutable Rosamere `1d7eda52`, shipping Fighter/BattleScene/GameState, LAN/rollback, authoritative data, Story, art or the live coordination board. Review semantic conflicts with both prior component/resim implementations.

Next bounded request: retain this experimental boundary, execute the pending action/parity tests when resources permit, repair any demonstrated failure, then request explicitly assigned follow-up action-history/stale/jab-chain/cancel work. Rook armor, spacing/platforms, projectiles, grab/throw, forms and terminal state are **deferred, not canceled**. Full-world audiovisual/progression/result correctness, reviewed shipping integration and genuine independent 4/6/8-client combat remain required. No array/bot/spectator proxy closes those gates.

`HUMAN=false`, `HUMAN_ART_APPROVED=false`, `RUNTIME_PAIRED_CONTACT_VERIFIED=false`, `RC2_READY=false`, `V1_0_0_RELEASE_AUTHORIZED=false`.
