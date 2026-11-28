# Da Dream Team — Game Plan

## Overview
- **Repository:** https://github.com/pixelgravity79/da-dream-team
- **Engine:** Godot 4 (2D, GDScript)
- **Genre:** Turn-based 2D physics projectile duel (inspired by artillery/aiming duel games, 100% original IP)
- **Target Platform:** PC / Android / Web

## Core Gameplay Loop
1. Two original fighters stand across a 2D arena with variable terrain height and distance.
2. On your turn, drag anywhere to set **angle** and **power** (with a short trajectory preview), then release to fire.
3. Camera tracks the projectile in flight; optional mid-air tap triggers weapon specials (split, drop, boost, bounce).
4. Projectiles check **headshot** (critical), **torso**, and **limb** hitboxes, apply knockback/ragdoll reaction, and deal damage.
5. First fighter to 0 HP loses (plus bonus modes later: Target Shoot, Sky Hunt, Tournament).

## Project Structure
- `scenes/main/` — Title screen, character select, match arena
- `scenes/fighters/` — Base fighter scene, hitboxes, health bar
- `scenes/projectiles/` — Base projectile physics + special weapon variants
- `scripts/systems/` — Turn manager, AI aim solver, wind/gravity, damage calculator
- `resources/roster/` — `.tres` data files for original characters & weapons

## Milestones & Agent Ownership
- [ ] **Milestone 1 (`main` — Antigravity / Gemini 4 Neon):** Create `project.godot`, folder structure, and base `CharacterData` / `WeaponData` resource schemas.
- [ ] **Milestone 2 (`feat/claude-systems` — Claude Code / Opus 5.5):** Build turn state machine, ballistic physics, weapon special behaviors (split/bounce/explode), hitbox multiplier system, and AI opponent.
- [ ] **Milestone 3 (`feat/cursor-gameplay` — Cursor / Grok 4.7):** Build drag-to-aim controls with angle/power HUD, smooth projectile-tracking camera, screen shake/particles, and character select UI.
- [ ] **Milestone 4 (`main` — Integration):** Merge branches, balance 4–6 starter original characters, and add Target Shoot / Sky Hunt modes.
