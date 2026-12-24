# Salient (working title)

A single-player sandbox military FPS: you are one soldier in an AI-driven war. Built with Godot 4.8 and GDScript.

## Run it

1. Install Godot once. In PowerShell: `winget install --id GodotEngine.GodotEngine -e`
2. Double-click `PLAY.bat`.

`CHECK.bat` runs a headless AI battle and prints a pass/fail report. Everything is logged in `logs\`.
To edit, open `project.godot` in Godot.

## Controls

| Key | Action |
|---|---|
| W A S D, Shift, Space | Move, sprint, jump |
| Ctrl or C | Crouch |
| Mouse, left / right button | Look, fire / aim |
| R, G | Reload, throw grenade |
| 1 2 3 or wheel | Primary, pistol, rocket launcher |
| Tab | Scores |
| K | Give up and redeploy |
| Esc | Pause |
| F3 | Performance figures |

Ammunition refills on objectives your side holds securely, and at your base.

## Change it without code

- `data/weapons.json`: every weapon, plus which weapon each AI role carries
- `data/factions.json`: names and colours
- `data/maps/harrow_valley.json`: objectives, hills, roads, forests, buildings

More in `docs/ARCHITECTURE.md` and `docs/ROADMAP.md`.
