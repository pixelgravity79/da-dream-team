# Da Dream Team — Multi-Agent Workflow Rules

Engine: Godot 4 (GDScript, plain-text `.tscn` / `.tres` / `.gd` files).

## Agent Roles & Branches
- **Antigravity (Gemini 4 Neon)** — `main` (planning, architecture, `PLAN.md` updates, merging)
- **Claude Code (Claude Opus 5.5)** — `feat/claude-systems` (core game systems, state machines, multi-file refactors)
- **Cursor (Grok 4.7)** — `feat/cursor-gameplay` (gameplay scripts, UI, rapid iteration, polish)

## Rules
1. Always read `PLAN.md` and `AGENTS.md` before making changes.
2. Only commit to your assigned branch; never push directly to another agent's branch.
3. Keep scenes modular (`.tscn`) and scripts focused (`.gd`) to minimize Git merge conflicts.
4. Update `PLAN.md` when completing a task or handing off work.
