# Making your own content

Everything below is plain JSON, so any text editor will do. No code needed.

## Mods

Each folder inside `mods/` is one mod. A folder whose name starts with `_` is switched off, so rename
`mods/_example` to `mods/example` to try the sample. It adds a rifle, a light tank, a third army and a small map,
and makes the scout car faster. Restart the game after changing a mod.

| File in the mod folder | Adds or changes |
|---|---|
| `weapons.json` | Weapons |
| `vehicles.json` | Vehicles |
| `factions.json` | Armies, chosen on the Forces page |
| `campaign.json` | A separate war, picked on the war map |
| `classes.json` | Classes, their weapons and gear |
| `maps/*.json` | Maps |

- **Change something:** use its existing `id` and list only the values you want to change.
- **Add something:** use a new `id`. Add `"like": "tank"` to start from an existing entry.
- **Find mistakes:** problems are listed on the Saved setups page of the main menu. Broken entries are skipped.

The game's own files in `data/` show every value available.

A weapon's `model` names the existing gun whose shape it borrows.

## Classes and campaign

`data/classes.json` lists each class's weapons and gear with the level that unlocks them. `data/campaign.json` lists the
fronts and their territories: map, mission (`breakthrough`, `conquest`, `assault` or `hunt`), position, links, hour, weather and
income. `dress` is another map whose colours, trees and light to borrow. `small` makes for a shorter battle with fewer soldiers. `need` is how many territories open the way to a front's headquarters.

## Squad missions

`data/missions.json` lists them and each front in `campaign.json` names its own under `missions`, in order. A mod's war can bring
its own `missions.json`, with maps in a `missions` folder beside it.

| Key | Meaning |
|---|---|
| `at` | How many places must be held before it comes up |
| `map`, `hour`, `weather` | Where and when. `start` and `help_from` move the two ends, as `[x, z]` |
| `goal`, `brief`, `effect` | One line, the text beside the map, and what it changes |
| `steps` | Targets: `kind` (`blow`, `kill`, `take`, `free`, `hold`, `leave`), `name`, `x`, `z`, and `stage`. Those of a later stage open when the earlier ones are done |
| `posts` | Guarded places, `[x, z, radius]`, one group each. A `kill` target leads the group numbered `post` |
| `patrols` | Rounds walked by a group each, as lists of `[x, z]` |
| `help` | Groups that come when the alarm is raised. A `hold` target has `secs` and `waves` of its own |
| `more` | How many more soldiers every enemy group has than the difficulty gives it |
| `supplies`, `destroys`, `weakens` | The reward: supplies, vehicles the enemy loses on this front, and the share of its reinforcements it loses |

`opening`, `on_alarm` and a step's `say` are lines on the radio, `[who, text]`. With `in_order` the steps' lines are used in the order
targets are dealt with, whichever they are.

`perk` is what the mission earns for the big battles: `name`, `about` (`KEY` becomes the support key), `kind` and `id`. For `kind` `call` the ids are
`intercept`, `flight`, `naval`, `broadcast`, `volunteers`, `drop` and `tank`; for `always` they are `plans`, `hunger`, `rested`, `skies`,
`shells`, `trained`, `doubt` and `everything`.

A `blow` target needs a `prop` (`mast`, `jammer`, `fuel`, `ammo`, `gun`) or a `ride`, the id of a parked vehicle. A `take` target
uses the `papers` prop. A beat in `campaign.json` with a mission's id as its fourth value is told once that mission is done.

A mod can add or change classes with its own `classes.json`. A `campaign.json` in a mod folder is a war of its own: it appears in
a list on the war map and has its own save. It can use maps from the same mod.

## Maps

The main menu's map editor covers most of this and saves to `mods/my_maps/maps`. The files it writes use these keys:

| Key | Meaning |
|---|---|
| `size` | Width in metres. Use a multiple of 80 |
| `symmetry` | `point` (default) or `mirror`, so both sides get equal ground |
| `relief`, `height`, `rim` | Bumpiness, base height, and height of the hills around the edge |
| `bases` | Two positions. South, with positive z, is the first army |
| `points` | Objectives in order of importance. The first should be in the middle |
| `hills` | `[x, z, radius, height]` |
| `forests` | `[x, z, radius, number of trees]` |
| `roads` | Lists of `[x, z]` points |
| `water` | Water level. Leave out for a dry map |
| `coast` | `{"from": x, "to": x, "bed": height}` slopes the ground into the sea to the east |
| `channels` | Rivers or ravines: `line`, `width`, `bank`, `bed` |
| `vehicles` | `type`, `team`, `x`, `z`. Planes want `"clear": 132` for a level, tree-free strip to take off from and land on, boats need `"afloat": true` |
| `theme` | Colours, tree type (`pine`, `palm`, `cactus`, `bare`, `snow`), fog and sun. `walls` (a list) and `roof` colour the houses and `pitch` flattens or steepens their roofs |

Structures are `[kind, x, z, width, depth, turned, extra]`:

| Kind | Notes |
|---|---|
| `house`, `warehouse`, `factory`, `bunker` | Width and depth from 10, 14, 18, 22 (bunkers may use 6) |
| `apartment` | The same sizes, plus the number of upper floors as the last value |
| `sandbags`, `wall`, `barrier` | Width only; depth 0 |
| `rocks`, `crates`, `containers`, `storage`, `tower`, `drums`, `loose` | Width and depth 0 |
| `bridge`, `pier` | Length, width, turned, and deck height |

## Saved setups

Setups saved from the menu are files in `scenarios/`. Copy one to share it.
