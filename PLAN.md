# Beanie Masters — Game Plan

- **Engine:** Godot 4 (2D, GDScript, bold flat cartoon vector art)
- **Starter Roster:** Scientist (Mini Clone / Dash Boost, formerly Chef Bruno), Electric Master (Arc Orb / 3x Split, formerly Nova the Spark), Beanie Expert (Snowflake / Shockwave Bounce, formerly Rico the Skater), Beanie Master (RNG Beanie / Vertical Drop, formerly Captain Barnaby)

## Milestones & Agent Ownership
- [x] **Milestone 1 (`main` — Antigravity / Gemini 4 Neon):** `project.godot`, `CharacterData`/`WeaponData`, base `fighter.tscn` & `arena.tscn`, 4 `.tres` roster files.
- [x] **Milestone 2 (`feat/claude-systems` — Claude Code / Opus 5.5):** Turn state machine, 2D ballistic physics, 4 mid-air weapon specials, hitbox damage calculator, AI aim solver.
- [x] **Milestone 3 (`feat/cursor-gameplay` — Cursor / Grok 4.7):** Drag-to-aim HUD + trajectory preview, projectile-following camera, screen shake/particles, 4-fighter select UI.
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
| `scripts/systems/input/debug_aim_input.gd` | Removed in Milestone 3. Drag aiming lives in `drag_aim_controller.gd` |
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
godot --headless --path . --fixed-fps 60 --script res://tests/gameplay_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/net_test.gd
# Balance report (not pass/fail): CPU vs CPU on random cliffs, every pairing
godot --headless --path . --fixed-fps 60 --script res://tests/balance_report.gd -- --matches=24
```

## Milestone 3 Hand-off (Cursor)

The game opens on `scenes/main/character_select.tscn`. That screen stages a `MatchSetup` and loads `scenes/main/arena.tscn`. Launching the arena directly still uses its exported roster indexes (the Milestone 2 headless cases do this). `scripts/systems/input/debug_aim_input.gd` is gone.

### Play
- **Drag to aim.** Press and drag with the mouse or a finger. Direction is the shot (0 = right, negative = up); length is power, full power at 260px. Release fires. A drag under 18px cancels. Elevation is clamped to -80..89 degrees.
- **Trajectory.** While the turn is in `AIMING`, dotted dots follow `TurnManager.get_preview_path`, and the shooter's weapon is the aim pointer (it replaced the arrow). Nothing else is drawn while dragging: no line or ring follows the finger.
- **Angle & power.** Bottom HUD reads `LEFT/RIGHT` plus elevation in degrees, and a power bar. It updates for CPU aiming too.
- **Special.** During a human flight the HUD says which special a tap will trigger. Every HUD overlay over the playfield uses `mouse_filter = IGNORE` (fighter nameplates included) so the tap reaches `TurnManager._unhandled_input`. The match-over panel is the exception, and it stays hidden until `match_over`.
- **Camera.** `FollowCamera` frames both fighters, then on `projectile_spawned` eases onto `get_focus_projectile()` (root shot, then a live fragment). `projectile_resolved` returns to the overview when the air is clear. Shake is `offset` plus a small roll.
- **Hits.** `projectile_impacted` spawns an `ImpactBurst`. `fighter_hit` floats the damage and, on `head`, a `HEADSHOT!` callout plus a white flash. Shockwaves and specials add a burst and shake.
- **Wind.** Top-center pill listens to `WindSystem.wind_changed` and shows `CALM` or `WIND LEFT/RIGHT` plus the integer level and chevrons.
- **Select.** Four cards: Chef Bruno, Nova the Spark, Rico the Skater, Captain Barnaby. Each side is Human or CPU. Picking the other side's fighter swaps them. Rematch keeps the pairing; Change Fighters returns to select.

### Files
| Path | Purpose |
|---|---|
| `scripts/systems/input/drag_aim_controller.gd` | Pointer drag → `set_aim` / `fire` |
| `scripts/ui/trajectory_preview.gd` | `get_preview_path` dots and the weapon aim pointer |
| `scripts/ui/aim_hud.gd` | Angle, power bar, tap hint |
| `scripts/ui/wind_indicator.gd` | Wind pill |
| `scripts/ui/battle_hud.gd` | Plates, turn banner, rematch / change fighters |
| `scripts/camera/follow_camera.gd` | Overview, projectile follow, trauma shake |
| `scripts/fx/hit_feedback.gd` | Wires impact, hit, shockwave and special signals |
| `scripts/fx/damage_popup.gd` | Floating damage and headshot text |
| `scripts/fx/impact_burst.gd` | Flat chunk burst |
| `scripts/main/character_select.gd` | 4-fighter select |
| `scripts/main/match_setup.gd` | Pending roster indexes and CPU flags |
| `scenes/main/character_select.tscn` | Main scene |
| `scenes/ui/fighter_card.tscn` | One roster card |
| `tests/gameplay_test.gd` | Aim math, HUD filters, fire, follow, popups, select |

## Arena polish (feat/astra-polish)

- The arena and select portraits share four vector costumes. Aim and release use the existing TurnManager signals. Idle, recoil, and KO animate the Visuals child, keeping the launch marker and collision zones fixed. Rematch resets the pose.
- All four weapons spin in flight with no trail behind them; the trails were removed later. Nova’s split bolts inherit her orb art.
- Repeating cloud, mountain, and forest layers use Parallax2D. WindSystem controls the cloud speed and direction. The grass and exposed rock follow the existing ground collider.
- Arena SFX generates three short PCM clips at runtime and plays them on shot release, special activation, and fighter damage.
- Verified on Godot 4.7.2 with both headless suites (43 systems checks and 60 gameplay checks), rendered roster pairings, KO-to-rematch recovery, and a recording of all three audio cues.

## Photo heads (Claude Code)

- Each roster fighter now wears a real face. `CharacterData.face_texture` is an optional oval-masked PNG in `resources/faces/<fighter_id>.png` (256×320, metadata stripped, mipmaps on). When it is set, `FighterArt` draws the photo as a 54×68 bobblehead oval with the ink outline, in place of the vector head and its hat/visor/beard. The body costume, arm, weapons and specials are unchanged. Clearing `face_texture` brings the cartoon head back.
- Hitboxes are unchanged. The head hitbox (r 20) plus the 10 px projectile radius covers almost all of the oval.
- Verified on Godot 4.7.2: both headless suites pass, and the select screen and both arena pairings were rendered and checked.
- **Beanie Expert** (`rico_skater`) throws a **Snowflake** with a frosty shockwave burst. **Beanie Master** (`captain_barnaby`) throws an **RNG Beanie**. `WeaponData.random_color` makes every launch roll its own hue: `Projectile.primary_color`/`accent_color` drive the art and bursts, and back-to-back throws step at least `MIN_HUE_STEP` around the hue wheel. Stats and specials are unchanged. `WeaponArt` draws the snowflake for SHOCKWAVE_BOUNCE and the beanie for VERTICAL_DROP. `fighter_id`s and file names are unchanged.
- **Weapon aim pointer.** `TrajectoryPreview` holds a `WeaponArt` child (`WeaponMarker`) in place of the old arrow. It sits `MARKER_BASE + power * MARKER_REACH` px out along the aim, stays upright with a small sway, and mirrors when aiming left. For a `random_color` weapon, the pointer and dots cycle hues (`HUE_CYCLE_SPEED`) through the shared `Projectile.hue_primary/hue_accent` palette. `refresh()` syncs it mid-frame.

## Device adaptation (Claude Code)

- `DeviceProfile` (static) classifies the device as desktop, tablet or phone. On the web it reads `pointer: coarse`, the user agent (iPadOS counts as a tablet), the screen's short side (< 600 CSS px means phone), full-screen support and standalone mode. Force a profile with `?device=phone|tablet|desktop` in the URL or `-- --device=phone` on the command line. Headless runs are desktop.
- `DeviceAdapter` (autoload) runs the detection at startup and prints `Beanie Masters device: ...` to the console. On phones it sets the root `content_scale_factor` to 4/3, which gives a logical viewport of at least 960×540 in landscape.
  - `FollowCamera.zoom_scale()` divides that factor back out, so the battlefield framing is identical on every device.
  - Fighter nameplates grow by the same factor.
- On a touch device held upright, an overlay says "Turn your device sideways" and pauses the tree. It offers PLAY FULL SCREEN where the browser supports it, which also locks landscape on Android, the Add to Home Screen tip on iPhone, and "Play anyway".
- `DeviceProfile.compact_ui()` (phones) switches the select screen, battle HUD, wind pill and aim HUD to compact layouts. The select layout is boxed to at least 16:10, so it never stretches on an upright screen. Touch devices get a FULL SCREEN button on the select screen, touch wording ("Tap anywhere", "lift to fire"), and a shorter full-power drag (`DeviceProfile.DRAG_REACH`).
- The web export's `html/head_include` adds the home-screen meta tags and CSS that disables long-press callouts, text selection, the tap highlight and overscroll bounce.
- Verified headless (device classification, plus a 960×540 phone-layout pass) and on the exported web build in Chromium with emulated iPhone 13 (both orientations), Pixel 7, iPad and desktop. The emulation covered touch-drag firing, mid-air tap hints, "Play anyway" and the full-screen button.
- **Scientist** (`chef_bruno`, formerly Chef Bruno) throws **Mini Clones** of herself. `WeaponData.throws_clone` makes `WeaponArt` hold a `FighterArt` child named `Clone`, drawn at `CLONE_SCALE` and centred on the projectile, showing the thrower's `character_data`. `Projectile` sets `clone_character` from its shooter, and the aim pointer sets it from the current fighter. The cartoon outfit is now a lab coat with a green shirt, buttons and a pocket of pens. Stats and the Dash Boost special are unchanged; spin is slowed to 9 rad/s.

## Random terrain: cliffs and a chasm (Claude Code)

First added as rolling hills, then reshaped in the Bowmasters style: each fighter stands on their own cliff with a deep chasm between them. The style is the genre's; the art is this game's own.

- Every match, and every rematch, gets new ground. `TerrainGenerator.generate(seed, p1_x, p2_x)` returns a surface polyline sampled every 20 px from x = -600 to 3000.
  - Each fighter stands on a flat pad (±56 px) at the top of a cliff, at a random height (-60 to 220 px above `BASE_Y`). The cliff tops get gentle noise and climb slowly away from the chasm.
  - Each cliff ends 70–160 px past its fighter in a sheer wall. Between the walls is a chasm down to `CHASM_Y` (670 px below `BASE_Y`), so a miss falls out of sight and lands on the chasm floor.
  - The middle of the chasm holds an open gap (40%), a rock spire 40–100 px above the higher cliff (40%), or a tall spire 130–220 px above it that must be lobbed over (20%). Spire tops always rise above the higher cliff, because the camera puts the fighters' feet low on screen, where the aim panel would hide a lower top.
  - Over 200 seeds: chasms are 420–680 px wide (median 540); 37% are open gaps; the other spires rise 46–337 px above the line between the fighters' feet (median 152); the two cliffs differ in height by up to 265 px (median 84).
- `Arena.build_terrain()` runs on `_ready` and on `rematch()`.
  - It reshapes `Ground/Collision` (a `CollisionPolygon2D`; Ground sits at the origin), hands the surface to `Ground/TerrainArt`, and stands the fighters on it.
  - A layout is used only if `has_clear_shots()` finds a clear windless arc both ways for the fighters' weapons. It uses `AimSolver` with `TerrainGenerator.segment_hits` as the obstacle check, so no physics is needed. Otherwise it tries the next seed (up to 12 tries, then level ground). Over 200 seeds every layout passed on the first try.
  - `terrain_seed` (-1 = random) pins a layout, and `flat_terrain` gives level ground.
- The ground art (`arena_scenery.gd`, GROUND layer):
  - sandstone rock with wavy strata lines;
  - darker shading on the sheer walls;
  - grass and a bright lip only on gentle tops, with tufts at the cliff edges;
  - pale mist rising out of the chasm, which hides its floor.
- The aim dots stop where the path meets the ground (`TrajectoryPreview._clip_to_ground`, bodies only, so fighters aren't revealed).
- The AI already rejected arcs blocked by terrain (`AimSolver.is_path_blocked`), so it lobs over spires.
- Balance on cliffs (`balance_report.gd`, 288 CPU matches): the player who goes first wins 51%, and no match was won by the first player's second throw.
- Tests:
  - The systems suite's four exact first-shot cases use `flat_terrain`. `TERRAIN_CASES` play real AI turns over seeded cliffs. `_test_terrain` covers:
    - determinism, flat pads and bounds;
    - a chasm at least 200 px wide every time;
    - `segment_hits`;
    - a miss falling into the chasm and landing on its floor;
    - playability over 60 seeds.
  - The gameplay suite checks a random arena: fighters on the ground, collision and art matching the surface, dots clipped at the fighter's own cliff, and a rematch that rolls new cliffs.


## Two-device play (Claude Code)

- **Flow.** On the select screen, TWO DEVICES opens `scenes/main/online_lobby.tscn`.
  - HOST A GAME shows a 4-digit code. JOIN A GAME takes the code from a number pad, or the keyboard's digits.
  - Once connected, both devices go to the select screen in online mode. The host is Player 1 and the guest is Player 2. Each picks only their own fighter (mirrored with `pick` messages), and the host's FIGHT! sends `start` with the shared terrain and wind seeds. The guest sees "WAITING FOR HOST TO START". LEAVE disconnects.
- **Connection.** `NetSession` is an autoload (`class_name Net`; use `Net.session()`, because the bare autoload name isn't registered yet when headless tests compile).
  - The free PeerJS server (`wss://0.peerjs.com`) is used only for the WebRTC handshake. The host registers `arcclash-<code>`, and the guest sends it an offer. Unknown codes come back as EXPIRE ("No game found with code ...").
  - After that the two browsers talk directly over one negotiated, reliable, ordered data channel, and the signalling socket is closed.
  - Messages are Dictionaries sent with `var_to_bytes`, so floats arrive exactly. They wait in an inbox: the select screen takes `pick`/`start`, and the arena's `NetMatch` takes the duel messages.
  - `?signal=ws://host:port` points the game at another PeerJS server (used to test with a local copy).
  - The public server only relays handshake messages in the official PeerJS client's shape, and drops the sender otherwise. OFFER and ANSWER use `{sdp: {type, sdp}, type: "data", connectionId, ...}`; OFFER also needs `label`, `reliable`, `serialization` and `browser`. CANDIDATE uses `{candidate: {candidate, sdpMid, sdpMLineIndex}, type: "data", connectionId}`. A local `peer` server does not check this, so test against 0.peerjs.com too.
- **Sync (`scripts/net/net_match.gd`).** Both devices simulate the whole match from the same seeds, so only the player on turn sends moves:
  - `aim` (live, about 15/s), `fire`, and `tap` at the thrower's exact `flight_time`, which the receiver replays with `schedule_special`.
  - `clock`, the thrower's flight progress. The replay's projectiles are capped by `Projectile.time_limit`, so they never run ahead.
  - `sync`, hit points after each turn, as a safety net (`corrections` should stay 0).
  - Messages carry `epoch` and `turn` and are applied strictly in order. Rematches are decided by the host (`rematch` with new seeds and epoch); "Change fighters" sends `to_select`.
  - `TurnManager` blocks local input for `Fighter.is_network_controlled` and takes `apply_network_aim/fire/special` and `set_network_flight_limit`.
  - A dropped connection shows "The other player left the game." That takes about 7 s when a tab is closed abruptly, and is immediate with LEAVE, which sends `bye`.
- **Tests.**
  - `tests/net_test.gd` runs a host arena and a guest arena in separate SubViewports, so each has its own physics world, joined by `LoopbackLink` with 8 frames of delay. Over four turns with mid-air specials, both devices must log identical wind, specials, impacts (to 4 decimals) and hits, with no HP corrections. Then a guest-requested rematch must give both the same new cliffs and wind.
  - The real flow (lobby, WebRTC, select, two turns, leaving) was checked in two Chromium browsers (desktop host and Pixel 7 guest), both against a local copy of the PeerJS server software and through the public 0.peerjs.com.


## Balance pass (Claude Code)

Before this pass, a fighter who went first could knock the other out in two throws. Beanie Master's Vertical Drop made 64-damage headshots routine, and matches lasted about 7 turns.

- **Numbers.**
  - Headshots are ×1.5 (was ×2).
  - HP: Scientist 125, Nova 125, Beanie Expert 130, Beanie Master 140 (were 105, 95, 100 and 115).
  - Base damage: Beanie Master 25 (was 32), Nova 19 (was 16). The others are unchanged.
- **Turn order (`Arena.fair_first_turn`).**
  - A coin flip picks who goes first, using `TurnManager.rng`, so both devices agree online. In a rematch the loser goes first.
  - The second thrower gets `second_turn_head_start` (+15%) max HP for that match (`Fighter.grant_head_start`; plates show `Fighter.max_hp`).
  - The turn-1 banner says who goes first.
- **Measured** with `tests/balance_report.gd`, 288 Normal-CPU matches. Player One always went first there, so "first wins" isolates the first-turn edge:

| | Before | After |
|---|---|---|
| First thrower wins | 66% | 54% |
| Won by the first thrower's 2nd throw | 8% | 0% |
| Match length | 7.5 turns | 12.1 turns |
| Hits the winner needed | 3.6 | ~6 |
| Win rates (Scientist / Nova / Expert / Master) | 53 / 28 / 50 / 69 % | 45 / 50 / 51 / 54 % |

- Every fighter now deals about 20 damage per turn and needs about 6.4 of its own turns to win.
- `ShockwaveBounceSpecial` now only splashes fighters in its own physics world. The report runs several arenas at once, and they were splashing each other. In the real game there is only one arena, so players never saw this.

## Wind that matters (Claude Code)

- The wind always pushed throws: at level 10 (160 px/s²) a typical throw lands about 220 px off. But the aim dots included the wind, so following them cancelled it out and players never felt it.
- The dots now show the calm-air path: `TurnManager.get_preview_path(..., include_wind = false)` from `TrajectoryPreview`. Players have to aim into the wind themselves. While it's windy, the aim hint says "Dots don't include the wind: aim into it!".
- `WindStreaks` (`WindLayer` CanvasLayer in the arena) blows white streaks across the screen. There are none when calm, and more and faster ones as the wind strengthens. It uses its own RNG, so cosmetic randomness stays in sync online.
- The CPU already solves for the wind, with misjudgement at lower difficulties, so its play and the balance report are unchanged.
- The wind sign shows no numbers. `WindIndicator.arrow_for(level)` draws an arrow pointing the way the wind blows. It grows longer and thicker with strength, and like a windsock it droops in a light wind and flies level at full strength. "WIND" sits on the side the arrow comes from, and the sign reads "CALM" at level 0. The wind levels underneath are unchanged.
- In wind the aim dots flutter (`TrajectoryPreview.dot_offset`). They're blown downwind and bob, with a ripple running along the path. The farthest dot moves up to `WIND_FLUTTER_PX` (48) at full wind, and dots near the thrower barely move, so strong wind makes the path harder to read. Only the drawing moves: `get_dots()` stays the calm-air path, and the shot itself is unaffected.
- The aim dots only show the rising part of the arc: `PREVIEW_APEX_FRACTION` (0.85) of the time to the top, between 0.3 and 1.1 s. Players see direction and power but not where the throw lands, so whether it will hit is a judgement call.

## High throws and game feel (Claude Code)

- **High throws hit harder.** `DamageCalculator.lob_multiplier(aim_angle)`: no bonus up to 35° above the horizontal, rising to +50% at 75° and steeper, the same for left and right.
  - `TurnManager.fire()` applies it to `Projectile.damage_multiplier`, so splash and split bolts inherit it.
  - The aim panel shows "+N% DMG" while the aim earns a bonus.
  - The Scientist's base damage went from 24 to 26 to keep her even (later 28: see Knockback).
  - Balance report: first thrower 51%, fighters 46–52%, about 10 turns per match, no knockout by turn 3.
- **Weapons stick in.** `HitFeedback` remembers each projectile's last contact. When the flight ends at that contact, it leaves a `StuckWeapon`: a frozen copy of the art, embedded 7 px along the travel direction. If the contact was a fighter, the copy is parented to that fighter's `Visuals`, so it rides along with knockouts. Bounces, splits and out-of-bounds throws leave nothing. Up to 10 are kept; each is gone 5 s after landing (it fades over its last 0.8 s), and all are cleared at the start of each match.
- **Effects and sounds.** `DustPuff` where throws land on the ground. `ArenaSfx` now synthesizes six cues: throw whoosh, special zap, body thump, headshot "bonk", ground thud, and a four-note fanfare at match end.
- **Blood.** `BloodSplatter` droplets on fighter hits: 10 normally, 18 on headshots, 6 for splash damage.
  - Players can turn it off with the BLOOD: ON/OFF button at the top left of the select screen.
  - `GameSettings` saves the choice to `user://settings.cfg`, which is browser storage on the web, so each device keeps its own.
  - The new effects use their own RNGs, so online play stays in sync whatever each player's setting.

## Knockback and falling off cliffs (Claude Code)

Every hit throws the target, and the wind decides where they tumble. First built as a fixed slide and roll, then remade as a small physics simulation so it looks and feels real.

- **The throw (`Knockback`, pure maths).** TurnManager adds up each target's blows during the shot: momentum is the sum of damage × the throw's travel direction at contact (for splash: away from the burst), plus spin.
  - `launch_velocity(momentum, damage)` sets the launch:
    - sideways: 4.2 px/s per point of damage, along the blow;
    - upward pop: 260 + 7 × damage px/s, less for blows coming down steeply and more for rising ones.
  - `spin_for(zone, damage, side)` turns the body (rad/s per point of damage):
    - head 0.12 (snaps them back hardest);
    - torso 0.08;
    - legs -0.1 (sweeps the feet out, turning the body the other way);
    - splash 0.06;
    - capped at 7.
  - So a solid hit tips them onto their back, and a light one leaves them on their feet.
- **Simulation (`Knockback.simulate`, fixed 1/60 s steps).**
  - In the air: gravity 1500 px/s², and wind up to 1300 px/s² at full strength. The wind outpushes the blow, so a strong wind toward the chasm carries a fighter toward their own edge.
  - Landing faster than 430 px/s bounces, keeping 30% of the speed. Every touchdown keeps 60% of the sideways speed.
  - On the ground they skid: friction 1150 px/s² against 20% of the wind plus the slope's pull. They always stop.
  - Sliding off an edge, or flying out over the chasm below the cliff top, is a fall; the path then follows the drop.
  - Limits: 320 px from their starting spot either way, and at least 260 px from the other fighter (level ground).
  - It returns the whole path, which steps are on the ground, the touchdowns, the resting x, and whether and where they fell.
  - Plain float maths, so both online devices get identical paths. `net_test`: 3 knockbacks, identical spots, 0 corrections.
- **Playback (`Fighter.start_knockback`).** The fighter follows the path exactly and ends on its last point.
  - In the air the body spins about its middle, which sinks toward the ground as it tips over.
  - Touching down tipped past 1 rad, they land lying flat and skid on their back. Otherwise they land on their feet with a squash and lean into the skid.
  - Every touchdown emits `landed(fighter, speed)` and kicks up dust, which `ArenaSfx` turns into a thud scaled by the speed. Skids kick up a dust trail.
  - At rest they get back up (0.5 s), or steady themselves (0.2 s).
  - Over the chasm the fighter's spot stays at cliff-top height, so the camera stays up, and only the picture drops, fading into the mist. Then they drop from the sky back onto their starting spot (`returned`) and TurnManager takes `FALL_DAMAGE` (20 HP), reported as `fighter_hit(target, null, 20, "fall")`. Effects: FELL OFF!, a falling whistle, and "-20".
- **Knockouts.** The launch is 2.2× faster (at least 300 px/s) with 1.5× the pop (at most 680 px/s), landing within 240 px. The loser flies about one turn of a spin, bounces, and stays lying (`is_lying`), or goes over the edge and stays gone. The match ends only once they land.
- **Turn flow, camera, online and rematches.**
  - RESOLVING waits for `fighters_settled()`.
  - `FollowCamera.overview_fit_zoom()` keeps both fighters in view.
  - `sync` carries positions and is applied once the receiving device reaches TURN_END.
  - `Arena.build_terrain()` puts everyone back on `spawn_x` with `place_at_home`.
- **Balance (576 CPU matches).**
  - The Scientist's base damage went from 26 to 28: she fell to 43% once knockback became physical.
  - Now: first thrower 47%; fighters 48–52%; no knockout by turn 3; 0.55 falls per match, 23 of which finished someone off.
- **Tests.**
  - The systems suite covers:
    - the launch: along the blow, popping up, a steep lob driving them low;
    - spin by zone;
    - knockout launch;
    - determinism;
    - flying up and skidding to rest;
    - wind with and against the blow;
    - bounces and limits;
    - flying off the edge, sliding off it, or staying on the cliff;
    - level ground.
  - The gameplay suite plays it live:
    - thrown along the simulated path, then gets back up;
    - blown toward the edge in a strong wind;
    - a harder hit carries them over the edge, where only the picture falls (the camera stays up), and they come back home 20 HP down;
    - the next turn waits;
    - a knockout flies back and stays lying;
    - the camera fit;
    - a rematch reset.

## Character select upgrade

The select screen is laid out like a fighting-game face-off:

- **Backdrop.** Player 1's orange half and Player 2's blue half meet at a white slash, with speed lines rushing toward the middle.
- **Showcases (`scripts/ui/fighter_showcase.gd`).** One slanted panel per player. Each shows:
  - the fighter standing large on a pedestal in front of turning light rays, facing the other player across the VS badge, idling, with their weapon turning over in the hand;
  - the name, tagline, weapon and special, and a description (the tagline and description are hidden on phones);
  - HEALTH / POWER / RANGE bars, five pips each, which refill when the pick changes;
  - the Human / CPU switch.

  The picking player's panel is bright, with a glowing outline and a pulsing PICKING tag. Online, the tags read YOU and OTHER DEVICE.
- **Ratings (`scripts/ui/fighter_stats.gd`).** Worked out from each fighter's own numbers (max HP, base damage with a bonus for Triple Split, and launch speed / √gravity), so they stay true after balance changes.
- **VS badge (`scripts/ui/vs_badge.gd`).** A turning comic starburst that beats, and jumps on each pick.
- **Roster cards (`scripts/ui/fighter_card.gd`).** Chest-up portraits on striped panels in each fighter's colour, with a name ribbon.
  - Picked cards get P1 / P2 badges and a pulsing border.
  - Cards lift when hovered or focused, and a ghost badge shows who the next pick goes to.
  - Online, the other player's fighter is dimmed.
- **Sounds (`scripts/fx/ui_sfx.gd`).** Synthesized: a hover tick, a pick pop, a switch blip and a FIGHT whoosh-boom.
- **FIGHT!** The button beats. Pressing it plays `SelectSplash` (1.25 s): the two picks slam in from either side, VS lands, and the screen fades to the arena sky. Then the arena loads. Online, both devices play it on `start`.


## Health bars and the win sequence

- **Health bars (`scripts/ui/health_bar.gd`).** `HealthBar` extends `ProgressBar` and draws itself, so code that sets `value` keeps working. It is used over each fighter's head and on the HUD plates.
  - The bar is an ink capsule with a glossy fill. The fill is green, turns yellow and then red, and pulses below 35%.
  - Notches mark every 25 HP.
  - A hit flashes the fill and leaves a pale damage trail, which waits 0.45 s and then drains away.
- **Win sequence (`scripts/ui/victory_overlay.gd`, replacing the old result panel; still named `ResultLayer`).**
  1. **KO** Cinema bars slide in, the screen flashes white, and "KO!" slams down and shakes. "DOUBLE KO!" on a draw.
     - At the same moment the camera zooms in on the winner (`FollowCamera.winner_zoom`, cleared on `match_started`).
     - The winner celebrates (`Fighter.celebrate()`): hops, sways and fist-pumps with the nameplate hidden. This stops at the next match or rematch.
  2. **Victory card (from 1.15 s).**
     - The screen dims behind turning rays in the winner's colour, and confetti rains down.
     - The card pops up with a VICTORY! ribbon, the winner cheering on a pedestal, "<NAME> WINS!", and their remaining HP (or FLAWLESS VICTORY!).
     - Then the Rematch and Change Fighters buttons fade in.

## Name and the two-devices screen

- **Name.** The game is now **Beanie Masters**: `config/name`, the web page title, the home-screen title, the workflow name and the console prints. The internal PeerJS id prefix stays `arcclash-`, so cached older clients can still find hosts.
- **Logo (`scripts/ui/game_logo.gd`).** "BEANIE" in white and "MASTERS" in gold, with thick ink outlines, between two bobbing beanies (orange for P1, blue for P2). It is shown on the select and lobby screens.
- **Shared backdrop.** `CartoonStyle.draw_versus_backdrop()` draws the orange-vs-blue split with speed lines. Both menus use it.
- **Two-devices lobby (`scripts/main/online_lobby.gd`).** It is restyled to match the select screen.
  - **Menu:** two big HOST / JOIN cards in the player colours. They have animated icons (a phone sending waves, a keypad) and lift on hover.
  - **Hosting:** a slanted orange panel with the code in four digit tiles. The tiles shimmer until the code arrives, then pop in. A spinner shows next to the status.
  - **Joining:** a slanted blue panel with the four digit tiles (the next one glows and blinks) and a chunky keypad whose keys press down.
  - Sounds come from `UiSfx`, and BACK / CANCEL sit bottom-left.

## Special damage, maps and bot difficulty

- **Specials hit harder.** `WeaponSpecial.activate()` multiplies the throw's `damage_multiplier` by `get_damage_bonus()` before the special runs, so split bolts and shockwave splash inherit the bonus.
  - Vertical Drop and Dash Boost (the Scientist): ×1.5.
  - Triple Split and Shockwave Bounce: ×1.3 (the default).
  - A "POWER +N%" callout appears where the special fires.
- **Maps (`scripts/fx/map_theme.gd`).** Five looks: Sunny Peaks, Desert Sunset, Frozen Peaks, Moonlit Night and Lava Land.
  - Each one is a palette for the sky gradient, clouds, peaks, tree line, cliffs and chasm haze, plus a tree style (pine, cactus, snowy pine, dead tree).
  - Each one also has a sky extra (`scripts/fx/sky_decor.gd`): a setting sun, stars and moon, falling snow, or rising embers.
  - Only the picture changes; terrain, wind and physics are identical.
  - `Arena.apply_map_theme()` repaints the scene. Its `map_theme` export, or `MatchSetup.map_theme`, picks the look.
- **Select screen.** It has a MAP button (cycles the maps, then Random) and a BOTS button (Easy / Normal / Hard). Both are saved on the device in `GameSettings`.
  - `commit_selection()` resolves Random and stages `MatchSetup.map_theme` and `MatchSetup.ai_difficulty`. The arena calls `TurnManager.set_ai_difficulty()`.
  - Online, the host's map choice goes in the `start` message, and the guest's MAP button reads "HOST PICKS". BOTS is hidden online.

## Rounder fighters and the slow-motion finisher

- **Rounder art (`FighterArt`).**
  - Every shape is drawn through `_patch(points, fill, smooth)`. This rounds the corners with Chaikin corner cutting, three rounds by default; the lightning bolt keeps sharp corners.
  - The body is a rounded bean and the legs are two separate columns; both are shaded with a lighter left side and a darker right side (`_shade`).
  - Shoes have a shine, and sleeves have a round shoulder and elbow.
- **Finishing blow in slow motion (`scripts/fx/finisher_slow_motion.gd`, added by the arena).**
  - While a throw is in the air, each frame looks 0.42 s ahead along its exact ballistic path, stopping at the ground.
  - If that path will hit an opponent (`zone_at` uses the real hitbox shapes) for at least their remaining HP, `Engine.time_scale` eases to 0.2. The camera leans in (`FollowCamera.zoom_boost`) and the screen edges darken.
  - After the knockout hit it holds for 0.45 s of real time, then eases back over 0.4 s. A throw that ends without the knockout also eases out, and there is a 2.6 s safety limit. Speed resets on `match_started` and when leaving the arena.
  - Flights are exact ballistic formulas and knockback is precomputed, so the slower clock does not change where anything lands; online play stays in sync.

## Random pick and achievements

- **RANDOM card (`scripts/ui/random_card.gd`).** A purple "?" tile at the end of the roster.
  - `CharacterSelect.pick_random()` chooses a fighter for whoever is picking (online: your own slot). It never takes the other player's fighter, and tries not to repeat the current one.
  - The showcase shuffles through the roster like a slot machine (about 0.9 s, ticking) before the pick lands. Other picks wait while it shuffles.
- **Achievements (`scripts/systems/achievements.gd`).** Twelve achievements, saved on the device in `user://achievements.cfg`:
  - First Victory, Headhunter, Power Play, Big Hitter (60+ in one hit), Sky Diver, Flawless, Comeback Kid (10% HP or less), Bot Basher (beat Hard), Long Distance (win online);
  - goal achievements with progress keys: Master of All (win with each fighter), Globetrotter (play every map), Veteran (10 wins).
  - The helper that re-reads the file is named `reread()`, not `reload()`: on a script class `reload()` is Godot's own Script method, which reloads the script and resets its static variables. `GameSettings` was renamed the same way.
- **Tracker (`scripts/systems/achievement_tracker.gd`, added by the arena).** Only this device's human players earn achievements (not CPUs, and not the other device online).
  - New unlocks queue `AchievementToast` banners: they drop in at the top with a trophy and a shine, and run in real time even during slow motion.
- **Trophy button.** It sits top-left on the select screen, beside BLOOD, and shows the unlocked count. It opens `AchievementsPanel`: a 3×4 grid of trophies (gold when earned), with progress bars for the goal achievements.
- **Tests** set `Achievements.path` to `user://test_achievements.cfg`, so they never touch a player's own file.

## All-time stats

- **`PlayerStats` (`scripts/systems/player_stats.gd`).** Saved in `user://stats.cfg`.
  - Counters: matches, wins, losses, draws, throws, throws that hit, headshots, damage dealt, biggest hit, specials used, cliff knockoffs, current and best win streak, and real seconds played. There are also per-fighter `played:<id>` and `won:<id>` counts.
  - The re-read helper is `reread()` (see the `reload()` note above).
- **Recording.** `AchievementTracker` records the stats for this device's human players only.
  - A throw counts as a hit once, even if split bolts hit twice.
  - Time is real time, even in slow motion.
  - The match result and time are saved at `match_over`, or on leaving the arena mid-match.
- **STATS tab.** The trophy button's panel has two tabs: ACHIEVEMENTS n/12 and ALL-TIME STATS.
  - The stats tab has 15 tiles (adding win rate, accuracy, streak now and favorite fighter) and a row with each fighter's face and their played / won record.
- **Trophy button.** It is wider, and the count (e.g. "4/12") sits clear of the trophy.
- **Tests** use `user://test_stats.cfg`.

## Smoother return from a fall

The fighter now comes back in four steps (`Fighter._play_return`):
1. A 0.25 s beat with nobody there.
2. They fade in 420 px above their spot and glide down over 0.95 s. The glide eases in and out, with a gentle sway, arms out and a slight stretch.
3. A shadow grows on the spot as they get closer.
4. A soft landing (`returned` fires here, with the 20 HP fall damage and the dust) that squashes, stretches a little and wobbles to rest over 0.45 s.

## Splat landing after a fall

The return now ends in a cartoon splat (`Fighter._play_return`, `splat_scale`, `splat_hop`):
1. After the fade-in they fall faster and faster (0.8 s), arms up and stretching.
2. On touchdown they flatten in 0.07 s into a pancake (160% wide, 30% tall). HitFeedback shows "SPLAT!", a big dust burst and a camera punch; the 20 HP fall damage applies here.
3. The pancake quivers for about half a second under three circling dizzy stars.
4. They pop back up tall with a 22 px hop, then wobble back to normal (1.15 s for the whole splat).


## Traced hitboxes

- **Outlines from the art.** The head, body and legs hitboxes used to be a circle and two rectangles. Each is now a `CollisionPolygon2D` traced from `FighterArt`, mirrored with facing:
  - `head_outline()` is the 54×68 photo oval;
  - `body_outline()` is the rounded body (`TORSO_POINTS`, shared with the drawing);
  - `legs_outline()` covers both legs and the shoes.

  The head hitbox centre moved to (0, -112).
- **The arm.** An `ArmHitbox` (zone "limb") is created in code and rebuilt when the arm moves more than 0.04 rad (`FighterArt.arm_outline`).
- **Choosing the zone.** `Fighter.zone_at(point, radius)` picks the outline the ball actually touches (0 inside, else the distance to the nearest edge). Where outlines overlap, the earlier one wins: head, then body, then legs, then arm. `Projectile._classify` uses it, so the hit centre no longer decides the zone, and `FinisherSlowMotion.zone_at` defers to it.
- **Splash.** Shockwave falloff still measures to the hitbox centres (unchanged, to keep splash balance).
- **Balance.** With accurate heads the Scientist's headshot rate rose and she won 60%, so her damage went from 28 to 26.
  - 576 CPU matches after the change: Scientist 54%, Electric Master 50%, Beanie Master 49%, Beanie Expert 47%; whoever goes first wins 54%.

## Hat Expert (unlockable fighter)

- **Fighter.** `resources/roster/hat_expert.tres` is roster index 4 (`MatchSetup.HAT_EXPERT`), after the four starters (`MatchSetup.STARTERS`).
  - His face (`resources/faces/hat_expert.png`) comes from the user's selfie, un-mirrored so the cap's lettering reads correctly, and cropped to the 256×320 oval.
  - Costume: a dark zip hoodie (`FighterArt` "hat_expert").
  - 140 HP. Weapon: Rubber Duck, 30 damage, drawn as a duck in a blue suit, red tie and red cap (`WeaponArt._draw_duck`).
- **Special: Hat Trick (`HatTrickSpecial`, `SpecialType.HAT_TRICK`).** The tap makes the duck hop back up (`hop_velocity`: keeps 80% of its forward speed, rises at 560 px/s × special_power) for a second arc, and plays a synthesized quack (`ArenaSfx.Cue.QUACK`). It gets the usual ×1.3 special damage bonus.
  - The CPU (`AIController._plan_hat_trick`) aims short of the target and searches tap times for a hop that reaches the head with a clear path.
- **Unlock.** `MatchSetup.is_unlocked(index)` is true for the starters, and for Hat Expert once `Achievements.all_unlocked()`.
  - While locked, his card is a dark silhouette with a padlock and a "LOCKED" ribbon. Tapping it explains how to unlock him. `assign_roster_index` and RANDOM skip him, and the stats tab hides him.
  - The tracker queues a "NEW FIGHTER UNLOCKED – Hat Expert" toast with the last achievement.
  - Master of All counts only the four starters.
- **Balance.** 480 CPU matches across all five fighters: Hat Expert 46% at 30 damage / 140 HP (24 damage / 130 HP gave 24%). The starters keep the four-fighter balance measured above.

## Slow-motion reliability and weapon sounds

- **Finisher look-ahead fixes (`FinisherSlowMotion`).**
  - Hitboxes are checked before the ground, so knockouts aimed at the feet count.
  - Steps are at most 5 px, so fast throws cannot skip a thin part like the arm.
  - Damage is added up per fighter over every throw in the air, so split bolts that knock someone out together count.
  - An armed snowflake's shockwave splash is predicted.
  - A dash's gravity pause ends at the right moment.
  - The look-ahead is 0.5 s.
  - A cheap distance test skips the exact outline check away from fighters.
- **Sounds (`ArenaSfx`, 16 synthesized cues plus a wind loop).**
  - Each weapon has its own voice:
    - Scientist: dash rocket burst and clone "boing";
    - Electric Master: crackling zap for the split and bolt hits;
    - Beanie Expert: icy shimmer on the throw, ice chime when armed, glass-like ice shatter on impacts (louder when the shockwave bursts);
    - Beanie Master: falling whistle for the drop and a soft woolly thump;
    - Hat Expert: a quack on hits and the Hat Trick, a rubber squeak off the ground.
  - Body hits are punchier, the throw whoosh is band-passed, and the headshot bonk is brighter.
  - **Wind:** a seamless 3 s loop of filtered noise with gusts. Its volume and pitch follow |wind level| / levels, it is silent in calm air, and a slow real-time swell keeps it from sounding like a steady hiss.
- **Hits sound like the weapon.** When someone is hit, `ArenaSfx._on_hit` plays the attacker's weapon sound (`hit_cue_for`: clone boing, zap, ice shatter, woolly thump, quack) 1.5 dB louder, or 3 dB on a headshot. The body thump or headshot bonk plays 7 dB quieter underneath. This covers direct hits, split bolts and shockwave splash; `_on_impact` now only voices ground impacts.


## Players (sign-in), backups and safer saving

- **Why progress gets lost.** Progress lives in the browser's storage for the site. It is lost by clearing site data, by private tabs, by switching browsers or between the iPhone home-screen app and Safari, and by Safari deleting a site's storage after about 7 days without a visit.
- **Players (`scripts/systems/profiles.gd`, `user://profiles.cfg`).** "Who's playing?": each player has a name (up to 12 letters), a face (a starter's photo), and their own achievements and stats files (`user://profile_<id>_achievements.cfg` / `_stats.cfg`).
  - The device remembers who signed in last; `Profiles.apply()` in the select screen's `_ready` points `Achievements.path` and `PlayerStats.path` at them.
  - The first player adopts any progress saved before sign-in existed.
  - `Profiles.enabled = false` in tests, and tests use their own `path` / `file_prefix`.
- **UI (`scripts/ui/profile_panel.gd`).** It opens by itself the first time (it cannot be closed until someone signs in). It has player tiles (tap to sign in), NEW PLAYER (name and face), REMOVE (tap twice), and on the web SAVE BACKUP / LOAD BACKUP.
  - The select screen's top-left now reads: a blood-drop toggle, the player button (face and name), and the trophy button.
- **Backups.** `Profiles.export_backup()` is JSON (`format: beanie-masters-backup`) with the name, face, `Achievements.snapshot()` and `PlayerStats.snapshot()`.
  - `import_backup()` restores over the same-named player, or as a new one. It merges: earned stays earned, and counters keep the larger value.
  - On the web the backup is downloaded as a file and loaded back through a file picker (`WebStorage.download_text` / `pick_text_file`).
- **Safer saving (`scripts/systems/web_storage.gd`).** All settings, profile, achievement and stats saves go through `WebStorage.save_config` / `load_config`.
  - On the web each save is also copied to localStorage, and a missing file is restored from that copy.
  - The game asks for persistent storage (`navigator.storage.persist()`) at start-up.

## Online accounts (username and password)

- **Off until configured.** `Cloud` (autoload, `scripts/systems/cloud/cloud_save.gd`) uses a Supabase project set in `scripts/systems/cloud/cloud_config.gd`. Empty values keep it switched off.
  - Parent setup steps: `docs/ONLINE_ACCOUNTS_SETUP.md`.
- **Accounts.** Supabase auth with email/password, where the username becomes `username@players.beaniemasters.example.com` (Confirm email turned off).
  - Usernames are 3–16 characters (letters, numbers, `_`); passwords are 6+ characters.
  - A local player stores only the account name and a refresh token, never the password.
- **Data.** Each account's own user metadata, `progress` = {name, avatar, data (a backup)}. It is read from the session's user on sign-in and refresh, and written with `PUT /auth/v1/user`. Only that account can read or change it, and no table or SQL is needed. The first version used a `progress` table, which needed SQL that was hard to paste on a phone.
- **Project.** `https://jhakxxwazfxosxietvyg.supabase.co` with a publishable key (`sb_publishable_…`). The key goes in `apikey`, and `Authorization` carries only a signed-in user's token. Confirm email is off. Checked against the real project with the same requests: sign-up, save, wrong password, sign-in restore and refresh.
- **Sync.** Every save first pulls the online copy and merges it (earned stays earned, counters keep the larger value), then upserts. Sign-in pulls and merges into a local player with that username (made if needed).
  - Saves happen after each match (`AchievementTracker`), when the select screen opens, and when signing in or creating an account.
- **UI.** The ProfilePanel shows CREATE ACCOUNT / SIGN IN for an unlinked player, "ONLINE ACCOUNT: name – saves automatically" with SIGN OUT ONLINE for a linked one, and SIGN IN ONLINE on the first screen.
- **Tests.** `tests/cloud_test.gd` runs against `tests/cloud_mock_server.py` (13 checks: sign-up, duplicate, wrong password, push, new-device restore, two-device merge, sign-out).

## Typing on phones (NativeForm)

- **Why.** The web export has `html/experimental_virtual_keyboard=false`, and Godot's own web text boxes do not reliably bring up a phone keyboard (and iPhone zooms in on small inputs). So signing in on a phone looked broken.
- **Fix: `NativeForm` (`scripts/systems/native_form.gd`).** On web plus touch (`NativeForm.wanted()`), the account form (username, password, confirm) and the new player's name open a game-styled HTML card at the top of the screen with real `<input>`s.
  - Inputs use 18 px text, so iPhone does not zoom, and have proper autocomplete hints, so password managers work.
  - Submit and Back return the values (or null) to a Godot callback. The card then removes itself and refocuses the canvas.
  - Desktop keeps Godot's own text boxes.

## Sign-in screen polish

- **Card.** `ProfilePanel` now matches the menus:
  - a striped navy card with a glowing gold border (like the victory card);
  - the title on a slanted ink ribbon with a gold edge ("WHO'S PLAYING?", "NEW PLAYER", "CREATE ACCOUNT", "SIGN IN ONLINE");
  - a round red close button.
- **Player cards (`ProfileTile`).** They are drawn like roster cards: the player's face on a striped panel in their fighter's colour, the name on an ink ribbon, and a lift on hover.
  - The signed-in player gets a pulsing gold border and a check badge.
  - NEW PLAYER is a dashed gold outline with a big plus.
- **Groups.** Backup and Online account sit in tinted boxes with heading tabs (`_section`).
- **Buttons and fields.** Buttons are chunky and press into a thick ink edge, like the lobby keypad. Text boxes have a thick ink bottom edge that turns gold while typing.
- **Face picker.** Round fighter photos (`FaceButton`), gold with a check when chosen.
- **Phone card.** The `NativeForm` card has the same look: stripes, a glowing gold border, a slanted ribbon title, and chunky buttons that press down.
- **Fix.** Reopening the panel right after one closes no longer finds the closing one.

## Pause menu

- **Pause button (`scripts/ui/pause_menu.gd`).** A round pause button sits under the left health panel. The arena adds it to the HUD, and it is hidden once the match is over (the victory card has its own buttons). Escape toggles it.
- **Offline (CPU, or two players on one device).** `get_tree().paused`, with RESUME, RESTART (`arena.rematch()`) and CHANGE FIGHTERS (`arena.leave_to_select()`). The menu uses `PROCESS_MODE_ALWAYS`, and the finisher slow motion waits while paused.
- **Online.** Nothing pauses. The menu explains that both players must agree and offers ASK TO CHANGE FIGHTERS, which sends `{"t": "change_ask"}`.
  - The other device pops up "CHANGE FIGHTERS?" with KEEP PLAYING (`{"t": "change_reply", "ok": false}`) or AGREE, which sends the existing `to_select` and takes both to character select.
  - CANCEL withdraws an ask, and two asks crossing count as agreeing.
  - Arena `_on_net_control` routes the messages to the menu.
- **Tests.** gameplay checks pause/resume and the online ask, agree and decline with a stand-in arena (`tests/fake_online_arena.gd`). net_test sends an ask and a decline between two real loopback devices.

## Polish pass: one menu style everywhere

- **`GameUI` (`scripts/ui/game_ui.gd`).** Shared menu pieces: `card()` / `card_style()` (striped navy, glowing gold border), `ribbon()` (title on a slanted ink ribbon), `close_button()` (round red X), and `chunky_button()` / `style_chunky()` (buttons that press into a thick ink edge).
- **Moved onto it.**
  - `NoticeOverlay`: one-button messages such as the locked-fighter notice and "the other player left".
  - The achievements and stats panel: round close button and chunky tabs.
  - The victory card: navy card glowing in the winner's colour, a gold-edged ribbon, and chunky uppercase REMATCH / CHANGE FIGHTERS buttons.

  These were the last screens in the old white or flat style.
- **Fix.** The online pause menu clears a waiting "change fighters" request when a new match or rematch starts.

## Sound sweep: immersion

- **`GameAudio` (autoload, `scripts/systems/game_audio.gd`).**
  - **Menu music (chill hangout):** a lo-fi loop (84 bpm, swung, 8 bars, 22.9 s) on the select and lobby screens, faded out in the arena.
    - Chords: Dm9, G13, Cmaj9, Am9 on an electric piano (sines with a bell-like attack and a slow tremolo).
    - Rhythm: a round bass on the root with the fifth on the swung "and" of three, a soft boom-bap kick, a muffled snare on 2 and 4, and swung hats.
    - Texture: a breathy tune in the second half, vinyl hiss and crackle, and a warm low-pass over everything.
    - Shipped as a baked file (`resources/audio/menu_loop.wav`, compressed with QOA on import), so it plays the moment the game opens. Made on the fly, it took several seconds on phones, and players who picked fighters quickly never heard it on their first visit. The recipe is `MenuMusic`: edit it, then re-bake with `godot --headless -s tools/bake_menu_music.gd`.
    - Web sound unlock: a head script in `export_presets.cfg` resumes the page's audio on the first tap anywhere, including the HTML sign-in card. `GameAudio` only starts the music once audio is running, and starts it afresh whenever a phone suspends audio and resumes it.
  - **No extra audio buses.** Adding a "Music" bus at runtime silenced all sound in the web build. Music muting is now done on the music player (`music_allowed()`), and "all off" mutes the Master bus. A test checks `AudioServer.bus_count == 1`. `tools/live_audio_probe.js` in the session scratchpad measured the web output: the old build peaked at 0.93, the broken one at 0, and the fixed one at 0.76.
  - **Button clicks:** a soft click for every button press, unless the screen played its own UiSfx cue in that frame (`UiSfx.last_frame`), so nothing doubles.
  - **Sound setting:** `GameSettings.sound_level` (2 = all on, 1 = music off, 0 = all off). The speaker button (`GameUI.sound_button`) cycles it; it sits top-right on the select screen (left of FULL SCREEN) and in the pause menu.
- **`ArenaSfx` additions.**
  - Each map has a seamless 4 s ambience loop (`synthesize_ambience`), started on `match_started`: birds over a breeze (Sunny Peaks), a dry breeze (Desert), a snowy hush (Frozen), crickets (Night), and a rumble with crackles (Lava).
  - Throw pitch and volume follow throw speed. Hit volume and pitch follow damage.
  - TURN: a two-note chime when a local human's turn starts.
  - SLOW: a swoosh when the finisher slow motion starts, with `AudioServer.playback_speed_scale` down to 0.6 at the slowest (reset on exit).
  - SPARKLE: a pop and bells when the victory card appears.

## Planted feet and new shoes

- **No more floating.** Fighters looked like they hovered for three reasons, all fixed:
  - **Idle bob:** the idle animation lifted the whole body, feet included, 2 px. It is now a slight breathing stretch up from the feet, so the feet stay on the ground.
  - **Grass edge:** the grass started exactly at the ground line, so soles balanced on its top edge. The grass top and its light lip now stand `GRASS_RISE` (4 px) above the ground line, so shoes sink into it. Collisions are unchanged.
  - **Slopes:** on a slope the downhill foot dangled. Each leg now reaches down (up to `MAX_FOOT_DROP`, 9 px) to the ground under its own shoe (`Fighter._foot_drops`, `FighterArt.foot_drop`).
- **Contact shadows:** soft shadows sit under each shoe while a fighter stands (`FighterArt.grounded`).
- **Shoes per fighter** (`FighterArt._draw_shoes`):
  - Beanie Master: glossy black captain's boots with a stacked heel and a gold buckle.
  - Scientist: white lab sneakers with green stripes.
  - Electric Master: dark tech runners with a glowing cyan sole and a lightning bolt.
  - Beanie Expert: light-blue skate shoes on a thick gum sole.
  - Hat Expert: red high-tops with white soles, toe caps, an ankle patch and laces.
- **Tests:** idle feet never lift; on a slope the downhill foot steps down for either facing.

## Sharper graphics

- **Why things looked low-resolution:** the game already draws at the screen's full resolution (a 3x phone gets a 2532x1170 canvas), but its edges were rough:
  - Godot fills shapes without antialiasing, so scenery, terrain and weapon fills had stair-stepped edges. 2D MSAA has no effect in the Compatibility renderer the web build uses (tested).
  - Godot's antialiased lines and circles blur by about one drawing unit. At 6x that is 6 of a 2.6-wide outline's 16 px, and wherever the camera or a menu draws things large, outlines go soft.
- **`Smooth`** (`scripts/fx/smooth.gd`) fixes both:
  - `fill` and `circle` feather each edge with an antialiased outline about one screen pixel wide (`edge_width` reads the drawing's real scale).
  - `stroke`, `ring` and `arc` turn a line into its own outline shape (`Geometry2D.offset_polyline`/`offset_polygon`) and fill that, so it stays crisp at any zoom. Rings are filled as two halves, so neither half has a hole.
  - See-through shapes keep the old drawing: an extra edge would show as a darker ring on them.
  - Measured at 6x: edges went from 3-6 px of blur to 1 px.
- **Where it is used:** every filled shape in the scenery, weapons, fighters and menus, and every outline, circle and arc in the fighters and weapons.
- **Cost:** a fighter redraw takes 0.35 ms instead of 0.1 ms. Only the fighter who is aiming redraws each frame.
- **Weapon detail:**
  - The electric orb has a glow, a shaded core, a shine, an outlined bolt and sparks.
  - The snowflake has crystal veins, diamond tips, an inner hexagon and a sparkle.
  - The beanie has knit stitches, shading, a ribbed cuff with highlights and a fluffy pom-pom.
  - The rocket ball has shading and a lit window.
  - Curves use more points.

## Secret boss: Top Dog

- **Unlocking:**
  - Earning every achievement opens **boss mode**, alongside Hat Expert. A "SECRET UNLOCKED: Boss Mode" toast follows his.
  - A fiery **BOSS** button then appears on the select screen (offline only).
- **The boss fight** (`Arena.boss_mode`):
  - Player One, a human with their own pick, fights Top Dog on the volcano.
  - **Terrain** (`TerrainGenerator.generate_boss`): the boss stands in the middle, on a rock pillar rising out of the lava. It is higher than the challenger's cliff, with chasms on both sides.
  - **The boss himself:** 1.4x as big (his hitboxes scale with him) with a pulsing fiery aura (`BossAura`). He has 10x the challenger's max HP (1400 vs a 140 HP fighter) and is heavy (`knockback_scale` 0.3).
  - **His aim** (`AIProfile.create_boss`): wild, 17 degrees and 18% power error, and it never zeroes in. He never uses Bone Rain.
  - **His damage:** every hit he lands takes 25% of the challenger's max HP, wherever it lands (`Fighter.boss_hit_share` and `DamageCalculator.direct_hit_damage`). The slow-motion finisher uses the same rule.
  - The challenger always throws first, with no head start for anyone.
  - **Balance** (`tests/boss_report.gd`, 30 matches): a Normal CPU standing in for the player wins 47%. Matches last about 40 turns, and the boss lands 17% of his throws.
- **Beating him** (`Achievements.mark_boss_beaten`):
  - Unlocks **Top Dog** as a playable fighter (roster 5) and shows a "BOSS DEFEATED! NEW FIGHTER" toast.
  - It is stored with the achievement progress, so backups and online accounts carry it. Until then his card is locked and RANDOM skips him.
- **Top Dog the fighter** (`resources/roster/top_dog.tres`):
  - **Stats:** a tiny bit better than Hat Expert, 145 HP and 31 damage (vs 140 / 30).
  - **Look:** his photo face is a 512x640 oval for sharpness. He has dark shaggy fur with tufts, the white chest patch from his photo, a blue collar and tag, furry legs and paws.
  - **Weapon:** a Bone. Its special is **Bone Rain** (`BoneRainSpecial`): tap mid-air and, with a bark, it bursts into three mini bones (65% damage each) that spread out, pop up and rain down. The CPU plans it like a vertical drop.
  - **Sounds:** a two-bark "woof!" for the special, and a hollow wooden clack when a bone hits.
- **Tests:**
  - 20 boss-mode checks: stats, unlocks, terrain, damage rule, weight, and backup restore.
  - The flock test now stops new flocks before checking that birds clear.
  - The knockback fall test reads health at the moment of the fall (the CPU sometimes threw again before the check).

## Roster in one or two rows

- A toggle in the select screen's top bar (next to the trophy) switches the roster between one row of tall cards and **two rows of wide name tags**: the face on the left and the name beside it.
- In two rows, the four starters are on top; Hat Expert, Top Dog and RANDOM are below, with an empty end so every tag keeps the same width.
- Two rows of tags take exactly the same height as one row of cards, so the face-off panels keep their full size and nothing overlaps.
- P1 / P2 badges sit at the tag's right end, with room kept for them. Locked fighters show a padlock over the face.
- The choice is saved on the device (`GameSettings.roster_rows`, `[ui] roster_rows`). The toggle's icon shows the layout you switch to.

## Brain Freeze (replaces Long Distance)

- **The swap:** the "Long Distance" achievement (win a match on two devices) is gone. **Brain Freeze** takes its slot, so there are still 12.
- **Old saves:** `Achievements._ensure_loaded` drops ids that no longer exist, so an old Long Distance no longer counts toward the total. Players who had all 12 that way earn Brain Freeze to complete the set again.
- **How it works:** tap the "BEANIE MASTERS" title on the select screen five times, each within 1.5 s of the last. The title squashes a little on each tap.
- **The fake crash** (`CharacterSelect.freeze`): the game "freezes" for 2.2 s.
  - A still picture of the screen covers everything and eats every click.
  - The music stops dead (`GameAudio.music_frozen` pauses it in place) and a stuck-audio stutter plays (`UiSfx.Cue.FREEZE`: the same 60 ms scrap of buzz repeating, then cut).
  - At the end, the picture shakes for 0.3 s and the game comes back to life. The music picks up where it stopped.
- **The unlock:** the first time, Brain Freeze is earned with a toast. If that completes the set, Hat Expert and Boss Mode are announced too, and their card and button unlock on the spot. Later tries still freeze, just without a new award.

## Boss mini clones and the new Bone Rain

- **Mini clones** (`Arena.summon_minions`):
  - **When:** every 300 HP the boss loses (falls included), checked once the shot is over, three mini clones of him (0.6x size) pop up on his pillar, in front of him, with a bark.
  - **Their stats:** each has 1 HP, so any hit finishes it, and every hit it lands does a flat 15 (`Fighter.fixed_hit_damage`).
  - **Their look:** no name or health bar is shown. A beaten clone fades and leaves the field at the next turn. A later wave brings fallen clones back (never more than three).
- **Sides** (`Fighter.team`, `is_ally`, `is_minion`):
  - Clones and boss never target each other (`AIController.choose_target`), and throws pass through allies (`Projectile._build_exclusions`).
  - The match ends when the challenger or the boss is beaten; clones do not keep it going.
  - The slow-motion finisher skips clones. `TurnManager.add_fighter` brings clones into a running match.
- **Turns** (`TurnManager.turn_picker`, `Arena._pick_boss_mode_turn`): the challenger and the boss's side alternate. The boss's side swaps between the boss and the next living clone: boss, clone 1, boss, clone 2...
- **Aim:**
  - Clones (`AIProfile.create_minion`, 5.5 degrees, no zeroing in) land about half to two thirds of their throws.
  - The boss's aim went wilder (34 degrees / 32% power), so he lands about one in ten.
  - The pillar top is wider (half-width 125) to fit the clones.
- **Balance** (`tests/boss_report.gd`, 40 matches, Normal CPU challenger): it wins 45% in about 52 turns. Per match: about 3 clone waves with about 9 clones knocked out, and the challenger takes about 54 damage from clones and 67 from the boss.
- **Bone Rain, reworked** (`BoneRainSpecial`): tap mid-air and the bone drops straight down (no sideways speed, no wind), then duplicates.
  - Two copies fan out to either side as they fall, three bones in all.
  - The middle bone hits with the full special bonus; each copy deals half of that.
  - The CPU plans it like a vertical drop.

## Expert bots: the mini boss

- **The setting:** BOTS now cycles Easy, Normal, Hard, **Expert** (purple), then back to Easy.
- **The mini boss** (`Arena.make_mini_boss`): when a CPU fights a human on Expert, the CPU's fighter, whichever character it is, becomes a **mini boss**. The human's fighter stays normal, and CPU vs CPU stays an ordinary match.
  - 250 HP (no head start on top).
  - 1.5x size, with hitboxes that grow with it.
  - The fiery `BossAura`.
  - It stays a mini boss on a rematch.
- **Aim** (`AIProfile.Difficulty.EXPERT`): between Normal and Hard (1.7 degrees). The extra health and size are the threat.
- **Simulated over 40 matches each:** a Normal CPU challenger wins 8% against the mini boss (about 7 turns) and 15% against a plain Hard bot. With Hard's aim the mini boss was unbeatable (0%); with Normal's it was 18%.
- **Achievements:** no achievement needs Expert. Beating it counts for Bot Basher, like Hard (`ai_difficulty >= HARD`).

## Smoother select screen (cached pictures)

- **The problem:** the spinning weapons on the select screen looked choppy because the screen was slow. It took about 3,600 draw calls a frame, mostly from the crisp outlines on every fighter, and the showcase fighters redrew completely every frame as their arms wound up.
- **The arm on its own layer:** `FighterArt` draws the throwing arm on a child layer (`ShoulderLayer`, `_draw_arm`). Turning it is now a rotation, not a full redraw of about 4 ms. This also helps the aiming fighter in the arena.
- **Cached pictures** (`ArtSnapshot`): a drawing is rendered once into an off-screen viewport at its on-screen size and shown as one sprite. It re-renders only when the size changes by more than 6%. Used for:
  - the roster card portraits (`FighterCard`, its own viewport);
  - the showcase bodies (`show_arm = false`, with a live arm layer over the picture);
  - the title's beanies.
- **Result:**
  - Draw calls went from 3,613 to 1,077 a frame (1,188 before the crisp edges).
  - Frame time on the test machine went from 69 to 45 ms. The test browser (software GPU) went from 5.2 to 8.5 fps.
  - The screen looks the same, checked in screenshots.

## Showcase crossfade

- **Before:** picking a fighter cut straight to the new one, which dropped in from below with a bounce.
- **Now:** the showcase holds two layers, each with a fighter picture, a live arm and a weapon. A new pick goes on the other layer, and the two crossfade over 0.45 s (sine ease).
  - The new fighter fades in, rising 10 px and growing from 96% to 100%.
  - The old fighter fades out, sinking 6 px and shrinking to 96%.
- **Picking again mid-fade:** the outgoing fighter fades from wherever it was, without popping back to full.
- **Glow and text:** the stage glow blends to the new fighter's colour. The details dip to 35% and fade back in, instead of blinking out.
- **Cost:** the hidden layer is not drawn, so the select screen stays at 1,077 draw calls.

## Smoothness sweep

- **Faster arena drawing.** It took 50-55 ms a frame on the test machine on Night and Volcano. Frame time is now 35-45% lower on every map (Sunny Peaks 44 -> 25 ms, Night 50 -> 29, Volcano 55 -> 29). The picture is unchanged (all five maps checked).
  - Stars, snowflakes and embers (`SkyDecor._Dots`) are one batched triangle array a frame, not one draw per dot. The 90 night stars alone were about 2,650 draw calls a frame. Each dot keeps a soft one-pixel rim.
  - The ground's grass is one band and one lip line per run of gentle ground (`_grass_run`), and the rock strata are long polylines, instead of segment by segment.
  - Clouds, trees, cacti, dead trees and snow caps merge same-coloured shapes into a few silhouettes first (`ArenaScenery._fill_merged`).
- **Screen changes fade** (`SceneFader` autoload, `MatchSetup.go_to`). Select, arena, lobby and back: a 0.22 s fade to dark blue, then the new screen fades in over 0.32 s. Clicks are blocked while covered. The game also fades in when it first opens.
- **Pop-ups open and close softly** (`GameUI.pop_in` / `pop_out`, real time so they work while paused or in slow motion).
  - **Opening:** the pop-up fades in while the card eases up from 94%.
  - **Closing:** it fades out while easing down slightly.
  - **Used for:** the pause menu, achievements, profiles and notices.
  - **Edge cases:** a pause menu re-shown mid-fade cancels the fade, and a closing profile panel is not reused.
- **Health bars glide.** The HUD bars' fill glides to the new value (the damage trail and flash are unchanged), and the small bar over each fighter's head slides down over 0.3 s.

## Top Dog on Two Devices

- **The change:** online (Two Devices), Top Dog is toned down (`MatchSetup.ONLINE_TOP_DOG`, `match_character`).
  - 135 HP instead of 145.
  - 26 damage instead of 31.
  - Bone Rain drops two bones instead of three.
- **Where it applies:** the online select screen shows and plays these stats. Both devices apply the same numbers, so matches stay in sync. Everywhere else he is unchanged.
- **Why** (40 simulated matches each, Normal CPU vs Normal CPU, Top Dog throwing first against the four starters):
  - He won 80% before, and 45% now.
  - A strong starter, Beanie Master, wins 56% the same way.
  - A first cut to 125 HP / 24 damage overshot to 33%.

## Character smoothness sweep

- **Turning around:** fighters turn with a quick paper-thin flip (`Fighter._turn`, 0.15 s, eased) instead of mirroring in one frame. Only while standing; flying, knocked out or celebrating use the real facing. Hitboxes still flip at once.
- **The arm glides:** it eases toward the aim (`_aim_shown`, rate 22/s), so a new turn's remembered aim no longer makes it jump. The throw swing still plays on top.
- **Fewer draw calls:** each outlined shape (`FighterArt._patch`) is the ink shape grown by half the outline with the colour shape shrunk by half on top. Shading stays inside, so the extra outline passes over the legs, body and paws are gone. The look is the same; the fighters' draw calls roughly halve (Snow map: 2,369 -> 1,904 a frame).
- **Top Dog's fur:** the chest patch blends into the fur through a pale rim, and the "bug leg" wisps and hook-like tufts became soft fur strokes, lighter on the lit side.

## Smoother blood

- **Shape:** droplets (`BloodSplatter`) are teardrops stretched along their flight, longer when fast and rounder as they slow, so fast drops no longer read as dots jumping frame to frame.
- **Motion:** they grow in over 0.06 s with a small stagger, so they leave as a spray instead of all popping on one frame, and arc with light air drag.
- **Fading:** they shrink as they fade, and the whole splatter fades as one (node alpha), so overlapping drops never go muddy.
- **Details:** a soft puff opens at the hit point. Edges are crisp (Smooth), with a darker rim and a faint shine.

## Knockback never passes through terrain

- **The problem:** fighters knocked off a cliff sometimes went through the rock. Stress test: 717 of 3,000 random hits on 200 layouts passed through solid rock at some point. There were three causes in `Knockback.simulate`:
  1. Once a body was marked as falling, terrain was ignored, so a sideways fall went straight through cliff walls and spires.
  2. Airborne collision only compared the new spot with the ground height there, so flying sideways into a wall below its top counted as landing and teleported the body onto the top.
  3. Any ground 60 px below the start counted as the chasm, so a lower cliff or ledge was fallen through.
- **The fixes:**
  - **Walls** (`_wall_ahead`, `BODY_HALF_WIDTH` 16, `WALL_STEP` 14): ground rising more than 14 px above the feet where the body's front would be is a wall. The body stops against it, bounces back lightly (`WALL_BOUNCE`), and slides down its face.
  - **Falling bodies** never land, so for them any ground at their height is a wall. They also stay over the open chasm: they are never moved, or drifted by the wind, over a ledge. When blocked, they ease back over open air (up to 40 px).
  - **The chasm** is only ground more than `CHASM_DROP` (320 px) below the start. Cliff tops differ by at most 280 px, so lower cliffs and ledges are landed on. The fighter's camera spot uses the same rule.
- **Result:** 0 of 3,000 random hits pass through rock, on normal layouts and on the boss arena. The simulation is still deterministic, so online matches stay in sync.
- **Test:** a new systems check throws bodies at a cliff wall at four speeds. They stop against it and fall down its face, never through it or onto its top.

## Online: no more false "The other player left"

- **The cause:** `NetSession` treated the WebRTC connection's "disconnected" state as the other player leaving. Browsers report "disconnected" for momentary packet loss (common on Wi-Fi and phones) and usually recover by themselves within seconds.
- **Now** (`Net.judge_link`):
  - **Left:** only on a "bye" (they pressed Leave), a closed or failed connection, a closed channel, or `SILENT_LIMIT` (30 s) of total silence.
  - **Pings:** each side sends a small ping every second, so silence means something.
  - **Hiccup:** while the link reports a drop, or after 3 s of silence, it is only shaky. A "Connection hiccup - reconnecting..." banner shows until it recovers; lockstep play simply waits.
- **Tests:**
  - New net checks cover the three outcomes (fine, hiccup, left).
  - With two real browsers on a local signalling server, the devices stayed connected for 60 s idle with no false leave.
  - Killing the host's tab abruptly showed the hiccup banner, then "left" after about 17 s. A real Leave (bye) is still instant.

## FPS counter, and the title no longer steals clicks

- **FPS counter:** an FPS switch in the select screen's top-right corner, left of the sound switch, turns the counter on and off. The choice is saved (`GameSettings.show_fps`, `[ui] fps`).
  - The counter (`FpsMeter` autoload) is a small pill in the bottom-left corner on every screen, updated twice a second.
  - It is green at 55+ fps, yellow at 30+ and red below.
- **Title clicks** (`GameLogo._has_point`, `title_rect`): the title's control spans almost the whole width (x 28 to 1252, down to y 80), while the top buttons end at y 46.
  - Since Brain Freeze made the title clickable, taps just below or between the top buttons landed on it.
  - Now only the words and the beanies beside them take clicks; the rest of the strip lets them through.
  - Tested by simulating taps near every top button, and on the title.

## 30 / 60 FPS, and FPS switches in the pause menu

- **Frame-rate cap** (`FrameRate`, `GameSettings.fps_60`, `[ui] fps_60`):
  - By default the game runs at 30 FPS, which slower devices hold steadily (a steady 30 feels smoother than a stuttering 60, and phones stay cooler).
  - Higher-end devices switch 60 FPS on. The switch is on the select screen (the "30" / "60" button top right) and in the pause menu (60 FPS: ON/OFF). It applies at once, even mid-match, and is saved.
  - Gameplay and online play are unaffected: physics runs on its own fixed 60 ticks a second.
- **Pause menu:** it also has an FPS COUNTER switch (`FpsMeter`).
- **Test fix:** the "come back on their starting spot" check reads the spot at the moment they land back from the fall. At 30 FPS, the CPU's next throw always hit them before the old check ran.

## Reaching 60 FPS on phones
- 60 FPS mode is now uncapped (`Engine.max_fps = 0`): the game draws once per screen refresh. On the web, a cap equal to the refresh rate skipped frames whenever the browser's frame timing jittered, which held phones well under 60. 30 FPS mode keeps its cap.
- Smooth shapes are batched: between `Smooth.begin(item)` and `Smooth.end(item)`, solid fills, circles and outlines (with their soft rims) collect into one triangle list sent by `RenderingServer.canvas_item_add_triangle_array`. Anything drawn natively in between (photos, transforms, thin lines) flushes first, so the layering stays the same. Fighters, arms, weapons and the scenery layers use it.
- Result: an arena frame went from about 1,700-2,200 draw calls to about 110-180, with the same picture. Draw calls are the main cost on phone browsers.
- Web debug: `?fpslog=1` logs the frame rate to the console every 2 s, and `?fpscap=60` / `?fpscap=30` picks the mode.

## A real duck quack (hen mallard)
- The Rubber Duck now sounds like a hen (female) mallard. Every hit is her loud, harsh "QUACK!": a rattly buzz (pulses in uneven strong/weak pairs) around 250-340 Hz, shaped by three nasal throat resonances (about 1.1, 1.9 and 3 kHz). The first resonance opens at the start for the "kw", and it ends on a breathy "ck". See `ArenaSfx.quack_samples`.
- The Hat Trick plays her falling call, "QUACK-quack-quack" (`Cue.QUACK_CALL`): each quack is shorter, softer and lower than the one before.

## The Tech Visitor
- Two-player matches only (two people on one device, or Two Devices; never against the CPU or in boss mode). After a shot, from turn 3 on, there is a 1-in-3 chance (`TechVisitor.CHANCE`, never twice in a row) that he floats down on a little cloud to the middle of the screen, phone "ding-ding" (`Cue.PHONE`), and throws his phone at whoever has the most health (a tie goes to whoever just threw). It deals 5 damage but never knocks anyone out (always leaves 1 HP). Then he floats away.
- `TurnManager.interlude` and the new `State.INTERLUDE` (between RESOLVING and TURN_END): the turn waits for him (`end_interlude()`, with an 8 s safety timeout). Because it comes before TURN_END, the thrower's online health sync already includes his hit.
- Online: the visit roll uses the shared-seed `TurnManager.rng` (exactly one roll whenever he could come), and the target comes from health alone, so both devices see the same visit (net_test checks it).
- Art: `resources/faces/tech_guy.png` (the photo, cropped to the oval like the other faces) on a FighterArt in a navy sweatshirt. `TechPhone` is a cartoon deep-red phone with a three-lens camera bump.
- Against the CPU: the pause menu's "?" switch (`VisitorToggle`, saved as `GameSettings.visitor_vs_cpu`) lets him drop in on CPU matches too, with the same rules. The switch only shows in ordinary offline CPU matches (`Arena.visitor_switch_shown`): never in boss mode or against Expert's mini boss, and he never comes there.

## FPS counter blends in
- The counter is no longer a dark pill with green/yellow/red numbers: it is small, see-through white text with a faint shadow, readable on sky, ground and menus without standing out. It warms slightly only below 25 FPS.

## Potato Mode
- A potato button on the select screen (top right, `PotatoButton`) and in the pause menu (`PotatoToggle`), saved as `GameSettings.potato`. For lower-powered devices; see `PotatoMode`.
- On: the game draws at its base size (`content_scale_mode` VIEWPORT, scaled up to the screen) instead of every pixel of a sharp screen, and holds a steady 30 FPS (it overrides the 60 FPS switch). No snow, embers or bird flocks, no boss glow, and fewer wind streaks, blood drops, impact pieces and dust puffs (`PotatoMode.pieces`).
- Gameplay is unchanged, so online matches stay in sync with any mix of settings. The effects it trims only use cosmetic randomness.
- Smoother visit (v2): he fades in while drifting down (cubic ease-out), and the cloud squashes and springs back (elastic) as he settles. He and the cloud bob and sway together while hovering. The throw is an underarm swing that keeps his face clear, with a follow-through; the phone bounces off the target and fades. Before leaving he dips, then rises and fades out.
- The cloud is one merged silhouette (`TechVisitor.cloud_shape`) with an ink outline, shaded underside, lit top, creases and highlights. It leaves fading puffs behind as it moves.

## 120 FPS
- The frame-rate switch now steps 30 -> 60 -> 120 (select screen "30"/"60"/"120" button, pause menu "N FPS" button), saved as `GameSettings.fps_target`. Older saves with `fps_60` on become 60.
- Caps (`FrameRate.cap_for`): 30 -> 30; 60 -> 62, which gives a steady 60 on 60 Hz and 120 Hz screens (the web limiter skips a refresh that comes a hair early, so an exact 60 would stutter on 60 Hz); 120 -> none, one frame per screen refresh (120 on 120 Hz, 144 on 144 Hz). Potato Mode still holds 30.
- Physics stays at 60 ticks a second (online lockstep needs it). So thrown weapons don't step at 120 FPS, `Projectile.render_position()` draws them between their last two ticks (`Engine.get_physics_interpolation_fraction`). The camera follows that drawn position. This is drawing only: flights, hits and online sync are unchanged.
- The browser has the final say: iPhone Safari limits pages to 60 unless its 120 Hz page setting is on, and some Android phones run the browser at 60 to save battery.

## Faster lobby
- The lobby was making about 680 draw calls a frame (the arena makes about 150). It now makes about 230, with the same picture:
  - The versus backdrop (redrawn every frame for its speed lines) is one batched draw. The gradients use `Smooth.fill_colors`, the rings `Smooth.band` (a cheap triangle strip instead of wide stroked arcs), and the speed lines are flat quads.
  - Each fighter panel and its stage (rays, glow, pedestal) is batched, and the panel's speed stripes are clipped once per size instead of every frame.
  - The HEALTH / POWER / RANGE pips (15 per panel, each several shapes) and each card's stripes and glow are batched.

## Reworked character models (clothing and shoes)
- Same cartoon style and the same silhouettes (the hitboxes are unchanged), with clothes and shoes built like real ones (`FighterArt`):
  - **Shoes** (`_sneaker`): a tongue in the throat, laces crossing between eyelets, a padded collar, a heel counter, a stitched toe box, and a midsole plus rubber outsole with tread as one boldly outlined sole.
  - Beanie Master: polished lace-up boots with gold hooks, a buckled ankle strap, a cap-toe, a stitched welt and a stacked heel.
  - Scientist: white leather sneakers with green stripes and a heel tab.
  - Electric Master: mesh runners on a chunky glowing sole.
  - Beanie Expert: suede skate shoes on a gum sole with a side stripe.
  - Hat Expert: canvas high-tops with a rubber toe cap, a sole stripe and an ankle patch.
  - **Trousers** (`_draw_legs`, `_draw_hems`): knee folds. Uniform trousers with a gold stripe tucked into the boots; pressed slacks with a crease; track pants with two stripes and ribbed ankles; chinos with a stitched seam; jeans with gold double stitching, a faded knee and rolled cuffs. Hems break over the shoes.
  - **Outfits** (`_draw_costume_body`): a double-breasted captain's coat (lapels with a gold edge, two rows of brass buttons, an epaulette, long tails); a lab coat (notched lapels, shirt and tie, breast pocket with pens, lower pockets, long tails); a track jacket (stand collar, zip, piping, bolt badge, ribbed hem); a pullover hoodie (hood, drawstrings, kangaroo pocket, ribbed waistband); the zip hoodie; and a crew-neck sweatshirt with a chest logo for the Tech Visitor.
  - **Sleeves** (`_draw_arm_shapes`): an elbow crease and shading, cuffs (gold rings and a shirt cuff, a turned-back lab-coat cuff, ribbed cuffs), and a thumb on the hand.
  - Small sewn-on pieces use `_panel` (a thinner outline) so they don't drown in ink.
- A fighter redraws only when something changes (landing, turning, a slope under its feet), so the extra detail (about 1 ms more per redraw) doesn't cost frame rate.

## Smoother models, fixed shoes
- **Shoes rebuilt** as rounder, chunkier cartoon sneakers (`_sneaker`):
  - A soft padded tongue instead of a spike.
  - Laces as short rounded bars inside the shoe's outline (they used to stick out).
  - Toe caps and heel tabs as colour panels instead of seam lines; the toe seam had been drawn outside the shoe as a grey hook.
  - A clean two-tone sole with no tick marks.
  - The runner's stray pull loop is gone, and the boot is simplified.
  - Stripes, bolts and swooshes are clipped to the shoe (`Geometry2D.intersect_polyline_with_polygon`).
- **Trousers** flare a touch and tuck behind the shoe; only jeans cuffs and track-pant ribs sit over it.
- **Smoother look**:
  - `Smooth.begin(item, soft)`: see-through details on fighters (creases, shading, glows) get the smooth edge too.
  - `_shade` lays soft gradients (`Smooth.fill_colors`, exact per vertex) instead of hard light and dark bands.
  - Creases (`_fold`) and sleeve light and shadow (`_glint`) are tapered brush-like curves.
  - Zip ticks and most stitch dashes became clean lines, and ribs are fainter.
  - Long coats are one outline with their tails (`_with_coat_tails`), open at the front.
- **Speed**: the body with its outfit, and the shoe, are worked out once per character and kept (`Smooth.take` / `Smooth.replay`, `_art_cache`). A redraw only rebuilds the legs: about 1.4 ms, as before the rework, with an identical picture.

## No legs below picked cards
- A roster card keeps MAX_LIFT of room above it and rises into that room when it is picked or hovered. The card clips to its whole control, room included, so the fighter's legs showed in a strip below the lifted card. The portrait sprite now uses a region that ends at the card's drawn bottom (`_card_rect().end.y`), in one-row cards and two-row tags alike.

## Polish sweep
- **Branded loading screen.** The web page showed the stock grey engine logo while loading. It now shows `resources/ui/splash.png`: the versus backdrop, the title and the four starting fighters (the unlockables stay a surprise). It sits on a matching dark navy background (`application/boot_splash`), with a gold progress bar in the game's style (CSS in the export's head include).
- **App icon.** A beanie icon (`resources/ui/icon.png`) for the browser tab and "Add to Home Screen" (`config/icon`, `html/export_icon`). Both images are baked from the game's own art by `tools/bake_brand_art.gd` (run it under a display, e.g. xvfb).
- **Nameplates** over fighters have a bolder outline and a soft shadow, so they read on bright skies (desert, snow, peaks).
- **The aim panel turns see-through** (`AimHud.is_covering_action`) while a fighter or the shot is behind it: a player standing low in the middle, a boss's player, narrow screens.
- **Headshot popups** read as one line, "HEADSHOT!  -42", lifted above the fighter's nameplate and rising together (`HitFeedback.headshot_number_gap`). The damage number used to climb into the callout.
- A stale "30 / 60" tooltip on the frame-rate button is gone.

## Tutorial (HOW TO PLAY)
- **Ways in:** a green HOW TO PLAY button starts the bottom row of the select screen (hidden while playing on two devices). A brand-new player's first FIGHT! (no matches played, tutorial never seen) offers it once: PLAY TUTORIAL or JUST FIGHT (`CharacterSelect.should_offer_tutorial`, `GameSettings.tutorial_seen`).
- **The match** (`MatchSetup.tutorial` → `Arena.tutorial_mode`): Player One's pick against a `TrainingDummy` on Sunny Peaks (a fixed layout). The dummy is a burlap sack with a target on its chest, straw hands and wooden feet, drawn by FighterArt, with 999 HP that the coach tops back up. The player keeps every turn (`turn_picker`). Nothing counts towards stats or trophies (no AchievementTracker), there is no Tech Visitor and no Expert mini boss, and the turn banner makes way for the coach. The pause menu offers START OVER and LEAVE TUTORIAL.
- **The coach** (`TutorialCoach`): a card between the health panels that waits for the player to really do each of 8 steps: Aim (drag), Throw!, Hit the dummy, Go for the head, Use your special, Mind the wind (a fixed headwind), Big hits (NEXT), You're ready! (PLAY A MATCH / KEEP PRACTISING).
  - A finished step chimes (`UiSfx.Cue.STEP`) and turns the card green; the next step starts on the player's next turn.
  - A miss shows a tip, and every action step has SKIP.
  - A throw that covers two lessons (a first throw that hits, a hit that is a headshot) skips the second.
  - Field hints sit on their own layer over the card: a finger showing the drag, a bouncing arrow over the dummy, a ring round its head, TAP!/CLICK! by the weapon in the air, and a glow round the WIND box.
  - The card fades a little while the aiming dots pass behind it, and a lot while the shot does.

## Slow motion for deadly falls
- `FinisherSlowMotion` handles three moments now (`Reason`): the finishing blow (as before), a deadly fall, and the fatal landing.
- **Deadly fall:** a fighter knocked towards a cliff edge who will not survive it (the hit already knocked them out, or their health is no more than `Knockback.FALL_DAMAGE`). The game slows to 0.3x from just before the edge (`FALL_LEAD` game seconds, via `Fighter.seconds_to_fall`) through the plunge. The camera leans in on them (`FollowCamera.lean_on`, `LEAN_ZOOM`), and it eases out once they drop out of sight.
- **Fatal landing:** if they come back down for the landing that knocks them out, it slows to 0.25x just before touchdown (`Fighter.return_landing_in`), holds a moment, then eases out.
- Falls someone survives, and minions, stay at full speed. Only the clock changes, so online play stays in sync.

## Loading screen fits every screen
- The web loading screen fills the whole screen on every shape (phones held either way, tablets, laptops, ultrawide monitors) instead of sitting in navy bars. The head include in `export_presets.cfg` styles the page's loading overlay and picks its picture.
- **Two pictures, "cover safe":** `web/loading_landscape.jpg` (1920x1080) and `web/loading_portrait.jpg` (1080x1920, the title on two lines and the starters two by two). The page fills the screen with them and trims the edges that screen's shape does not fit, so the title and fighters keep to the middle: whole from a 2.4:1 ultrawide to a 4:3 tablet, and on tall phones held upright.
- **What loads where:** the page's own small picture (`index.png`, the landscape picture at 1280x720, which is `resources/ui/splash.png`) shows at once. Portrait screens then fade in the upright picture. Landscape screens bigger or denser than about 1400 pixels across fade in the sharp landscape one; smaller screens, and phones with data saver on, keep the small one. If a picture cannot be fetched, the small one stays. Turning the device while it loads swaps pictures.
- **Progress bar** sized for the screen (narrower on upright screens, thinner on phones), clear of the iPhone home bar, with LOADING 42% above it (STARTING... once the download is done and the game is starting up).
- **Upright touch screens** also see "Turn your device sideways to play" with a little phone that turns (it stays still with reduced motion), matching the game's own rotate prompt, so players can turn before the game asks.
- `tools/bake_brand_art.gd` bakes all three pictures and the icon (`CartoonStyle.draw_versus_backdrop` takes how far the slash leans and where it starts, for the upright picture). `web/` has a `.gdignore`, so the JPGs stay out of the game files, and the deploy workflow copies them next to `index.html`.
- `splash.png` is set to "skip" import. The export always packs the boot splash as a plain picture on its own, so the converted texture copy it also packed (which the game never used) is gone. ("keep" would pack the plain picture twice.) The game files (`index.pck`) shrink from 2.34 MB to 2.23 MB, even with the sharper splash.
