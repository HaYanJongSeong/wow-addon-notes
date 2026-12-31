# ConsolePort unified local-overlay lineage — staged candidate (2026-12-09)

Stage only. Nothing installed, no game launch, no git. Parent deploys/publishes.

## Base (Linux host installed vanilla, read-only source)

`~/Games/World of Warcraft/_retail_/Interface/AddOns/` — hashes verified
equal to the task list (see `baseline.sha256`):

- LAB `8fd1f467…` (112521 B), Local `66708a25…`, Manager `df5fe632…`
- LBG `765afe66…` (= old baseline), Cluster Buttons `e7a8487d…`, Group `8c783c76…`

Key finding from diffing seam-era files against today's vanilla: outside the
Crossbar hooks there are **no other upstream changes** — LAB differs in only
13 hunks (all Crossbar hook removals + the stock `Update` body restoration),
Manager differs only by the Crossbar block after `env.Manager = Manager;`,
Local only by the two LBG-wrapper guards. LBG/Cluster/Group/Skins hashes are
identical to the seam-era baselines. The hand-port therefore transplants each
hook at its named anchor in today's vanilla (asserted unique) instead of
blindly copying seam-era files; results were then diff-checked against the
historical seam-era/glow/deck files (content-identical modulo CR/EOF, below).

## Per-step candidate hashes (manifests in each step dir)

Changed files per step (full hash lists in `step0N-*/candidate.sha256`):

| Step | LAB | Manager | Others |
|---|---|---|---|
| 01 seam(+glow) | `b2e43052…` | `4f3a5bc0…` | LBG `7f1f0958…`, Local `2520311f…`, Cluster `e9bfbfbe…` |
| 02 recovery | (unchanged) | `3d92a119…` | — |
| 03 quest-area | `413828d9…` | `9ca1b198…` | — |
| 04 range-dot | `8c13f717…` | `8c048b8f…` | — |
| 05 smart-unified | (unchanged) | (unchanged) | Smart `3fd23998…`, toc `4a607f11…` (unchanged content) |

Final LAB step3 quest-only intermediate was verified content-identical to
deck-candidate LAB (`1b1c7135…`) before layer+halo were applied.

## Conflicts encountered and resolutions

1. **y-glow is not a named step, but deck quest/range lineage sits on glow LAB
   (`8eddb12c…`).** Step 01 therefore ports seam + the y-glow support files
   (LBG steady/immediate, Local crossbar pass-through + `EnsureCrossbarGlow`,
   Cluster steady/`EnsureOverlayGlow`, LAB objective gate). Without the LAB
   objective gate, unknown items falsely report ready (range harness
   "unknown quest item never positive"). The glow ready-restore branch itself
   is removed again at step 04 by the range diff.
2. **LBG glow patch is required in the final, not optional.** Probe: running
   the range harness with vanilla LBG fails "Group stock proc clears at Smart
   takeover" (`tests/logs/range-vanilla-lbg-probe.log`, 1 failed) because the
   immediate hide never recycles the overlay. With glow LBG: 11/11 pass.
   Local's `HideOverlayGlow(button, crossbar)` pass-through is likewise kept.
   Known dead code retained for lineage fidelity: Local `EnsureCrossbarGlow`
   and Cluster `EnsureOverlayGlow` have no caller after the range step
   (grep-verified); harmless, parent may prune later.
3. **Transition LAB/Local ready-restore dropped** (per spec): no
   `ReleaseSmartCrossbarGlow` anywhere in final (grep-verified); range
   `Show/HideOverlayGlow` signatures replace the transition versions, and
   Smart ready glow never starts (range harness Group+Cluster tests).
4. **Transition Manager dedup kept — justification:** the dedup hunk applies
   cleanly to the recovery+quest Manager (GNU patch dry-run exit 0, no fuzz;
   probe recorded during build) and the result is content-identical to the
   staging hand-merge spec Manager `5c21710c…` except EOF newline. It prevents
   a mount-frame refresh (both Y widgets hidden) from losing the Smart reader.
   Manager harness tests cover dedup + nil-widget reader retention.
5. **Line endings:** historical seam-era files mix LF insertions into CRLF
   files. Candidate CP files are normalized to uniform CRLF (today vanilla's
   dominant style); Smart stays LF. Content diffs (`diff --strip-trailing-cr`)
   against the historical files are empty at steps 01–02 and for Manager at
   step 04. Manager/Local EOF (no trailing newline) is preserved from today's
   vanilla, hence hash differs from historical files whose final newline is
   present — content otherwise identical. Lua/WoW are unaffected.
6. **Smart namespace:** step 05 follows the instruction literally — Deck
   `afe7113e` (`lootRefresh.questArea`) + Linux desktop mount parts — instead of the
   staging candidate's localized `questArea` variant (`a8ba082c…`). Diff
   between final and `a8ba082c…` is namespace + mount-handler position only
   (mount handler before blob handler, as in the Linux desktop `82e34da8…`; disjoint
   events, no behavioural difference). Deck namespace also matches the range
   harness Smart-reader chunk stub.
7. **Range harness Blizzard source unavailable on the Linux host** (searched bounded
   staging dirs; stock `blizzard/Shared/ActionButton.lua` not present).
   `tests/testroot/blizzard/Shared/ActionButton.lua` is a minimal stub
   providing exactly the two extracted chunks (`RANGE_INDICATOR = '●'` and
   `ActionButton_UpdateRangeIndicator` with the pinned shown/gray/red/hidden
   semantics the harness asserts absolutely as well). One harness test is
   therefore stub-relative; the other 10 assert absolute values.

## Tests (logs in `tests/logs/`)

Interpreters: Lua 5.4.9 (range/manager/seam harnesses — they use
`table.unpack`), LuaJIT 2.1 (Smart suite, its native harness), syntax via
both `luac -p` and `luajit -b`.

- `range-verify.log` — y-range-dot-deck verify.lua (verbatim) against final
  LAB/LBG/Local/Cluster/Group/Skins/Smart: **11 tests, 0 failed**. Covers:
  unknown-item never positive, red blocked tint (range/cooldown/health),
  Group stock proc clears at Smart takeover + resumes on handoff, Cluster
  Smart never starts intro/loop while native stock proc starts, pinned
  range dot gray/red/hidden, Smart macro-step (soft vs cursor) dot control,
  quest-area halo behind icon (Group + Cluster skin reparent, cast frame
  preserved) coexisting with dot/tint, blob exit + OnHide stop, invalid
  quest IDs/atlas absence, halo without animation support.
- `manager-recovery.log` — extracted Manager block harness: **7 tests,
  0 failed**. Covers seam registration publishing item+questID to Group Y,
  LT/RT layer/chord away+back restore without press/re-register, payload
  re-read on return, mount native-route suppress/restore, transition dedup.
- `seam-queue.log` — **3 tests, 0 failed**: LAB provider texture reaches
  Group Y (`CrossbarTexture`), Smart `PLAYER_MOUNT_DISPLAY_CHANGED`
  registration/handler counts, `queueSmartCrossbarRefresh` queue-once/
  next-frame/combat-skip behaviour.
- `smart-suite-final.log` — Deck Smart test suite (4877-line host harness)
  against final Smart lua+toc: **passed=902 failed=0 scenarios=199**.
  Test copy differs from Deck's only by the mount event-count expectation
  (+1 when `PLAYER_MOUNT_DISPLAY_CHANGED` is registered, same dynamic logic
  as the y-recovery regression patch). Deck baseline Smart scores the same
  902/902 (`smart-suite-deck-baseline.log`), so the mount addition breaks
  nothing. The suite's AT scenario covers quest publish (5th return),
  blob-event reconcile, and quest completion clearing proof.
- `syntax.log` — luac+luajit clean on all 6 candidate lua files.
- `range-vanilla-lbg-probe.log` — negative probe for conflict 2 above.

Per-step coverage: step 01 syntax + seam-queue texture test; step 02
manager-recovery (LT/RT + mount route) + seam-queue mount queue; step 03
range-verify quest-area tests + Smart AT scenario; step 04 range-verify
11/11; step 05 Smart suite 902/902.

## Exact deploy file list (parent deploys from `candidate/`)

Deploy (replace installed file with candidate file):

1. `ConsolePort/Libs/External/LibActionButton-1.0/LibActionButton-1.0.lua` — `8c13f71798400cdda0aba1b9d0e3b0b04b1c0858c4237a492683f2ecb0e6f0c6`
2. `ConsolePort/Libs/External/LibButtonGlow-1.0/LibButtonGlow-1.0.lua` — `7f1f0958e5ee70742ca4ca95fa81eb5c18220c721f03f540510a3f3be68236e5`
3. `ConsolePort/Libs/Local/ActionButton.lua` — `2520311f38b57563ed4b58c044483e62ad2463ca8bcf274308133ce05c7550a6`
4. `ConsolePort_Bar/Controller/Manager/Manager.lua` — `8c048b8f0675324574624da144412b4b9a882d6aaf4203f9d4f2651a471ac6a8`
5. `ConsolePort_Bar/Widget/Cluster/Buttons.lua` — `e9bfbfbee92514b1c45ec004d39e0264420bf14a644b6e1fef929a2c7b54ebcb`
6. `ConsolePort_SmartExtraButton/ConsolePort_SmartExtraButton.lua` — `3fd239980a2dacc813c24620ad4fccc736ea74d4746bc112e0527acc79a8380f`

Verify-only (content unchanged from installed; included in `candidate/` for
completeness — Smart toc stays 0.11.21, no settings integration added):

7. `ConsolePort_SmartExtraButton/ConsolePort_SmartExtraButton.toc` — `4a607f11397b6a4570de7ce433deb3c0f40ebb2446b35d8028d766c6a69d2ab7`

Not deployed (unchanged vanilla): Group `Group.lua`, Cluster `Skins.lua`,
`ConsolePort/Controller/Layers.lua`.

Smart note for parent 3-way merge: final Smart = Deck `afe7113e…` + mount
registration/handler/comment only (diff vs Deck is 3 hunks). The separate
settings lane's canonical 0.11.22 should merge cleanly against those hunks;
settings strings in final Smart count identically to Deck (no settings added).
