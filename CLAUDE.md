](image.png)# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

"TheBond" — a Godot **4.8** (Forward+, Vulkan, Jolt Physics) 3D squad-brawler written entirely in GDScript. 2D billboard sprites (`Sprite3D`) fight on `GridMap` island arenas. The player leads a faction, recruits neutral/rival units by killing them, and progresses through timed rounds, class evolutions and upgrade cards across four biomes.

There is no build system, linter or test suite. All work happens through the Godot editor; the Godot executable is not on PATH. If you need to validate scripts headlessly, ask the user for their Godot binary path (e.g. `<godot> --headless --path . --quit` to surface parse errors, or `<godot> --path . res://Scenes/game.tscn` to run).

## Conventions

- Code identifiers are English; **doc comments, `@export_group` names and UI strings are Turkish**. Keep that style when adding exports/comments.
- Statically typed GDScript throughout (`var x: float`, `-> void`, typed arrays). Match it.
- Each `.gd` has a sibling `.gd.uid`; scenes reference resources by `uid://`. When creating a script, Godot generates the `.uid` — don't hand-write UIDs into `.tscn` files unless necessary.
- Heavy tuning lives in `@export` vars and `.tres` resources (classes, cards, materials), not constants. Prefer adding an export over hardcoding a number.
- Physics layers: 1 = World, 2 = Units. Render layers: 1 terrain/static, 2 characters, 3 foliage/props.
- Inputs: only WASD move and Q `switch_control` (attacks are automatic). Hold Q toggles INDIVIDUAL ↔ PIVOT; tap Q swaps squad member in INDIVIDUAL, cycles pivot camera zoom-out steps in PIVOT (`CameraRig.cycle_pivot_zoom`). Space is not a gameplay key, only a "skip scene" key (e.g. deathcam); the boot logo intro (`intro_logo.tscn`) is unskippable, the match-start camera tour can be skipped with Space.

## Architecture

### Autoloads (global singletons, see `project.godot`)
- **SquadManager** (`Scripts/Systems/squad_manager.gd`) — the central hub. Owns `MatchState` (INTRO / PLAYING / LEVEL_UP / GAME_OVER), the faction registry (`FactionData`: leader, color, members), unit registration/conversion, leader promotion, the anti-dogpile attack-slot system, focus targets, and walkable-map queries. Faction IDs: `0` = neutral, `1` = player, `>1` = rival bots. Most cross-system communication goes through its signals (`enemy_killed`, `unit_converted`, `faction_eliminated`, `match_state_changed`, …).
- **ProgressionManager** (`Scenes/Systems/progression_manager.tscn` → `progression_manager.gd`) — round bar (fills per unit recruited into the player squad, not by time; each squad member who kills/beats `kills_per_unit_level` (3) enemies during a bar — capped, no stockpiling — levels up once when the bar completes), class selection, build vs. general card phases, room modifiers, and all stat scaling multipliers (army, enemy, rival per-round via `RivalRoundScaling`). It constructs its UI (`ProgressionHUD`, `ClassSelectionUI`, `MutationSelectionUI`) in code with `.new()`.
- **GameManager** (`Scripts/Systems/game_manager.gd`) — biome definitions (`BIOME_DEFS`: grassland → rainforest → desert → snow, mapped to `Scenes/game*.tscn`), scene transitions with fade, spawning `player.tscn` at each scene's `PlayerSpawn` marker, restart, game-over UI.
- **AudioManager**, **PerformanceDebugOverlay**.
- Other systems such as `CombatEffects` and `HitFeedbackController` are `class_name` classes used via static calls, not autoloads.

### Scenes
- Main scene is `Scenes/game.tscn` (grassland). Each biome scene has the same skeleton: `GridMap`, `LightingAtmosphere`, `SkyBackdrop`, `PlayerSpawn`, `EnemySpawner`, `MatchIntroController`, `HitFeedbackController`, plus `EnvironmentDetails` (scatterers, decals, props, landmarks). The player is **not** placed in biome scenes; GameManager spawns it.
- `game_2d.tscn` / `player2d.tscn` are an old 2D prototype — not part of the game loop.

### Actors: Player and Unit share a component composition
`player.tscn` (`Player`) and `unit.tscn` (`Unit`) are both `CharacterBody3D` with the same child components in `Scripts/Components/`: `HealthComponent` (damage/death signals), `MeleeCombatComponent` (attack arc, block, dodge, hitstop, `receive_melee_hit`), `BodyVisualComponent` (sprite-sheet frames/animation clips), `BounceAnimatorComponent`, `StepDustComponent`, `FactionRing`, `FacingIndicator`, `HealthBar3D`. Changes to shared behavior usually need to be applied to both `player.gd` and `unit.gd`, which duplicate APIs like `get_faction_id`, `get_power_weight`, `apply_knockback_impulse`, `perform_dodge_boomerang`, `set_facing_dir`.

- **Unit AI** (`unit.gd`): state machine (`AIState`) — neutrals wander; followers use formation slots, leash to their leader, orbit-wait when attack slots are full, and separate from allies.
- **No main character / per-unit builds**: each player-faction body carries its own `UnitBuild` (`Scripts/Resources/unit_build.gd`) with its card bonuses. `Player` is just the currently controlled body: `_adopt_unit_as_player` takes over the unit's class, level, HP and build, and `_spawn_follower_from_current_body` hands them back. `ProgressionManager.player_build` / `selected_class_*` mirror the controlled body via `sync_controlled_body`. At round end every squad member picks its own card in turn (`_start_squad_card_queue`).
- **Rival leaders**: a `Unit` with `is_faction_leader` gets a `BotBrainComponent` attached at runtime (farm neutrals / hunt rival / evade / roam, power-ratio based decisions).
- **Death flow**: on kill by a non-neutral faction, a recruit roll (`ProgressionManager.get_recruit_chance_for_faction`) either converts the unit to the killer's faction via `SquadManager.convert_unit` or it dies (dismemberment via `CombatEffects`). When a leader dies, `SquadManager.promote_new_leader` picks a successor; for the player, control smoothly transfers to the nearest squad member, and game over only happens when none remain.
- **EnemySpawner** (`Scripts/Systems/enemy_spawner.gd`) scans the GridMap for walkable cells (registers the layout with SquadManager), spawns neutrals and rival bot factions, and dynamically respawns to keep population targets.

### Data resources (`Scripts/Resources/` classes, `Resources/` instances)
- `UnitClassProfile` (`Resources/Classes/class_*.tres`, collected in `unit_class_registry.tres`): class type (SMALL/MEDIUM/LARGE/KING), sprite frame indices, animation clips, per-level `ClassLevelData` (max 5 levels), build-card pools; `create_unit_stats(level)` produces `UnitStats`.
- `UpgradeCardData` + `CardEffectEntry` (`Resources/Cards/{General,Small,Medium,Large,Special}`): cards are lists of effects; build cards can also be generated from `CardStatRollEntry` pools and `CardRecipeRule`s.
- Unit sprites come from the sheet `Sprites/TREECHaseprite V1.png`.

### Rendering/atmosphere
`lighting_atmosphere.gd`, `sky_backdrop_controller.gd` and `island_underside_controller.gd` drive per-biome lighting, sky and the floating-island underside. Wind and cloud-shadow parameters are **global shader uniforms** defined in `project.godot` (`global_wind_*`, `global_cloud_*`) and consumed by shaders in `Shaders/`.
