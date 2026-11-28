# Arc Clash — Game Plan

- **Engine:** Godot 4 (2D, GDScript, bold flat cartoon vector art)
- **Starter Roster:** Chef Bruno (Pizza Cutter / Dash Boost), Nova the Spark (Arc Orb / 3x Split), Rico the Skater (Boomboard / Shockwave Bounce), Captain Barnaby (Anchor Hook / Vertical Drop)

## Milestones & Agent Ownership
- [x] **Milestone 1 (`main` — Antigravity / Gemini 4 Neon):** `project.godot`, `CharacterData`/`WeaponData`, base `fighter.tscn` & `arena.tscn`, 4 `.tres` roster files.
- [x] **Milestone 2 (`feat/claude-systems` — Claude Code / Opus 5.5):** Turn state machine, 2D ballistic physics, 4 mid-air weapon specials, hitbox damage calculator, AI aim solver.
- [ ] **Milestone 3 (`feat/cursor-gameplay` — Cursor / Grok 4.7):** Drag-to-aim HUD + trajectory preview, projectile-following camera, screen shake/particles, 4-fighter select UI.
- [ ] **Milestone 4 (`main` — Integration):** Merge branches, balance, Target Shoot / Sky Hunt modes.

## Milestone 2 Hand-off (Claude Code)

### Files
| Path | Purpose |
|---|---|
| `scripts/systems/turn_manager.gd` | `TurnManager` state machine: IDLE → TURN_START → AIMING → IN_FLIGHT → RESOLVING → TURN_END → … → MATCH_OVER |
| `scripts/systems/wind_system.gd` | `WindSystem`: per-turn wind (horizontal px/s², integer levels ±10) |
| `scripts/systems/physics/ballistics.gd` | `Ballistics`: shared exact constant-acceleration math, launch velocity, path sampling |
| `scripts/systems/projectiles/projectile.gd` | `Projectile`: manual integration + swept circle cast vs. hitboxes/terrain, special hooks |
| `scripts/systems/projectiles/projectile_hit.gd` | `ProjectileHit`: contact info (zone, fighter, normal, position) |
| `scripts/systems/projectiles/shockwave_ring.gd` | Visual ring for the shockwave |
| `scripts/systems/specials/*.gd` | `WeaponSpecial` base + `DashBoostSpecial`, `TripleSplitSpecial`, `ShockwaveBounceSpecial`, `VerticalDropSpecial`, `SpecialFactory` |
| `scripts/systems/combat/damage_calculator.gd` | `DamageCalculator`: head 2.0 / torso 1.0 / limb 0.75, splash falloff |
| `scripts/systems/ai/*.gd` | `AimSolver` (closed-form, wind-aware), `AIController` (targeting, special plans, error), `AIProfile` (Easy/Normal/Hard), `AimSolution` |
| `scripts/systems/input/debug_aim_input.gd` | **Temporary** keyboard aim + dotted preview. Delete when the M3 HUD lands |
| `scenes/projectiles/projectile.tscn`, `mini_bolt.tscn`, `shockwave_ring.tscn` | Projectile scenes (mini bolt inherits projectile) |
| `tests/systems_test.gd` | Headless checks: math and one real AI turn per fighter |

### Specials (tap mid-air)
- **Dash Boost (Bruno):** speed × `special_power` (min 900 px/s) along the current heading; gravity and wind are off for 0.45 s.
- **Triple Split (Nova):** `round(special_power)` bolts fanned over 22°; the centre bolt keeps the original path. 0.7× damage each.
- **Shockwave Bounce (Rico):** arms the board. The next impact releases a splash (radius 110 × `special_power`, 0.6× base damage with falloff, can hit the shooter). On terrain the board also bounces once.
- **Vertical Drop (Barnaby):** stops horizontal motion and plunges at 420 × `special_power` px/s, ignoring wind from then on.

### API for Milestone 3 (HUD / camera / FX)
- Aim: `TurnManager.set_aim(angle, power)` (radians, 0 = right, negative = up; power 0..1), then `fire()`. Read `aim_angle`, `aim_power` and `is_accepting_aim()`.
- Tap: `request_special_tap()`. TurnManager already handles left click, touch and `ui_accept` through `_unhandled_input`, so HUD controls drawn over the play area need `mouse_filter = IGNORE`.
- Preview: `get_preview_path(duration, step)`, or `Ballistics.sample_path_until_blocked(...)` for a preview that stops at collisions.
- Camera: `projectile_spawned(projectile)` (fragments included), `get_focus_projectile()`, `projectile_resolved`.
- FX: `projectile_impacted(projectile, hit)`, `shockwave_triggered(center, radius)`, `special_activated(fighter, projectile, type)`, `fighter_hit(target, attacker, damage, zone)`.
- Flow: `turn_started(fighter, n)`, `state_changed`, `turn_ended`, `match_over(winner)` (winner is null on a draw), `WindSystem.wind_changed(strength, level)`.
- Fighters: `Fighter.is_ai_controlled` and `ai_profile`. `TurnManager.default_ai_difficulty` sets the preset for AI fighters without a profile.

### Balance knobs for Milestone 4
These are the constants at the top of each special script, `Ballistics.MAX_LAUNCH_SPEED`, `WindSystem.max_strength`, `DamageCalculator.ZONE_MULTIPLIERS` and the `AIProfile` presets.

### Tests
```
godot --headless --path . --import
godot --headless --path . --fixed-fps 60 --script res://tests/systems_test.gd
```
