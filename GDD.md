# *Kinetic Descent* — Game Design Document (GDD)

> **Working Title**: Kinetic Descent  
> **Genre**: 2D Top-Down Mobile Horde-Action / Arcade Roguelite  
> **Inspirations**: *Left 4 Dead 2* (AI Director, Special Infected), *Deep Rock Galactic* (Swarm Pacing, Weapon Overclocks, Descent/Extraction Tension), *Geometry Wars* / *Ultrakill* (Minimalist Visual Clarity, High-Skill Dopamine Juice)  
> **Engine & Target**: Godot 4.8 (`gl_compatibility` renderer) — Android / iOS (Landscape 16:9+), with full Desktop Mouse/Keyboard support for rapid testing  
> **Mode**: Pure Solo Lone-Wolf — Endless & Daily Seeded Leaderboards  

---

## 1. Executive Summary & Design Pillars

### High Concept
Drop into compact, procedurally generated subterranean arenas where a condition-driven **AI Director** relentlessly adapts to how you play. Keep moving, keep shooting and chain **Active Reloads** to crank your **Overdrive Multiplier**, complete zero-downtime in-arena objectives to draft transformative **Weapon Overclocks**, and descend endlessly for top rank on **Endless** and **Daily Seeded** leaderboards.

### Core Design Pillars
1. **Skill Expression Over Stat Grind**: Every run starts on equal footing. Top leaderboard ranks come from mastering Active Reload timing, positioning, and Overclock synergies—never from grinding `+50% HP` meta upgrades.
2. **Zero Dead Time**: No long corridors between fights. Objectives spawn *inside* the active arena, triggering immediate Crescendo surges and opening the Descent Portal to the next floor.
3. **AI-Directed Tension (L4D2 / DRG DNA)**: Combat breathes through an adaptive `BUILD_UP → PEAK_HORDE → RELAX / CRESCENDO` rhythm, spawning counter-play Specials based on player behavior (camping, kiting, chokepoint holding).
4. **Minimalist Geometry, Maximalist Juice**: Zero 2D sprite bottleneck. Ultra-readable geometric silhouettes (`Polygon2D` + shaders) carry 100% of the visual budget in tactile game feel: hitstop, 1-frame impact flashes, directional camera kick, persistent battle scars, and pitch-escalating audio.

---

## 2. Core Gameplay Loops

```mermaid
flowchart LR
    subgraph Moment["10-Second Combat Loop"]
        Move["Kite & Position"] --> Shoot["Twin-Stick Fire"]
        Shoot --> Skill["Active Reload + Shockwave"]
        Skill --> OD["Build Overdrive (1.0x - 5.0x)"]
        OD --> Move
    end

    subgraph Floor["2-Minute Sector Loop"]
        Spawn["Drop into Procedural Arena"] --> Pressure["AI Director Escalates Horde & Specials"]
        Pressure --> Obj["In-Arena Micro-Objective Activates"]
        Obj --> Surge["Crescendo Surge"]
        Surge --> Draft["Draft 1 of 3 Weapon Overclocks"]
        Draft --> Portal["Enter Descent Portal (+Floor Multiplier)"]
        Portal --> Spawn
    end

    subgraph Meta["Run-to-Run Loop"]
        Die["Run Ends"] --> Board["Submit Score (Endless / Daily Seed)"]
        Board --> Unlock["Unlock New Starting Weapons / Sidegrades"]
        Unlock --> Retry["Instant 1-Tap Restart"]
    end
```

---

## 3. Controls & Mobile Ergonomics

Designed for **landscape two-thumb mobile play** with zero finger gymnastics, plus automatic switching to **WASD + Mouse** on desktop.

| Input | Mobile Control | Desktop Fallback | Mechanical Role |
|---|---|---|---|
| **Move** | Left floating virtual joystick. The ship faces where it moves unless Attack is aiming it | `W A S D` | 360° movement; deadzone 12%, full speed at 75% radius |
| **Aim & Shoot** | Large Attack button (bottom-right; anywhere free on the right half works). Hold to fire where the ship faces, drag to aim anywhere, independent of movement | Mouse cursor + `LMB` | Precision 360° aiming & firing |
| **Active Reload** | Contextual thumb button (pulses when mag ≤ 50% or reloading), or press Attack in the sweet spot | `R` (start) · `R` or `LMB` (sweet-spot) | Triggers reload / hits Active Reload sweet-spot, which also releases the Shockwave |

### Mobile Input Forgiveness (Skill-Friendly, Never Frustrating)
- **Clear View**: On touch the camera ignores the arena walls and zooms in `1.2x`, so the ship stays centered between the thumbs.
- **Aim Assist (Subtle, Toggleable)**: Light magnetic snapping (`±6°`) toward enemy centers only on touch input; disabled for mouse.

---

## 4. Kinetic Overdrive Combat System

### 4.1 Player Baseline Metrics
- **Max HP**: `100` (4 discrete armor/HP segments of 25 HP; clear audio/visual break per segment). Losing a segment releases the Armor Shockwave (see 4.2).
- **Base Move Speed**: `260 px/s` (scales up to `300 px/s` at Overdrive `5.0x`).

### 4.2 Reload Shockwave
- **Trigger**: Every landed Active Reload. It needs no button of its own.
- **Effect**: Throws every enemy within `150px` back `130px` and interrupts Specials that are winding up. It deals no damage, and the Bulwark's weight resists most of the push.
- **Cooldown**: `1.5s`, shorter than it takes to empty a magazine.
- **Breaking a surround**: Land the reload, then run through the gap. With a nearly full magazine, press Reload early to bring the next sweet spot forward.
- **Armor Shockwave**: Losing an armor segment releases a larger crimson wave by itself: `190px` reach, `150px` push, no cooldown. The last segment releases none.
- **Thrown enemies** can't attack until they recover.

### 4.3 Active Reload
- **Streak**: Every sweet-spot reload in a row raises the streak. Each step from the second hit to the fifth adds `+15%` damage to Overcharged Rounds (up to `+60%`) and `+15px` to the Shockwave's reach and push (up to `210px` / `190px`). A miss ends the streak, and so does letting a reload finish by itself. Taking damage does not.
- **Streak display**: `x2` and up sits beside the magazine bar, turns white at the cap and flashes crimson when lost.
- Triggered automatically on empty mag or manually via Reload button.
- **One place to look**: A magazine bar sits just under the ship on every device and turns into the reload bar when the gun runs dry. One pip per round; the last 25% stand taller and turn orange, then crimson, with a number. A marker sweeps the reload bar over `1.1s`, and the sweet spot swells white while a press will land. It is drawn `1.3x` larger on touch. The mouse crosshair only repeats the ammo color.
- **Timing cue**: A tick (and a short vibration on touch, with a menu toggle) plays `0.1s` before the sweet spot, so a reaction to it lands inside.
- **Attack press**: On touch, pressing Attack during a reload counts as the sweet-spot press. A mistimed press spends the chance but never jams. The Reload button still jams.
- **Attack button**: A fresh attack click during a reload counts as the sweet-spot press.
- **Forgiveness**: Presses in the first `0.3s` of a reload are ignored, so pressing Reload just as the mag runs dry never jams. Presses up to `0.04s` outside the sweet spot still hit, and a press within `0.15s` after a reload does not start another.
- **Sweet-Spot Window (`0.42s – 0.62s`)**:
  - **Hit**: Instant reload completion + **Overcharged Rounds (`3.0s`)** → `+35%` fire rate, `+1` pierce, cyan tracer trails, crisp metallic chime, and the Reload Shockwave (see 4.2).
  - **Miss (Early/Late)**: Brief `0.45s` jam stall with dull clunk sound (pure risk-reward).
  - **Ignore**: Completes normal `1.1s` reload safely with no penalty.

### 4.4 Overdrive Multiplier (`1.0x` → `5.0x`)
Overdrive is the heartbeat of both combat power and leaderboard scoring.

| Tier | Multiplier | Move Speed | Audio / Visual Escalation | How to Build / Lose |
|---|---|---|---|---|
| **T1 — Cold** | `1.0x` | `+0%` | Clean base mix, minimal bloom | Starting state |
| **T2 — Warm** | `2.0x` | `+4%` | Hi-hat pulse enters, subtle weapon trails | `+0.05x` per Swarmer kill, `+0.35x` per Special kill |
| **T3 — Charged** | `3.0x` | `+8%` | Bassline intensifies | `+0.50x` per Active Reload |
| **T4 — Surge** | `4.0x` | `+12%` | Dynamic glow boost, louder/punchier gunfire | Chained Active Reloads and Special kills |
| **T5 — OVERDRIVE** | `5.0x` | `+15%` | Max bloom, chromatic edge pulse, pitch-peaked kill chimes | **Decay**: Starts after `3.5s` without damage/kill. **Hit Penalty**: Taking damage drops 1 full tier (`-1.0x`). |

---

## 5. Weapons & Weapon Overclocks

### 5.1 MVP Starting Weapon: **Pulse Carbine**
- **Role**: Versatile, high-feedback kinetic rifle that rewards tracking, Active Reloads, and Overclock builds.
- **Stats**: Damage `18`, Fire Rate `8.5 shots/s`, Mag Size `24`, Reload `1.1s`, Projectile Speed `950 px/s`, Spread `±2.5°` (tightens to `±1.0°` when Overcharged).

### 5.2 MVP Weapon Overclocks (10 Transformative Mods)
Drafted `1-of-3` upon completing each floor's Micro-Objective. Inspired by DRG Overclocks—each visibly changes how you play rather than adding boring `+5% damage`.

**Design rule**: kills set something off. Chains ripple from enemy to enemy, and their sounds climb in pitch link by link.

**Levels**: every Overclock has levels I to III. The draft offers an owned Overclock as its next level, and stops offering it at level III.

| Overclock | Type | Level I | Level II | Level III |
|---|---|---|---|---|
| **1. Shrapnel Burst** | Clean | Every kill throws the body onward: up to `3` enemies within `120px` in a `90°` cone take `12` damage. Specials throw `1.5x` as far and as hard | `5` enemies, `140px`, `130°`, `18` damage | `8` enemies, `160px`, every direction, `26` damage |
| **2. Starburst** | Balanced | Landing an Active Reload fires `16` shots in every direction for `125%` weapon damage, each piercing `3` enemies. They are real bullets, so their kills feed every other Overclock | `20` shots, `160%` damage, pierce `4` | `28` shots, `220%` damage, pierce `6` |
| **3. Chain Arc** | Balanced | At Overdrive ≥ `2.0x`, every kill arcs lightning to `2` nearby enemies for `60%` weapon damage | `3` enemies | Every arc jumps onward to `1` more enemy |
| **4. Volatile Shells** | Clean | Enemies killed within `1.5s` of an overcharged hit explode (`90px`, `35` damage), chaining to others hit the same way | `110px`, `50` damage | `135px`, `70` damage |
| **5. Live Wire** | Balanced | Landing an Active Reload wires enemies within `200px` for `3s`. Shooting one sends a current through up to `5` others for `50%` weapon damage, even through armor | `250px`, `4.5s`, `8` others, `65%` | `300px`, `6s`, `12` others, `80%` |
| **6. Kinetic Overclock** | Unstable | `+60%` fire rate and `+1` pierce, **but** the sweet spot is `35%` narrower | `+80%` fire rate | `+100%` fire rate, `+2` pierce |
| **7. Splitter Rounds** | Clean | A bullet kill splits into `2` seeking shots for `70%` of its damage | `3` shots | `4` shots, which can split once more |
| **8. Wildfire** | Balanced | Overcharged hits burn for `3s` at `12` damage per second; when a burning enemy dies, the fire jumps to `2` others | `18` per second, jumps to `3` | `26` per second, jumps to `4` |
| **9. Thunderclap** | Clean | Every `20th` kill strikes the thickest crowd with lightning (`120px`, `60` damage) | Every `17th` kill, `145px`, `85` damage | Every `14th` kill, `175px`, `120` damage |
| **10. Wrecking Ball** | Clean | Every `20th` kill launches a spiked ball for `3s`. It hunts enemies near the ship, bounces off walls and deals `50` damage per hit. Its own kills do not charge the next one | Every `17th` kill, `2` balls, `75` damage | Every `14th` kill, `3` balls, `110` damage |

### 5.3 Overclock Fusions
Owning both Overclocks of a pair switches on a bonus effect, at any level.

| Fusion | Pair | Bonus |
|---|---|---|
| **Firestorm** | Chain Arc + Wildfire | Every arc sets its target on fire |
| **Power Grid** | Chain Arc + Live Wire | Every arc wires its target |
| **Storm Ball** | Wrecking Ball + Thunderclap | The ball zaps up to `3` enemies within `190px` as it rolls past, for `60%` weapon damage |
| **Cluster Rounds** | Splitter Rounds + Volatile Shells | Every kill by a split shot explodes |
| **Buzzsaw** | Kinetic Overclock + Shrapnel Burst | Shrapnel flies `2x` as far and hits `50%` harder |
| **Sunburst** | Starburst + Wildfire | Starburst shots set everyone they hit on fire |

**Draft**: cards name the Overclocks they fuse with. While the player owns half of a pair, one card always completes a fusion.

### 5.4 Overclock Presentation
- **Installing**: the arena darkens, time slows, the name slams across the screen and the power bursts out of the ship. Fusions get the largest version.
- **Ship**: every Overclock bolts its own part onto the ship, and the part grows with its level. Looks only: the hitbox never changes.
- **Shots**: bolts take turns wearing each owned Overclock's color and grow `6%` per drafted level, up to `60%`. Damage is unaffected.
- **Charge**: six lights around the ship fill up before each Thunderclap strike. The Wrecking Ball swings faster around the ship as its next launch nears.
- **Status**: burning enemies carry flames, and a live web joins wired ones.
- **Chain counter**: counts kills made by Overclocks, not by the gun, until `0.75s` pass without one. Payoffs land at `20`, `50` and `100`.

*(Post-MVP Roadmap: Unlockable starting sidegrade weapons such as **Breach Shotgun**, **Rail-Lance**, and **Arc SMG**, each with unique Active Reload timing and Overclock pools.)*

---

## 6. Enemy Roster & Counterplay Matrix

Every enemy uses a distinct **shape + color + telegraph** so players can read a 110-enemy screen in `<100ms` on a phone.

| Archetype | Shape & Palette | HP (Floor 1) | Speed | Behavior & Telegraph | Skill Counterplay |
|---|---|---|---|---|---|
| **Swarmer** | Sharp Triangle (`#FF6B35` Orange) | `16` | `185 px/s` | Spawns in hordes of 12–20 from up to three entrances, growing to 26–44 by Floor 10; flanks around cover to surround player. Contact deals `7` damage. | Kite into a line → wipe with Overcharged pierce / Volatile Shells. Land a reload to break a surround. |
| **Pouncer** *(Hunter)* | Elongated Chevron (`#FF1E56` Crimson) | `75` | `210 px/s` (lunge `680 px/s`) | Stalks mid-range, **coils for 0.55s** with a bright white laser-line telegraph + rising shriek, then lunges. | **Sidestep as it lunges** (its direction is locked), then shoot it while it recovers for `0.8s`. Or hit it twice in mid-air to swat it down. |
| **Spitter** *(Acid)* | Pulsing Hexagon (`#7CFC00` Acid Green) | `65` | `135 px/s` | Maintains distance; **charges glowing core for 0.6s**, fires lobbed acid orb leaving a `4s` DoT pool. | **Keep moving so the orb misses**, then push in and shoot it during its `1.9s` recovery. Killing it while it charges bursts its sac on its neighbors. |
| **Bulwark** *(Charger/Praetorian)* | Heavy Octagon (`#8A2BE2` Violet + `#00F5FF` Cyan Rear Core) | `220` | `110 px/s` | Frontal armor plate deflects bullets (`0` dmg, metallic spark); slowly pressures chokepoints. Up close it winds up for `0.6s`, then slams a `92px` ring. | **Step out of the ring** during the wind-up, then circle behind while it recovers for `1.3s` to shred its glowing Cyan Core (`2.5x` weakpoint dmg). Or break the plate with `16` frontal shots. |

### Enemy Reactions
Enemies answer to where and when they are hit. Every reaction reads at a glance, needs no extra input and pays off in crowd control.

| Trigger | Reaction |
|---|---|
| Swarmer hit dead center | Driven straight back for a moment |
| Swarmer clipped on its side | Spins out sideways, stunned for `0.45s` |
| Enemy shot dead | The body knocks over `1` Swarmer behind it (`2` when Overcharged) for `0.45s` |
| Swarmer on fire | Runs `20%` faster but flails from side to side |
| Light enemy thrown into a wall or cover | Slams and lies stunned for `0.8s` |
| A Special dies, or `12` enemies die within `0.6s` | Swarmers within `330px` panic and flee for `1s`, marked with a "!". At most once every `12s` |

Specials each have a moment to punish. It shows a callout and pays bonus score, multiplied by Overdrive and floor:

| Callout | How | Effect | Points |
|---|---|---|---|
| **Swatted** | Hit a Pouncer twice during its lunge | It crashes, stunned for `1.4s`, and topples Swarmers in its path | `30` |
| **Mid-Air Kill** | Kill a Pouncer during its lunge or crash | Brief slow motion | `75` |
| **Sac Burst** | Kill a Spitter while it charges | Explodes for `40` damage within `110px`, rising with the floor | `50` |
| **Armor Broken** | Stop `16` shots on a Bulwark's plate, which cracks as it weakens | Stunned for `1.3s`, then `1.7x` faster with no frontal armor | `50` |

### Endless Floor Scaling Formula
For Sector Floor $F \ge 1$:
- **Enemy HP Multiplier**: $1 + 0.20 \times (F - 1) + 0.065 \times (F - 1)^2$
- **Enemy Damage Multiplier**: $1 + 0.16 \times (F - 1)$
- **AI Director Threat Budget**: $100 \times (1 + 0.36 \times (F - 1))$
- **Special Spawn Cap**: $\min(2 + \lfloor F / 2 \rfloor,\; 8)$ simultaneous Specials
- **Leaderboard Score Multiplier**: $1.0 + 0.25 \times (F - 1)$

---

## 7. Condition-Driven AI Director (L4D2 / DRG Style)

The `AIDirector` prevents flat, predictable wave spawning by evaluating a real-time **Player Stress Score** $S \in [0, 1]$ every `0.5s`:

$$S = 0.35 \cdot (1 - \text{HP\%}) + 0.25 \cdot \text{RecentDmg} + 0.25 \cdot \text{NearbyThreat} + 0.15 \cdot (1 - \text{Ammo\%})$$

### Pacing State Machine
```mermaid
stateDiagram-v2
    [*] --> BUILD_UP
    BUILD_UP --> PEAK_HORDE : Threat budget ready & Stress < 0.70
    PEAK_HORDE --> RELAX : Horde budget spent OR Stress > 0.85
    RELAX --> BUILD_UP : 4.5s breather complete
    BUILD_UP --> CRESCENDO : Micro-Objective activated
    PEAK_HORDE --> CRESCENDO : Micro-Objective activated
    CRESCENDO --> RELAX : Objective cleared & Descent Portal opens
```

### Condition-Driven Special Selection
Instead of pure random rolls, the Director inspects player telemetry over the last `6s`:
- **Player stayed within a `180px` radius (Camping)** → High weight for **Spitter** (forces relocation with acid pools).
- **Player moving fast with low Stress (`S < 0.35`)** → High weight for **Pouncer** (tests reflex sidestepping).
- **Player holding a narrow chokepoint with high kills/sec** → High weight for **Bulwark** (pushes through gunfire, forcing a flanking run).

---

## 8. Procedural Arena & Micro-Objectives

### 8.1 Seeded Procedural Generator (`28 × 18` Tiles)
- Uses a dedicated `RandomNumberGenerator` seeded from `run_seed ^ (floor_index * 2654435761)` so **Daily Seeded Runs** generate identical floors, hazards, and Overclock drafts for every player worldwide.
- **Structural Invariants** (validated after generation):
  1. **Zero Dead-End Traps**: Every carved room/alcove connects to at least 2 flanking loops.
  2. **Readable Sightlines**: Central arena keeps at least `35%` open maneuver space.
  3. **Destructible Cover**: `6–10` low-HP geometric pillars (`80 HP`) that crack and shatter under crossfire, dynamically changing arena flow mid-fight.
  4. **Hazard Nodes**: `2–3` volatile amber diamond canisters per floor; shooting them, or a blast knocking an enemy into them, triggers a high-knockback chain explosion.
  5. **NavMesh Baking**: Runtime `NavigationRegion2D` updates whenever destructible pillars shatter.

### 8.2 In-Arena Micro-Objectives (Zero Walking Downtime)
After `25s` of combat on a floor (or `50` kills), an in-arena objective activates with a bold geometric waypoint:
1. **Charge Beacon**: A pulsing cyan circle (`140px` radius) spawns in a contested lane. Standing inside fills the ring in `8s` (pauses if you kite out) while the AI Director enters `CRESCENDO`.
2. **Shatter Nodes**: `3` shielded resonance crystals spawn around the arena. Breaking all 3 completes the objective; each destroyed crystal releases a shockwave that stuns nearby Swarmers.

**Completion Payoff**:
- Immediate slow-mo pulse + arena shockwave clearing minor projectiles.
- **Overclock Draft** (`1-of-3` modal, game paused).
- **Descent Portal** opens in the center: step in immediately to descend to Floor $F+1$, or stay a few extra seconds to farm stragglers for Overdrive carry-over (Overdrive carries between floors!).

---

## 9. Visual Direction, Audio & Game Feel ("Juice") Spec

Because the game uses **minimalist geometric shapes**, *game feel* is a first-class system (`JuiceManager`), not an afterthought.

### Visual Palette & Contrast
- **Direction**: Hard-edged and inked. Solid shapes, held poses and hard offset shadows. Effects shrink, break apart or cut out; they do not fade, blur or glow into place.
- **Floor**: Dark painted deck plates with a stenciled floor number and hazard striping. Five dark palettes cycle by floor so each descent looks different, and bright entities still pop on mobile OLED/LCD screens.
- **Type**: Barlow Condensed (SIL OFL), Extra Bold Italic for numbers and titles.
- **Screen flashes**: Full-screen impact frames never repeat within `0.4s` and can be turned off in the menu.
- **Dimming**: The arena floor darkens under the biggest effects, at most once every `0.7s` in a fight.
- **Loudness**: Big hits turn other sounds down for a moment. Their punch sits in the mid range, so it carries on phone speakers.
- **Player**: Crisp pure white + electric cyan accent (`#FFFFFF` / `#00F5FF`).
- **Enemy Telegraphs**: Pure white flash + bright silhouette rim (`#FFFFFF`) 0.5s before any Special attacks.
- **2D Glow**: Only near-white pixels glow (`hdr_threshold: 0.82`, `bloom: 0`), so dark floors stay dark at every Overdrive tier.

### Juice Checklist (Mandatory for MVP)
| Feedback Event | Hitstop | Impact Frame | Camera Shake | Particles / Debris | Audio Cue |
|---|---|---|---|---|---|
| **Bullet Hit** | `0ms` | No | `1px` micro | Contact star + sparks + body squash + 50ms white hit-flash shader | Crisp percussive tick |
| **Swarmer Kill** | `0ms` | No | `2px` | The body breaks apart along the killing shot, and the pieces stay on the floor | Pitch-escalating chime (scales with combo) |
| **Active Reload Hit** | `20ms` | Subtle cyan flash | `3px` | Zoom punch (`1.0 → 1.03`) | Sharp metallic *clack-zing!*, rising in pitch with the streak |
| **Reload Shockwave** | `28–50ms`, by enemies hit | Two held poses on reaching a x5 streak | `5–9px` | White ring out to its full reach with a cyan inner ring, contact stars and squashed bodies | Low thump under the reload sound |
| **Last 5 Rounds** | — | — | — | Ammo pips under the ship stand taller, orange then crimson, with a count | Tick rising in pitch, low clunk when dry |
| **Elite / Special Kill** | `40ms` | One held pose in the Special's color | `7px` | The body breaks into larger pieces that stay on the floor | Deep synth crunch + Overdrive swell |
| **Overclock Installed** | Slow motion | Two held poses at level III | `7–11px` | A burst in the Overclock's color, its own power thrown outward, and the part locking onto the ship | Suction, two latches, then a slam with a power chord |
| **Fusion** | Slow motion | Three held poses in gold | `16px` | Both powers at once, with a ring in each color | Two tones collide into one chord and a climbing run |
| **Thunderclap** | `60ms` | One held pose | `17px` | Forked bolts reaching everyone hit | Triple crack with a rolling tail |
| **Starburst / Wrecking Ball Launch** | `35ms` / `40ms` | No | `9px` / `10px` | A white star with one long point per shot / a two-tone star the ball bursts out of | A slam with pings flying apart / a cannon boom with a hanging clang |
| **Wrecking Ball Hit** | `0ms` | No | `4px`, `7px` on walls | A star on every body and a spray of sparks off every wall | Anvil knock that climbs in pitch hit by hit |
| **Chain Payoff** | Slow motion from `50` | Two held poses at `100` | `8–14px` | A ring in the tier's color while the counter punches up | Three-note climb onto a drum, higher each tier |
| **Canister / Cover Break** | `25ms` / `0ms` | No | `11px` / `5.5px` | Breaks into its own pieces, which stay on the floor; a canister throws them wide | Explosion / stone shatter |
| **Player Hit** | `50ms` | Red teeth on the screen edge facing the attacker | `12px` | Armor-segment shatter particles | Low-pass muffle (0.4s) + glass/shield crack |

---

## 10. Competitive Leaderboards & Progression

### Score Formula
$$\text{Kill Points} = \text{BaseEnemyValue} \times \text{OverdriveMultiplier} \times \text{FloorMultiplier}$$
- **Swarmer**: `5 pts` | **Pouncer / Spitter**: `75 pts` | **Bulwark**: `150 pts`
- **Style Bonuses**: Active Reload (`+50`), Objective Cleared (`+500 × FloorMult`).

### Leaderboard Modes
1. **Endless Mode**: Random seed per run; tracks highest score, deepest floor, and longest Active Reload streak.
2. **Daily Seeded Run**: Deterministic seed generated from UTC date (`YYYYMMDD`). Everyone gets the exact same procedural arenas, objective types, and Overclock draft choices—pure skill comparison.

### Persistence & Phase 2 Online Plan
- **MVP (Phase 1)**: Local `LeaderboardService` persisting to `user://leaderboard.json` behind an async signal interface (`submit_score`, `fetch_top_scores`).
- **Phase 2**: Plug in lightweight online backend (Supabase / LootLocker / SilentWolf) + replay seed/checksum validation without touching gameplay code.

---

## 11. MVP Scope vs. Post-MVP Roadmap

| Feature Area | MVP Vertical Slice (Phase 1) | Post-MVP Expansion (Phase 2+) |
|---|---|---|
| **Weapons** | 1 (Pulse Carbine) | 4+ unlockable sidegrades (Breach Shotgun, Rail-Lance, Arc SMG) |
| **Overclocks** | 10 transformative Overclocks with 3 levels each | 24+ Overclocks + Weapon-specific Unstable tiers |
| **Enemies** | 4 (Swarmer, Pouncer, Spitter, Bulwark) | Boss Sectors every 5 floors, Puller (Smoker), Detonator (Bulk Detonator) |
| **Objectives** | 2 (Charge Beacon, Shatter Nodes) | Escort Core, Fuse Overload, Cursed Mutator Floors |
| **Leaderboards** | Local Endless + Daily Seed | Global Online Leaderboards + Friend Ranks + Daily Medals |
| **Audio** | Procedural/retro-synth SFX + dynamic layers | Adaptive multi-stem electronic/industrial soundtrack |
