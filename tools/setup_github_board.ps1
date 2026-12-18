<#
.SYNOPSIS
    Bulk-creates Milestones, Labels, all 23 Kinetic Descent vertical-slice Issues,
    and a GitHub Project v2 Kanban board via the GitHub CLI (`gh`).

.EXAMPLE
    .\tools\setup_github_board.ps1 -Repo "your-username/kinetic-descent"
    .\tools\setup_github_board.ps1 -Repo "your-username/kinetic-descent" -CreateProject
#>

param(
    [Parameter(Mandatory = $true)]
    [string]$Repo,

    [switch]$CreateProject,

    [string]$ProjectTitle = "Kinetic Descent — Vertical Slices"
)

$ErrorActionPreference = "Stop"

# Verify gh auth
gh auth status | Out-Null

Write-Host "Setting up GitHub Issues for $Repo..." -ForegroundColor Cyan

# 1. Create Labels
$labels = @(
    @{ name = "slice-0";  color = "6E7781"; desc = "Slice 0: Foundation & Contracts" },
    @{ name = "slice-1";  color = "0E8A16"; desc = "Slice 1: The Feel Box" },
    @{ name = "slice-2";  color = "1D76DB"; desc = "Slice 2: The Director's Loop" },
    @{ name = "slice-3";  color = "5319E7"; desc = "Slice 3: Endless Descent" },
    @{ name = "slice-4";  color = "D93F0B"; desc = "Slice 4: Competitive & 60fps Ship" },
    @{ name = "combat";   color = "FBCA04"; desc = "Player, weapons, Overdrive, projectiles" },
    @{ name = "enemies";  color = "B60205"; desc = "Enemy archetypes & AI Director" },
    @{ name = "arena";    color = "006B75"; desc = "Procedural arena, objectives & Overclocks" },
    @{ name = "ui-juice"; color = "C5DEF5"; desc = "UI, mobile touch, JuiceManager, SFX, leaderboards" },
    @{ name = "ready";    color = "2DA44E"; desc = "Unblocked and ready to pull" }
)

foreach ($l in $labels) {
    gh label create $l.name --repo $Repo --color $l.color --description $l.desc --force | Out-Null
}
Write-Host "Labels created." -ForegroundColor Green

# 2. Create Milestones (idempotent)
$existingMilestones = (gh api "repos/$Repo/milestones?state=all" | ConvertFrom-Json)
$milestoneTitles = @(
    "Slice 0: Foundation & Contracts",
    "Slice 1: The Feel Box",
    "Slice 2: The Director's Loop",
    "Slice 3: The Endless Descent",
    "Slice 4: Competitive & 60fps Ship"
)

foreach ($title in $milestoneTitles) {
    if (-not ($existingMilestones | Where-Object { $_.title -eq $title })) {
        gh api "repos/$Repo/milestones" -f title="$title" | Out-Null
    }
}
Write-Host "Milestones created." -ForegroundColor Green

# 3. Define all 23 Issues (created in order so GitHub #1..#23 match VERTICAL_SLICES.md)
$issues = @(
    @{
        id = 1; title = "[#01] Bootstrap Godot 4.8 project, .gitignore, physics layers & Autoload stubs"
        milestone = "Slice 0: Foundation & Contracts"; labels = "slice-0,ui-juice,ready"
        blockedBy = "None"; unblocks = "#2, #3, #4, Slice 1"
        files = "project.godot, .gitignore, scenes/main.tscn, scripts/autoload/*.gd"
        done = "Opens in Godot 4.8 (gl_compatibility, 1280x720, 6 physics layers) with 0 errors; sandboxes/ ignored in .gitignore; Main.tscn runs #0D1017 viewport."
    },
    @{
        id = 2; title = "[#02] Define Player, Weapon & Overdrive signal/API contracts"
        milestone = "Slice 0: Foundation & Contracts"; labels = "slice-0,combat"
        blockedBy = "#1"; unblocks = "#5, #6, #9"
        files = "scenes/player/player.tscn, scripts/player/player.gd, scenes/combat/projectile.tscn"
        done = "Stubs emit overdrive_changed, parry_landed, active_reload_triggered, player_damaged via EventBus."
    },
    @{
        id = 3; title = "[#03] Define EnemyBase & AIDirector spawn contracts"
        milestone = "Slice 0: Foundation & Contracts"; labels = "slice-0,enemies"
        blockedBy = "#1"; unblocks = "#7, #11, #12"
        files = "scripts/enemies/enemy_base.gd, scripts/director/ai_director.gd"
        done = "EnemyBase exposes take_damage(), apply_knockback(), on_parried(), and emits enemy_died."
    },
    @{
        id = 4; title = "[#04] Define ArenaData & OverclockResource contracts"
        milestone = "Slice 0: Foundation & Contracts"; labels = "slice-0,arena"
        blockedBy = "#1"; unblocks = "#8, #13, #17, #18"
        files = "scripts/arena/arena_data.gd, scripts/overclocks/overclock_resource.gd"
        done = "Resource classes load in Inspector; ArenaData exposes spawn_points, objective_points, portal_point."
    },
    @{
        id = 5; title = "[#05] Implement Player movement, Dash i-frames & Shove-Parry cone"
        milestone = "Slice 1: The Feel Box"; labels = "slice-1,combat"
        blockedBy = "#2"; unblocks = "#6, #10, Slice 2"
        files = "scenes/player/player.tscn, scripts/player/player.gd"
        done = "360-deg move (260 px/s), Dash (155px, 0.18s i-frames, afterimage), Shove (110-deg cone, 150ms parry window) triggers parry_landed + Dash reset."
    },
    @{
        id = 6; title = "[#06] Implement Pulse Carbine, Active Reload & Overdrive (1.0x-5.0x)"
        milestone = "Slice 1: The Feel Box"; labels = "slice-1,combat"
        blockedBy = "#2, #5"; unblocks = "#10, #15"
        files = "scripts/combat/{weapon_pulse_carbine,overdrive_system,projectile}.gd"
        done = "24-round mag; Active Reload sweet-spot (0.42-0.62s) grants 3s Overcharged rounds (+35% fire rate, +1 pierce); Overdrive scales 1.0x-5.0x and drops 1 tier on hit."
    },
    @{
        id = 7; title = "[#07] Implement EnemyBase, Swarmer & Pouncer + debug spawner"
        milestone = "Slice 1: The Feel Box"; labels = "slice-1,enemies"
        blockedBy = "#3"; unblocks = "#11, #12, Slice 2"
        files = "scripts/enemies/{enemy_base,swarmer,pouncer}.gd, scenes/enemies/{swarmer,pouncer}.tscn"
        done = "Swarmers flank in packs; Pouncer coils (0.55s white laser telegraph) and lunges; parrying Pouncer stuns (1.5s) and launches it backward."
    },
    @{
        id = 8; title = "[#08] Build static TestArena with destructible cover & hazard canisters"
        milestone = "Slice 1: The Feel Box"; labels = "slice-1,arena"
        blockedBy = "#4"; unblocks = "#13, Slice 2"
        files = "scenes/arena/test_arena.tscn, scripts/arena/{destructible_cover,hazard_node}.gd"
        done = "28x18 arena with NavigationRegion2D, 4 destructible pillars (80 HP), and 2 explosive amber canisters knocking back & damaging nearby enemies."
    },
    @{
        id = 9; title = "[#09] Build JuiceManager, Mobile Twin-Stick Touch Controls, HUD & core SFX"
        milestone = "Slice 1: The Feel Box"; labels = "slice-1,ui-juice"
        blockedBy = "#1, #2"; unblocks = "#14, #19"
        files = "scripts/autoload/juice_manager.gd, shaders/{hit_flash,impact_frame}.gdshader, scenes/ui/{touch_controls,hud}.tscn, scripts/ui/{touch_controls,hud}.gd"
        done = "Perfect Parry triggers 60ms hitstop + 1-frame B&W impact flash + 10px shake + clang SFX; touch twin-sticks + Dash/Shove/Reload work under touch emulation and auto-hide on desktop."
    },
    @{
        id = 10; title = "[#10] Add Parry Projectile Reflection, Rear Weakpoint Crits & Input Buffering"
        milestone = "Slice 2: The Director's Loop"; labels = "slice-2,combat"
        blockedBy = "#5, #6"; unblocks = "#15, #20"
        files = "scripts/player/player.gd, scripts/combat/projectile.gd"
        done = "Parrying enemy orbs swaps ownership (1.8x speed, 3x dmg, AoE); hitting Bulwark rear cone deals 2.5x dmg; 100ms input buffer works for Dash/Shove."
    },
    @{
        id = 11; title = "[#11] Implement Spitter (acid orb + DoT pool) & Bulwark (frontal armor + rear core)"
        milestone = "Slice 2: The Director's Loop"; labels = "slice-2,enemies"
        blockedBy = "#7"; unblocks = "#12, #16"
        files = "scenes/enemies/{spitter,bulwark}.tscn, scripts/enemies/{spitter,bulwark}.gd, scenes/combat/acid_pool.tscn"
        done = "Spitter telegraphs (0.6s) and fires parryable orb leaving 4s acid pool; Bulwark deflects frontal shots with sparks and exposes cyan rear weakpoint."
    },
    @{
        id = 12; title = "[#12] Implement Condition-Driven AIDirector (BUILD_UP / PEAK_HORDE / RELAX)"
        milestone = "Slice 2: The Director's Loop"; labels = "slice-2,enemies"
        blockedBy = "#7, #11"; unblocks = "#16, #17, Slice 3"
        files = "scripts/director/ai_director.gd"
        done = "Evaluates Player Stress Score every 0.5s; transitions BUILD_UP -> PEAK_HORDE -> RELAX; spawns Spitters on camping (180px/6s), Pouncers on low-stress kiting, Bulwarks on chokepoint holds."
    },
    @{
        id = 13; title = "[#13] Build Seeded Procedural ArenaGenerator (28x18) + runtime NavMesh rebake"
        milestone = "Slice 2: The Director's Loop"; labels = "slice-2,arena"
        blockedBy = "#8"; unblocks = "#17, #22, Slice 3"
        files = "scripts/arena/arena_generator.gd, scenes/arena/procedural_arena.tscn"
        done = "Same seed generates identical layout 100% of the time; guarantees >=2 flanking loops, 35%+ open center, 6-10 destructible cover blocks, 2-3 hazard nodes, and rebakes NavMesh on cover break."
    },
    @{
        id = 14; title = "[#14] Add Special Telegraph VFX/SFX, Overdrive T1-T5 Escalation & Director Debug HUD"
        milestone = "Slice 2: The Director's Loop"; labels = "slice-2,ui-juice"
        blockedBy = "#9, #11, #12"; unblocks = "#19, #23"
        files = "scripts/ui/debug_overlay.gd, scripts/autoload/juice_manager.gd, scripts/ui/hud.gd"
        done = "Distinct audio/visual telegraphs for all 3 Specials; bloom & combo kill pitch scale across Overdrive T1-T5; toggleable debug overlay shows Director state & Stress Score."
    },
    @{
        id = 15; title = "[#15] Expose Overclock Modifier Hooks on Player, Weapon & Overdrive"
        milestone = "Slice 3: The Endless Descent"; labels = "slice-3,combat"
        blockedBy = "#6, #10"; unblocks = "#18, Slice 4"
        files = "scripts/player/player.gd, scripts/combat/{weapon_pulse_carbine,overdrive_system}.gd"
        done = "Clean hooks for on_parry, on_active_reload, on_kill, on_dash_through, fire_rate_mult, sweet_spot_scale; multiple Overclocks stack cleanly."
    },
    @{
        id = 16; title = "[#16] Add CRESCENDO State & Infinite Floor Scaling to AIDirector"
        milestone = "Slice 3: The Endless Descent"; labels = "slice-3,enemies"
        blockedBy = "#12"; unblocks = "#21, Slice 4"
        files = "scripts/director/ai_director.gd"
        done = "Micro-Objective activation triggers CRESCENDO surge; Floor F scales Enemy HP (+16%/floor), Threat Budget (+22%/floor), and Special Cap (min(2+floor/2, 8))."
    },
    @{
        id = 17; title = "[#17] Implement Micro-Objectives (Charge Beacon & Shatter Nodes) + Descent Portal"
        milestone = "Slice 3: The Endless Descent"; labels = "slice-3,arena"
        blockedBy = "#12, #13"; unblocks = "#19, #22, Slice 4"
        files = "scenes/objectives/{charge_beacon,shatter_nodes,descent_portal}.tscn, scripts/objectives/micro_objective.gd"
        done = "Spawns after 25s or 25 kills; Charge Beacon fills in 8s while inside; Shatter Nodes spawn 3 crystals; completion triggers Overclock draft and opens Descent Portal to Floor F+1 with Overdrive carryover."
    },
    @{
        id = 18; title = "[#18] Implement OverclockDB & all 6 MVP Weapon Overclocks"
        milestone = "Slice 3: The Endless Descent"; labels = "slice-3,arena"
        blockedBy = "#4, #15"; unblocks = "#19, #22, Slice 4"
        files = "scripts/overclocks/overclock_db.gd, scripts/overclocks/mods/*.gd"
        done = "All 6 Overclocks (Ricochet Shove, Cryo Vent, Chain Arc, Volatile Shells, Blink-Strike, Kinetic Overclock) work individually and in combination; deterministic seeded 1-of-3 draft selection."
    },
    @{
        id = 19; title = "[#19] Build Objective Waypoints, Overclock 1-of-3 Draft UI, Floor Wipe & Overclock VFX"
        milestone = "Slice 3: The Endless Descent"; labels = "slice-3,ui-juice"
        blockedBy = "#14, #17, #18"; unblocks = "#23, Slice 4"
        files = "scenes/ui/{overclock_draft,objective_indicator}.tscn, scripts/ui/overclock_draft.gd"
        done = "Off-screen geometric arrow points to active objective; Draft modal pauses combat cleanly and supports touch tap; distinct VFX for Cryo nova, Chain lightning, and Volatile explosions."
    },
    @{
        id = 20; title = "[#20] Combat Feel Tuning & Toggleable Touch-Only Aim Assist (+/-6 deg)"
        milestone = "Slice 4: Competitive & 60fps Ship"; labels = "slice-4,combat"
        blockedBy = "#15"; unblocks = "MVP Ship"
        files = "scripts/player/player.gd, scripts/combat/weapon_pulse_carbine.gd"
        done = "Touch aim assist snaps subtly (+/-6 deg) on touch only (disabled on mouse); Dash/Shove/Reload feel verified across 5-minute runs."
    },
    @{
        id = 21; title = "[#21] Floor 1-10 Difficulty Balancing & Off-Screen Fairness Pass"
        milestone = "Slice 4: Competitive & 60fps Ship"; labels = "slice-4,enemies"
        blockedBy = "#16"; unblocks = "MVP Ship"
        files = "scripts/director/ai_director.gd, scripts/enemies/*.gd"
        done = "No enemy deals damage within 0.8s of spawning; Floors 1-10 ramp smoothly from warm-up to frantic skill test."
    },
    @{
        id = 22; title = "[#22] Automated Determinism & Core Logic Test Suite"
        milestone = "Slice 4: Competitive & 60fps Ship"; labels = "slice-4,arena"
        blockedBy = "#13, #17, #18"; unblocks = "MVP Ship"
        files = "tests/test_determinism.gd, tests/test_director_and_combat.gd"
        done = "Headless Godot test run asserts: identical Daily Seed (YYYYMMDD) arena/objective/draft output, Director stress transitions, Overdrive/Active Reload math."
    },
    @{
        id = 23; title = "[#23] Score Formula, Endless & Daily Seed LeaderboardService, Menus & Mobile 60 FPS Pass"
        milestone = "Slice 4: Competitive & 60fps Ship"; labels = "slice-4,ui-juice"
        blockedBy = "#19, #22"; unblocks = "MVP Ship"
        files = "scripts/autoload/leaderboard_service.gd, scenes/ui/{main_menu,game_over,leaderboard}.tscn"
        done = "Persists Endless & Daily Seed scores in user://leaderboard.json behind async Phase 2-ready signals; 1-tap Instant Restart works; maintains 60 FPS with 50+ active Swarmers + particles + decals under gl_compatibility."
    }
)

$createdUrls = @()
foreach ($issue in $issues) {
    $body = @"
### Dependencies
- **Blocked By**: $($issue.blockedBy)
- **Unblocks**: $($issue.unblocks)

### File Lock (Owned while In Progress)
``$($issue.files)``

### Done-When (Verify)
- [ ] $($issue.done)

---
*Ref: [GDD.md](GDD.md) & [VERTICAL_SLICES.md](VERTICAL_SLICES.md)*
"@

    $url = gh issue create --repo $Repo --title $issue.title --body $body --label $issue.labels --milestone $issue.milestone
    $createdUrls += $url.Trim()
    Write-Host "Created: $url" -ForegroundColor Gray
}

Write-Host "All 23 issues created!" -ForegroundColor Green

# 4. Optional: Create GitHub Project v2 and add all issues
if ($CreateProject) {
    $owner = $Repo.Split("/")[0]
    Write-Host "Creating GitHub Project '$ProjectTitle' for owner '$owner'..." -ForegroundColor Cyan
    $projJson = gh project create --owner $owner --title $ProjectTitle --format json | ConvertFrom-Json
    $projNum = $projJson.number

    foreach ($url in $createdUrls) {
        gh project item-add $projNum --owner $owner --url $url | Out-Null
    }
    Write-Host "Project #$projNum created and populated with all 23 issues!" -ForegroundColor Green
    Write-Host "Open board: $($projJson.url)" -ForegroundColor Yellow
}
