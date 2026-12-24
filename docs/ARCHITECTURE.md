# Architecture

`Battle` (scripts/core/battle.gd) creates the systems, owns the clock and ticks them in a fixed order:
rules, commanders, soldiers, projectiles, vehicles. Systems report outcomes through signals.

| Brief's module | Script | Depends on |
|---|---|---|
| Match management | match/match_manager.gd | objectives, soldier roster |
| Objective management | match/capture_point.gd | nothing |
| Faction management | core/factions.gd, ai/commander.gd | objectives, squads |
| Squad management | ai/squad.gd | soldiers |
| AI controller | ai/soldier_brain.gd | map, squads, combat |
| Movement, health, damage | ai/soldier_system.gd | navigation, map |
| Navigation | world/nav_grid.gd | nothing |
| Map | world/map_data.gd | navigation |
| Combat and weapons | combat/ | soldiers, world raycasts |
| Vehicle management | vehicles/vehicle_system.gd, vehicle_brain.gd | map, combat, objectives |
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
