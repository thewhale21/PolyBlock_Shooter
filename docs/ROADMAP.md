# Roadmap

| Stage | Contents | State |
|---|---|---|
| 1. Foundation | Infantry, squads, conquest | Done |
| 2. Ground vehicles | Scout car, truck, carrier, tank | Done |
| 3. Modes and sandbox | Five modes, uneven armies, allowed weapons and vehicles | Done |
| 4. Physics | Ragdolls, knock-down, destruction, loose objects | Done |
| 5. Air | Two helicopters, two planes, flak | Done |
| 6. Maps and boats | Four more maps, landing and patrol boats | Done |
| 7. Custom content | Mods, saved setups | Done |
| 8. Visuals | Detailed models, soldier and first-person animation, new effects, sky, water, grass | Done, needs play-testing |
| 9. Control | In-battle sound and picture settings, vehicles on the deploy screen | Done |
| 10. Review fixes | New sounds, squad orders, map, gear, night and weather, scoring, melee, key changes | Done, needs play-testing |
| 11. Battlefield feel | Upstairs, friendly rounds stopped, planes that land, death camera, command wheel, spotting, squad spawning, mortars, assists | Done, needs play-testing |
| 12. War | Classes and unlocks, medics who revive, Breakthrough, campaign, slide, vault, lean and prone, craters, wall holes, falling bridges, radio, photo mode, controller, map editor | Done, needs play-testing |
| 13. Smarter war | Soldiers who lie down, vault, use smoke, hold windows and storm buildings; low-flying pilots; three maps; long campaign; training; cheaper graphics; Windows build | Done, needs play-testing |
| 14. Polish | Balance and speed from play-testing | Next |

## Known gaps

- Warehouses have no upstairs.
- A bridge with an objective on it always stands, so neither side can be cut off. The others are mended after two and a half minutes.
- AI soldiers do not slide or lean.
- The radio is spoken by a Windows voice unless somebody records the messages.
- The Windows build is not signed, so Windows warns about it.
- Sounds are synthesised by `tools/make_sounds.py`. Models and textures are generated in code; there are no recordings or art files.
- AI soldiers share bandages and spare ammunition only when the player asks through the command wheel.
- Uneven maps, piers and individual colours still need a text editor.
- Playing over a network has been tested with stand-in players and simulated delay, not yet by many people at once.
- Driving over a slow connection lags behind the keys, because vehicles are moved by the server.
- A server trusts its players about where they stand, within limits. It is made for friends.
