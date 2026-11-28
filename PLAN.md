
# Arc Clash — Game Plan

## Overview
- **Repository:** https://github.com/pixelgravity79/da-dream-team
- **Engine:** Godot 4 (2D, GDScript)
- **Genre:** Turn-based 2D physics projectile duel (100% original IP)
- **Art Style:** Bold flat cartoon vector art (built with Godot `Polygon2D` shapes first so it's immediately playable)
- **Target Platform:** PC / Android / Web

## Starter Roster (4 Original Fighters)
1. **Chef Bruno** — *Spinning Pizza Cutter* (mid-air tap: straight high-speed dash boost)
2. **Nova the Spark** — *Arc Orb* (mid-air tap: splits into 3 mini-bolts)
3. **Rico the Skater** — *Boomboard* (mid-air tap: bounces with a shockwave burst)
4. **Captain Barnaby** — *Anchor Hook* (heavy arc; mid-air tap: drops straight down for headshots)

## Core Gameplay Loop
1. Two fighters spawn on opposite sides of a 2D arena with varied terrain height and distance.
2. Active player drags anywhere to set **angle** and **power** (with a short trajectory preview), then releases to throw.
3. Camera tracks the projectile; tapping mid-air triggers the weapon's special ability.
4. Hitboxes calculate **Headshot (2x)**, **Torso (1x)**, and **Limb (0.75x)** damage with knockback and cartoon hit effects.
5. First fighter to 0 HP loses.

## Project Structure
- `project.godot` — Godot 4 project config
- `scenes/main/` — Title screen, character select, match arena
- `scenes/fighters/` — Base fighter scene, hitboxes, health bar
- `scenes/projectiles/` — Base projectile + 4 weapon variants
- `scripts/systems/` — Turn manager, AI aim solver, wind/gravity, damage calculator
- `resources/roster/` — `.tres` data files for the 4 starter fighters

## Milestones & Agent Ownership
- [ ] **Milestone 1 (`main` — Antigravity / Gemini 4 Neon):** Create `project.godot`, folder layout, `CharacterData.gd`, `WeaponData.gd`, and the 4 `.tres` roster files.
- [ ] **Milestone 2 (`feat/claude-systems` — Claude Code / Opus 5.5):** Build turn state machine, ballistic physics, 4 mid-air weapon specials, hitbox damage calculator, and AI opponent.
- [ ] **Milestone 3 (`feat/cursor-gameplay` — Cursor / Grok 4.7):** Build drag-to-aim controls with angle/power HUD, projectile-tracking camera, screen shake/particles, and character select UI.
- [ ] **Milestone 4 (`main` — Integration):** Merge branches, tune balance, and add Target Shoot / Sky Hunt modes.
