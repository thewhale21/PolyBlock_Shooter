# Architecture

`Battle` (scripts/core/battle.gd) creates the systems, owns the clock and ticks them in a fixed order:
rules, commanders, soldiers, projectiles, vehicles. Systems report outcomes through signals.

| Brief's module | Script | Depends on |
|---|---|---|
| Match management | match/match_manager.gd | objectives, soldier roster |
| Objective management | match/capture_point.gd | nothing |
| Game modes | match/modes/ | match manager |
| Destruction | world/destruction.gd | map |
| Faction management | core/factions.gd, ai/commander.gd | objectives, squads |
| Squad management | ai/squad.gd | soldiers |
| AI controller | ai/soldier_brain.gd | map, squads, combat |
| Movement, health, damage | ai/soldier_system.gd | navigation, map |
| Navigation | world/nav_grid.gd | nothing |
| Map | world/map_data.gd | navigation |
| Combat and weapons | combat/ | soldiers, world raycasts |
| Vehicle management | vehicles/vehicle_system.gd | map, combat, objectives |
| Vehicle AI | vehicles/vehicle_brain.gd, air_brain.gd | vehicles, objectives |
| Flight | vehicles/flight.gd | map |
| Data and mods | core/data_loader.gd, scenarios.gd | nothing |
| Player | player/player.gd | the same soldier record the AI uses |
| Presentation | view/, ui/ | reads everything, changes nothing |

## Decisions worth knowing

- **Soldiers are data, not physics bodies.** They walk the height map and a 2 m grid, and are drawn with MultiMesh.
  Only the player and the dead use the physics engine.
- **The player is a `Soldier` too.** Capture, targeting, damage and scoring have no special player path.
- **Projectiles are simulated**, with travel time and drop. Each does one world raycast and a spatial-hash lookup per tick.
- **AI fire does not hurt its own side.** You can hurt yourself with explosives, but not friendlies.

- **Vehicles are data too**, driven by a simple model on the height map with exact wall and trunk collision, not by
  the physics engine. That keeps them testable and predictable. `VehicleView` adds a solid body for the player to bump into.
- **Armour subtracts from `pierce`** (both in the data files), so rifles never hurt a tank and rockets always do.
- **Vehicles have their own route grid**, with obstacles swollen by half a tank and unreachable pockets sealed off.

- **Destruction changes the data first.** `Destruction` updates walls, cover and routes; `MapView` only redraws. Each
  structure has its own mesh and body, so breaking a wall rebuilds one building.
- **Adding a mode** means one class extending `GameMode`, listed in `game_mode.gd`.
- **Water, bridges and piers** are part of the map data. `height_at` includes decks; `terrain_at` does not.

## AI layers

1. **Commander** (every 0.5 s) scores objectives per squad. Every minute or two it masses squads for a push.
2. **Squad** shares sightings, sometimes takes a flanking route, and moves by bounds: half advance while half fire.
3. **Soldier** (about 2 to 4 times a second) looks, listens, takes cover, retreats when hurt, throws grenades, and
   hunts enemies hiding on an objective.

Vehicles add a driver, who picks objectives, stops to let the gun work, withdraws to repair, or shuttles troops, and
gunners, who only choose targets their weapon can hurt. Respawning soldiers claim seats in vehicles waiting at base,
up to 40% of a side. One soldier in twelve carries rockets.

## Performance controls

| Cost | Limit |
|---|---|
| Thinking | Staggered timers, slower beyond 140 m from the player |
| Line of sight | At most 2 candidates, 4 rays, per soldier per think |
| Pathfinding | Queue, 4 searches per tick |
| Movement | 30 Hz, half the soldiers each tick, smoothed when drawn |
| Neighbour checks | 10 m spatial hash |
| Bodies | 40 at most, removed after 14 s |

F3 shows live figures. If AI time passes about 6 ms, move `SoldierSystem._move` and `NavGrid` to C# or C++ first.

## How things are drawn

No art files: every mesh is built in code and every surface is a shader in `shaders/`.

- `MeshKit` builds meshes. UV.x holds a material number (brick, planks, camouflage...) that `surface.gdshader` draws, UV.y is a spare number.
- `SoldierModel`, `GunModels`, `VehicleModels` and `Scenery` hold the shapes. `SoldierView`, `VehicleView`, `MapView` and `Effects` place and move them.
- Soldiers are MultiMeshes. `soldier.gdshader` poses the bones on the GPU from eight numbers per soldier (walk cycle, speed, stance, aim, recoil, reload, throw, knock-down), so a hundred soldiers cost a few draw calls. Mesh vertex colours must be white, because the colour channel carries part of the pose.
- `ViewModel` is the player's own weapon and arms. `pose` is a pure function from a few numbers to transforms.
- `Effects` keeps all particles in one MultiMesh drawn by `particle.gdshader`.
- `Settings.QUALITY` decides grass, shadows, glow, lights, ragdolls and how far detailed soldiers reach.

## Added after the review

- `Leadership` (ai/) gives the player's squad its orders. While `Squad.led` is on, `Commander` leaves that squad alone.
- `Gadgets` (combat/) owns mines, medic bags and smoke. `Battle.sight_clear` is the AI's line of sight and accounts for smoke and vehicles.
- `Tally` (match/) keeps score, the last death and the end-of-battle report.
- `Weather` (view/) recolours a map's theme for the hour and weather, and draws rain, snow and lightning. `BattleConfig.sight()` shortens how far the AI sees to match.
- `Sound` plays the files in `sounds/` through the buses in `Settings.BUSES`.
- `Controls` holds default keys; the player's changes live in `Settings.keys`.

## Upstairs, spotting and the rest

- `MapData.lofts` lists every building with stairs: floor heights, the walk up each flight (`legs`) and places worth holding (`posts`). `ramps` are the stairs themselves; MapView gives each one a smooth slope to walk on and Scenery draws the steps.
- `Lofts` (ai/) moves soldiers indoors above ground level. The navigation grid is flat, so a soldier walks to the stair foot on the grid and then follows the stored points. `soldier.loft` is null whenever the grid is in charge.
- Rounds stop at friendly soldiers without harm. `ProjectileSystem.friend_in_line` lets the AI hold fire; `SoldierBrain._masked` then steps the soldier sideways.
- `AirBrain._come_home` flies the circuit, approach, roll-out and turn-round, in that order, tracked by `vehicle.landing`. A map entry with `clear` gets a level strip that long.
- `Spotting` (combat/) marks enemies for the player's side. Marks live on the Soldier or Vehicle as `marked_until`.
- `Leadership.MENU` is the command wheel. Orders go to the squad; requests (mortars, smoke, ammunition, medic) are carried out by `Gadgets` or the nearest friend.
- `DeathCam` (view/) runs from the player's death until it emits `finished`, when `main.gd` shows the deploy screen.

## Classes, campaign and the rest

- `Progress` (core/) reads `data/classes.json`, keeps experience per class in `user://progress.json` and turns the player's choices into a kit. `WeaponDef.fitted` returns a changed copy for sights and attachments; `GunModels.dress` and `paint` show them.
- `Rescue` (match/) keeps the list of fallen soldiers who can still be revived. AI medics are ordinary soldiers with `calling = "medic"` and an errand.
- `BreakthroughMode` serves both "breakthrough" and "holdline". Points outside the open sector cannot be captured.
- `LastPush` (match/) watches tickets and sends one raid and extra vehicles for each losing side.
- `Campaign` (core/) is only data: fronts, territories, income, shop, upgrades and the enemy's moves. `MISSIONS` sets the length and pace of each kind of battle. `config_for` turns a territory into a `BattleConfig`; `battle_over` applies the result. `CampaignScreen` draws it.
- `RaidMode` (match/modes/) runs a squad mission from the entry in `data/missions.json` that `Campaign.mission_config` puts in `BattleConfig.raid`. It places the garrison itself (`Squad.kept` keeps the commander away from it), decides who has noticed what, calls in help, and keeps the list of targets as `CapturePoint`s so that markers, the compass and squad orders work as usual. `RaidView` draws the targets. The maps are in `data/missions/`.
- `Music` (view/) picks and fades the tracks that `tools/make_music.py` writes.
- `Support` (combat/) also fires the enemy's guns, which answer the player's perks, and holds what squad missions have earned in the campaign: calls from the support wheel, limited per battle, and perks that are always on.
- Craters change `MapData`'s heights and emit `cratered`. `MapView` redraws only the 16 m chunks touched, and marks the bare earth in its ground map.
- A wall holed by a shell becomes smaller boxes (`box_added`), so cover, sight and collision all agree with what is drawn.
- A fallen bridge leaves the route grids and comes back after 150 s.
- `Radio` (view/) speaks through the system's text-to-speech. `PhotoMode` pauses the battle and frees the camera.
- `Controls` maps keys and controller buttons to the same actions. `Controls.pad` is true while the controller was used last, and prompts follow it.
- `MapEditor` (ui/) edits the same JSON that maps are stored in, and saves to `mods/my_maps/maps`.

## Fieldcraft, rooms and low flying

- `Fieldcraft` (ai/) decides when a soldier lies down, hops a low wall or throws smoke. While `soldier.hop` is set it moves the soldier along a straight line and ignores the route grid.
- `Rooms` (ai/) covers ground floors: `garrison` puts defenders at windows (`soldier.nest`), `assault` runs a building assault (`room.breach`) in three stages: gather at a door, grenade, sweep.
- `Skyline` (world/) stores the highest thing in every 6 m square. `AirBrain._hug` uses it to pick a course and height for helicopters, `_skim` for planes.
- `BattleConfig.dormant` makes one side stand still, for `Training` (ui/). Each lesson there is a title, a text, something to set up and a test for being done.

## Speed on small graphics chips

Almost all the cost is per pixel, so:

- `Grain` (view/) makes every material and gives it one small noise texture. Shaders look random values up instead of computing them.
- `Pacer` (core/) lowers the 3D resolution in steps while frames take too long, and stops trying if that does not help.
- `SoldierView` skips soldiers behind the camera, and trees are grouped in 120 m tiles so the engine can.
- `Settings.set_light` writes `override.cfg`, which Godot reads at start, to choose the Mobile renderer.
- `Bench` (tests/) times the three lowest presets; the menu's tuner uses the same function.

## Playing with friends

A server runs the ordinary `Battle`; nothing in it knows about networks. `Seat` stands for one person (soldier, score, squad),
and `Battle.take_seat` puts somebody in the place of an AI soldier.

- `net/link.gd` carries packets (ENet, UDP). Everything above it works with anything that has the same functions, which is how the tests run without a network.
- `net/wire.gd` writes things down and reads them back. Whatever arrives is checked there: types, ranges, map names.
- `net/game_server.gd` is the lobby and the life of battles. Started by `--server`, `--server=settings file`, or the "Windows Server" export.
- `net/server_rules.gd` holds what a server running by itself can be set to: `server.cfg`, its limits and the list of battles. `net/server_page.gd` serves `data/server_page.html` and answers it, so the settings can change while the server runs. To add a setting: `DEFAULTS` and `LIMITS`, `ServerRules.setup`, one line in the page's `draw()`, and a note in `tools/server.cfg`.
- `net/relay.gd` is the server's side of one battle. It listens to the battle's signals and sends them on: soldiers 20 times a second (far ones a third as often), shots and events 30 times, everything slow four times and only when changed.
- `net/game_client.gd` is a guest's connection, and `net/mirror.gd` the guest's side of a battle. With `Battle.remote` set nothing is simulated: soldiers go where the server says, and events are announced with the battle's own signals, so the views need no changes.

A guest owns their own movement, stance and ammunition; the server owns everything that hurts somebody. Each shot says what
time the shooter was looking at, and the server tests it against where people were then, at most 0.35 seconds back.
Destruction is sent as a list in the order it happened, so both ends keep the same numbering, and the whole list goes to
anybody who joins late.

To send a new thing: connect to its signal in `Relay`, add a line to `Mirror._happen`, and check that it is only plain values.
A mode lists the names of what its status needs in `shared()`.
