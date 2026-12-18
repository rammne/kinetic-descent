# *Kinetic Descent* — Pull-Based Vertical Slices & Developer Guidelines

> **Reference Docs**: [GDD.md](GDD.md)  
> **Engine**: Godot 4.8 (`gl_compatibility`)  
> **Team Model**: 4 Developers — **Role-Free, Pull-Based Kanban** (anyone can claim any unblocked issue)  
> **Core Rule**: Every slice ends with a **playable, integrated build** on `main`. Ownership follows the **active issue**, never a fixed person.

---

## 1. Developer Guidelines (Zero-Idle, Conflict-Free Godot 4.8 Workflow)

### A. Pull-Based Kanban Rules
1. **Pull any unblocked issue**: Check the `Blocked By` column. If every listed dependency is merged to `main`, anyone on the team can claim it and move it to `In Progress`.
2. **WIP Limit = 1 per person**: Finish and merge your current issue before pulling another (keeps PRs small and unblocks teammates fast).
3. **Pipelined Slices (Never Sit Idle)**: If all remaining issues in Slice `N` are claimed, immediately pull an unblocked issue from Slice `N+1` using the existing `EventBus` / base-class contracts.

### B. Godot Git & Anti-Conflict Rules
1. **File Lock Follows the Issue**: Each issue lists a **File Lock**. Do not claim two open issues simultaneously if their File Locks overlap.
2. **Personal Sandboxes (`.gitignore`d)**: Keep a local `sandboxes/my_sandbox.tscn` (ignored in `.gitignore`) to test your current issue in isolation—never commit personal test scenes.
3. **Keep `project.godot` & `Main.tscn` PRs Tiny**: Never bundle `project.godot` or `Main.tscn` changes into a multi-day feature branch. If you need a new Input Action, Autoload, or Physics Layer, open a 2-minute standalone PR and merge it immediately.
4. **Branch Naming**: `slice-N/issue-XX-short-name` (e.g., `slice-1/issue-05-shove-parry`). Rebase/pull from `main` daily.

### C. Architecture & Code Rules
1. **No Hardcoded Scene Paths**: Never write `get_node("/root/Main/Player")`. Communicate via `EventBus` signals, Godot groups (`"player"`, `"enemies"`, `"destructible"`), or `@export` / dependency injection.
2. **Contract-First**: If an issue requires changing a shared contract (`EventBus.gd`, `EnemyBase.gd`, `ArenaData.gd`, `OverclockResource.gd`), ping the team before merging.
3. **Deterministic RNG Only for Gameplay**: Procedural arena, objectives, and Overclock drafts must use the run's seeded `RandomNumberGenerator` (never global `randf()` / `randi()`) so Daily Seeded runs stay 100% identical.
4. **Mobile `gl_compatibility` Discipline**: Keep shaders lightweight, pool or cap `GPUParticles2D` / decals, and verify touch input with Godot's `emulate_touch_from_mouse` enabled.

### D. End-of-Slice Integration Playtest (15 Mins)
When all issues in a Slice are merged, one developer wires them into `Main.tscn` (a small integration PR), and all 4 developers playtest together for 15 minutes to log feel/balance tweaks before closing the slice.

---

## 2. Critical Path & Slice Blocking Map

```mermaid
flowchart TD
    I01["#01 Project & EventBus"] --> I02["#02 Player/Weapon Contracts"]
    I01 --> I03["#03 EnemyBase Contract"]
    I01 --> I04["#04 ArenaData & Overclock Contract"]

    I02 --> S1["Slice 1: The Feel Box (#05–#09)"]
    I03 --> S1
    I04 --> S1

    S1 -->|"Needs #05, #06, #07, #08"| S2["Slice 2: The Director's Loop (#10–#14)"]
    S2 -->|"Needs #10, #11, #12, #13"| S3["Slice 3: Endless Descent (#15–#19)"]
    S3 -->|"Needs #15, #16, #17, #18"| S4["Slice 4: Competitive & 60fps Ship (#20–#23)"]
```

### Slice-Level Blocking Summary
| Slice | Hard Blocked By (Must Merge First) | Can Start Early (Using Stubs) |
|---|---|---|
| **Slice 0** | Nothing (`#01` first, then `#02–#04` in parallel) | — |
| **Slice 1** | `#01` (`project.godot` + `EventBus`) | `#09` (Juice/UI) can start right after `#01` + `#02` |
| **Slice 2** | `#05` (Player + Shove-Parry), `#07` (`EnemyBase`), `#08` (`TestArena`) | `#13` (`ArenaGenerator`) can start as soon as `#08` merges |
| **Slice 3** | `#12` (`AIDirector`), `#13` (`ArenaGenerator`) | `#15` (Overclock hooks) can start right after `#10` merges |
| **Slice 4** | `#17` (Objectives + Portal), `#18` (6 Overclocks) | `#23` (Leaderboard UI) can start with mock run-end payload |

---

## 3. Pull-Based Issue Board (Slices 0–4)

### Slice 0 — Foundation & Interface Contracts
**Goal**: Lock `project.godot`, physics layers, autoload stubs, and shared contracts so all 4 devs can pull issues concurrently.

| Issue | Title | Blocked By | Unblocks | File Lock | Done-When (Verify) |
|---|---|---|---|---|---|
| **`#01`** | Bootstrap Godot 4.8 project, `.gitignore`, physics layers & Autoload stubs | None | `#02`, `#03`, `#04`, **Slice 1** | `project.godot`, `.gitignore`, `scenes/main.tscn`, `scripts/autoload/*.gd` | Opens in Godot 4.8 (`gl_compatibility`, `1280x720`, 6 physics layers) with 0 errors; `sandboxes/` ignored in `.gitignore`; `Main.tscn` runs `#0D1017` viewport. |
| **`#02`** | Define Player, Weapon & Overdrive signal/API contracts | `#01` | `#05`, `#06`, `#09` | `scenes/player/player.tscn`, `scripts/player/player.gd`, `scenes/combat/projectile.tscn` | Stubs emit `overdrive_changed`, `parry_landed`, `active_reload_triggered`, `player_damaged` via `EventBus`. |
| **`#03`** | Define `EnemyBase` & `AIDirector` spawn contracts | `#01` | `#07`, `#11`, `#12` | `scripts/enemies/enemy_base.gd`, `scripts/director/ai_director.gd` | `EnemyBase` exposes `take_damage()`, `apply_knockback()`, `on_parried()`, and emits `enemy_died`. |
| **`#04`** | Define `ArenaData` & `OverclockResource` contracts | `#01` | `#08`, `#13`, `#17`, `#18` | `scripts/arena/arena_data.gd`, `scripts/overclocks/overclock_resource.gd` | Resource classes load in Inspector; `ArenaData` exposes `spawn_points`, `objective_points`, `portal_point`. |

---

### Slice 1 — "The Feel Box" (Playable Combat Core)
**Goal**: Deliver a **fun, tactile combat loop** in a static test arena with mobile twin-stick controls, Shove-Parry, Active Reload, Overdrive, and full juice.

| Issue | Title | Blocked By | Unblocks | File Lock | Done-When (Verify) |
|---|---|---|---|---|---|
| **`#05`** | Implement Player movement, Dash i-frames & Shove-Parry cone | `#02` | `#06`, `#10`, **Slice 2** | `scenes/player/player.tscn`, `scripts/player/player.gd` | 360° move (`260 px/s`), Dash (`155px`, `0.18s` i-frames, afterimage), Shove (`110°` cone, `150ms` parry window) triggers `parry_landed` + Dash reset. |
| **`#06`** | Implement Pulse Carbine, Active Reload & Overdrive (`1.0x–5.0x`) | `#02`, `#05` | `#10`, `#15` | `scripts/combat/{weapon_pulse_carbine,overdrive_system,projectile}.gd` | 24-round mag; Active Reload sweet-spot (`0.42–0.62s`) grants `3s` Overcharged rounds (`+35%` fire rate, `+1` pierce); Overdrive scales `1.0x–5.0x` and drops 1 tier on hit. |
| **`#07`** | Implement `EnemyBase`, Swarmer & Pouncer + debug spawner | `#03` | `#11`, `#12`, **Slice 2** | `scripts/enemies/{enemy_base,swarmer,pouncer}.gd`, `scenes/enemies/{swarmer,pouncer}.tscn` | Swarmers flank in packs; Pouncer coils (`0.55s` white laser telegraph) and lunges; parrying Pouncer stuns (`1.5s`) and launches it backward. |
| **`#08`** | Build static `TestArena` with destructible cover & hazard canisters | `#04` | `#13`, **Slice 2** | `scenes/arena/test_arena.tscn`, `scripts/arena/{destructible_cover,hazard_node}.gd` | `28x18` arena with `NavigationRegion2D`, 4 destructible pillars (`80 HP`), and 2 explosive amber canisters knocking back & damaging nearby enemies. |
| **`#09`** | Build `JuiceManager`, Mobile Twin-Stick Touch Controls, HUD & core SFX | `#01`, `#02` | `#14`, `#19` | `scripts/autoload/juice_manager.gd`, `shaders/{hit_flash,impact_frame}.gdshader`, `scenes/ui/{touch_controls,hud}.tscn`, `scripts/ui/{touch_controls,hud}.gd` | Perfect Parry triggers `60ms` hitstop + 1-frame B&W impact flash + `10px` shake + clang SFX; touch twin-sticks + Dash/Shove/Reload work under touch emulation and auto-hide on desktop. |

**Slice 1 Playtest Gate**: Play 2 minutes on desktop + touch emulation; verify Shove-Parrying a Pouncer and hitting Active Reload feel unmistakably punchy.

---

### Slice 2 — "The Director's Loop" (Procedural Arena + Full Roster + AI Director)
**Goal**: Replace the static arena & debug spawner with seeded procedural arenas, all 4 enemies, and the L4D2/DRG condition-driven AI Director.

| Issue | Title | Blocked By | Unblocks | File Lock | Done-When (Verify) |
|---|---|---|---|---|---|
| **`#10`** | Add Parry Projectile Reflection, Rear Weakpoint Crits & Input Buffering | `#05`, `#06` | `#15`, `#20` | `scripts/player/player.gd`, `scripts/combat/projectile.gd` | Parrying enemy orbs swaps ownership (`1.8x` speed, `3x` dmg, AoE); hitting Bulwark rear cone deals `2.5x` dmg; `100ms` input buffer works for Dash/Shove. |
| **`#11`** | Implement Spitter (acid orb + DoT pool) & Bulwark (frontal armor + rear core) | `#07` | `#12`, `#16` | `scenes/enemies/{spitter,bulwark}.tscn`, `scripts/enemies/{spitter,bulwark}.gd`, `scenes/combat/acid_pool.tscn` | Spitter telegraphs (`0.6s`) and fires parryable orb leaving `4s` acid pool; Bulwark deflects frontal shots with sparks and exposes cyan rear weakpoint. |
| **`#12`** | Implement Condition-Driven `AIDirector` (`BUILD_UP / PEAK_HORDE / RELAX`) | `#07`, `#11` | `#16`, `#17`, **Slice 3** | `scripts/director/ai_director.gd` | Evaluates Player Stress Score every `0.5s`; transitions `BUILD_UP → PEAK_HORDE → RELAX`; spawns Spitters on camping (`180px/6s`), Pouncers on low-stress kiting, Bulwarks on chokepoint holds. |
| **`#13`** | Build Seeded Procedural `ArenaGenerator` (`28x18`) + runtime NavMesh rebake | `#08` | `#17`, `#22`, **Slice 3** | `scripts/arena/arena_generator.gd`, `scenes/arena/procedural_arena.tscn` | Same seed generates identical layout 100% of the time; guarantees ≥2 flanking loops, `35%+` open center, `6–10` destructible cover blocks, `2–3` hazard nodes, and rebakes NavMesh on cover break. |
| **`#14`** | Add Special Telegraph VFX/SFX, Overdrive T1–T5 Escalation & Director Debug HUD | `#09`, `#11`, `#12` | `#19`, `#23` | `scripts/ui/debug_overlay.gd`, `scripts/autoload/juice_manager.gd`, `scripts/ui/hud.gd` | Distinct audio/visual telegraphs for all 3 Specials; bloom & combo kill pitch scale across Overdrive `T1–T5`; toggleable debug overlay shows Director state & Stress Score. |

**Slice 2 Playtest Gate**: Verify 3 consecutive seeds generate valid, playable arenas with zero stuck enemies and visibly adaptive AI Director spawns.

---

### Slice 3 — "The Endless Descent" (Micro-Objectives + 6 Overclocks + Infinite Floors)
**Goal**: Complete the zero-downtime endless descent loop with Crescendo objectives, 6 transformative DRG-style Overclocks, and floor-to-floor scaling.

| Issue | Title | Blocked By | Unblocks | File Lock | Done-When (Verify) |
|---|---|---|---|---|---|
| **`#15`** | Expose Overclock Modifier Hooks on Player, Weapon & Overdrive | `#06`, `#10` | `#18`, **Slice 4** | `scripts/player/player.gd`, `scripts/combat/{weapon_pulse_carbine,overdrive_system}.gd` | Clean hooks for `on_parry`, `on_active_reload`, `on_kill`, `on_dash_through`, `fire_rate_mult`, `sweet_spot_scale`; multiple Overclocks stack cleanly. |
| **`#16`** | Add `CRESCENDO` State & Infinite Floor Scaling to `AIDirector` | `#12` | `#21`, **Slice 4** | `scripts/director/ai_director.gd` | Micro-Objective activation triggers `CRESCENDO` surge; Floor $F$ scales Enemy HP (`+16%/floor`), Threat Budget (`+22%/floor`), and Special Cap (`min(2+floor/2, 8)`). |
| **`#17`** | Implement Micro-Objectives (Charge Beacon & Shatter Nodes) + Descent Portal | `#12`, `#13` | `#19`, `#22`, **Slice 4** | `scenes/objectives/{charge_beacon,shatter_nodes,descent_portal}.tscn`, `scripts/objectives/micro_objective.gd` | Spawns after `25s` or `25` kills; Charge Beacon fills in `8s` while inside; Shatter Nodes spawn `3` crystals; completion triggers Overclock draft and opens Descent Portal to Floor $F+1$ with Overdrive carryover. |
| **`#18`** | Implement `OverclockDB` & all 6 MVP Weapon Overclocks | `#04`, `#15` | `#19`, `#22`, **Slice 4** | `scripts/overclocks/overclock_db.gd`, `scripts/overclocks/mods/*.gd` | All 6 Overclocks (*Ricochet Shove*, *Cryo Vent*, *Chain Arc*, *Volatile Shells*, *Blink-Strike*, *Kinetic Overclock*) work individually and in combination; deterministic seeded 1-of-3 draft selection. |
| **`#19`** | Build Objective Waypoints, Overclock 1-of-3 Draft UI, Floor Wipe & Overclock VFX | `#14`, `#17`, `#18` | `#23`, **Slice 4** | `scenes/ui/{overclock_draft,objective_indicator}.tscn`, `scripts/ui/overclock_draft.gd` | Off-screen geometric arrow points to active objective; Draft modal pauses combat cleanly and supports touch tap; distinct VFX for Cryo nova, Chain lightning, and Volatile explosions. |

**Slice 3 Playtest Gate**: Complete a continuous 3-floor descent, draft 3 different Overclocks, and verify zero dead time and smooth floor transitions.

---

### Slice 4 — "Competitive Loop & Mobile 60 FPS Polish"
**Goal**: Ship the complete MVP with Endless & Daily Seeded Leaderboards, automated determinism/logic tests, and verified 60 FPS mobile performance.

| Issue | Title | Blocked By | Unblocks | File Lock | Done-When (Verify) |
|---|---|---|---|---|---|
| **`#20`** | Combat Feel Tuning & Toggleable Touch-Only Aim Assist (`±6°`) | `#15` | MVP Ship | `scripts/player/player.gd`, `scripts/combat/weapon_pulse_carbine.gd` | Touch aim assist snaps subtly (`±6°`) on touch only (disabled on mouse); Dash/Shove/Reload feel verified across 5-minute runs. |
| **`#21`** | Floor 1–10 Difficulty Balancing & Off-Screen Fairness Pass | `#16` | MVP Ship | `scripts/director/ai_director.gd`, `scripts/enemies/*.gd` | No enemy deals damage within `0.8s` of spawning; Floors 1–10 ramp smoothly from warm-up to frantic skill test. |
| **`#22`** | Automated Determinism & Core Logic Test Suite | `#13`, `#17`, `#18` | MVP Ship | `tests/test_determinism.gd`, `tests/test_director_and_combat.gd` | Headless Godot test run asserts: identical Daily Seed (`YYYYMMDD`) arena/objective/draft output, Director stress transitions, Overdrive/Active Reload math. |
| **`#23`** | Score Formula, Endless & Daily Seed `LeaderboardService`, Menus & Mobile 60 FPS Pass | `#19`, `#22` | MVP Ship | `scripts/autoload/leaderboard_service.gd`, `scenes/ui/{main_menu,game_over,leaderboard}.tscn` | Persists Endless & Daily Seed scores in `user://leaderboard.json` behind async Phase 2-ready signals; 1-tap Instant Restart works; maintains 60 FPS with 50+ active Swarmers + particles + decals under `gl_compatibility`. |
