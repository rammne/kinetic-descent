# *Kinetic Descent* — Game Design Document (GDD)

> **Working Title**: Kinetic Descent  
> **Genre**: 2D Top-Down Mobile Horde-Action / Arcade Roguelite  
> **Inspirations**: *Left 4 Dead 2* (AI Director, Special Infected, Shove), *Deep Rock Galactic* (Swarm Pacing, Weapon Overclocks, Descent/Extraction Tension), *Geometry Wars* / *Ultrakill* (Minimalist Visual Clarity, High-Skill Dopamine Juice)  
> **Engine & Target**: Godot 4.8 (`gl_compatibility` renderer) — Android / iOS (Landscape 16:9+), with full Desktop Mouse/Keyboard support for rapid testing  
> **Mode**: Pure Solo Lone-Wolf — Endless & Daily Seeded Leaderboards  

---

## 1. Executive Summary & Design Pillars

### High Concept
Drop into compact, procedurally generated subterranean arenas where a condition-driven **AI Director** relentlessly adapts to how you play. Chain **Shove-Parries**, **Dash i-frames**, and **Active Reloads** to crank your **Overdrive Multiplier**, complete zero-downtime in-arena objectives to draft transformative **Weapon Overclocks**, and descend endlessly for top rank on **Endless** and **Daily Seeded** leaderboards.

### Core Design Pillars
1. **Skill Expression Over Stat Grind**: Every run starts on equal footing. Top leaderboard ranks come from mastering Shove-Parry timing, Active Reloads, positioning, and Overclock synergies—never from grinding `+50% HP` meta upgrades.
2. **Zero Dead Time**: No long corridors between fights. Objectives spawn *inside* the active arena, triggering immediate Crescendo surges and opening the Descent Portal to the next floor.
3. **AI-Directed Tension (L4D2 / DRG DNA)**: Combat breathes through an adaptive `BUILD_UP → PEAK_HORDE → RELAX / CRESCENDO` rhythm, spawning counter-play Specials based on player behavior (camping, kiting, chokepoint holding).
4. **Minimalist Geometry, Maximalist Juice**: Zero 2D sprite bottleneck. Ultra-readable geometric silhouettes (`Polygon2D` + shaders) carry 100% of the visual budget in tactile game feel: hitstop, 1-frame impact flashes, directional camera kick, persistent battle scars, and pitch-escalating audio.

---

## 2. Core Gameplay Loops

```mermaid
flowchart LR
    subgraph Moment["10-Second Combat Loop"]
        Move["Kite & Position"] --> Shoot["Twin-Stick Fire"]
        Shoot --> Skill["Shove-Parry / Dash / Active Reload"]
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
| **Move** | Left floating virtual joystick | `W A S D` | 360° movement; deadzone 12%, full speed at 75% radius |
| **Aim & Shoot** | Right virtual joystick (auto-fires past 40% drag; tap-aim optional) | Mouse cursor + `LMB` | Precision 360° aiming & firing |
| **Shove-Parry** | Large primary right-thumb button (bottom-right) | `RMB` or `E` | Knockback all around the ship + 150ms Parry window |
| **Dash** | Secondary right-thumb button (above-left of Shove) | `Space` or `Shift` | Directional burst along move vector with i-frames |
| **Active Reload** | Contextual thumb button (pulses when mag ≤ 50% or reloading), or tap with the aiming thumb in the sweet spot | `R` (start) · `R` or `LMB` (sweet-spot) | Triggers reload / hits Active Reload sweet-spot |

### Mobile Input Forgiveness (Skill-Friendly, Never Frustrating)
- **Input Buffering (100ms)**: Pressing Dash or Shove-Parry slightly before cooldown finishes executes immediately on frame 0.
- **Parry Leniency**: The shove reaches all around the ship (`85px` radius), so nobody has to turn first, and prioritizes parrying enemy projectiles/lunges over normal knockback. Parried things fly along the aim, or straight back if they came from elsewhere.
- **Clear View**: On touch the camera ignores the arena walls and zooms in `1.2x`, so the ship stays centered between the thumbs.
- **Aim Assist (Subtle, Toggleable)**: Light magnetic snapping (`±6°`) toward enemy centers only on touch input; disabled for mouse.

---

## 4. Kinetic Overdrive Combat System

### 4.1 Player Baseline Metrics
- **Max HP**: `100` (4 discrete armor/HP segments of 25 HP; clear audio/visual break per segment).
- **Base Move Speed**: `260 px/s` (scales up to `300 px/s` at Overdrive `5.0x`).
- **Dash**: Distance `155 px`, Duration `0.16s`, Invulnerability `0.18s`, Cooldown `1.4s` (instant reset on Perfect Parry).

### 4.2 Shove-Parry (Signature Skill Mechanic)
- **Cooldown**: `0.85s` (reduced to `0.25s` on Perfect Parry).
- **Normal Shove**: Pushes Swarmers back `140 px`, interrupts wind-up animations, deals `5` stagger damage.
- **Perfect Parry (`150ms` active window)**:
  - **Triggers against**: Pouncer mid-lunge, Spitter acid orb, Bulwark slam shockwave.
  - **Payoff**:
    1. **60ms Hitstop** + **two-pose high-contrast Impact Frame**.
    2. **Projectile**: Reflected at `1.8x` speed, `3.0x` damage, pierces Swarmers, explodes on impact.
    3. **Melee Special (Pouncer)**: Stunned for `1.5s`, launched backward into its own horde like a bowling ball.
    4. **Resource Refund**: Instant Dash reset, `+25%` magazine refill, and `+0.75x` Overdrive spike.

### 4.3 Active Reload
- Triggered automatically on empty mag or manually via Reload button.
- **One place to look**: A magazine bar sits just under the ship on every device and turns into the reload bar when the gun runs dry. One pip per round; the last 25% stand taller and turn orange, then crimson, with a number. A marker sweeps the reload bar over `1.1s`, and the sweet spot swells white while a press will land. It is drawn `1.3x` larger on touch. The mouse crosshair only repeats the ammo color.
- **Timing cue**: A tick (and a short vibration on touch, with a menu toggle) plays `0.1s` before the sweet spot, so a reaction to it lands inside.
- **Aim-thumb tap**: On touch, putting the aiming thumb down during a reload counts as the sweet-spot press. A mistimed tap spends the chance but never jams, because the same tap also grabs the aim stick. The Reload button still jams.
- **Attack button**: A fresh attack click during a reload counts as the sweet-spot press.
- **Forgiveness**: Presses in the first `0.3s` of a reload are ignored, so pressing Reload just as the mag runs dry never jams. Presses up to `0.04s` outside the sweet spot still hit, and a press within `0.15s` after a reload does not start another.
- **Sweet-Spot Window (`0.42s – 0.62s`)**:
  - **Hit**: Instant reload completion + **Overcharged Rounds (`3.0s`)** → `+35%` fire rate, `+1` pierce, cyan tracer trails, crisp metallic chime.
  - **Miss (Early/Late)**: Brief `0.45s` jam stall with dull clunk sound (pure risk-reward).
  - **Ignore**: Completes normal `1.1s` reload safely with no penalty.

### 4.4 Overdrive Multiplier (`1.0x` → `5.0x`)
Overdrive is the heartbeat of both combat power and leaderboard scoring.

| Tier | Multiplier | Move Speed | Audio / Visual Escalation | How to Build / Lose |
|---|---|---|---|---|
| **T1 — Cold** | `1.0x` | `+0%` | Clean base mix, minimal bloom | Starting state |
| **T2 — Warm** | `2.0x` | `+4%` | Hi-hat pulse enters, subtle weapon trails | `+0.10x` per Swarmer kill, `+0.35x` per Special kill |
| **T3 — Charged** | `3.0x` | `+8%` | Bassline intensifies, Overclock T3 synergies activate | `+0.50x` per Active Reload |
| **T4 — Surge** | `4.0x` | `+12%` | Dynamic glow boost, louder/punchier gunfire | `+0.75x` per Perfect Parry |
| **T5 — OVERDRIVE** | `5.0x` | `+15%` | Max bloom, chromatic edge pulse, pitch-peaked kill chimes | **Decay**: Starts after `3.5s` without damage/kill. **Hit Penalty**: Taking damage drops 1 full tier (`-1.0x`). |

---

## 5. Weapons & Weapon Overclocks

### 5.1 MVP Starting Weapon: **Pulse Carbine**
- **Role**: Versatile, high-feedback kinetic rifle that rewards tracking, Active Reloads, and Overclock builds.
- **Stats**: Damage `18`, Fire Rate `8.5 shots/s`, Mag Size `24`, Reload `1.1s`, Projectile Speed `950 px/s`, Spread `±2.5°` (tightens to `±1.0°` when Overcharged).

### 5.2 MVP Weapon Overclocks (6 Transformative Mods)
Drafted `1-of-3` upon completing each floor's Micro-Objective. Inspired by DRG Overclocks—each visibly changes how you play rather than adding boring `+5% damage`.

| Overclock | Type | Effect | Skill / Synergy Hook |
|---|---|---|---|
| **1. Ricochet Shove** | Clean | Perfect Parry blasts `5` piercing kinetic shards in a `90°` cone. | Rewards aggressive frontline parrying into dense swarms. |
| **2. Cryo Vent** | Balanced | Hitting an Active Reload unleashes a `160px` frost nova; frozen enemies shatter on death for AoE damage. | Turns reload timing into an offensive crowd-control nuke. |
| **3. Chain Arc** | Balanced | While at Overdrive ≥ `3.0x`, every kill arcs lightning to `2` nearby enemies for `60%` weapon damage. | Rewards keeping Overdrive high without taking chip damage. |
| **4. Volatile Shells** | Clean | Enemies killed within `0.6s` of being Shoved explode (`90px` radius, `35` dmg), chaining to other shoved enemies. | Shove a pack → shoot one → chain-detonate the whole pack. |
| **5. Blink-Strike** | Balanced | Dashing through an enemy marks them for `2.5s`; next shot on a marked target is a guaranteed `2.5x` crit + hitstop. | Rewards daring Dash-through positioning on Bulwarks/Specials. |
| **6. Kinetic Overclock** | Unstable | `+60%` fire rate and `+1` pierce, **but** Active Reload sweet-spot is `35%` narrower. | High-risk ceiling for leaderboard veterans. |

*(Post-MVP Roadmap: Unlockable starting sidegrade weapons such as **Breach Shotgun**, **Rail-Lance**, and **Arc SMG**, each with unique Active Reload timing and Overclock pools.)*

---

## 6. Enemy Roster & Counterplay Matrix

Every enemy uses a distinct **shape + color + telegraph** so players can read a 60-enemy screen in `<100ms` on a phone.

| Archetype | Shape & Palette | HP (Floor 1) | Speed | Behavior & Telegraph | Skill Counterplay |
|---|---|---|---|---|---|
| **Swarmer** | Sharp Triangle (`#FF6B35` Orange) | `28` | `185 px/s` | Spawns in packs of 6–12; flanks around cover to surround player. | Shove back to clump → wipe with Volatile Shells / Overcharged pierce. |
| **Pouncer** *(Hunter)* | Elongated Chevron (`#FF1E56` Crimson) | `75` | `210 px/s` (lunge `680 px/s`) | Stalks mid-range, **coils for 0.55s** with a bright white laser-line telegraph + rising shriek, then lunges. | **Shove-Parry mid-lunge** → 60ms hitstop, launches Pouncer into horde stunned for 1.5s. |
| **Spitter** *(Acid)* | Pulsing Hexagon (`#7CFC00` Acid Green) | `65` | `135 px/s` | Maintains distance; **charges glowing core for 0.6s**, fires lobbed acid orb leaving a `4s` DoT pool. | **Shove-Parry the orb** back into the horde to detonate for massive AoE + armor shred. |
| **Bulwark** *(Charger/Praetorian)* | Heavy Octagon (`#8A2BE2` Violet + `#00F5FF` Cyan Rear Core) | `220` | `110 px/s` | Frontal armor plate deflects bullets (`0` dmg, metallic spark); slowly pressures chokepoints. | **Dash behind** to shred its glowing Cyan Core (`2.5x` weakpoint dmg), or bounce a Spitter orb onto it. |

### Endless Floor Scaling Formula
For Sector Floor $F \ge 1$:
- **Enemy HP Multiplier**: $1 + 0.16 \times (F - 1)$
- **AI Director Threat Budget**: $100 \times (1 + 0.22 \times (F - 1))$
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
- **Player moving fast with low Stress (`S < 0.35`)** → High weight for **Pouncer** (tests reflex Shove-Parry).
- **Player holding a narrow chokepoint with high kills/sec** → High weight for **Bulwark** (pushes through gunfire, forcing flanking Dash).

---

## 8. Procedural Arena & Micro-Objectives

### 8.1 Seeded Procedural Generator (`28 × 18` Tiles)
- Uses a dedicated `RandomNumberGenerator` seeded from `run_seed ^ (floor_index * 2654435761)` so **Daily Seeded Runs** generate identical floors, hazards, and Overclock drafts for every player worldwide.
- **Structural Invariants** (validated after generation):
  1. **Zero Dead-End Traps**: Every carved room/alcove connects to at least 2 flanking loops.
  2. **Readable Sightlines**: Central arena keeps at least `35%` open maneuver space.
  3. **Destructible Cover**: `6–10` low-HP geometric pillars (`80 HP`) that crack and shatter under crossfire, dynamically changing arena flow mid-fight.
  4. **Hazard Nodes**: `2–3` volatile amber diamond canisters per floor; shooting or shoving enemies into them triggers a high-knockback chain explosion.
  5. **NavMesh Baking**: Runtime `NavigationRegion2D` updates whenever destructible pillars shatter.

### 8.2 In-Arena Micro-Objectives (Zero Walking Downtime)
After `25s` of combat on a floor (or `25` kills), an in-arena objective activates with a bold geometric waypoint:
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
- **Player**: Crisp pure white + electric cyan accent (`#FFFFFF` / `#00F5FF`).
- **Enemy Telegraphs**: Pure white flash + bright silhouette rim (`#FFFFFF`) 0.5s before any parryable attack.
- **2D Glow**: Only near-white pixels glow (`hdr_threshold: 0.82`, `bloom: 0`), so dark floors stay dark at every Overdrive tier.

### Juice Checklist (Mandatory for MVP)
| Feedback Event | Hitstop | Impact Frame | Camera Shake | Particles / Decals | Audio Cue |
|---|---|---|---|---|---|
| **Bullet Hit** | `0ms` | No | `1px` micro | Contact star + sparks + body squash + 50ms white hit-flash shader | Crisp percussive tick |
| **Shove (air)** | `0ms` | No | `2px` | Inked crescent swing + player lunge | Air blast |
| **Shove (contact)** | `43–75ms`, by enemies hit | In-world: squashed bodies and contact stars held through the hitstop | `6–12px` directional kick | Skid streaks behind each enemy, zoom punch up to `1.05` | Body slam layered on the air blast |
| **Swarmer Kill** | `0ms` | No | `2px` | The body breaks apart along the killing shot, and the pieces stay on the floor | Pitch-escalating chime (scales with combo) |
| **Active Reload Hit** | `20ms` | Subtle cyan flash | `3px` | Radial cyan ring burst | Sharp metallic *clack-zing!* |
| **Last 5 Rounds** | — | — | — | Ammo pips under the ship stand taller, orange then crimson, with a count | Tick rising in pitch, low clunk when dry |
| **Perfect Parry** | **`60ms`** | **Two held B&W poses (`33ms` each) with speed lines** | **`10px` directional kick** | Shockwave ring + sparks + brief radial zoom punch (`1.0 → 1.06`) | Heavy resonant metallic *CLANG* + sub-bass drop |
| **Elite / Special Kill** | `40ms` | One held pose in the Special's color | `7px` | Geometric shatter + lingering floor scar | Deep synth crunch + Overdrive swell |
| **Player Hit** | `50ms` | Red teeth on the screen edge facing the attacker | `12px` | Armor-segment shatter particles | Low-pass muffle (0.4s) + glass/shield crack |

---

## 10. Competitive Leaderboards & Progression

### Score Formula
$$\text{Kill Points} = \text{BaseEnemyValue} \times \text{OverdriveMultiplier} \times \text{FloorMultiplier}$$
- **Swarmer**: `10 pts` | **Pouncer / Spitter**: `75 pts` | **Bulwark**: `150 pts`
- **Style Bonuses**: Perfect Parry (`+100 × FloorMult`), Active Reload (`+50`), Objective Cleared (`+500 × FloorMult`).

### Leaderboard Modes
1. **Endless Mode**: Random seed per run; tracks highest score, deepest floor, and highest Parry streak.
2. **Daily Seeded Run**: Deterministic seed generated from UTC date (`YYYYMMDD`). Everyone gets the exact same procedural arenas, objective types, and Overclock draft choices—pure skill comparison.

### Persistence & Phase 2 Online Plan
- **MVP (Phase 1)**: Local `LeaderboardService` persisting to `user://leaderboard.json` behind an async signal interface (`submit_score`, `fetch_top_scores`).
- **Phase 2**: Plug in lightweight online backend (Supabase / LootLocker / SilentWolf) + replay seed/checksum validation without touching gameplay code.

---

## 11. MVP Scope vs. Post-MVP Roadmap

| Feature Area | MVP Vertical Slice (Phase 1) | Post-MVP Expansion (Phase 2+) |
|---|---|---|
| **Weapons** | 1 (Pulse Carbine) | 4+ unlockable sidegrades (Breach Shotgun, Rail-Lance, Arc SMG) |
| **Overclocks** | 6 transformative Overclocks | 24+ Overclocks + Weapon-specific Unstable tiers |
| **Enemies** | 4 (Swarmer, Pouncer, Spitter, Bulwark) | Boss Sectors every 5 floors, Puller (Smoker), Detonator (Bulk Detonator) |
| **Objectives** | 2 (Charge Beacon, Shatter Nodes) | Escort Core, Fuse Overload, Cursed Mutator Floors |
| **Leaderboards** | Local Endless + Daily Seed | Global Online Leaderboards + Friend Ranks + Daily Medals |
| **Audio** | Procedural/retro-synth SFX + dynamic layers | Adaptive multi-stem electronic/industrial soundtrack |
